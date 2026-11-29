-- =====================================================================================
-- 00_schema_and_load.sql
-- EdTech Lead Funnel & SLA Analytics | PostgreSQL 13+
--
-- Run from the project root so the relative CSV paths resolve:
--   psql -d leadfunnel -f sql/00_schema_and_load.sql
-- =====================================================================================

DROP TABLE IF EXISTS payments, enrollments, calls, lead_assignments,
                     marketing_spend, courses, counselors, leads CASCADE;

CREATE TABLE leads (
  lead_id          SERIAL PRIMARY KEY,
  full_name        VARCHAR(100),
  email            VARCHAR(150),
  phone            VARCHAR(20),
  city             VARCHAR(60),
  source           VARCHAR(40),     -- Google Ads, Instagram, Organic, Referral, Webinar, LinkedIn
  course_interest  VARCHAR(80),
  experience_level VARCHAR(30),     -- Fresher, 1-3 yrs, 3+ yrs
  start_timeline   VARCHAR(30),     -- Immediately, 1 month, 3 months, Exploring
  score            INT,
  priority         VARCHAR(10),     -- HOT, WARM, COLD
  created_at       TIMESTAMP
);

CREATE TABLE counselors (
  counselor_id SERIAL PRIMARY KEY,
  name         VARCHAR(100),
  team         VARCHAR(40),
  city         VARCHAR(60),
  joined_on    DATE
);

CREATE TABLE lead_assignments (
  assignment_id    SERIAL PRIMARY KEY,
  lead_id          INT REFERENCES leads(lead_id),
  counselor_id     INT REFERENCES counselors(counselor_id),
  assigned_at      TIMESTAMP,
  first_contact_at TIMESTAMP        -- NULL if never contacted
);

CREATE TABLE calls (
  call_id      SERIAL PRIMARY KEY,
  lead_id      INT REFERENCES leads(lead_id),
  counselor_id INT REFERENCES counselors(counselor_id),
  call_time    TIMESTAMP,
  duration_sec INT,
  outcome      VARCHAR(30)          -- Connected, No Answer, Busy, Callback, Not Interested
);

CREATE TABLE courses (
  course_id       SERIAL PRIMARY KEY,
  course_name     VARCHAR(100),
  category        VARCHAR(50),
  fee             NUMERIC(10,2),
  duration_months INT
);

CREATE TABLE enrollments (
  enrollment_id SERIAL PRIMARY KEY,
  lead_id       INT REFERENCES leads(lead_id),
  course_id     INT REFERENCES courses(course_id),
  enrolled_on   DATE,
  status        VARCHAR(20),        -- Active, Completed, Dropped
  discount_pct  NUMERIC(5,2)
);

-- NOTE: no FOREIGN KEY on payments.enrollment_id on purpose. Payments arrive from a
-- payment-gateway export, so orphan rows are possible and are audited in Q94.
CREATE TABLE payments (
  payment_id    SERIAL PRIMARY KEY,
  enrollment_id INT,
  amount        NUMERIC(10,2),
  paid_on       DATE,
  method        VARCHAR(20),        -- UPI, Card, NetBanking, EMI
  status        VARCHAR(20)         -- Success, Failed, Refunded (a refund is its own row)
);

CREATE TABLE marketing_spend (
  source VARCHAR(40),
  month  DATE,                      -- first day of the month
  spend  NUMERIC(12,2)
);

-- Load CSVs (column order in each CSV matches the table definitions above)
\copy leads             FROM 'data/leads.csv'             CSV HEADER
\copy counselors        FROM 'data/counselors.csv'        CSV HEADER
\copy courses           FROM 'data/courses.csv'           CSV HEADER
\copy lead_assignments  FROM 'data/lead_assignments.csv'  CSV HEADER
\copy calls             FROM 'data/calls.csv'             CSV HEADER
\copy enrollments       FROM 'data/enrollments.csv'       CSV HEADER
\copy payments          FROM 'data/payments.csv'          CSV HEADER
\copy marketing_spend   FROM 'data/marketing_spend.csv'   CSV HEADER

-- Keep SERIAL sequences in sync with the explicitly loaded ids (needed for Q97)
SELECT setval(pg_get_serial_sequence('leads', 'lead_id'),                     (SELECT MAX(lead_id) FROM leads));
SELECT setval(pg_get_serial_sequence('counselors', 'counselor_id'),           (SELECT MAX(counselor_id) FROM counselors));
SELECT setval(pg_get_serial_sequence('lead_assignments', 'assignment_id'),    (SELECT MAX(assignment_id) FROM lead_assignments));
SELECT setval(pg_get_serial_sequence('calls', 'call_id'),                     (SELECT MAX(call_id) FROM calls));
SELECT setval(pg_get_serial_sequence('courses', 'course_id'),                 (SELECT MAX(course_id) FROM courses));
SELECT setval(pg_get_serial_sequence('enrollments', 'enrollment_id'),         (SELECT MAX(enrollment_id) FROM enrollments));
SELECT setval(pg_get_serial_sequence('payments', 'payment_id'),               (SELECT MAX(payment_id) FROM payments));

-- Sanity check: row counts
SELECT 'leads' AS tbl, COUNT(*) FROM leads
UNION ALL SELECT 'counselors', COUNT(*) FROM counselors
UNION ALL SELECT 'lead_assignments', COUNT(*) FROM lead_assignments
UNION ALL SELECT 'calls', COUNT(*) FROM calls
UNION ALL SELECT 'courses', COUNT(*) FROM courses
UNION ALL SELECT 'enrollments', COUNT(*) FROM enrollments
UNION ALL SELECT 'payments', COUNT(*) FROM payments
UNION ALL SELECT 'marketing_spend', COUNT(*) FROM marketing_spend;
