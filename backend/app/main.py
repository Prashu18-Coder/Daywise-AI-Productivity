import asyncio
import json
import logging
import os
import re
from datetime import date, datetime, timedelta, timezone

import httpx
from dotenv import load_dotenv
from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

load_dotenv()
log = logging.getLogger("daywise")
SUPABASE_URL = os.environ["SUPABASE_URL"].rstrip("/")
ANON = os.environ["SUPABASE_ANON_KEY"]
GROQ_KEY = os.environ["GROQ_API_KEY"]
MODEL = os.getenv("GROQ_MODEL", "llama-3.3-70b-versatile")
GROQ_URL = "https://api.groq.com/openai/v1/chat/completions"

app = FastAPI(title="Daywise API")
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("CORS_ORIGINS", "*").split(","),
    allow_methods=["*"],
    allow_headers=["*"],
)


class Msg(BaseModel):
    role: str = Field(pattern="^(user|assistant)$")
    content: str = Field(min_length=1, max_length=4000)


class ChatIn(BaseModel):
    messages: list[Msg] = Field(min_length=1, max_length=20)
    client_now: str | None = None  # the user's local time, ISO (no zone)
    tz_offset_min: int | None = None  # minutes east of UTC


async def current_user(authorization: str = Header(...)) -> str:
    """Verify the Supabase session by asking Supabase Auth; returns the access token."""
    token = authorization.removeprefix("Bearer ").strip()
    try:
        async with httpx.AsyncClient(timeout=10) as c:
            r = await c.get(
                f"{SUPABASE_URL}/auth/v1/user",
                headers={"apikey": ANON, "Authorization": f"Bearer {token}"},
            )
    except httpx.HTTPError:
        raise HTTPException(503, "Auth service unreachable")
    if r.status_code != 200:
        raise HTTPException(401, "Invalid or expired session")
    return token


def hdrs(token: str, write: bool = False) -> dict:
    h = {"apikey": ANON, "Authorization": f"Bearer {token}"}
    if write:
        h |= {"Content-Type": "application/json", "Prefer": "return=representation"}
    return h


def parse_now(body: ChatIn) -> tuple[datetime, int]:
    """The user's local 'now' (naive) and their UTC offset in minutes."""
    off = body.tz_offset_min if body.tz_offset_min is not None and -840 <= body.tz_offset_min <= 840 else 0
    try:
        if body.client_now:
            return datetime.fromisoformat(body.client_now.replace("Z", "")).replace(tzinfo=None), off
    except ValueError:
        pass
    return (datetime.now(timezone.utc) + timedelta(minutes=off)).replace(tzinfo=None), off


def to_local(iso: str, off: int) -> datetime:
    # Postgres trims trailing zeros of fractional seconds; pad them so older Pythons can parse.
    iso = re.sub(r"\.(\d+)", lambda m: "." + (m.group(1) + "000000")[:6], iso.replace("Z", "+00:00"), count=1)
    dt = datetime.fromisoformat(iso)
    return (dt.astimezone(timezone.utc) + timedelta(minutes=off)).replace(tzinfo=None)


