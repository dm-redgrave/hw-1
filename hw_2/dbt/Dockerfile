FROM apache/airflow:2.11.0-python3.11

USER root
COPY requirements.txt /tmp/dbt-requirements.txt
RUN python -m venv /opt/dbt-venv \
    && /opt/dbt-venv/bin/python -m pip install --no-cache-dir -r /tmp/dbt-requirements.txt \
    && /opt/dbt-venv/bin/python -m pip check
USER airflow

ENV DBT_SEND_ANONYMOUS_USAGE_STATS=false \
    DBT_LOG_PATH=/tmp/dbt-logs \
    DBT_TARGET_PATH=/tmp/dbt-target
