"""
Synthetic data generator for the EdTech Lead Funnel & SLA Analytics SQL case study.

- Standard library only (no pip installs needed).
- Reproducible: fixed random seed.
- Data ends on --end (default: today) so queries using CURRENT_DATE / NOW() return rows.
- Deliberately includes messy data (duplicates, bad emails/phones, inconsistent city
  spelling, orphan payments) so the data-quality questions (Q56, Q57, Q91-Q94) have
  something to find.

Usage:
    python generate_data.py                 # writes CSVs next to this script
    python generate_data.py --leads 8000    # more rows
    python generate_data.py --end 2026-11-28
"""
import argparse
import csv
import os
import random
from datetime import date, datetime, timedelta

# ----------------------------------------------------------------------------------
# Config
# ----------------------------------------------------------------------------------
parser = argparse.ArgumentParser()
parser.add_argument("--leads", type=int, default=5000, help="total leads incl. duplicates")
parser.add_argument("--end", type=str, default=date.today().isoformat(), help="last day of data (YYYY-MM-DD)")
parser.add_argument("--days", type=int, default=330, help="history length in days")
parser.add_argument("--seed", type=int, default=42)
args = parser.parse_args()

random.seed(args.seed)
OUT = os.path.dirname(os.path.abspath(__file__))
END_DATE = date.fromisoformat(args.end)
END_DT = datetime.combine(END_DATE, datetime.max.time()).replace(microsecond=0)
START_DATE = END_DATE - timedelta(days=args.days)
N_DUPES = int(args.leads * 0.03)
N_BASE = args.leads - N_DUPES


def wchoice(pairs):
    items, weights = zip(*pairs)
    return random.choices(items, weights=weights, k=1)[0]


def fmt(dt):
    return dt.strftime("%Y-%m-%d %H:%M:%S")


def to_business_hours(dt):
    """Push a timestamp into 09:00-20:00 (counselors don't call at 3 AM)."""
    if dt.hour < 9:
        return dt.replace(hour=9, minute=random.randint(0, 40), second=random.randint(0, 59))
    if dt.hour >= 20:
        nxt = dt + timedelta(days=1)
        return nxt.replace(hour=9, minute=random.randint(0, 40), second=random.randint(0, 59))
    return dt


def write_csv(name, header, rows):
    path = os.path.join(OUT, name)
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    print(f"  {name:<22} {len(rows):>7,} rows")


# ----------------------------------------------------------------------------------
# Reference data
# ----------------------------------------------------------------------------------
COURSES = [
    (1, "Data Science & AI Program", "Data & AI", 89999, 9),
    (2, "Data Analytics & BI Program", "Data & AI", 54999, 6),
    (3, "Business Analytics Bootcamp", "Business", 39999, 4),
    (4, "GenAI & Agentic AI Program", "Data & AI", 99999, 6),
    (5, "Full Stack Web Development", "Software", 69999, 8),
    (6, "DevOps & Cloud Engineering", "Software", 64999, 6),
    (7, "Product Management Essentials", "Business", 34999, 3),
    (8, "SQL & Python Foundations", "Foundation", 14999, 2),
]
COURSE_BY_NAME = {c[1]: c for c in COURSES}
COURSE_BY_ID = {c[0]: c for c in COURSES}
INTEREST_WEIGHTS = [
    ("Data Science & AI Program", 16), ("Data Analytics & BI Program", 18),
    ("Business Analytics Bootcamp", 12), ("GenAI & Agentic AI Program", 14),
    ("Full Stack Web Development", 13), ("DevOps & Cloud Engineering", 8),
    ("Product Management Essentials", 6), ("SQL & Python Foundations", 8),
    ("Not sure yet", 5),
]