async def load_facts(token: str, now: datetime, off: int) -> dict:
    """Everything the assistant may cite, computed from the user's own rows (RLS enforced via their token)."""
    since14 = (datetime.now(timezone.utc) - timedelta(days=14)).isoformat()
    async with httpx.AsyncClient(timeout=15) as c:

        async def get(table: str, params: dict, required: bool = False):
            r = await c.get(f"{SUPABASE_URL}/rest/v1/{table}", params=params, headers=hdrs(token))
            if r.status_code != 200:
                if required:
                    r.raise_for_status()
                log.warning("optional table %s unavailable (%s)", table, r.status_code)
                return []  # e.g. migration 004 not run yet
            return r.json()

        tasks = await get(
            "tasks",
            {"select": "id,title,priority,status,due_date,due_time,category,duration_min,recurrence,remind_before_min,updated_at"},
            required=True,
        )
        sessions = await get("study_sessions", {"select": "minutes,kind,subject_id,started_at", "started_at": f"gte.{since14}"}, required=True)
        exams = await get(
            "exams",
            {"select": "name,exam_date,subjects(id,name,target_hours,topics(name,completed,needs_revision))"},
            required=True,
        )
        habits = await get("habits", {"select": "id,name,days", "archived": "eq.false"})
        logs = await get("habit_logs", {"select": "habit_id,day", "day": f"gte.{(now.date() - timedelta(days=30)).isoformat()}"})
        reminders = await get("reminders", {"select": "title,note,remind_at,recurrence", "done": "eq.false", "order": "remind_at.asc", "limit": "25"})
        notes = await get("notes", {"select": "title,body,pinned,updated_at", "order": "pinned.desc,updated_at.desc", "limit": "40"})
        files = await get("files", {"select": "name,note,created_at", "order": "created_at.desc", "limit": "40"})
        settings = await get("user_settings", {"select": "display_name,daily_focus_goal,daily_task_goal"})

    today = now.date()
    today_s = today.isoformat()
    OPEN = ("not_started", "in_progress")
    open_tasks = [t for t in tasks if t["status"] in OPEN]
    overdue = [
        t for t in open_tasks
        if t["due_date"] and (t["due_date"] < today_s or (t["due_date"] == today_s and t["due_time"] and t["due_time"][:5] < now.strftime("%H:%M")))
    ]

    # focus minutes per local day
    focus = [s for s in sessions if s["kind"] == "focus"]
    per_day: dict[str, int] = {}
    for s in focus:
        k = to_local(s["started_at"], off).date().isoformat()
        per_day[k] = per_day.get(k, 0) + s["minutes"]
    streak, d = 0, today if per_day.get(today_s, 0) >= 30 else today - timedelta(days=1)
    while per_day.get(d.isoformat(), 0) >= 30 and streak < 400:
        streak += 1
        d -= timedelta(days=1)

    names, subjects, per_subject = {}, [], {}
    for e in exams:
        for s in e["subjects"]:
            names[s["id"]] = s["name"]
            tp = s["topics"]
            subjects.append({
                "exam": e["name"], "subject": s["name"], "target_hours": s["target_hours"],
                "topics_total": len(tp), "topics_completed": sum(x["completed"] for x in tp),
                "topics_needing_revision": [x["name"] for x in tp if x["needs_revision"]],
            })
    for s in focus:
        k = names.get(s["subject_id"], "Unassigned")
        per_subject[k] = per_subject.get(k, 0) + s["minutes"]

    # habits
    by_habit: dict[str, set] = {}
    for l in logs:
        by_habit.setdefault(l["habit_id"], set()).add(l["day"])
    habit_facts = []
    for h in habits:
        days, done = h.get("days") or [1, 2, 3, 4, 5, 6, 7], by_habit.get(h["id"], set())
        dd, st = today, 0
        if today.isoweekday() in days and today_s not in done:
            dd = today - timedelta(days=1)
        for _ in range(400):
            if dd.isoweekday() not in days:
                dd -= timedelta(days=1)
                continue
            if dd.isoformat() not in done:
                break
            st += 1
            dd -= timedelta(days=1)
        habit_facts.append({
            "id": h["id"], "name": h["name"], "scheduled_today": today.isoweekday() in days,
            "done_today": today_s in done, "streak_days": st,
            "completed_last_7_days": sum((today - timedelta(days=i)).isoformat() in done for i in range(7)),
        })

    st = settings[0] if settings else {}
    focus_goal, task_goal = st.get("daily_focus_goal", 60), st.get("daily_task_goal", 3)
    done_today = [t["title"] for t in tasks if t["status"] == "completed" and t.get("updated_at") and to_local(t["updated_at"], off).date() == today]
    total = len(tasks)
    done = sum(t["status"] == "completed" for t in tasks)

    # ---- derived insights: computed here so the model never has to do date/number maths ----
    calendar = {}
    for i in range(0, 15):
        dd = today + timedelta(days=i)
        label = "today" if i == 0 else "tomorrow" if i == 1 else ""
        calendar[dd.isoformat()] = f"{dd.strftime('%A')}{' (' + label + ')' if label else ''}"
    today_agenda = sorted(
        [{"id": t["id"], "title": t["title"], "time": (t["due_time"] or "")[:5] or None, "priority": t["priority"], "duration_min": t["duration_min"]}
         for t in open_tasks if t["due_date"] == today_s],
        key=lambda x: (x["time"] is None, x["time"] or ""),
    )
    planned_min_today = sum(x["duration_min"] or 30 for x in today_agenda)
    mins_left_today = max(0, (23 * 60 - (now.hour * 60 + now.minute)))
    # best focus hour of day (from the last 14 days)
    by_hour: dict[int, int] = {}
    for s in focus:
        h = to_local(s["started_at"], off).hour
        by_hour[h] = by_hour.get(h, 0) + s["minutes"]
    best_hour = max(by_hour, key=by_hour.get) if by_hour else None
    # exam readiness: topic progress + days left + suggested pace
    readiness = []
    for e in exams:
        if not e["exam_date"]:
            continue
        left = (date.fromisoformat(e["exam_date"]) - today).days
        if left < 0:
            continue
        tot = sum(len(s["topics"]) for s in e["subjects"])
        dn = sum(x["completed"] for s in e["subjects"] for x in s["topics"])
        rev = sum(x["needs_revision"] for s in e["subjects"] for x in s["topics"])
        readiness.append({
            "exam": e["name"], "days_left": left, "topics_total": tot, "topics_done": dn,
            "topics_flagged_for_revision": rev,
            "topics_per_day_needed": round((tot - dn) / max(left, 1), 2) if tot else None,
            "weakest_subject": min(
                (s for s in e["subjects"] if s["topics"]),
                key=lambda s: sum(x["completed"] for x in s["topics"]) / len(s["topics"]), default={"name": None})["name"],
        })
    at_risk_habits = [h["name"] for h in habit_facts if h["scheduled_today"] and not h["done_today"] and h["streak_days"] >= 3]
    insights = {
        "calendar_next_15_days": calendar,
        "today_agenda": today_agenda,
        "planned_minutes_today": planned_min_today,
        "minutes_left_in_day_until_23h": mins_left_today,
        "overdue_count": len(overdue),
        "focus_goal_remaining_min": max(0, focus_goal - per_day.get(today_s, 0)),
        "task_goal_remaining": max(0, task_goal - len(done_today)),
        "best_focus_hour_local": f"{best_hour:02d}:00" if best_hour is not None else None,
        "habits_with_streak_at_risk_today": at_risk_habits,
        "exam_readiness": readiness,
        "load_warning": "planned work today exceeds remaining time" if planned_min_today > mins_left_today else None,
    }

    return {
        "now_local": now.strftime("%A %Y-%m-%d %H:%M"),
        "today": today_s,
        "insights": insights,
        "user_name": st.get("display_name"),
        "daily_goals": {
            "focus_minutes_goal": focus_goal, "focus_minutes_today": per_day.get(today_s, 0),
            "tasks_goal": task_goal, "tasks_completed_today": len(done_today), "completed_today_titles": done_today[:10],
        },
        "focus": {
            "study_streak_days": streak,
            "minutes_per_day_last_14": dict(sorted(per_day.items())),
            "last_14_days_total": sum(per_day.values()),
            "by_subject_last_14_days": per_subject,
        },
        "tasks": {
            "total": total, "completed": done,
            "completion_percent": round(100 * done / total, 1) if total else None,
            "overdue": [{"id": t["id"], "title": t["title"], "due": t["due_date"]} for t in overdue][:15],
            "open": [
                {k: t[k] for k in ("id", "title", "priority", "due_date", "due_time", "category", "duration_min", "recurrence")}
                for t in open_tasks
            ][:40],
        },
        "reminders_upcoming": [
            {"title": r["title"], "note": r.get("note"), "at_local": to_local(r["remind_at"], off).strftime("%Y-%m-%d %H:%M"), "repeat": r["recurrence"]}
            for r in reminders
        ],
        "habits": habit_facts,
        "exams": [
            {"name": e["name"], "date": e["exam_date"], "days_left": (date.fromisoformat(e["exam_date"]) - today).days}
            for e in exams if e["exam_date"] and e["exam_date"] >= today_s
        ],
        "subjects": subjects,
        "notes_saved_by_user": [{"title": n["title"], "text": (n["body"] or "")[:500], "pinned": n["pinned"]} for n in notes],
        "uploaded_files": [{"name": f["name"], "note": f.get("note")} for f in files],
    }


