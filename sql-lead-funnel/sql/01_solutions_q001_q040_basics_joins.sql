-- =====================================================================================
-- Solutions Q1-Q40 | Basics, Aggregation & Joins | PostgreSQL
-- Conventions:
--   * "Revenue" = SUM(payments.amount) WHERE status = 'Success' (gross collected)
--   * "Converted lead" = a lead with at least one row in enrollments
--   * City names are messy on purpose; INITCAP(TRIM(city)) is the cleaned version
-- =====================================================================================


-- ============================ SECTION A: BASICS (Q1-Q15) =============================

-- Q1. Leads created in the last 30 days
SELECT *
FROM leads
WHERE created_at >= CURRENT_DATE - INTERVAL '30 days'
ORDER BY created_at DESC;

-- Q2. Total number of leads
SELECT COUNT(*) AS total_leads
FROM leads;

-- Q3. Leads by source
SELECT source, COUNT(*) AS leads
FROM leads
GROUP BY source
ORDER BY leads DESC;

-- Q4. Distinct cities (raw values; note the inconsistent spellings, fixed later in Q93)
SELECT DISTINCT city
FROM leads
ORDER BY city;

-- Q5. Leads with missing email (NULL or blank)
SELECT lead_id, full_name, phone, source, created_at
FROM leads
WHERE email IS NULL OR TRIM(email) = '';

-- Q6. Top 10 HOT leads by score
SELECT lead_id, full_name, city, source, score
FROM leads
WHERE priority = 'HOT'
ORDER BY score DESC, created_at
LIMIT 10;

-- Q7. Leads from Patna, Ranchi or Lucknow (cleaned city so 'patna ' and 'PATNA' also match)
SELECT lead_id, full_name, INITCAP(TRIM(city)) AS city, source, created_at
FROM leads
WHERE INITCAP(TRIM(city)) IN ('Patna', 'Ranchi', 'Lucknow')
ORDER BY city, created_at;

-- Q8. Course interest contains "Data" (case-insensitive)
SELECT lead_id, full_name, course_interest
FROM leads
WHERE course_interest ILIKE '%data%';

-- Q9. Leads created in October 2026 (half-open range keeps the whole of 31 Oct)
SELECT lead_id, full_name, created_at
FROM leads
WHERE created_at >= DATE '2026-10-01'
  AND created_at <  DATE '2026-11-01'
ORDER BY created_at;

-- Q10. Courses with fee above 50,000
SELECT course_id, course_name, fee
FROM courses
WHERE fee > 50000
ORDER BY fee DESC;

-- Q11. Counselors who joined in 2025
SELECT counselor_id, name, team, joined_on
FROM counselors
WHERE joined_on >= DATE '2025-01-01'
  AND joined_on <  DATE '2026-01-01'
ORDER BY joined_on;

-- Q12. Calls by outcome
SELECT outcome, COUNT(*) AS calls
FROM calls
GROUP BY outcome
ORDER BY calls DESC;

-- Q13. Average call duration (seconds)
SELECT ROUND(AVG(duration_sec), 1) AS avg_duration_sec
FROM calls;

-- Q14. Shortest and longest call
SELECT MIN(duration_sec) AS shortest_sec,
       MAX(duration_sec) AS longest_sec
FROM calls;

-- Q15. Freshers who want to start immediately
SELECT lead_id, full_name, course_interest, score, priority
FROM leads
WHERE experience_level = 'Fresher'
  AND start_timeline   = 'Immediately'
ORDER BY score DESC;


-- ====================== SECTION B: AGGREGATION & JOINS (Q16-Q40) =====================

-- Q16. Leads assigned per counselor (LEFT JOIN keeps counselors with 0)
SELECT c.counselor_id, c.name, c.team, COUNT(a.assignment_id) AS leads_assigned
FROM counselors c
LEFT JOIN lead_assignments a ON a.counselor_id = c.counselor_id
GROUP BY c.counselor_id, c.name, c.team
ORDER BY leads_assigned DESC;

-- Q17. Counselors with no assigned leads (anti-join)
SELECT c.counselor_id, c.name, c.team, c.joined_on
FROM counselors c
LEFT JOIN lead_assignments a ON a.counselor_id = c.counselor_id
WHERE a.assignment_id IS NULL;

-- Q18. Leads that never received a call
SELECT l.lead_id, l.full_name, l.priority, l.created_at
FROM leads l
WHERE NOT EXISTS (SELECT 1 FROM calls c WHERE c.lead_id = l.lead_id)
ORDER BY l.created_at DESC;

