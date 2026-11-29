-- =====================================================================================
-- Solutions Q41-Q70 | Subqueries, CTEs & Window Functions | PostgreSQL
-- Refund rows are stored as separate payments with status = 'Refunded' (amount = the
-- original payment refunded), so net revenue = Success - Refunded.
-- =====================================================================================


-- Q41. Leads scoring above the overall average
SELECT lead_id, full_name, score, priority
FROM leads
WHERE score > (SELECT AVG(score) FROM leads)
ORDER BY score DESC;

-- Q42. Leads scoring above the average of their own source (correlated subquery)
SELECT l.lead_id, l.full_name, l.source, l.score
FROM leads l
WHERE l.score > (SELECT AVG(l2.score) FROM leads l2 WHERE l2.source = l.source)
ORDER BY l.source, l.score DESC;

-- Q43. Second-highest-fee course without LIMIT/OFFSET
SELECT course_id, course_name, fee
FROM courses
WHERE fee = (
  SELECT MAX(fee) FROM courses
  WHERE fee < (SELECT MAX(fee) FROM courses)
);

-- Q44. Rank counselors by enrollments within each team
WITH enr AS (
  SELECT c.counselor_id, c.name, c.team, COUNT(e.enrollment_id) AS enrollments
  FROM counselors c
  LEFT JOIN lead_assignments a ON a.counselor_id = c.counselor_id
  LEFT JOIN enrollments e      ON e.lead_id      = a.lead_id
  GROUP BY c.counselor_id, c.name, c.team
)
SELECT team, name, enrollments,
       RANK() OVER (PARTITION BY team ORDER BY enrollments DESC) AS rank_in_team
FROM enr
ORDER BY team, rank_in_team;

-- Q45. Top 3 leads by score within each source
SELECT *
FROM (
  SELECT lead_id, full_name, source, score,
         ROW_NUMBER() OVER (PARTITION BY source ORDER BY score DESC, lead_id) AS rn
  FROM leads
) t
WHERE rn <= 3
ORDER BY source, rn;

-- Q46. Running total of daily revenue
WITH daily AS (
  SELECT paid_on, SUM(amount) AS revenue
  FROM payments
  WHERE status = 'Success'
  GROUP BY paid_on
)
SELECT paid_on, revenue,
       SUM(revenue) OVER (ORDER BY paid_on) AS running_revenue
FROM daily
ORDER BY paid_on;

