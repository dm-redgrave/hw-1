\getenv airflow_password AIRFLOW_DB_PASSWORD
\getenv etl_password ETL_DB_PASSWORD

CREATE ROLE airflow LOGIN PASSWORD :'airflow_password';
CREATE DATABASE airflow OWNER airflow;
REVOKE CONNECT ON DATABASE airflow FROM PUBLIC;

CREATE ROLE etl_user LOGIN PASSWORD :'etl_password';
REVOKE CONNECT ON DATABASE earthquakes FROM PUBLIC;
GRANT CONNECT ON DATABASE earthquakes TO etl_user;

CREATE SCHEMA stg AUTHORIZATION etl_user;
CREATE SCHEMA ods AUTHORIZATION etl_user;
SET ROLE etl_user;

CREATE TABLE stg.earthquake_batches (
    batch_id     TEXT PRIMARY KEY,
    payload      JSONB NOT NULL,
    loaded_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    processed_at TIMESTAMPTZ
);

CREATE TABLE ods.earthquakes (
    event_id    TEXT PRIMARY KEY,
    occurred_at TIMESTAMPTZ NOT NULL,
    magnitude   DOUBLE PRECISION NOT NULL,
    place       TEXT,
    longitude   DOUBLE PRECISION NOT NULL,
    latitude    DOUBLE PRECISION NOT NULL,
    depth_km    DOUBLE PRECISION NOT NULL,
    updated_at  TIMESTAMPTZ NOT NULL,
    batch_id    TEXT NOT NULL REFERENCES stg.earthquake_batches (batch_id)
);