-- Q19. Calls and average duration per counselor
SELECT c.counselor_id, c.name,
       COUNT(*)                        AS total_calls,
       ROUND(AVG(ca.duration_sec), 1)  AS avg_duration_sec
FROM calls ca
JOIN counselors c ON c.counselor_id = ca.counselor_id
GROUP BY c.counselor_id, c.name
ORDER BY total_calls DESC;

-- Q20. Enrollments per course
SELECT co.course_name, COUNT(e.enrollment_id) AS enrollments
FROM courses co
LEFT JOIN enrollments e ON e.course_id = co.course_id
GROUP BY co.course_name
ORDER BY enrollments DESC;

-- Q21. Successful revenue per course
SELECT co.course_name, SUM(p.amount) AS revenue
FROM payments p
JOIN enrollments e ON e.enrollment_id = p.enrollment_id
JOIN courses co    ON co.course_id    = e.course_id
WHERE p.status = 'Success'
GROUP BY co.course_name
ORDER BY revenue DESC;

-- Q22. Successful revenue by month
SELECT DATE_TRUNC('month', paid_on)::date AS month, SUM(amount) AS revenue
FROM payments
WHERE status = 'Success'
GROUP BY 1
ORDER BY 1;

-- Q23. Share (%) of payments by method (window over the grouped result)
SELECT method,
       COUNT(*) AS payments,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_payments
FROM payments
GROUP BY method
ORDER BY payments DESC;

-- Q24. Leads that converted into an enrollment
SELECT COUNT(DISTINCT lead_id) AS converted_leads
FROM enrollments;

-- Q25. Overall lead-to-enrollment conversion rate
SELECT COUNT(DISTINCT l.lead_id)                              AS leads,
       COUNT(DISTINCT e.lead_id)                              AS converted,
       ROUND(100.0 * COUNT(DISTINCT e.lead_id)
                   / COUNT(DISTINCT l.lead_id), 2)            AS conversion_pct
FROM leads l
LEFT JOIN enrollments e ON e.lead_id = l.lead_id;

-- Q26. Conversion rate by source
SELECT l.source,
       COUNT(DISTINCT l.lead_id) AS leads,
       COUNT(DISTINCT e.lead_id) AS converted,
       ROUND(100.0 * COUNT(DISTINCT e.lead_id) / COUNT(DISTINCT l.lead_id), 2) AS conversion_pct
FROM leads l
LEFT JOIN enrollments e ON e.lead_id = l.lead_id
GROUP BY l.source
ORDER BY conversion_pct DESC;

-- Q27. Top 5 cities by conversion rate (min 20 leads, cleaned city names)
SELECT INITCAP(TRIM(l.city)) AS city,
       COUNT(DISTINCT l.lead_id) AS leads,
       COUNT(DISTINCT e.lead_id) AS converted,
       ROUND(100.0 * COUNT(DISTINCT e.lead_id) / COUNT(DISTINCT l.lead_id), 2) AS conversion_pct
FROM leads l
LEFT JOIN enrollments e ON e.lead_id = l.lead_id
GROUP BY INITCAP(TRIM(l.city))
HAVING COUNT(DISTINCT l.lead_id) >= 20
ORDER BY conversion_pct DESC
LIMIT 5;

-- Q28. Conversion rate by priority
SELECT l.priority,
       COUNT(DISTINCT l.lead_id) AS leads,
       COUNT(DISTINCT e.lead_id) AS converted,
       ROUND(100.0 * COUNT(DISTINCT e.lead_id) / COUNT(DISTINCT l.lead_id), 2) AS conversion_pct
FROM leads l
LEFT JOIN enrollments e ON e.lead_id = l.lead_id
GROUP BY l.priority
ORDER BY conversion_pct DESC;

-- Q29. Average discount by course
SELECT co.course_name, ROUND(AVG(e.discount_pct), 2) AS avg_discount_pct
FROM enrollments e
JOIN courses co ON co.course_id = e.course_id
GROUP BY co.course_name
ORDER BY avg_discount_pct DESC;

-- Q30. Failed payments by method
SELECT method, COUNT(*) AS failed_payments
FROM payments
WHERE status = 'Failed'
GROUP BY method
ORDER BY failed_payments DESC;

-- Q31. Enrollments with no successful payment
SELECT e.enrollment_id, e.lead_id, e.course_id, e.enrolled_on, e.status
FROM enrollments e
WHERE NOT EXISTS (
  SELECT 1 FROM payments p
  WHERE p.enrollment_id = e.enrollment_id AND p.status = 'Success'
)
ORDER BY e.enrolled_on;

