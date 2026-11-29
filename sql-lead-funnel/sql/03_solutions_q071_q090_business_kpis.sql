-- =====================================================================================
-- Solutions Q71-Q90 | Business & KPI Analysis | PostgreSQL
-- SLA definition used here: first contact within 15 minutes of assignment.
-- Leads never contacted (first_contact_at IS NULL) count as SLA misses.
-- =====================================================================================


-- Q71. SLA compliance: % of assigned leads first contacted within 15 minutes
SELECT COUNT(*)                                                                    AS assigned_leads,
       COUNT(*) FILTER (WHERE first_contact_at <= assigned_at + INTERVAL '15 minutes') AS within_sla,
       ROUND(100.0 * COUNT(*) FILTER (WHERE first_contact_at <= assigned_at + INTERVAL '15 minutes')
                   / COUNT(*), 2)                                                  AS sla_compliance_pct
FROM lead_assignments;

-- Q72. SLA breaches (contacted, but late) with minutes over the 15-minute limit
SELECT a.assignment_id, a.lead_id, a.counselor_id, a.assigned_at, a.first_contact_at,
       ROUND(EXTRACT(EPOCH FROM (a.first_contact_at - a.assigned_at)) / 60 - 15, 1) AS minutes_late
FROM lead_assignments a
WHERE a.first_contact_at > a.assigned_at + INTERVAL '15 minutes'
ORDER BY minutes_late DESC;

-- Q73. Average first-response time by counselor (minutes)
SELECT c.counselor_id, c.name, c.team,
       COUNT(*) AS contacted_leads,
       ROUND(AVG(EXTRACT(EPOCH FROM (a.first_contact_at - a.assigned_at)) / 60)::numeric, 1) AS avg_response_min
FROM lead_assignments a
JOIN counselors c ON c.counselor_id = a.counselor_id
WHERE a.first_contact_at IS NOT NULL
GROUP BY c.counselor_id, c.name, c.team
ORDER BY avg_response_min;

-- Q74. Average first-response time by lead priority (minutes)
SELECT l.priority,
       COUNT(*) AS contacted_leads,
       ROUND(AVG(EXTRACT(EPOCH FROM (a.first_contact_at - a.assigned_at)) / 60)::numeric, 1) AS avg_response_min
FROM lead_assignments a
JOIN leads l ON l.lead_id = a.lead_id
WHERE a.first_contact_at IS NOT NULL
GROUP BY l.priority
ORDER BY avg_response_min;

-- Q75. HOT leads not contacted within 1 hour of assignment (including never contacted)
SELECT l.lead_id, l.full_name, l.score, a.counselor_id, a.assigned_at, a.first_contact_at,
       CASE WHEN a.first_contact_at IS NULL THEN 'Never contacted' ELSE 'Contacted late' END AS issue
FROM leads l
JOIN lead_assignments a ON a.lead_id = l.lead_id
WHERE l.priority = 'HOT'
  AND (a.first_contact_at IS NULL OR a.first_contact_at > a.assigned_at + INTERVAL '1 hour')
ORDER BY a.assigned_at DESC;

-- Q76. Weekly KPI report: leads, HOT %, contacted %, enrolled %
WITH lead_flags AS (
  SELECT l.lead_id, l.created_at, l.priority,
         (a.first_contact_at IS NOT NULL)                                   AS contacted,
         EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = l.lead_id)   AS enrolled
  FROM leads l
  LEFT JOIN lead_assignments a ON a.lead_id = l.lead_id
)
SELECT DATE_TRUNC('week', created_at)::date AS week_start,
       COUNT(*)                                                         AS leads,
       ROUND(100.0 * COUNT(*) FILTER (WHERE priority = 'HOT') / COUNT(*), 1) AS hot_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE contacted)        / COUNT(*), 1) AS contacted_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE enrolled)         / COUNT(*), 1) AS enrolled_pct
FROM lead_flags
GROUP BY 1
ORDER BY 1;

-- Q77. Score buckets with conversion rate: does a higher score really mean a better lead?
SELECT (LEAST(l.score, 99) / 20) * 20                         AS bucket_start,
       (LEAST(l.score, 99) / 20) * 20 + 19                    AS bucket_end,
       COUNT(DISTINCT l.lead_id)                              AS leads,
       COUNT(DISTINCT e.lead_id)                              AS converted,
       ROUND(100.0 * COUNT(DISTINCT e.lead_id) / COUNT(DISTINCT l.lead_id), 2) AS conversion_pct
