{{ config(materialized='view') }}

WITH revisions AS (
    SELECT
        feature ->> 'id' AS event_id,
        (feature #>> '{properties,mag}')::double precision AS magnitude,
        to_timestamp((feature #>> '{properties,updated}')::bigint / 1000.0) AS updated_at,
        b.batch_id,
        b.processed_at
    FROM {{ source('stg', 'earthquake_batches') }} AS b
    CROSS JOIN LATERAL jsonb_array_elements(b.payload -> 'features') AS f(feature)
    WHERE b.processed_at IS NOT NULL
)
SELECT DISTINCT ON (event_id, updated_at)
    event_id, magnitude, updated_at, batch_id
FROM revisions
ORDER BY event_id, updated_at, processed_at, batch_id
