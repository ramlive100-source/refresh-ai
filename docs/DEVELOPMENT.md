# REFRESH AI Development Guide

## Prerequisites

- **Flutter SDK** (`>= 3.50.1`, Dart `^3.14.0`) + Android SDK (JDK 17+ / Gradle)
- **Python 3.12+**
- **Docker** (for local PostgreSQL 16 and Redis 7)
- **Google Gemini API Key** (from Google AI Studio)
- **Firebase Project** (Email/Password sign-in enabled)

## 1. Local Infrastructure (PostgreSQL & Redis)

```bash
cp .env.example .env
docker compose -f infrastructure/docker-compose.yml up -d postgres redis
```

## 2. Backend Setup (`backend/`)

```bash
cd backend
python -m venv .venv
# Windows PowerShell:
.\.venv\Scripts\Activate.ps1
# macOS/Linux:
# source .venv/bin/activate

pip install -r requirements.txt
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

> **Local run without Docker / PostgreSQL**: If Docker or a local PostgreSQL instance is unavailable, you can run Alembic migrations and Uvicorn against a local SQLite database for local development:
> ```powershell
> $env:DATABASE_URL = "sqlite+aiosqlite:///./refresh_ai_local.db"
> .\.venv\Scripts\alembic.exe upgrade head
> .\.venv\Scripts\uvicorn.exe app.main:app --reload --host 127.0.0.1 --port 8000
> ```

OpenAPI documentation is available at `http://127.0.0.1:8000/api/v1/docs`.

### Running Backend Tests & Linter

```bash
cd backend
.\.venv\Scripts\pytest.exe -v
.\.venv\Scripts\ruff.exe check app tests
```

## 3. Firebase Configuration

1. Create a Firebase project and enable **Email/Password** authentication in Firebase Console -> Authentication -> Sign-in method.
2. **Backend**: Set `FIREBASE_PROJECT_ID` in `.env` and either:
   - Point `FIREBASE_CREDENTIALS_PATH` to your downloaded Firebase Admin service account JSON file (outside git), OR
   - Use Application Default Credentials (`gcloud auth application-default login`), OR
   - For local emulator testing, set `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`.
3. **Android Client**: Download `google-services.json` from Firebase Console and place it at `apps/refresh_ai_flutter/android/app/google-services.json` (and apply the Google Services Gradle plugin if using `flutterfire configure`).
4. **Web Client**: Pass Firebase Web SDK parameters via `--dart-define`:
   ```bash
   flutter run -d chrome \
     --dart-define=REFRESH_AI_API_URL=http://127.0.0.1:8000 \
     --dart-define=FIREBASE_API_KEY=<web-api-key> \
     --dart-define=FIREBASE_APP_ID=<web-app-id> \
     --dart-define=FIREBASE_MESSAGING_SENDER_ID=<sender-id> \
     --dart-define=FIREBASE_PROJECT_ID=<project-id> \
     --dart-define=FIREBASE_AUTH_DOMAIN=<project-id>.firebaseapp.com
   ```

## 4. Flutter Setup & Tests

```bash
cd apps/refresh_ai_flutter
flutter pub get
flutter analyze
flutter test
```

### Android Release Build

Set `ANDROID_HOME` (or `sdk.dir` in gitignored `apps/refresh_ai_flutter/android/local.properties`):

```powershell
$env:ANDROID_HOME = "C:\Users\arjun\Android\Sdk"
flutter build apk --release
```

### Web Release Build

```bash
cd apps/refresh_ai_flutter
flutter build web --release
```


