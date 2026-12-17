{{ config(materialized='table') }}

WITH revisions AS (
    SELECT
        event_id, magnitude, updated_at, batch_id,
        lag(magnitude) OVER (PARTITION BY event_id ORDER BY updated_at) AS previous_magnitude
    FROM {{ ref('magnitude_revisions') }}
),
versions AS (
    SELECT
        event_id, magnitude, batch_id,
        updated_at AS valid_from,
        lead(updated_at) OVER (PARTITION BY event_id ORDER BY updated_at) AS valid_to
    FROM revisions
    WHERE magnitude IS DISTINCT FROM previous_magnitude
)
SELECT
    event_id, magnitude, batch_id, valid_from, valid_to,
    valid_to IS NULL AS is_current
FROM versions
