WITH incoming AS (
    SELECT
        feature ->> 'id' AS event_id,
        to_timestamp((feature #>> '{properties,updated}')::bigint / 1000.0) AS updated_at
    FROM stg.earthquake_batches AS b
    CROSS JOIN LATERAL jsonb_array_elements(b.payload -> 'features') AS f(feature)
    WHERE b.batch_id = %s
)
SELECT
    count(*) AS total_rows,
    count(DISTINCT event_id) AS unique_ids,
    (
        SELECT count(*)
        FROM incoming AS i
        LEFT JOIN ods.earthquakes AS e ON e.event_id = i.event_id
        WHERE e.event_id IS NULL OR e.updated_at < i.updated_at
    ) AS missing_or_outdated
FROM ods.earthquakes;
