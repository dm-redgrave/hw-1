import json
import logging
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path

from airflow import DAG
from airflow.decorators import task
from airflow.exceptions import AirflowFailException
from airflow.models.param import Param
from airflow.operators.bash import BashOperator
from airflow.providers.postgres.hooks.postgres import PostgresHook

ROOT = Path(__file__).resolve().parents[1]


def read_sql(filename):
    return (ROOT / "sql" / filename).read_text(encoding="utf-8")


@contextmanager
def db_cursor():
    conn = PostgresHook(postgres_conn_id="earthquakes").get_conn()
    try:
        with conn, conn.cursor() as cursor:
            yield cursor
    finally:
        conn.close()


@task
def extract_to_stg(params):
    batch_id = params["batch_id"]
    data = (ROOT / "sample_data" / f"{batch_id}.geojson").read_text(encoding="utf-8")
    payload = json.loads(data)
    events = payload["features"]
    if not events or len(events) != payload["metadata"]["count"]:
        raise AirflowFailException("Unexpected event count in the USGS response")

    logging.info("Batch %s, source events: %s", batch_id, len(events))
    values = (batch_id, data)
    with db_cursor() as cursor:
        cursor.execute("""
            INSERT INTO stg.earthquake_batches (batch_id, payload)
            VALUES (%s, %s::jsonb)
            ON CONFLICT (batch_id) DO NOTHING
        """, values)
        if cursor.rowcount == 0:
            cursor.execute("""
                SELECT 1 FROM stg.earthquake_batches
                WHERE batch_id = %s AND payload = %s::jsonb
            """, values)
            if not cursor.fetchone():
                raise AirflowFailException("Use a new batch ID for changed data")
    return batch_id


@task
def check_quality(batch_id):
    with db_cursor() as cursor:
        cursor.execute(read_sql("check_quality.sql"), (batch_id,))
        size, unique, bad_coords, bad_mag = cursor.fetchone()
    if not size or size != unique or bad_coords or bad_mag:
        raise AirflowFailException(
            f"Batch {batch_id}: rows={size}, unique IDs={unique}, "
            f"invalid coordinates={bad_coords}, invalid magnitudes={bad_mag}"
        )
    logging.info("Batch %s passed quality checks for %s events", batch_id, size)
    return batch_id


@task
def load_ods(batch_id):
    with db_cursor() as cursor:
        cursor.execute(read_sql("load_ods.sql"), (batch_id,))
        changed = cursor.rowcount
        cursor.execute(read_sql("verify_ods.sql"), (batch_id,))
        total, unique, missing = cursor.fetchone()
        if total != unique or missing:
            raise AirflowFailException(
                f"ODS verification failed: rows={total}, unique IDs={unique}, "
                f"missing or outdated={missing}"
            )
        cursor.execute("""
            UPDATE stg.earthquake_batches SET processed_at = now()
            WHERE batch_id = %s AND processed_at IS NULL
        """, (batch_id,))
    logging.info(
        "Batch %s, inserted or updated: %s, ODS rows: %s, unique IDs: %s",
        batch_id, changed, total, unique
    )


with DAG(
    dag_id="earthquakes",
    start_date=datetime(2026, 1, 1, tzinfo=timezone.utc),
    schedule=None,
    catchup=False,
    max_active_runs=1,
    default_args={"retries": 2, "retry_delay": timedelta(seconds=15)},
    params={"batch_id": Param("batch_001", type="string", pattern=r"^batch_[0-9]{3}$")}
) as dag:
    staged = extract_to_stg()
    checked = check_quality(staged)
    build_history = BashOperator(
        task_id="build_history",
        cwd=str(ROOT / "dbt"),
        bash_command="/opt/dbt-venv/bin/dbt build --profiles-dir . --no-use-colors"
    )
    load_ods(checked) >> build_history
