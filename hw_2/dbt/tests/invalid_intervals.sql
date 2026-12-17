WITH versions AS (
    SELECT
        event_id, valid_from, valid_to, is_current, magnitude,
        lead(valid_from) OVER w AS next_start,
        lag(magnitude) OVER w AS previous_magnitude
    FROM {{ ref('magnitude_history') }}
    WINDOW w AS (PARTITION BY event_id ORDER BY valid_from)
)
SELECT *
FROM versions
WHERE valid_from IS NULL
   OR valid_to <= valid_from
   OR valid_to IS DISTINCT FROM next_start
   OR is_current IS DISTINCT FROM (valid_to IS NULL)
   OR magnitude = previous_magnitude