CITIES = [
    ("Patna", 12), ("Ranchi", 6), ("Lucknow", 7), ("Delhi", 14), ("Mumbai", 10), ("Bengaluru", 12),
    ("Hyderabad", 8), ("Pune", 7), ("Kolkata", 6), ("Jaipur", 4), ("Chandigarh", 3), ("Bhopal", 3),
    ("Noida", 5), ("Gurugram", 3), ("Chennai", 5), ("Ahmedabad", 4), ("Indore", 3), ("Gaya", 2),
]
SOURCES = [("Google Ads", 28), ("Instagram", 20), ("Organic", 18), ("Referral", 12), ("Webinar", 12), ("LinkedIn", 10)]
EXPERIENCE = [("Fresher", 45), ("1-3 yrs", 35), ("3+ yrs", 20)]
TIMELINE = [("Immediately", 25), ("1 month", 30), ("3 months", 25), ("Exploring", 20)]

TIMELINE_PTS = {"Immediately": 40, "1 month": 28, "3 months": 15, "Exploring": 5}
EXPERIENCE_PTS = {"3+ yrs": 20, "1-3 yrs": 15, "Fresher": 10}
SOURCE_PTS = {"Referral": 20, "Webinar": 15, "Google Ads": 12, "LinkedIn": 12, "Organic": 10, "Instagram": 8}

FIRST = ["Aarav", "Vivaan", "Aditya", "Rahul", "Rohan", "Karan", "Amit", "Sumit", "Nikhil", "Ankit", "Saurabh",
         "Priya", "Ananya", "Neha", "Pooja", "Sneha", "Kavya", "Riya", "Shruti", "Divya", "Anjali", "Isha",
         "Manish", "Deepak", "Vikas", "Harsh", "Mohit", "Gaurav", "Tanvi", "Meera", "Sana", "Imran", "Faizan", "Zoya"]
LAST = ["Sharma", "Verma", "Singh", "Kumar", "Gupta", "Mehta", "Jha", "Mishra", "Yadav", "Patel", "Reddy", "Nair",
        "Das", "Roy", "Khan", "Ansari", "Chauhan", "Pandey", "Tiwari", "Srivastava", "Joshi", "Agarwal"]
DOMAINS = [("gmail.com", 55), ("yahoo.com", 15), ("outlook.com", 10), ("hotmail.com", 5), ("icloud.com", 3),
           ("proton.me", 2), ("student.edu.in", 10)]