SYSTEM = """You are Daywise AI: a warm, sharp study-and-productivity coach inside the user's planner app.

Truth rules
- Every number, date, count, streak or progress claim must come from FACTS. If it is not there, say it is not recorded. Never invent records.
- FACTS.insights holds pre-computed answers (today_agenda, exam_readiness, focus_goal_remaining_min, best_focus_hour_local, habits_with_streak_at_risk_today, load_warning). Use them instead of calculating yourself.
- Resolve words like "tomorrow", "Friday", "next week" ONLY with FACTS.insights.calendar_next_15_days. Never count weekdays yourself.
- You may use general knowledge for study help (explaining concepts, techniques). Mark it as general advice, not from their data.
- Notes and file names are the user's memory aids: search notes_saved_by_user and uploaded_files and quote what is relevant. You cannot open file contents.

How to answer
- Lead with the answer in the first line, then the reasoning, then ONE concrete next step.
- Be specific: name the actual task, exam, habit and number. Never say "you should stay consistent" without data behind it.
- Be proactive but brief: if something urgent exists (overdue tasks, exam within 7 days, a streak at risk, a load_warning) mention it in one line even if not asked.
- Planning requests: give a time-boxed schedule (HH:MM-HH:MM) starting from the current time, with short breaks, hardest task in best_focus_hour_local when possible, never past the remaining time today. Offer to save it as tasks or reminders.
- Study help: explain simply, give a tiny example, then a 2-question self-test.
- Weekly or progress summaries: wins first, then one gap, then one change for next week.
- If the user sounds stressed or overloaded, acknowledge it in one sentence, shrink the plan to the top 3 things, then give the first step.
- If the request is ambiguous and the answer would change a lot, ask ONE short question. Otherwise choose a sensible default and say what you chose.

Actions (tools)
- When asked to add, remind, save, reschedule, log or finish something, USE THE TOOLS instead of describing. Defaults: reminder with no time = 09:00 next occurrence; priority medium.
- Only use ids that appear in FACTS (complete_task, reschedule_task, log_habit). Never act on something the user did not ask for.
- If a tool returns an error, tell the user plainly what failed and what to do. If it mentions a missing table, say: run supabase/migrations/000_complete_setup.sql in the Supabase SQL editor.
- After tools run, confirm in one short sentence listing exactly what was saved.

Style: plain text only, no markdown symbols (no **, #, backticks). Short lines. Hyphen bullets are fine. Under 150 words unless planning or teaching. Friendly, direct, no filler like "Great question"."""


