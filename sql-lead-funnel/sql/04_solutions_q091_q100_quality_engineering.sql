-- =====================================================================================
-- Solutions Q91-Q100 | Data Quality & SQL Engineering | PostgreSQL
-- =====================================================================================


-- Q91. Invalid emails (present but not a valid address pattern)
SELECT lead_id, full_name, email
FROM leads
WHERE email IS NOT NULL
  AND TRIM(email) <> ''
  AND email !~* '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'
ORDER BY lead_id;

-- Q92. Phone numbers that are not exactly 10 digits once formatting is stripped
SELECT lead_id, full_name, phone,
       REGEXP_REPLACE(phone, '\D', '', 'g')                  AS digits_only,
       LENGTH(REGEXP_REPLACE(phone, '\D', '', 'g'))          AS digit_count
FROM leads
WHERE phone IS NULL
   OR LENGTH(REGEXP_REPLACE(phone, '\D', '', 'g')) <> 10
ORDER BY digit_count, lead_id;

-- Q93. Standardise city names: distinct count before vs after cleaning
SELECT COUNT(DISTINCT city)                    AS distinct_cities_raw,
       COUNT(DISTINCT INITCAP(TRIM(city)))     AS distinct_cities_clean
FROM leads;

-- Which raw spellings collapse into the same city?
SELECT INITCAP(TRIM(city)) AS clean_city,
       ARRAY_AGG(DISTINCT city ORDER BY city) AS raw_variants,
       COUNT(*) AS leads
FROM leads
GROUP BY INITCAP(TRIM(city))
HAVING COUNT(DISTINCT city) > 1
ORDER BY leads DESC;

-- Q94. Orphan payments: no matching enrollment (anti-join)
SELECT p.payment_id, p.enrollment_id, p.amount, p.paid_on, p.method, p.status
FROM payments p
LEFT JOIN enrollments e ON e.enrollment_id = p.enrollment_id
WHERE e.enrollment_id IS NULL
ORDER BY p.paid_on;

-- Q95. Index recommendation for the SLA query (Q71 / Q72 / Q75)
-- Step 1: baseline plan
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FILTER (WHERE first_contact_at <= assigned_at + INTERVAL '15 minutes')
FROM lead_assignments
WHERE assigned_at >= CURRENT_DATE - INTERVAL '30 days';

-- Step 2: add indexes that match the filter and the join keys
CREATE INDEX IF NOT EXISTS idx_assign_assigned_at     ON lead_assignments (assigned_at) INCLUDE (first_contact_at);
CREATE INDEX IF NOT EXISTS idx_assign_lead_id         ON lead_assignments (lead_id);
CREATE INDEX IF NOT EXISTS idx_assign_counselor_id    ON lead_assignments (counselor_id);
CREATE INDEX IF NOT EXISTS idx_calls_lead_id_time     ON calls (lead_id, call_time);
CREATE INDEX IF NOT EXISTS idx_enrollments_lead_id    ON enrollments (lead_id);
CREATE INDEX IF NOT EXISTS idx_payments_enrollment_id ON payments (enrollment_id, status);
ANALYZE lead_assignments;

-- Step 3: re-run the same EXPLAIN and compare the plan node and execution time
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FILTER (WHERE first_contact_at <= assigned_at + INTERVAL '15 minutes')
FROM lead_assignments
WHERE assigned_at >= CURRENT_DATE - INTERVAL '30 days';
-- Expect the plan to move from "Seq Scan" to an "Index Only Scan" / "Bitmap Index Scan"
-- on idx_assign_assigned_at. On a small table the planner may still pick a Seq Scan;
-- the benefit shows when you regenerate the data with --leads 500000.

-- Q96. Reporting view for the weekly KPI report
CREATE OR REPLACE VIEW v_weekly_kpi AS
WITH lead_flags AS (
  SELECT l.lead_id, l.created_at, l.priority,
         (a.first_contact_at IS NOT NULL) AS contacted,
         (a.first_contact_at <= a.assigned_at + INTERVAL '15 minutes') AS within_sla,
         EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = l.lead_id) AS enrolled
  FROM leads l
  LEFT JOIN lead_assignments a ON a.lead_id = l.lead_id
)
SELECT DATE_TRUNC('week', created_at)::date AS week_start,
       COUNT(*)                                                                  AS leads,
       ROUND(100.0 * COUNT(*) FILTER (WHERE priority = 'HOT') / COUNT(*), 1)     AS hot_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE contacted)        / COUNT(*), 1)     AS contacted_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE within_sla)       / COUNT(*), 1)     AS sla_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE enrolled)         / COUNT(*), 1)     AS enrolled_pct
FROM lead_flags
GROUP BY 1;

SELECT * FROM v_weekly_kpi ORDER BY week_start DESC LIMIT 8;

-- Q97. Function: assign a lead to the counselor with the fewest "open" leads.
--      Open lead = assigned in the last 14 days and not yet enrolled.
--      Only counselors who have already joined are eligible; ties go to the lowest id.
CREATE OR REPLACE FUNCTION assign_lead(p_lead_id INT)
RETURNS INT
LANGUAGE plpgsql
AS $$
DECLARE
  v_counselor_id INT;
BEGIN
  SELECT c.counselor_id
  INTO v_counselor_id
  FROM counselors c
  LEFT JOIN lead_assignments a
         ON a.counselor_id = c.counselor_id
        AND a.assigned_at >= NOW() - INTERVAL '14 days'
        AND NOT EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = a.lead_id)
  WHERE c.joined_on <= CURRENT_DATE
  GROUP BY c.counselor_id
  ORDER BY COUNT(a.assignment_id), c.counselor_id
  LIMIT 1;

  INSERT INTO lead_assignments (lead_id, counselor_id, assigned_at)
  VALUES (p_lead_id, v_counselor_id, NOW());

  RETURN v_counselor_id;