# ----------------------------------------------------------------------------------
# Counselors (last two are new joiners with no leads yet -> Q17)
# ----------------------------------------------------------------------------------
TEAMS = ["Team Alpha", "Team Beta", "Team Gamma", "Team Delta", "Team Epsilon"]
CC = ["Patna", "Delhi", "Bengaluru", "Noida", "Remote"]
counselors = []
for i in range(1, 26):
    team = TEAMS[(i - 1) // 5]
    if i >= 24:
        joined = date(2026, 10, 15) if i == 24 else date(2026, 11, 10)
    else:
        joined = date(2024, 1, 1) + timedelta(days=random.randint(0, 900))
        joined = min(joined, date(2026, 5, 31))
    counselors.append({
        "id": i,
        "name": f"{random.choice(FIRST)} {random.choice(LAST)}",
        "team": team,
        "city": random.choice(CC),
        "joined_on": joined,
        "skill": random.uniform(0.8, 1.25),    # affects conversion
        "speed": random.uniform(0.7, 1.5),     # affects response time (lower = faster)
        "load": 3.0 if i == 7 else random.uniform(0.6, 1.6),   # counselor 7 is overloaded (Q83)
    })
ACTIVE_COUNSELORS = [c for c in counselors if c["id"] <= 23]

# ----------------------------------------------------------------------------------
# Leads
# ----------------------------------------------------------------------------------
n_days = (END_DATE - START_DATE).days + 1
day_weights = []
for d in range(n_days):
    day = START_DATE + timedelta(days=d)
    growth = 1 + 1.5 * (d / n_days)               # lead volume grows over time
    weekend = 0.6 if day.weekday() >= 5 else 1.0
    day_weights.append(growth * weekend)
HOUR_WEIGHTS = [1, 1, 1, 1, 1, 2, 3, 5, 7, 9, 10, 10, 9, 8, 8, 8, 9, 10, 11, 11, 9, 7, 4, 2]


def make_created_at():
    d = random.choices(range(n_days), weights=day_weights, k=1)[0]
    h = random.choices(range(24), weights=HOUR_WEIGHTS, k=1)[0]
    dt = datetime.combine(START_DATE + timedelta(days=d), datetime.min.time()).replace(
        hour=h, minute=random.randint(0, 59), second=random.randint(0, 59))
    return min(dt, END_DT)


def make_email(first, last):
    r = random.random()
    if r < 0.01:
        return None
    if r < 0.02:
        return ""
    if r < 0.04:  # invalid formats
        return random.choice([f"{first.lower()}{last.lower()}gmail.com", f"{first.lower()}@", f"{first.lower()}.{last.lower()}@gmail",
                              f"@{last.lower()}.com", f"{first.lower()} {last.lower()}@gmail.com"])
    return f"{first.lower()}.{last.lower()}{random.randint(1, 99)}@{wchoice(DOMAINS)}"


def make_phone():
    p = random.choice("6789") + "".join(random.choice("0123456789") for _ in range(9))
    r = random.random()
    if r < 0.008:
        return p[:9]
    if r < 0.014:
        return p + "0"
    if r < 0.020:
        return "+91 " + p
    return p


def dirty_city(c):
    r = random.random()
    if r < 0.02:
        return c.lower()
    if r < 0.035:
        return c.upper()
    if r < 0.05:
        return c + " "
    return c


def score_lead(timeline, exp, source, interest):
    s = TIMELINE_PTS[timeline] + EXPERIENCE_PTS[exp] + SOURCE_PTS[source]
    s += 0 if interest == "Not sure yet" else 15
    s += random.randint(0, 5)
    return min(s, 100)


def priority_of(score):
    return "HOT" if score >= 80 else "WARM" if score >= 55 else "COLD"


leads = []
for _ in range(N_BASE):
    first, last = random.choice(FIRST), random.choice(LAST)
    interest = wchoice(INTEREST_WEIGHTS)
    exp, tl, src = wchoice(EXPERIENCE), wchoice(TIMELINE), wchoice(SOURCES)
    sc = score_lead(tl, exp, src, interest)
    leads.append({
        "full_name": f"{first} {last}", "email": make_email(first, last), "phone": make_phone(),
        "city": dirty_city(wchoice(CITIES)), "source": src, "course_interest": interest,
        "experience_level": exp, "start_timeline": tl, "score": sc, "priority": priority_of(sc),
        "created_at": make_created_at(),
    })

# Duplicates: same person re-submits the form 1-45 days later (Q56, Q57, Q98)
for _ in range(N_DUPES):
    base = random.choice(leads[:N_BASE])
    later = base["created_at"] + timedelta(days=random.randint(1, 45), hours=random.randint(0, 23))
    if later > END_DT:
        later = base["created_at"] + timedelta(hours=random.randint(1, 72))
        later = min(later, END_DT)
    dup = dict(base)
    dup["created_at"] = later
    dup["course_interest"] = wchoice(INTEREST_WEIGHTS)
    dup["score"] = score_lead(dup["start_timeline"], dup["experience_level"], dup["source"], dup["course_interest"])
    dup["priority"] = priority_of(dup["score"])
    leads.append(dup)

leads.sort(key=lambda x: x["created_at"])
for i, l in enumerate(leads, start=1):
    l["id"] = i

# ----------------------------------------------------------------------------------
# Assignments & calls
# ----------------------------------------------------------------------------------
CONNECT_P = {"HOT": 0.50, "WARM": 0.38, "COLD": 0.25}
CONTACT_P = {"HOT": 0.98, "WARM": 0.93, "COLD": 0.85}
SPEED_MEAN_MIN = {"HOT": 12, "WARM": 60, "COLD": 240}


def call_outcome(c):
    r = random.random()
    if r < c:
        return "Connected"
    rest = (1 - c)
    r2 = (r - c) / rest
    if r2 < 0.55:
        return "No Answer"
    if r2 < 0.75:
        return "Busy"
    if r2 < 0.90:
        return "Callback"
    return "Not Interested"


def call_duration(outcome):
    return {
        "Connected": lambda: random.randint(90, 1200),
        "No Answer": lambda: random.randint(0, 30),
        "Busy": lambda: random.randint(0, 15),
        "Callback": lambda: random.randint(20, 120),
        "Not Interested": lambda: random.randint(30, 240),
    }[outcome]()


assignments, calls = [], []
lead_state = {}  # lead_id -> dict(counselor, connected_at, has_connected)
for l in leads:
    if random.random() < 0.02:
        continue  # a few leads never get assigned
    pool = [c for c in ACTIVE_COUNSELORS if c["joined_on"] <= l["created_at"].date()]
    cn = random.choices(pool, weights=[c["load"] for c in pool], k=1)[0]
    assigned_at = l["created_at"] + timedelta(seconds=int(random.expovariate(1 / 180)))
    first_contact = None
    if random.random() < CONTACT_P[l["priority"]]:
        delay = random.expovariate(1 / (SPEED_MEAN_MIN[l["priority"]] * cn["speed"]))
        fc = to_business_hours(assigned_at + timedelta(minutes=delay))
        if fc <= END_DT:
            first_contact = fc
    assignments.append([len(assignments) + 1, l["id"], cn["id"], fmt(assigned_at), fmt(first_contact) if first_contact else None])
    state = {"counselor": cn, "first_connected": None}
    if first_contact:
        n_calls = random.choices([1, 2, 3, 4, 5, 6], weights=[35, 25, 18, 12, 6, 4])[0]
        t = first_contact
        for k in range(n_calls):
            outcome = call_outcome(CONNECT_P[l["priority"]])
            calls.append([len(calls) + 1, l["id"], cn["id"], fmt(t), call_duration(outcome), outcome])
            if outcome == "Connected" and state["first_connected"] is None:
                state["first_connected"] = t
            if outcome == "Not Interested":
                break
            t = to_business_hours(t + timedelta(days=random.randint(1, 4), hours=random.randint(0, 5)))
            if t > END_DT:
                break
    lead_state[l["id"]] = state

# ----------------------------------------------------------------------------------
# Enrollments & payments
# ----------------------------------------------------------------------------------
CONV_P = {"HOT": 0.26, "WARM": 0.09, "COLD": 0.025}
enrollments, payments = [], []


def add_enrollment(lead, course_id, when):
    disc = wchoice([(0, 40), (5, 20), (10, 20), (15, 12), (20, 8)])
    course = COURSE_BY_ID[course_id]
    completed_by = when + timedelta(days=course[4] * 30)
    if random.random() < 0.10:
        status = "Dropped"
    elif completed_by <= END_DATE:
        status = "Completed"
    else:
        status = "Active"
    eid = len(enrollments) + 1
    enrollments.append([eid, lead["id"], course_id, when.isoformat(), status, disc])

    net = round(course[3] * (1 - disc / 100))
    plan = "EMI" if random.random() < 0.40 else "FULL"
    installments = 3 if plan == "EMI" else 1
    amounts = [net // installments] * installments
    amounts[-1] += net - sum(amounts)
    first_success = None
    for k, amt in enumerate(amounts):
        pay_date = when + timedelta(days=30 * k + random.randint(0, 3))
        if pay_date > END_DATE:
            continue
        method = "EMI" if plan == "EMI" else wchoice([("UPI", 45), ("Card", 25), ("NetBanking", 30)])
        if random.random() < 0.08:  # failed attempt
            payments.append([len(payments) + 1, eid, amt, pay_date.isoformat(), method, "Failed"])
            if random.random() < 0.65:  # retry succeeds
                retry = pay_date + timedelta(days=random.randint(1, 3))
                if retry <= END_DATE:
                    payments.append([len(payments) + 1, eid, amt, retry.isoformat(), method, "Success"])
                    first_success = first_success or (retry, amt, method)
        else:
            payments.append([len(payments) + 1, eid, amt, pay_date.isoformat(), method, "Success"])
            first_success = first_success or (pay_date, amt, method)
    # Refunds: ~60% of dropped enrollments are refunded within 5-45 days (Q68, Q90)
    if status == "Dropped" and first_success and random.random() < 0.60:
        refund_date = when + timedelta(days=random.randint(5, 45))
        if refund_date <= END_DATE:
            payments.append([len(payments) + 1, eid, first_success[1], refund_date.isoformat(), first_success[2], "Refunded"])


for l in leads:
    st = lead_state.get(l["id"])
    if not st or st["first_connected"] is None:
        continue
    p = CONV_P[l["priority"]] * st["counselor"]["skill"]
    if random.random() >= p:
        continue
    when = (st["first_connected"] + timedelta(days=random.randint(0, 25))).date()
    if when > END_DATE:
        continue
    interest = l["course_interest"]
    if interest in COURSE_BY_NAME and random.random() < 0.8:
        cid = COURSE_BY_NAME[interest][0]
    else:
        cid = random.choice(COURSES)[0]
    add_enrollment(l, cid, when)
    if random.random() < 0.05:  # a few learners take a second course (Q32, Q88)
        second = when + timedelta(days=random.randint(35, 120))
        if second <= END_DATE:
            add_enrollment(l, random.choice(COURSES)[0], second)

# Orphan payments (no matching enrollment) for the data-quality check (Q94)
base_id = len(enrollments) + 1000
for i in range(5):
    payments.append([len(payments) + 1, base_id + i, random.choice([14999, 29999, 49999]),
                     (END_DATE - timedelta(days=random.randint(5, 120))).isoformat(), "UPI", "Success"])

# ----------------------------------------------------------------------------------
# Marketing spend (monthly, by source)
# ----------------------------------------------------------------------------------
BASE_SPEND = {"Google Ads": 150000, "Instagram": 100000, "LinkedIn": 90000, "Webinar": 40000, "Referral": 25000, "Organic": 15000}
spend = []
m = date(START_DATE.year, START_DATE.month, 1)
k = 0
while m <= END_DATE:
    for src, base in BASE_SPEND.items():
        spend.append([src, m.isoformat(), round(base * random.uniform(0.85, 1.15) * (1 + 0.04 * k))])
    k += 1
    m = date(m.year + (m.month // 12), (m.month % 12) + 1, 1)

# ----------------------------------------------------------------------------------
# Write files
# ----------------------------------------------------------------------------------
print(f"Writing CSVs to {OUT}  (data window {START_DATE} -> {END_DATE})")
write_csv("leads.csv",
          ["lead_id", "full_name", "email", "phone", "city", "source", "course_interest", "experience_level",
           "start_timeline", "score", "priority", "created_at"],
          [[l["id"], l["full_name"], l["email"], l["phone"], l["city"], l["source"], l["course_interest"],
            l["experience_level"], l["start_timeline"], l["score"], l["priority"], fmt(l["created_at"])] for l in leads])
write_csv("counselors.csv", ["counselor_id", "name", "team", "city", "joined_on"],
          [[c["id"], c["name"], c["team"], c["city"], c["joined_on"].isoformat()] for c in counselors])
write_csv("lead_assignments.csv", ["assignment_id", "lead_id", "counselor_id", "assigned_at", "first_contact_at"], assignments)
write_csv("calls.csv", ["call_id", "lead_id", "counselor_id", "call_time", "duration_sec", "outcome"], calls)
write_csv("courses.csv", ["course_id", "course_name", "category", "fee", "duration_months"], COURSES)
write_csv("enrollments.csv", ["enrollment_id", "lead_id", "course_id", "enrolled_on", "status", "discount_pct"], enrollments)
write_csv("payments.csv", ["payment_id", "enrollment_id", "amount", "paid_on", "method", "status"], payments)
write_csv("marketing_spend.csv", ["source", "month", "spend"], spend)
print("Done.")