-- Q32. Leads with more than one enrollment
SELECT lead_id, COUNT(*) AS enrollments
FROM enrollments
GROUP BY lead_id
HAVING COUNT(*) > 1
ORDER BY enrollments DESC;

-- Q33. Cities with more than 50 leads (cleaned)
SELECT INITCAP(TRIM(city)) AS city, COUNT(*) AS leads
FROM leads
GROUP BY INITCAP(TRIM(city))
HAVING COUNT(*) > 50
ORDER BY leads DESC;

-- Q34. Counselor(s) with the most enrollments (RANK keeps ties)
WITH enr AS (
  SELECT a.counselor_id, COUNT(*) AS enrollments
  FROM enrollments e
  JOIN lead_assignments a ON a.lead_id = e.lead_id
  GROUP BY a.counselor_id
),
ranked AS (
  SELECT counselor_id, enrollments, RANK() OVER (ORDER BY enrollments DESC) AS rnk
  FROM enr
)
SELECT c.counselor_id, c.name, c.team, r.enrollments
FROM ranked r
JOIN counselors c ON c.counselor_id = r.counselor_id
WHERE r.rnk = 1;

-- Q35. Course with the highest average amount collected per enrollment
WITH collected AS (
  SELECT e.enrollment_id, e.course_id,
         COALESCE(SUM(p.amount) FILTER (WHERE p.status = 'Success'), 0) AS collected
  FROM enrollments e
  LEFT JOIN payments p ON p.enrollment_id = e.enrollment_id
  GROUP BY e.enrollment_id, e.course_id
)
SELECT co.course_name, ROUND(AVG(c.collected), 0) AS avg_collected_per_enrollment
FROM collected c
JOIN courses co ON co.course_id = c.course_id
GROUP BY co.course_name
ORDER BY avg_collected_per_enrollment DESC
LIMIT 1;

-- Q36. Called at least once but never enrolled
SELECT l.lead_id, l.full_name, l.priority, l.source
FROM leads l
WHERE EXISTS     (SELECT 1 FROM calls c       WHERE c.lead_id = l.lead_id)
  AND NOT EXISTS (SELECT 1 FROM enrollments e WHERE e.lead_id = l.lead_id);

-- Q37. Pending amount per enrollment = fee - discount - successful payments
--      (Dropped enrollments excluded: nothing more is due from them)
SELECT e.enrollment_id, co.course_name, e.status,
       ROUND(co.fee * (1 - e.discount_pct / 100), 0)                          AS net_fee,
       COALESCE(pay.paid, 0)                                                  AS paid,
       ROUND(co.fee * (1 - e.discount_pct / 100), 0) - COALESCE(pay.paid, 0)  AS pending
FROM enrollments e
JOIN courses co ON co.course_id = e.course_id
LEFT JOIN (
  SELECT enrollment_id, SUM(amount) AS paid
  FROM payments
  WHERE status = 'Success'
  GROUP BY enrollment_id
) pay ON pay.enrollment_id = e.enrollment_id
WHERE e.status <> 'Dropped'
ORDER BY pending DESC;

-- Q38. Average leads per counselor within each team (counselors with 0 leads included)
WITH per_counselor AS (
  SELECT c.counselor_id, c.team, COUNT(a.assignment_id) AS leads
  FROM counselors c
  LEFT JOIN lead_assignments a ON a.counselor_id = c.counselor_id
  GROUP BY c.counselor_id, c.team
)
SELECT team, ROUND(AVG(leads), 1) AS avg_leads_per_counselor, COUNT(*) AS counselors
FROM per_counselor
GROUP BY team
ORDER BY avg_leads_per_counselor DESC;

-- Q39. Pivot: course_interest (rows) x experience_level (columns) using FILTER
SELECT course_interest,
       COUNT(*) FILTER (WHERE experience_level = 'Fresher') AS fresher,
       COUNT(*) FILTER (WHERE experience_level = '1-3 yrs') AS yrs_1_3,
       COUNT(*) FILTER (WHERE experience_level = '3+ yrs')  AS yrs_3_plus,
       COUNT(*)                                             AS total
FROM leads
GROUP BY course_interest
ORDER BY total DESC;

-- Q40. Crosstab: source (rows) x priority (columns)
SELECT source,
       COUNT(*) FILTER (WHERE priority = 'HOT')  AS hot,
       COUNT(*) FILTER (WHERE priority = 'WARM') AS warm,
       COUNT(*) FILTER (WHERE priority = 'COLD') AS cold,
       COUNT(*)                                  AS total
FROM leads
GROUP BY source
ORDER BY hot DESC;
