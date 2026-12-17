INSERT INTO ods.earthquakes AS current_event (
    event_id, occurred_at, magnitude, place, longitude, latitude,
    depth_km, updated_at, batch_id
)
SELECT
    feature ->> 'id',
    to_timestamp((feature #>> '{properties,time}')::bigint / 1000.0),
    (feature #>> '{properties,mag}')::double precision,
    feature #>> '{properties,place}',
    (feature #>> '{geometry,coordinates,0}')::double precision,
    (feature #>> '{geometry,coordinates,1}')::double precision,
    (feature #>> '{geometry,coordinates,2}')::double precision,
    to_timestamp((feature #>> '{properties,updated}')::bigint / 1000.0),
    b.batch_id
FROM stg.earthquake_batches AS b
CROSS JOIN LATERAL jsonb_array_elements(b.payload -> 'features') AS f(feature)
WHERE b.batch_id = %s AND b.processed_at IS NULL
ON CONFLICT (event_id) DO UPDATE SET
    occurred_at = EXCLUDED.occurred_at,
    magnitude   = EXCLUDED.magnitude,
    place       = EXCLUDED.place,
    longitude   = EXCLUDED.longitude,
    latitude    = EXCLUDED.latitude,
    depth_km    = EXCLUDED.depth_km,
    updated_at  = EXCLUDED.updated_at,
    batch_id    = EXCLUDED.batch_id
WHERE EXCLUDED.updated_at > current_event.updated_at;
