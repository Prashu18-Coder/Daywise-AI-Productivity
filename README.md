# Daywise v4 — Make Every Day Count.

Flutter app + Supabase (auth, Postgres, RLS, Storage) + FastAPI service (Groq AI assistant).
Black & gold UI (Orbitron), live clock, calendar, tasks (recurring + reminders), habits, daily goals,
reminders, notes & file vault, Google sign-in, and an AI that can also add things for you.

## What's new in v4
- **Black & gold theme**, no green. Gold text on black, black text on gold buttons.
- **Live date & time** at the top right of the Today page.
- **Calendar** (month view): tasks, reminders and exams per day; add a task or reminder on any date.
- **Reminders**: standalone (one-off or repeating) and per-task ("10 min before", "1 day before"...). Alerts pop up while Daywise is open.
- **Recurring tasks**: daily / weekdays / weekly / monthly. Ticking one off creates the next occurrence.
- **Habits**: weekday schedule, streaks, 7-day check-in dots (tap a past dot to fix a day).
- **Daily goals**: focus minutes + tasks per day (+ habits) with progress on Today.
- **Settings**: display name, goals, default focus length, reminder alerts, sign out.
- **Google sign-in**.
- **Notes & Files**: write notes (pin them), upload PDFs / images / documents (20 MB each), add a note to any file, search both.
- **Smarter AI**: knows your local time, goals, habits, reminders, exams and notes; can create tasks, reminders, notes and habits and tick off tasks when you ask.

Navigation: bottom tabs are TODAY, TASKS, CALENDAR, HABITS, MORE. MORE holds Notes & Files, Reminders, AI Assistant, Focus, Exams, Settings.

## 1. Supabase
**Fastest fix (recommended):** in **SQL Editor** paste and run `supabase/migrations/000_complete_setup.sql` once. It is re-runnable and creates everything (reminders, habits, notes, files, settings, storage bucket, grants). Use this if you see `PGRST205 Could not find the table 'public.reminders'`. Then restart the backend.

1. Or create a project and run, in order:
   `001_init.sql`, `002_grants.sql`, `003_v2.sql`, **`004_v4.sql`** (new; also creates the private `vault` storage bucket).
   Upgrading from v3: just run `004_v4.sql`.
2. **Authentication → Providers → Email**: turn "Confirm email" off for personal use.
3. Click **Connect** and copy the Project URL and the publishable key (`sb_publishable_...`).

## 2. Google sign-in
1. Google Cloud Console → APIs & Services → Credentials → **Create OAuth client ID** (type *Web application*).
   Add this **Authorized redirect URI**: `https://YOURPROJECT.supabase.co/auth/v1/callback`
2. Supabase → **Authentication → Providers → Google**: enable, paste the Client ID and Client secret.
3. Supabase → **Authentication → URL Configuration**:
   - Site URL: your app URL (for local testing `http://localhost:5000`).
   - Redirect URLs: add `http://localhost:5000/**` and `io.supabase.daywise://login-callback/`.
4. Run the web app on a fixed port so the redirect matches: `flutter run -d chrome --web-port 5000 ...`
5. **Android**: in `android/app/src/main/AndroidManifest.xml`, inside the main `<activity>`, add
```xml
<intent-filter>
  <action android:name="android.intent.action.VIEW" />
  <category android:name="android.intent.category.DEFAULT" />
  <category android:name="android.intent.category.BROWSABLE" />
  <data android:scheme="io.supabase.daywise" android:host="login-callback" />
</intent-filter>
```
   **iOS**: in `ios/Runner/Info.plist` add a URL type with scheme `io.supabase.daywise`.

## 3. Backend (terminal 1)
```
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env     # fill SUPABASE_URL, SUPABASE_ANON_KEY (= publishable key), GROQ_API_KEY
uvicorn app.main:app --host 0.0.0.0 --port 8000
```
Needs Python 3.10+. Check http://localhost:8000/health shows {"ok":true}. Restart it after updating to v4.

## 4. App (terminal 2, from the folder containing pubspec.yaml)
```
flutter create . --project-name daywise --org com.daywise   # once
flutter pub get
del test\widget_test.dart
dart run flutter_launcher_icons                             # optional
```
`run.bat`:
```
@echo off
flutter run -d chrome --web-port 5000 ^
 --dart-define=SUPABASE_URL=https://YOURPROJECT.supabase.co ^
 --dart-define=SUPABASE_ANON_KEY=sb_publishable_YOURKEY ^
 --dart-define=API_URL=http://localhost:8000
```

## Notes
- Reminder alerts are in-app: they show while Daywise is open (tab or app running). They are not system push notifications.
- The AI sees note text and file *names/notes*, not the contents of uploaded files.
- Streak day = 30+ minutes of completed focus time (local time), worth 10 points. Stopping a session early discards it.
- Android release builds need the INTERNET permission in AndroidManifest.xml.
- Files live in a private bucket under your user id and are opened with short-lived signed links.