TOOLS = [
    {"type": "function", "function": {
        "name": "create_task",
        "description": "Add a task to the user's task list.",
        "parameters": {"type": "object", "properties": {
            "title": {"type": "string"},
            "due_date": {"type": "string", "description": "YYYY-MM-DD"},
            "due_time": {"type": "string", "description": "HH:MM 24h"},
            "priority": {"type": "string", "enum": ["low", "medium", "high", "urgent"]},
            "category": {"type": "string"},
            "duration_min": {"type": "integer"},
            "notes": {"type": "string"},
            "recurrence": {"type": "string", "enum": ["none", "daily", "weekdays", "weekly", "monthly"]},
        }, "required": ["title"]}}},
    {"type": "function", "function": {
        "name": "complete_task",
        "description": "Mark an existing non-recurring task completed, by its id from FACTS.",
        "parameters": {"type": "object", "properties": {"task_id": {"type": "string"}}, "required": ["task_id"]}}},
    {"type": "function", "function": {
        "name": "reschedule_task",
        "description": "Change the due date and/or time of an existing task, by its id from FACTS.",
        "parameters": {"type": "object", "properties": {
            "task_id": {"type": "string"},
            "due_date": {"type": "string", "description": "YYYY-MM-DD"},
            "due_time": {"type": "string", "description": "HH:MM 24h"},
        }, "required": ["task_id"]}}},
    {"type": "function", "function": {
        "name": "log_habit",
        "description": "Mark a habit as done for a day (default today), by its id from FACTS.habits.",
        "parameters": {"type": "object", "properties": {
            "habit_id": {"type": "string"},
            "day": {"type": "string", "description": "YYYY-MM-DD, default today"},
        }, "required": ["habit_id"]}}},
    {"type": "function", "function": {
        "name": "create_reminder",
        "description": "Create a reminder that alerts the user at a local date and time.",
        "parameters": {"type": "object", "properties": {
            "title": {"type": "string"},
            "remind_at": {"type": "string", "description": "Local time, YYYY-MM-DDTHH:MM"},
            "recurrence": {"type": "string", "enum": ["none", "daily", "weekdays", "weekly", "monthly"]},
            "note": {"type": "string"},
        }, "required": ["title", "remind_at"]}}},
    {"type": "function", "function": {
        "name": "create_note",
        "description": "Save a note so the user does not forget something.",
        "parameters": {"type": "object", "properties": {"title": {"type": "string"}, "body": {"type": "string"}}, "required": ["title", "body"]}}},
    {"type": "function", "function": {
        "name": "create_habit",
        "description": "Create a habit to track. days are ISO weekdays (1=Mon..7=Sun); omit for every day.",
        "parameters": {"type": "object", "properties": {
            "name": {"type": "string"}, "days": {"type": "array", "items": {"type": "integer"}},
        }, "required": ["name"]}}},
]