FROM leads l
LEFT JOIN enrollments e ON e.lead_id = l.lead_id
GROUP BY 1, 2
ORDER BY 1;

-- Q78. Best experience_level x start_timeline combinations (min 30 leads for a fair sample)
SELECT l.experience_level, l.start_timeline,
       COUNT(DISTINCT l.lead_id) AS leads,
       COUNT(DISTINCT e.lead_id) AS converted,
       ROUND(100.0 * COUNT(DISTINCT e.lead_id) / COUNT(DISTINCT l.lead_id), 2) AS conversion_pct
FROM leads l
LEFT JOIN enrollments e ON e.lead_id = l.lead_id
GROUP BY l.experience_level, l.start_timeline
HAVING COUNT(DISTINCT l.lead_id) >= 30
ORDER BY conversion_pct DESC;

-- Q79. CAC by source = total marketing spend / converted leads
WITH spend AS (
  SELECT source, SUM(spend) AS total_spend FROM marketing_spend GROUP BY source
),
conv AS (
  SELECT l.source, COUNT(DISTINCT e.lead_id) AS converted
  FROM leads l
  JOIN enrollments e ON e.lead_id = l.lead_id
  GROUP BY l.source
)
SELECT s.source, s.total_spend, COALESCE(c.converted, 0) AS converted_leads,
       ROUND(s.total_spend / NULLIF(c.converted, 0), 0) AS cac
FROM spend s
LEFT JOIN conv c ON c.source = s.source
ORDER BY cac;

-- Q80. CAC by source and month (conversions attributed to the month the lead was created)
WITH conv AS (
  SELECT DATE_TRUNC('month', l.created_at)::date AS month, l.source,
         COUNT(DISTINCT e.lead_id) AS converted
  FROM leads l
  JOIN enrollments e ON e.lead_id = l.lead_id
  GROUP BY 1, 2
)
SELECT s.month, s.source, s.spend, COALESCE(c.converted, 0) AS converted_leads,
       ROUND(s.spend / NULLIF(c.converted, 0), 0) AS cac
FROM marketing_spend s
LEFT JOIN conv c ON c.month = s.month AND c.source = s.source
ORDER BY s.month, s.source;

-- Q81. Revenue per lead by source (net of refunds)
WITH lead_rev AS (
  SELECT e.lead_id,
         SUM(CASE p.status WHEN 'Success' THEN p.amount WHEN 'Refunded' THEN -p.amount ELSE 0 END) AS net_revenue
  FROM enrollments e
  JOIN payments p ON p.enrollment_id = e.enrollment_id
  GROUP BY e.lead_id
)
SELECT l.source,
       COUNT(*)                                          AS leads,
       COALESCE(SUM(r.net_revenue), 0)                   AS net_revenue,
       ROUND(COALESCE(SUM(r.net_revenue), 0) / COUNT(*), 0) AS revenue_per_lead
FROM leads l
LEFT JOIN lead_rev r ON r.lead_id = l.lead_id
GROUP BY l.source
ORDER BY revenue_per_lead DESC;

-- Q82. Best hour of day for connected calls (min 50 calls per hour)
SELECT EXTRACT(HOUR FROM call_time)::int AS hour_of_day,
       COUNT(*)                          AS calls,
       ROUND(100.0 * COUNT(*) FILTER (WHERE outcome = 'Connected') / COUNT(*), 1) AS connect_rate_pct
FROM calls
GROUP BY 1
HAVING COUNT(*) >= 50
ORDER BY connect_rate_pct DESC;