-- Q47. 7-day moving average of daily leads (calendar fills days with zero leads)
WITH bounds AS (
  SELECT MIN(created_at)::date AS d0, MAX(created_at)::date AS d1 FROM leads
),
cal AS (
  SELECT gs::date AS day
  FROM bounds, generate_series(d0::timestamp, d1::timestamp, INTERVAL '1 day') AS gs
),
daily AS (
  SELECT c.day, COUNT(l.lead_id) AS leads
  FROM cal c
  LEFT JOIN leads l ON l.created_at::date = c.day
  GROUP BY c.day
)
SELECT day, leads,
       ROUND(AVG(leads) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS moving_avg_7d
FROM daily
ORDER BY day;

-- Q48. Month-over-month lead growth %
WITH monthly AS (
  SELECT DATE_TRUNC('month', created_at)::date AS month, COUNT(*) AS leads
  FROM leads
  GROUP BY 1
)
SELECT month, leads,
       LAG(leads) OVER (ORDER BY month) AS prev_month,
       ROUND(100.0 * (leads - LAG(leads) OVER (ORDER BY month))
                   / NULLIF(LAG(leads) OVER (ORDER BY month), 0), 1) AS growth_pct
FROM monthly
ORDER BY month;

-- Q49. Month-over-month net revenue growth % (Success minus Refunded)
WITH monthly AS (
  SELECT DATE_TRUNC('month', paid_on)::date AS month,
         SUM(CASE status WHEN 'Success'  THEN amount
                         WHEN 'Refunded' THEN -amount
                         ELSE 0 END) AS net_revenue
  FROM payments
  GROUP BY 1
)
SELECT month, net_revenue,
       ROUND(100.0 * (net_revenue - LAG(net_revenue) OVER (ORDER BY month))
                   / NULLIF(LAG(net_revenue) OVER (ORDER BY month), 0), 1) AS growth_pct
FROM monthly
ORDER BY month;

-- Q50. First and last call outcome for each lead
SELECT DISTINCT lead_id,
       FIRST_VALUE(outcome) OVER w AS first_outcome,
       LAST_VALUE(outcome)  OVER w AS last_outcome
FROM calls
WINDOW w AS (PARTITION BY lead_id ORDER BY call_time
             ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
ORDER BY lead_id;

-- Q51. Gap between consecutive calls to the same lead
SELECT lead_id, call_id, call_time,
       call_time - LAG(call_time) OVER (PARTITION BY lead_id ORDER BY call_time) AS gap_since_previous_call
FROM calls
ORDER BY lead_id, call_time;

-- Q52. Leads with 3 or more "No Answer" calls
SELECT lead_id, COUNT(*) AS no_answer_calls
FROM calls
WHERE outcome = 'No Answer'
GROUP BY lead_id
HAVING COUNT(*) >= 3
ORDER BY no_answer_calls DESC;

-- Q53. Call-duration quartiles
SELECT quartile,
       COUNT(*)          AS calls,
       MIN(duration_sec) AS min_sec,
       MAX(duration_sec) AS max_sec
FROM (
  SELECT duration_sec, NTILE(4) OVER (ORDER BY duration_sec) AS quartile
  FROM calls
) t
GROUP BY quartile
ORDER BY quartile;

-- Q54. Cumulative % of revenue by course (Pareto)
WITH rev AS (
  SELECT co.course_name, SUM(p.amount) AS revenue
  FROM payments p
  JOIN enrollments e ON e.enrollment_id = p.enrollment_id
  JOIN courses co    ON co.course_id    = e.course_id
  WHERE p.status = 'Success'
  GROUP BY co.course_name
)
SELECT course_name, revenue,
       ROUND(100.0 * revenue / SUM(revenue) OVER (), 1)                          AS share_pct,
       ROUND(100.0 * SUM(revenue) OVER (ORDER BY revenue DESC) / SUM(revenue) OVER (), 1) AS cumulative_pct
FROM rev
ORDER BY revenue DESC;

-- Q55. Courses that together make up 80% of revenue
--      (keep every course whose cumulative share BEFORE itself is still under 80%)
WITH rev AS (
  SELECT co.course_name, SUM(p.amount) AS revenue
  FROM payments p
  JOIN enrollments e ON e.enrollment_id = p.enrollment_id
  JOIN courses co    ON co.course_id    = e.course_id
  WHERE p.status = 'Success'
  GROUP BY co.course_name
),
cum AS (
  SELECT course_name, revenue,
         revenue / SUM(revenue) OVER ()                                AS share,
         SUM(revenue) OVER (ORDER BY revenue DESC) / SUM(revenue) OVER () AS cum_share
  FROM rev
)
SELECT course_name, revenue, ROUND(100 * cum_share, 1) AS cumulative_pct
FROM cum
WHERE cum_share - share < 0.80
ORDER BY revenue DESC;

-- Q56. Deduplicate leads by email, keeping the earliest record.
--      Rows with no email can't be matched, so each is kept as its own record.
WITH ranked AS (
  SELECT l.*,
         ROW_NUMBER() OVER (
           PARTITION BY COALESCE(NULLIF(LOWER(TRIM(email)), ''), 'no-email-' || lead_id)
           ORDER BY created_at, lead_id
         ) AS rn
  FROM leads l
)
SELECT lead_id, full_name, email, phone, created_at
FROM ranked
WHERE rn = 1
ORDER BY created_at;
-- To see just the duplicates that would be removed, change the filter to: WHERE rn > 1

-- Q57. Same phone number submitted again within 30 days
SELECT a.lead_id AS first_lead_id, b.lead_id AS repeat_lead_id, a.phone,
       a.created_at AS first_submitted, b.created_at AS repeat_submitted,
       b.created_at - a.created_at AS gap
FROM leads a
JOIN leads b
  ON  a.phone = b.phone
  AND a.lead_id <> b.lead_id
  AND b.created_at >  a.created_at
  AND b.created_at <= a.created_at + INTERVAL '30 days'
ORDER BY a.phone, a.created_at;

-- Q58. Heatmap data: leads by weekday and hour (ISO weekday: 1 = Monday)
SELECT EXTRACT(ISODOW FROM created_at)::int AS weekday_no,
       TO_CHAR(created_at, 'Dy')            AS weekday,
       EXTRACT(HOUR FROM created_at)::int   AS hour_of_day,
       COUNT(*)                             AS leads
FROM leads
GROUP BY 1, 2, 3
ORDER BY 1, 3;

-- Q59. Longest streak of consecutive days that each had at least one lead (gaps & islands)
WITH days AS (
  SELECT DISTINCT created_at::date AS day FROM leads
),
grp AS (
  SELECT day, day - (ROW_NUMBER() OVER (ORDER BY day))::int AS island
  FROM days
)
SELECT MIN(day) AS streak_start, MAX(day) AS streak_end, COUNT(*) AS streak_days
FROM grp
GROUP BY island
ORDER BY streak_days DESC
LIMIT 1;

-- Q60. Counselors whose conversion rate beats their team's overall rate
WITH per_counselor AS (
  SELECT c.counselor_id, c.name, c.team,
         COUNT(DISTINCT a.lead_id) AS leads,
         COUNT(DISTINCT e.lead_id) AS converted
  FROM counselors c
  JOIN lead_assignments a ON a.counselor_id = c.counselor_id
  LEFT JOIN enrollments e ON e.lead_id      = a.lead_id
  GROUP BY c.counselor_id, c.name, c.team
),
rates AS (
  SELECT *,
         100.0 * converted / leads AS conv_pct,
         100.0 * SUM(converted) OVER (PARTITION BY team)
               / SUM(leads)     OVER (PARTITION BY team) AS team_conv_pct
  FROM per_counselor
)
SELECT team, name, leads, converted,
       ROUND(conv_pct, 2) AS conv_pct, ROUND(team_conv_pct, 2) AS team_conv_pct
FROM rates
WHERE conv_pct > team_conv_pct
ORDER BY team, conv_pct DESC;

-- Q61. Median call duration per counselor
SELECT c.name,
       COUNT(*) AS calls,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ca.duration_sec) AS median_duration_sec
FROM calls ca
JOIN counselors c ON c.counselor_id = ca.counselor_id
GROUP BY c.counselor_id, c.name
ORDER BY median_duration_sec DESC;

-- Q62. Leads that enrolled within 7 days of being created
SELECT l.lead_id, l.full_name, l.created_at::date AS created_on, e.enrolled_on,
       e.enrolled_on - l.created_at::date AS days_to_enroll
FROM leads l
JOIN enrollments e ON e.lead_id = l.lead_id
WHERE e.enrolled_on - l.created_at::date BETWEEN 0 AND 7
ORDER BY days_to_enroll, l.lead_id;

-- Q63. Average days from lead creation to enrollment, by source
SELECT l.source,
       COUNT(*) AS enrollments,
       ROUND(AVG(e.enrolled_on - l.created_at::date), 1) AS avg_days_to_enroll
FROM leads l
JOIN enrollments e ON e.lead_id = l.lead_id
GROUP BY l.source
ORDER BY avg_days_to_enroll;

-- Q64. Recursive CTE calendar: days with zero leads
WITH RECURSIVE bounds AS (
  SELECT MIN(created_at)::date AS d0, MAX(created_at)::date AS d1 FROM leads
),
cal AS (
  SELECT d0 AS day, d1 FROM bounds
  UNION ALL
  SELECT day + 1, d1 FROM cal WHERE day < d1
)
SELECT c.day
FROM cal c
LEFT JOIN leads l ON l.created_at::date = c.day
WHERE l.lead_id IS NULL
ORDER BY c.day;
-- (With ~5,000 leads over ~11 months there may be no empty days; try it on a single source:
--  add AND l.source = 'Referral' to the join condition to see gaps.)

-- Q65. Monthly lead cohorts: % enrolled within 30 / 60 / 90 days of lead creation
WITH first_enroll AS (
  SELECT lead_id, MIN(enrolled_on) AS first_enrolled
  FROM enrollments
  GROUP BY lead_id
)
SELECT DATE_TRUNC('month', l.created_at)::date AS cohort_month,
       COUNT(*) AS cohort_size,
       ROUND(100.0 * COUNT(*) FILTER (WHERE f.first_enrolled - l.created_at::date <= 30) / COUNT(*), 2) AS enrolled_30d_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE f.first_enrolled - l.created_at::date <= 60) / COUNT(*), 2) AS enrolled_60d_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE f.first_enrolled - l.created_at::date <= 90) / COUNT(*), 2) AS enrolled_90d_pct