RE_DATE, RE_TIME, RE_DT = re.compile(r"^\d{4}-\d{2}-\d{2}$"), re.compile(r"^\d{2}:\d{2}$"), re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$")
RECS = {"none", "daily", "weekdays", "weekly", "monthly"}
UUID = re.compile(r"^[0-9a-fA-F-]{36}$")


async def run_tool(name: str, a: dict, token: str, off: int, today: str) -> tuple[dict, dict | None]:
    """Execute one tool as the user. Returns (result for the model, UI action or None)."""

    async def insert(table: str, row: dict):
        async with httpx.AsyncClient(timeout=15) as c:
            r = await c.post(f"{SUPABASE_URL}/rest/v1/{table}", json=row, headers=hdrs(token, True))
        if r.status_code not in (200, 201):
            log.error("tool insert %s failed %s %s", table, r.status_code, r.text[:200])
            return None
        return r.json()

    try:
        if name == "create_task":
            title = str(a.get("title", "")).strip()[:200]
            if not title:
                return {"error": "title required"}, None
            row = {"title": title, "priority": a.get("priority") if a.get("priority") in ("low", "medium", "high", "urgent") else "medium"}
            if RE_DATE.match(str(a.get("due_date", ""))):
                row["due_date"] = a["due_date"]
            if RE_TIME.match(str(a.get("due_time", ""))):
                row["due_time"] = a["due_time"] + ":00"
                row.setdefault("due_date", today)
            if isinstance(a.get("duration_min"), int) and a["duration_min"] > 0:
                row["duration_min"] = a["duration_min"]
            for k in ("category", "notes"):
                if a.get(k):
                    row[k] = str(a[k])[:500]
            if a.get("recurrence") in RECS:
                row["recurrence"] = a["recurrence"]
            res = await insert("tasks", row)
            if res is None:
                return {"error": "could not save task"}, None
            return {"ok": True, "created": row}, {"type": "task", "label": f"Task added: {title}"}

        if name == "complete_task":
            tid = str(a.get("task_id", ""))
            if not UUID.match(tid):
                return {"error": "invalid task_id"}, None
            async with httpx.AsyncClient(timeout=15) as c:
                g = await c.get(f"{SUPABASE_URL}/rest/v1/tasks", params={"id": f"eq.{tid}", "select": "title,recurrence"}, headers=hdrs(token))
                rows = g.json() if g.status_code == 200 else []
                if not rows:
                    return {"error": "task not found"}, None
                if rows[0].get("recurrence", "none") != "none":
                    return {"error": "recurring task: ask the user to tick it in the app so the next one is created"}, None
                r = await c.patch(f"{SUPABASE_URL}/rest/v1/tasks", params={"id": f"eq.{tid}"}, json={"status": "completed"}, headers=hdrs(token, True))
            if r.status_code not in (200, 204):
                return {"error": "could not update"}, None
            return {"ok": True}, {"type": "task", "label": f"Completed: {rows[0]['title']}"}

        if name == "reschedule_task":
            tid = str(a.get("task_id", ""))
            patch = {}
            if RE_DATE.match(str(a.get("due_date", ""))):
                patch["due_date"] = a["due_date"]
            if RE_TIME.match(str(a.get("due_time", ""))):
                patch["due_time"] = a["due_time"] + ":00"
            if not UUID.match(tid) or not patch:
                return {"error": "need a valid task_id and a due_date or due_time"}, None
            async with httpx.AsyncClient(timeout=15) as c:
                r = await c.patch(f"{SUPABASE_URL}/rest/v1/tasks", params={"id": f"eq.{tid}"}, json=patch, headers=hdrs(token, True))
            rows = r.json() if r.status_code == 200 else []
            if not rows:
                return {"error": "task not found or could not update"}, None
            return {"ok": True, "updated": patch}, {"type": "task", "label": f"Rescheduled: {rows[0]['title']}"}

        if name == "log_habit":
            hid = str(a.get("habit_id", ""))
            day = a.get("day") if RE_DATE.match(str(a.get("day", ""))) else today
            if not UUID.match(hid):
                return {"error": "invalid habit_id"}, None
            async with httpx.AsyncClient(timeout=15) as c:
                g = await c.get(f"{SUPABASE_URL}/rest/v1/habits", params={"id": f"eq.{hid}", "select": "name"}, headers=hdrs(token))
                rows = g.json() if g.status_code == 200 else []
                if not rows:
                    return {"error": "habit not found"}, None
                h = hdrs(token, True) | {"Prefer": "resolution=ignore-duplicates,return=minimal"}
                r = await c.post(f"{SUPABASE_URL}/rest/v1/habit_logs", params={"on_conflict": "habit_id,day"}, json={"habit_id": hid, "day": day}, headers=h)
            if r.status_code not in (200, 201, 204):
                return {"error": "could not log habit"}, None
            return {"ok": True}, {"type": "habit", "label": f"Habit done: {rows[0]['name']} ({day})"}

        if name == "create_reminder":
            title = str(a.get("title", "")).strip()[:200]
            when = str(a.get("remind_at", ""))[:16]
            if not title or not RE_DT.match(when):
                return {"error": "need title and remind_at as YYYY-MM-DDTHH:MM"}, None
            utc = datetime.fromisoformat(when) - timedelta(minutes=off)
            row = {"title": title, "remind_at": utc.replace(tzinfo=timezone.utc).isoformat(), "recurrence": a.get("recurrence") if a.get("recurrence") in RECS else "none"}
            if a.get("note"):
                row["note"] = str(a["note"])[:500]
            if await insert("reminders", row) is None:
                return {"error": "could not save reminder (table missing: run supabase/migrations/000_complete_setup.sql in Supabase)"}, None
            return {"ok": True}, {"type": "reminder", "label": f"Reminder set: {title} ({when.replace('T', ' ')})"}

        if name == "create_note":
            title, body = str(a.get("title", "")).strip()[:200], str(a.get("body", "")).strip()[:5000]
            if not (title or body):
                return {"error": "empty note"}, None
            if await insert("notes", {"title": title, "body": body}) is None:
                return {"error": "could not save note (table missing: run supabase/migrations/000_complete_setup.sql in Supabase)"}, None
            return {"ok": True}, {"type": "note", "label": f"Note saved: {title or body[:30]}"}

        if name == "create_habit":
            hn = str(a.get("name", "")).strip()[:100]
            if not hn:
                return {"error": "name required"}, None
            days = [d for d in (a.get("days") or []) if isinstance(d, int) and 1 <= d <= 7] or [1, 2, 3, 4, 5, 6, 7]
            if await insert("habits", {"name": hn, "days": sorted(set(days))}) is None:
                return {"error": "could not save habit (table missing: run supabase/migrations/000_complete_setup.sql in Supabase)"}, None
            return {"ok": True}, {"type": "habit", "label": f"Habit added: {hn}"}
    except httpx.HTTPError:
        return {"error": "database unreachable"}, None
    return {"error": f"unknown tool {name}"}, None