-- Q83. Workload imbalance: counselors carrying more than 1.5x their team's average lead count
--      (window functions can't be used in WHERE, so the flag is computed in a second CTE)
WITH load AS (
  SELECT c.counselor_id, c.name, c.team, COUNT(a.assignment_id) AS leads
  FROM counselors c
  LEFT JOIN lead_assignments a ON a.counselor_id = c.counselor_id
  GROUP BY c.counselor_id, c.name, c.team
),
with_avg AS (
  SELECT name, team, leads,
         AVG(leads) OVER (PARTITION BY team) AS team_avg
  FROM load
)
SELECT name, team, leads,
       ROUND(team_avg, 1)                       AS team_avg,
       ROUND(leads / NULLIF(team_avg, 0), 2)    AS x_team_avg
FROM with_avg
WHERE leads > 1.5 * team_avg
ORDER BY x_team_avg DESC;

-- Q84. Leads assigned 48+ hours ago with no call logged
SELECT a.assignment_id, a.lead_id, a.counselor_id, a.assigned_at,
       ROUND(EXTRACT(EPOCH FROM (NOW() - a.assigned_at)) / 3600) AS hours_waiting
FROM lead_assignments a
WHERE a.assigned_at < NOW() - INTERVAL '48 hours'
  AND NOT EXISTS (SELECT 1 FROM calls c WHERE c.lead_id = a.lead_id)
ORDER BY a.assigned_at;

-- Q85. Funnel: Lead -> Contacted -> Connected -> Enrolled -> Paid, with drop-off at each step
WITH f AS (
  SELECT l.lead_id,
         (a.first_contact_at IS NOT NULL) AS contacted,
         EXISTS (SELECT 1 FROM calls c WHERE c.lead_id = l.lead_id AND c.outcome = 'Connected') AS connected,
         EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = l.lead_id)                       AS enrolled,
         EXISTS (SELECT 1 FROM enrollments e
                 JOIN payments p ON p.enrollment_id = e.enrollment_id AND p.status = 'Success'
                 WHERE e.lead_id = l.lead_id)                                                   AS paid
  FROM leads l
  LEFT JOIN lead_assignments a ON a.lead_id = l.lead_id
),
stages AS (
  SELECT 1 AS ord, 'Lead'      AS stage, COUNT(*)                          AS n FROM f
  UNION ALL SELECT 2, 'Contacted', COUNT(*) FILTER (WHERE contacted) FROM f
  UNION ALL SELECT 3, 'Connected', COUNT(*) FILTER (WHERE connected) FROM f
  UNION ALL SELECT 4, 'Enrolled',  COUNT(*) FILTER (WHERE enrolled)  FROM f
  UNION ALL SELECT 5, 'Paid',      COUNT(*) FILTER (WHERE paid)      FROM f
)
SELECT stage, n,
       ROUND(100.0 * n / FIRST_VALUE(n) OVER (ORDER BY ord), 1)                        AS pct_of_leads,
       ROUND(100.0 * (LAG(n) OVER (ORDER BY ord) - n)
                   / NULLIF(LAG(n) OVER (ORDER BY ord), 0), 1)                         AS dropoff_from_prev_pct
FROM stages
ORDER BY ord;

-- Q86. The same funnel split by source (one row per source)
WITH f AS (
  SELECT l.lead_id, l.source,
         (a.first_contact_at IS NOT NULL) AS contacted,
         EXISTS (SELECT 1 FROM calls c WHERE c.lead_id = l.lead_id AND c.outcome = 'Connected') AS connected,
         EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = l.lead_id)                       AS enrolled,
         EXISTS (SELECT 1 FROM enrollments e
                 JOIN payments p ON p.enrollment_id = e.enrollment_id AND p.status = 'Success'
                 WHERE e.lead_id = l.lead_id)                                                   AS paid
  FROM leads l
  LEFT JOIN lead_assignments a ON a.lead_id = l.lead_id
)
SELECT source,
       COUNT(*)                                   AS leads,
       COUNT(*) FILTER (WHERE contacted)          AS contacted,
       COUNT(*) FILTER (WHERE connected)          AS connected,
       COUNT(*) FILTER (WHERE enrolled)           AS enrolled,
       COUNT(*) FILTER (WHERE paid)               AS paid,
       ROUND(100.0 * COUNT(*) FILTER (WHERE connected) / NULLIF(COUNT(*) FILTER (WHERE contacted), 0), 1) AS connect_rate_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE enrolled)  / NULLIF(COUNT(*) FILTER (WHERE connected), 0), 1) AS connected_to_enrolled_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE enrolled)  / COUNT(*), 2)                                      AS lead_to_enrolled_pct
FROM f
GROUP BY source
ORDER BY lead_to_enrolled_pct DESC;

