WITH current_versions AS (
    SELECT event_id, magnitude
    FROM {{ ref('magnitude_history') }}
    WHERE is_current
)
SELECT event_id
FROM {{ source('ods', 'earthquakes') }} AS e
FULL JOIN current_versions AS h USING (event_id)
GROUP BY event_id, e.magnitude
HAVING count(h.event_id) <> 1 OR min(h.magnitude) IS DISTINCT FROM e.magnitude