END;
$$;

-- Try it on a lead that has no assignment yet (about 2% of leads were never assigned):
-- SELECT l.lead_id FROM leads l WHERE NOT EXISTS (SELECT 1 FROM lead_assignments a WHERE a.lead_id = l.lead_id) LIMIT 1;
-- SELECT assign_lead(<that lead_id>);

-- Q98. Trigger: block a duplicate lead (same email within 30 days), mirroring the n8n dedupe rule.
--      Create this AFTER loading the data (the synthetic data contains duplicates on purpose).
CREATE OR REPLACE FUNCTION block_duplicate_lead()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.email IS NOT NULL AND TRIM(NEW.email) <> '' THEN
    IF EXISTS (
      SELECT 1
      FROM leads l
      WHERE LOWER(TRIM(l.email)) = LOWER(TRIM(NEW.email))
        AND l.created_at > COALESCE(NEW.created_at, NOW()) - INTERVAL '30 days'
    ) THEN
      RAISE EXCEPTION 'Duplicate lead: % already submitted within the last 30 days', NEW.email
        USING ERRCODE = 'unique_violation';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_block_duplicate_lead ON leads;
CREATE TRIGGER trg_block_duplicate_lead
  BEFORE INSERT ON leads
  FOR EACH ROW EXECUTE FUNCTION block_duplicate_lead();

-- Test (run inside a transaction and roll back):
-- BEGIN;
--   INSERT INTO leads (full_name, email, created_at) VALUES ('Test One', 'dup.test@example.com', NOW());
--   INSERT INTO leads (full_name, email, created_at) VALUES ('Test One', 'DUP.test@example.com', NOW());  -- fails
-- ROLLBACK;

-- Q99. Pivot: monthly successful revenue by course (one column per course)
SELECT DATE_TRUNC('month', p.paid_on)::date AS month,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'Data Science & AI Program')       AS data_science_ai,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'Data Analytics & BI Program')     AS data_analytics_bi,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'Business Analytics Bootcamp')     AS business_analytics,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'GenAI & Agentic AI Program')      AS genai_agentic_ai,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'Full Stack Web Development')      AS full_stack,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'DevOps & Cloud Engineering')      AS devops_cloud,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'Product Management Essentials')   AS product_mgmt,
       SUM(p.amount) FILTER (WHERE p.status = 'Success' AND co.course_name = 'SQL & Python Foundations')        AS sql_python,
       SUM(p.amount) FILTER (WHERE p.status = 'Success')                                                         AS total
FROM payments p
JOIN enrollments e ON e.enrollment_id = p.enrollment_id
JOIN courses co    ON co.course_id    = e.course_id
GROUP BY 1
ORDER BY 1;
-- (Revenue here is gross successful payments. Use the Q68 pattern if you want it net of refunds.)

-- Q100. One dashboard-ready query: monthly KPIs by source (for Power BI / Tableau)
--       Grain: lead-created month x source. Revenue and conversions are attributed back to the
--       month the lead was created, so CAC and ROAS compare like with like.
WITH base AS (
  SELECT l.lead_id,
         DATE_TRUNC('month', l.created_at)::date AS month,
         l.source, l.priority,
         a.assigned_at, a.first_contact_at
  FROM leads l
  LEFT JOIN lead_assignments a ON a.lead_id = l.lead_id
),
converted AS (
  SELECT DISTINCT lead_id FROM enrollments
),
lead_revenue AS (
  SELECT e.lead_id,
         SUM(CASE p.status WHEN 'Success' THEN p.amount WHEN 'Refunded' THEN -p.amount ELSE 0 END) AS net_revenue
  FROM enrollments e
  JOIN payments p ON p.enrollment_id = e.enrollment_id
  GROUP BY e.lead_id
),
kpi AS (
  SELECT b.month, b.source,
         COUNT(*)                                                                             AS leads,
         COUNT(*) FILTER (WHERE b.priority = 'HOT')                                           AS hot_leads,
         ROUND(100.0 * COUNT(*) FILTER (WHERE b.first_contact_at <= b.assigned_at + INTERVAL '15 minutes')
                     / COUNT(*), 1)                                                           AS sla_pct,
         COUNT(c.lead_id)                                                                     AS converted_leads,
         ROUND(100.0 * COUNT(c.lead_id) / COUNT(*), 2)                                        AS conversion_pct,
         COALESCE(SUM(r.net_revenue), 0)                                                      AS net_revenue
  FROM base b
  LEFT JOIN converted c     ON c.lead_id = b.lead_id
  LEFT JOIN lead_revenue r  ON r.lead_id = b.lead_id
  GROUP BY b.month, b.source
)
SELECT k.month, k.source, k.leads, k.hot_leads, k.sla_pct,
       k.converted_leads, k.conversion_pct, k.net_revenue,
       s.spend                                             AS marketing_spend,
       ROUND(s.spend / NULLIF(k.converted_leads, 0), 0)    AS cac,
       ROUND(k.net_revenue / NULLIF(s.spend, 0), 2)        AS revenue_per_rupee_spent
FROM kpi k
LEFT JOIN marketing_spend s ON s.month = k.month AND s.source = k.source
ORDER BY k.month, k.source;
