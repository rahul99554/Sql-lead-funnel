# 100 Business Questions

### Section A: Basics (Q1 to Q15): SELECT, WHERE, ORDER BY, LIKE, IN, NULL

1. Show all leads created in the last 30 days.
2. Count the total number of leads.
3. Count leads by source.
4. List all distinct cities in the leads table.
5. Find leads whose email is NULL or an empty string.
6. Show the top 10 HOT leads by score (highest first).
7. List leads from Patna, Ranchi, or Lucknow.
8. Find leads whose course_interest contains the word "Data".
9. List leads created between 1 Oct 2026 and 31 Oct 2026.
10. Show courses with a fee above 50,000, ordered by fee descending.
11. List counselors who joined in 2025.
12. Count calls by outcome.
13. What is the average call duration overall?
14. Find the shortest and longest call duration.
15. List leads who are "Fresher" with a start_timeline of "Immediately".

### Section B: Aggregation & Joins (Q16 to Q40)

16. How many leads is each counselor assigned?
17. Which counselors have no assigned leads? (LEFT JOIN)
18. Which leads have never received a call?
19. For each counselor, show total calls and average call duration.
20. Count enrollments per course.
21. Total successful revenue per course.
22. Total successful revenue by month.
23. Share (%) of payments by method.
24. How many leads converted into an enrollment?
25. Overall lead-to-enrollment conversion rate.
26. Conversion rate by source.
27. Top 5 cities by conversion rate, considering only cities with at least 20 leads (HAVING).
28. Conversion rate by priority (HOT / WARM / COLD).
29. Average discount percentage by course.
30. Failed payment count by payment method.
31. Which enrollments have no successful payment?
32. Which leads have more than one enrollment?
33. Which cities have more than 50 leads?
34. Which counselor closed the most enrollments?
35. Which course has the highest average amount collected per enrollment?
36. Leads who were called at least once but never enrolled.
37. Pending amount per enrollment: fee minus discount minus successful payments.
38. Average number of assigned leads per counselor within each team.
39. Pivot: count of leads by course_interest (rows) and experience_level (columns) using CASE.
40. Crosstab of source (rows) vs priority (columns).

### Section C: Subqueries, CTEs & Window Functions (Q41 to Q70)

41. Leads with a score above the overall average.
42. Leads whose score is above the average score of their own source (correlated subquery).
43. Find the course with the second-highest fee without using LIMIT/OFFSET.
44. Rank counselors by enrollments within each team (RANK).
45. Top 3 leads by score within each source (ROW_NUMBER).
46. Running total of revenue by day.
47. 7-day moving average of daily lead count.
48. Month-over-month lead growth % (LAG).
49. Month-over-month revenue growth %.
50. For each lead, show the first and last call outcome (FIRST_VALUE / LAST_VALUE).
51. Time gap between consecutive calls to the same lead.
52. Leads with 3 or more "No Answer" outcomes.
53. Split calls into duration quartiles (NTILE).
54. Cumulative % of revenue by course, sorted descending (Pareto).
55. Which courses together make up 80% of revenue?
56. Remove duplicate leads by email, keeping the earliest record (ROW_NUMBER).
57. Find leads with the same phone number created within 30 days of each other.
58. Heatmap data: lead count by weekday and hour of day.
59. Longest streak of consecutive days that had at least one lead (gaps and islands).
60. Counselors whose conversion rate beats their team's average.
61. Median call duration per counselor (PERCENTILE_CONT).
62. Leads who enrolled within 7 days of being created.
63. Average days from lead creation to enrollment, by source.
64. Use a recursive CTE to build a date calendar and find days with zero leads.
65. Monthly lead cohorts: % enrolled within 30, 60, and 90 days.
66. Number of active counselors (at least one call) per month.
67. Leads created more than 90 days ago but called in the last 30 days (re-engaged).
68. Net revenue after refunds by month.
69. Top 2 courses by revenue within each category.
70. Each counselor's enrollments this month vs last month.

### Section D: Business & KPI Analysis (Q71 to Q90)

71. SLA compliance: % of leads first contacted within 15 minutes of assignment.
72. List SLA breaches with how many minutes late they were.
73. Average first-response time by counselor.
74. Average first-response time by priority.
75. HOT leads not contacted within 1 hour of assignment.
76. Weekly KPI report: leads, HOT %, contacted %, enrolled %.
77. Score buckets (0 to 20, 21 to 40, ...) with conversion rate per bucket, to validate the scoring model.
78. Which experience_level and start_timeline combination converts best?
79. Customer acquisition cost (CAC) by source: spend divided by enrollments.
80. CAC by source and month.
81. Revenue per lead by source.
82. Best hour of day for "Connected" call outcomes.
83. Flag counselors whose workload is more than 1.5 times their team average.
84. Leads assigned more than 48 hours ago with no call logged.
85. Funnel: Lead, Contacted, Connected, Enrolled, Paid, with drop-off % at each step.
86. The same funnel split by source.
87. Does a higher discount improve payment completion? Compare buckets.
88. Top 10 customers by lifetime value.
89. Pipeline forecast: HOT leads not yet enrolled multiplied by historical HOT conversion and average fee.
90. Dropped enrollments within 30 days of enrollment, by course.

### Section E: Data Quality & SQL Engineering (Q91 to Q100)

91. Find invalid emails (missing "@" or domain).
92. Find phone numbers that are not exactly 10 digits.
93. Standardise city names (trim and consistent case) and show distinct counts before and after.
94. Find orphan records: payments with no matching enrollment (anti-join).
95. Propose indexes for Q71 and compare EXPLAIN ANALYZE before and after.
96. Create a view `v_weekly_kpi` for reporting.
97. Write a function that assigns a new lead to the counselor with the fewest open leads.
98. Write a trigger or constraint that blocks a duplicate lead (same email) within 30 days, mirroring the n8n dedupe logic.
99. Pivot monthly revenue by course into columns.
100. Build one dashboard-ready query that combines leads, SLA %, conversion %, revenue, and CAC for Power BI or Tableau.

---