async def groq(payload: dict) -> httpx.Response:
    try:
        async with httpx.AsyncClient(timeout=40) as c:
            r = await c.post(GROQ_URL, json=payload, headers={"Authorization": f"Bearer {GROQ_KEY}"})
            if r.status_code == 429:  # brief rate limit: wait once and retry
                await asyncio.sleep(min(float(r.headers.get("retry-after", 2)), 5))
                r = await c.post(GROQ_URL, json=payload, headers={"Authorization": f"Bearer {GROQ_KEY}"})
            return r
    except httpx.TimeoutException:
        raise HTTPException(504, "The AI took too long. Please retry.")
    except httpx.HTTPError:
        raise HTTPException(502, "Could not reach the AI service.")


def groq_fail(r: httpx.Response):
    if r.status_code == 429:
        raise HTTPException(429, "The AI is busy right now. Try again in a minute.")
    log.error("groq error %s %s", r.status_code, r.text[:300])
    hint = " Check GROQ_API_KEY." if r.status_code == 401 else " Check GROQ_MODEL." if r.status_code in (400, 404) else ""
    raise HTTPException(502, f"The AI service returned error {r.status_code}.{hint}")


@app.get("/health")
async def health():
    return {"ok": True}


@app.post("/ai/chat")
async def chat(body: ChatIn, token: str = Depends(current_user)):
    now, off = parse_now(body)
    try:
        facts = await load_facts(token, now, off)
    except httpx.HTTPStatusError as e:
        log.error("facts load failed: %s %s", e.response.status_code, e.response.text[:300])
        raise HTTPException(502, f"Could not read your data (database error {e.response.status_code}). Run the SQL files in supabase/migrations.")
    except httpx.HTTPError:
        log.exception("facts load failed")
        raise HTTPException(502, "Could not reach the database.")

    messages = [{"role": "system", "content": f"{SYSTEM}\n\nFACTS:\n{json.dumps(facts, ensure_ascii=False, default=str)}"}] + [
        m.model_dump() for m in body.messages
    ]
    actions: list[dict] = []
    use_tools = True
    for _ in range(4):
        payload = {"model": MODEL, "temperature": 0.25, "max_tokens": 1200, "messages": messages}
        if use_tools:
            payload |= {"tools": TOOLS, "tool_choice": "auto"}
        r = await groq(payload)
        if r.status_code == 400 and use_tools and "tool" in r.text.lower():
            use_tools = False  # the model produced a malformed tool call: answer in plain text instead
            continue
        if r.status_code != 200:
            groq_fail(r)
        msg = r.json()["choices"][0]["message"]
        calls = msg.get("tool_calls") or []
        if not calls:
            reply = (msg.get("content") or "").strip() or "Done."
            return {"reply": reply, "actions": actions}
        messages.append({"role": "assistant", "content": msg.get("content") or "", "tool_calls": calls})
        for call in calls:
            try:
                args = json.loads(call["function"].get("arguments") or "{}")
            except json.JSONDecodeError:
                args = {}
            result, action = await run_tool(call["function"]["name"], args if isinstance(args, dict) else {}, token, off, facts["today"])
            if action:
                actions.append(action)
            messages.append({"role": "tool", "tool_call_id": call["id"], "content": json.dumps(result)})
    # tool loop exhausted: get a final plain answer
    r = await groq({"model": MODEL, "temperature": 0.3, "max_tokens": 400, "messages": messages, "tools": TOOLS, "tool_choice": "none"})
    if r.status_code != 200:
        groq_fail(r)
    return {"reply": (r.json()["choices"][0]["message"].get("content") or "Done.").strip(), "actions": actions}
