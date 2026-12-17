WITH events AS (
    SELECT
        NULLIF(trim(feature ->> 'id'), '') AS event_id,
        (feature #>> '{geometry,coordinates,0}')::double precision AS longitude,
        (feature #>> '{geometry,coordinates,1}')::double precision AS latitude,
        (feature #>> '{properties,mag}')::double precision AS magnitude
    FROM stg.earthquake_batches AS b
    CROSS JOIN LATERAL jsonb_array_elements(b.payload -> 'features') AS f(feature)
    WHERE b.batch_id = %s
)
SELECT
    count(*) AS batch_size,
    count(DISTINCT event_id) AS unique_ids,
    count(*) FILTER (
        WHERE (longitude BETWEEN -180 AND 180 AND latitude BETWEEN -90 AND 90) IS NOT TRUE
    ) AS invalid_coordinates,
    count(*) FILTER (WHERE (magnitude >= 4.5) IS NOT TRUE) AS invalid_magnitudes
FROM events;
