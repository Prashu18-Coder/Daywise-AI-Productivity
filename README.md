# Daywise

**Make Every Day Count.**

Daywise is a free productivity app that brings your tasks, calendar, habits, notes and focus time into one place. It is **currently in development**, and contributions are welcome.

## Download the app

**APK location in this project:** [`apk/Daywise.zip`](apk/Daywise.zip)

1. Open the link above and download the zip file on your Android phone.
2. Extract it and tap the `.apk` file inside.
3. If Android asks, allow installation from unknown sources.
4. Open Daywise and create your account.

## Screenshots

| Home | Calendar |
|---|---|
| <img src="docs/screenshots/home.png" alt="Home page" width="300"> | <img src="docs/screenshots/calendar.png" alt="Calendar page" width="300"> |

| Notes | AI Assistant |
|---|---|
| <img src="docs/screenshots/notes.png" alt="Notes page" width="300"> | <img src="docs/screenshots/ai-assistant.png" alt="AI Assistant page" width="300"> |

## Features

| Feature | What it does |
|---|---|
| Home | Today's tasks, schedule, reminders and a daily progress meter |
| Tasks | Priorities, due dates and repeating tasks |
| Calendar | Month view of tasks, reminders and exams |
| Habits | Weekly schedule, check-ins and streaks |
| Focus | Pomodoro and deep-work timer |
| Study streak | A day with 30 or more focus minutes earns 10 points |
| Notes and Files | Write notes and upload PDFs, images and documents |
| Reminders | One-off and repeating alerts while the app is open |
| Exams | Track subjects, topics and preparation |
| AI Assistant | Ask about your day, or let it add tasks, notes and habits |
| Sudoku | A short break between focus sessions |
| Sign in | Email and password, or Google |

## Built with

- **App:** Flutter (Android and web), Riverpod
- **Database, login and file storage:** Supabase
- **Backend:** Python, FastAPI
- **AI:** Groq

## Project structure

```
lib/                  Flutter app
  pages/              One file per screen
backend/app/main.py   AI assistant API
supabase/migrations/  Database setup
apk/                  Android app download
docs/screenshots/     Images used in this README
```

## Run it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install), Python 3.10 or newer, a free [Supabase](https://supabase.com) project and a [Groq](https://console.groq.com) API key.

### 1. Database

In the Supabase **SQL Editor**, paste and run `supabase/migrations/000_complete_setup.sql` once.

Then open **Authentication**:

- **URL Configuration:** set Site URL to `http://localhost:5000`, and add `http://localhost:5000/**` and `io.supabase.daywise://login-callback/` to Redirect URLs.
- **Providers, Email:** turn off "Confirm email" while developing.
- **Providers, Google (optional):** add a Client ID and secret from Google Cloud. The authorized redirect URI is `https://YOUR-PROJECT.supabase.co/auth/v1/callback`.

### 2. Backend

```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
```

Create `backend/.env` with your own values:

```
SUPABASE_URL=https://YOUR-PROJECT.supabase.co
SUPABASE_ANON_KEY=your-publishable-key
GROQ_API_KEY=your-groq-key
```

Start it:

```powershell
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

`http://localhost:8000/health` should show `{"ok":true}`.

### 3. App

From the project root, in a second terminal:

```powershell
flutter pub get
flutter run -d chrome --web-port 5000 --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=your-publishable-key --dart-define=API_URL=http://localhost:8000
```

To build the Android app, use `flutter build apk --release` with the same three `--dart-define` values. The file is created at `build/app/outputs/flutter-apk/app-release.apk`. On a phone, `API_URL` must be an address the phone can reach, such as a deployed `https://` backend.

## Contributing

1. Fork this repository.
2. Create a branch: `git switch -c feature/your-idea`
3. Make your changes and run `flutter analyze`.
4. Push and open a pull request.

Never commit `.env` files or secret keys.

## Credits

Made with love by **Sai Prasanth Madala**.

© 2026 Daywise. All rights reserved.