-- Q87. Does a bigger discount improve payment completion?
--      Only enrollments older than 90 days, so EMI instalments have had time to fall due.
--      "Completed payment" = successful payments cover the net fee.
WITH enr AS (
  SELECT e.enrollment_id, e.discount_pct,
         ROUND(co.fee * (1 - e.discount_pct / 100), 0) AS net_fee,
         COALESCE((SELECT SUM(p.amount) FROM payments p
                   WHERE p.enrollment_id = e.enrollment_id AND p.status = 'Success'), 0) AS paid
  FROM enrollments e
  JOIN courses co ON co.course_id = e.course_id
  WHERE e.status <> 'Dropped'
    AND e.enrolled_on <= CURRENT_DATE - 90
)
SELECT discount_pct,
       COUNT(*) AS enrollments,
       COUNT(*) FILTER (WHERE paid >= net_fee - 1) AS fully_paid,
       ROUND(100.0 * COUNT(*) FILTER (WHERE paid >= net_fee - 1) / COUNT(*), 1) AS completion_pct
FROM enr
GROUP BY discount_pct
ORDER BY discount_pct;

-- Q88. Top 10 customers by lifetime value (net of refunds)
SELECT l.lead_id, l.full_name, l.city,
       COUNT(DISTINCT e.enrollment_id) AS enrollments,
       SUM(CASE p.status WHEN 'Success' THEN p.amount WHEN 'Refunded' THEN -p.amount ELSE 0 END) AS lifetime_value
FROM leads l
JOIN enrollments e ON e.lead_id = l.lead_id
JOIN payments p    ON p.enrollment_id = e.enrollment_id
GROUP BY l.lead_id, l.full_name, l.city
ORDER BY lifetime_value DESC
LIMIT 10;

-- Q89. Pipeline forecast for live HOT leads (created in the last 30 days, not yet enrolled)
--      expected revenue = open HOT leads x historical HOT conversion rate x average net fee
WITH hot_hist AS (
  SELECT COUNT(DISTINCT l.lead_id) AS hot_leads,
         COUNT(DISTINCT e.lead_id) AS hot_converted
  FROM leads l
  LEFT JOIN enrollments e ON e.lead_id = l.lead_id
  WHERE l.priority = 'HOT'
    AND l.created_at < CURRENT_DATE - INTERVAL '30 days'    -- only leads old enough to have converted
),
avg_fee AS (
  SELECT AVG(co.fee * (1 - e.discount_pct / 100)) AS avg_net_fee
  FROM enrollments e JOIN courses co ON co.course_id = e.course_id
),
open_hot AS (
  SELECT COUNT(*) AS open_hot_leads
  FROM leads l
  WHERE l.priority = 'HOT'
    AND l.created_at >= CURRENT_DATE - INTERVAL '30 days'
    AND NOT EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = l.lead_id)
)
SELECT o.open_hot_leads,
       ROUND(100.0 * h.hot_converted / h.hot_leads, 2)                                  AS hot_conversion_pct,
       ROUND(a.avg_net_fee, 0)                                                         AS avg_net_fee,
       ROUND(o.open_hot_leads * (1.0 * h.hot_converted / h.hot_leads) * a.avg_net_fee, 0) AS expected_revenue
FROM open_hot o, hot_hist h, avg_fee a;

-- Q90. Early drop-offs by course.
--      The schema has no "dropped_on" date, so an early drop is proxied by:
--      status = 'Dropped' AND a refund was issued within 30 days of enrollment.
SELECT co.course_name,
       COUNT(DISTINCT e.enrollment_id)                         AS early_drops,
       ROUND(COUNT(DISTINCT e.enrollment_id) * 100.0
         / NULLIF((SELECT COUNT(*) FROM enrollments e2 WHERE e2.course_id = co.course_id), 0), 1) AS pct_of_course_enrollments
FROM enrollments e
JOIN courses co  ON co.course_id = e.course_id
JOIN payments p  ON p.enrollment_id = e.enrollment_id AND p.status = 'Refunded'
WHERE e.status = 'Dropped'
  AND p.paid_on - e.enrolled_on <= 30
GROUP BY co.course_id, co.course_name
ORDER BY early_drops DESC;