FROM leads l
LEFT JOIN first_enroll f ON f.lead_id = l.lead_id
GROUP BY 1
ORDER BY 1;
-- Recent cohorts look lower only because they haven't had 30/60/90 days to convert yet.

-- Q66. Active counselors per month (at least one call logged)
SELECT DATE_TRUNC('month', call_time)::date AS month,
       COUNT(DISTINCT counselor_id)         AS active_counselors,
       COUNT(*)                             AS calls
FROM calls
GROUP BY 1
ORDER BY 1;

-- Q67. Re-engaged leads: created 90+ days ago but called in the last 30 days
SELECT l.lead_id, l.full_name, l.created_at::date AS created_on,
       MAX(c.call_time) AS last_call
FROM leads l
JOIN calls c ON c.lead_id = l.lead_id
WHERE l.created_at < CURRENT_DATE - INTERVAL '90 days'
  AND c.call_time >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY l.lead_id, l.full_name, l.created_at
ORDER BY last_call DESC;

-- Q68. Net revenue after refunds, by month
SELECT DATE_TRUNC('month', paid_on)::date AS month,
       SUM(amount) FILTER (WHERE status = 'Success')  AS gross_revenue,
       SUM(amount) FILTER (WHERE status = 'Refunded') AS refunds,
       COALESCE(SUM(amount) FILTER (WHERE status = 'Success'), 0)
     - COALESCE(SUM(amount) FILTER (WHERE status = 'Refunded'), 0) AS net_revenue
FROM payments
GROUP BY 1
ORDER BY 1;

-- Q69. Top 2 courses by revenue within each category
WITH rev AS (
  SELECT co.category, co.course_name, SUM(p.amount) AS revenue
  FROM payments p
  JOIN enrollments e ON e.enrollment_id = p.enrollment_id
  JOIN courses co    ON co.course_id    = e.course_id
  WHERE p.status = 'Success'
  GROUP BY co.category, co.course_name
)
SELECT *
FROM (
  SELECT category, course_name, revenue,
         RANK() OVER (PARTITION BY category ORDER BY revenue DESC) AS rnk
  FROM rev
) t
WHERE rnk <= 2
ORDER BY category, rnk;

-- Q70. Each counselor's enrollments this month vs last month.
--      A counselor x month grid is built first so months with zero enrollments are not skipped by LAG.
WITH months AS (
  SELECT gs::date AS month
  FROM generate_series(
         (SELECT DATE_TRUNC('month', MIN(enrolled_on)) FROM enrollments),
         (SELECT DATE_TRUNC('month', MAX(enrolled_on)) FROM enrollments),
         INTERVAL '1 month') AS gs
),
counts AS (
  SELECT a.counselor_id, DATE_TRUNC('month', e.enrolled_on)::date AS month, COUNT(*) AS enrollments
  FROM enrollments e
  JOIN lead_assignments a ON a.lead_id = e.lead_id
  GROUP BY 1, 2
),
grid AS (
  SELECT c.counselor_id, c.name, m.month, COALESCE(ct.enrollments, 0) AS enrollments
  FROM counselors c
  CROSS JOIN months m
  LEFT JOIN counts ct ON ct.counselor_id = c.counselor_id AND ct.month = m.month
)
SELECT name, month, enrollments,
       LAG(enrollments) OVER (PARTITION BY counselor_id ORDER BY month) AS prev_month,
       enrollments - LAG(enrollments) OVER (PARTITION BY counselor_id ORDER BY month) AS change
FROM grid
ORDER BY month DESC, change DESC NULLS LAST, name;
