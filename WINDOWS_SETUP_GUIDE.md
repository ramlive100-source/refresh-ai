# REFRESH AI — Windows Local Development Setup Guide

**Product:** REFRESH AI (`YOUR AI. YOUR MEMORY. YOUR SYSTEM.`)  
**Repository Root:** `C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai`  
**Target Workstation:** Windows 11 (`Rishi` active session, user home `C:\Users\arjun`, Desktop `C:\Users\arjun\OneDrive\Desktop`)

> [!IMPORTANT]
> - Keep **PostgreSQL 16** as the canonical database (via Docker Compose or native PostgreSQL). SQLite (`sqlite+aiosqlite`) is only for temporary local fallback testing when PostgreSQL is unavailable.
> - Real Gemini responses require a live `GEMINI_API_KEY` in `.env`, and real sign-in requires Firebase credentials. Unit/widget tests use mocks and do **not** prove live Gemini API or Firebase connectivity.
> - Do **not** deploy to Cloud Run or Firebase Hosting until local end-to-end testing succeeds.

---

## 1. Current System Inventory (Verified Audit)

### Already Installed on This Machine
| Tool | Verified Status & Location |
|---|---|
| Git | `C:\Program Files\Git\cmd\git.exe` |
| Python 3.12 | `C:\Users\arjun\AppData\Local\Programs\Python\Python312\python.exe` (+ `backend\.venv`) |
| Backend Python deps | `fastapi 0.165.0`, `google-genai 3.6.1`, `firebase-admin 7.8.0`, `sqlalchemy 2.1.9`, `alembic 1.20.1`, `psycopg 3.3.9`, `asyncpg 0.32.0`, `aiosqlite 0.22.1`, `redis 5.3.1`, `uvicorn 0.55.0`, `pydantic 2.14.4` |
| Node.js & npm | `C:\Program Files\nodejs\node.exe`, `C:\Program Files\nodejs\npm.ps1` |
| Flutter SDK & Dart | `3.50.1` / Dart `3.14.0` at `C:\Users\arjun\Tools\flutter\bin\flutter.bat` |
| JDK 21 (Temurin) | `C:\Program Files\Eclipse Adoptium\jdk-21.0.13.10002-hotspot\bin\java.exe` (`JAVA_HOME` set) |
| Google Chrome | `157.0.8103.79` at `C:\Program Files\Google\Chrome\Application\chrome.exe` |
| Android SDK core | `C:\Users\arjun\Android\Sdk` (`platform-tools 37.0.1`, `cmdline-tools\latest`, `build-tools 34/35/36`, `platforms android-34/35/36/37.0`, `cmake 3.22.1`, `ndk 28.2.13676358`) |

### Missing / Unconfigured on This Machine
| Component | Verified Status | Needed For |
|---|---|---|
| `ANDROID_HOME` & `ANDROID_SDK_ROOT` env vars | **Unset globally** (`adb`, `sdkmanager`, `avdmanager`, `emulator` not on `PATH`) | Command-line Android builds, AVD creation, `adb install` |
| Android SDK Licenses | Partial acceptance (`! Some Android licenses not accepted`) | Clean `flutter doctor` & SDK component installs |
| Android Emulator & System Image | **Missing** (`Sdk\emulator\emulator.exe` and `Sdk\system-images` do not exist; note `$env:USERPROFILE\.android\avd\LOCK_IN_PHASE4A_TEST` is only leftover metadata without an emulator image) | Running Android app / integration tests without a physical phone |
| ChromeDriver | **Missing** (`chromedriver` not found on `PATH`) | Running `flutter test integration_test/app_flow_test.dart -d chrome` |
| WSL 2 & Docker Desktop | **Missing** (`wsl --status`: not installed; `docker`: not found) | Running `infrastructure/docker-compose.yml` (`postgres`, `redis`, `backend`) |
| PostgreSQL (`psql`) | **Missing** (no `psql` binary or `*postgres*` service) | Canonical relational DB (if not using Docker) |
| Redis (`redis-server` / `redis-cli`) | **Missing** (no `redis-server` or `*memurai*` service) | Distributed rate-limiting cache (if not using Docker; in-memory fallback works locally) |
| Firebase CLI & FlutterFire CLI | **Missing** (`firebase` and `flutterfire` not found) | Firebase Auth Emulator and `flutterfire configure` |
| Project secrets & Firebase files | **Missing** (`.env` and `apps\refresh_ai_flutter\android\app\google-services.json` do not exist yet) | Live Gemini API calls & real Firebase Authentication |

---

## 2. Step-by-Step Windows Installation & Setup

Open **PowerShell** (run as Administrator only where marked) and follow the sections in order.

### Step 1: Verify Flutter SDK

Flutter `3.50.1` is already installed at `C:\Users\arjun\Tools\flutter`.

If setting up on a fresh machine or verifying `PATH`:
```powershell
# Confirm Flutter is on PATH (add C:\Users\arjun\Tools\flutter\bin if missing)
where.exe flutter
flutter --version
```
If `flutter` is missing on a fresh profile:
```powershell
[Environment]::SetEnvironmentVariable("Path", "$env:Path;C:\Users\arjun\Tools\flutter\bin", "User")
```

**Verify:**
```powershell
flutter doctor -v
```

---

### Step 2: Configure Android SDK Environment Variables, PATH & Licenses

The Android SDK is already at `C:\Users\arjun\Android\Sdk`, and `apps\refresh_ai_flutter\android\local.properties` already records `sdk.dir=C:\\Users\\arjun\\Android\\Sdk`. Set global User environment variables so CLI tools work in every new terminal:

```powershell
$sdkPath = "C:\Users\arjun\Android\Sdk"
[Environment]::SetEnvironmentVariable("ANDROID_HOME", $sdkPath, "User")
[Environment]::SetEnvironmentVariable("ANDROID_SDK_ROOT", $sdkPath, "User")

$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$additions = @(
  "$sdkPath\platform-tools",
  "$sdkPath\cmdline-tools\latest\bin",
  "$sdkPath\emulator"
)
foreach ($p in $additions) {
  if ($userPath -notlike "*$p*") {
    $userPath = "$userPath;$p"
  }
}
[Environment]::SetEnvironmentVariable("Path", $userPath.Trim(';'), "User")
```

Restart PowerShell, then accept all Android SDK licenses:
```powershell
flutter config --android-sdk "C:\Users\arjun\Android\Sdk"
flutter doctor --android-licenses
```
Press `y` and Enter to accept each prompt.

**Verify:**
```powershell
echo $env:ANDROID_HOME
adb --version
sdkmanager --version
```

---

### Step 3: Install Android Emulator & Create an AVD

Currently `C:\Users\arjun\Android\Sdk\emulator\emulator.exe` and `system-images` are **not installed**. Install them via `sdkmanager`:

```powershell
sdkmanager "emulator" "platforms;android-35" "system-images;android-35;google_apis;x86_64"
```

Create a clean Pixel-style AVD for **REFRESH AI**:
```powershell
avdmanager create avd -n refresh_ai_pixel -k "system-images;android-35;google_apis;x86_64" --device "pixel_6"
```
*(If prompted `Do you wish to create a custom hardware profile? [no]`, press Enter.)*

**Enable Hardware Acceleration (recommended on Windows 11):**
Run in an **Administrator PowerShell** if emulator complains about WHPX/Hypervisor:
```powershell
dism /Online /Enable-Feature /All /FeatureName:HypervisorPlatform /NoRestart
dism /Online /Enable-Feature /All /FeatureName:VirtualMachinePlatform /NoRestart
```
Reboot Windows if either feature was newly enabled.

**Verify Emulator:**
```powershell
flutter emulators
emulator -avd refresh_ai_pixel
# In a second PowerShell window once Android home screen finishes booting:
adb devices
```
Expected `adb devices` output shows `emulator-5554    device`.

---

### Step 4: Install ChromeDriver (Matching Chrome 157)

Google Chrome **`157.0.8103.79`** is installed. ChromeDriver must match the exact Chrome major version (`157.*`) so `flutter test integration_test/app_flow_test.dart -d chrome` works.

1. Query Chrome for Testing for the exact matching `157` Windows `win64` ChromeDriver URL and install it cleanly into `C:\Users\arjun\Tools\chromedriver`:
```powershell
$chromeVer = (Get-Item "C:\Program Files\Google\Chrome\Application\chrome.exe").VersionInfo.ProductVersion
$major = $chromeVer.Split('.')[0]
Write-Host "Installed Chrome version: $chromeVer (major $major)"

$known = Invoke-RestMethod "https://googlechromelabs.github.io/chrome-for-testing/known-good-versions-with-downloads.json"
$match = $known.versions | Where-Object { $_.version -like "$major.*" -and $_.downloads.chromedriver } | Select-Object -Last 1
$dlUrl = ($match.downloads.chromedriver | Where-Object { $_.platform -eq "win64" }).url
Write-Host "Downloading ChromeDriver $($match.version): $dlUrl"

$destDir = "C:\Users\arjun\Tools\chromedriver"
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
$zipPath = Join-Path $env:TEMP "chromedriver-win64.zip"
Invoke-WebRequest -Uri $dlUrl -OutFile $zipPath
Expand-Archive -Path $zipPath -DestinationPath $destDir -Force
Copy-Item "$destDir\chromedriver-win64\chromedriver.exe" "$destDir\chromedriver.exe" -Force

$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($userPath -notlike "*$destDir*") {
  [Environment]::SetEnvironmentVariable("Path", "$userPath;$destDir", "User")
}
```
Restart PowerShell.

**Verify:**
```powershell
chromedriver --version
# Expected: ChromeDriver 157.x.x.x ...
```

---

### Step 5: Install WSL 2 & Docker Desktop

Both WSL 2 and Docker Desktop are currently **missing**. Installing Docker Desktop lets you run **PostgreSQL 16 + Redis 7** with a single command using [docker-compose.yml](file:///C:/Users/arjun/.gemini/antigravity/scratch/refresh_ai/infrastructure/docker-compose.yml).

1. Open **PowerShell as Administrator** and install WSL 2:
```powershell
wsl --install --no-distribution
```
Reboot Windows if prompted.

2. Install **Docker Desktop for Windows**:
```powershell
winget install --id Docker.DockerDesktop --accept-package-agreements --accept-source-agreements
```
Launch **Docker Desktop** from the Start Menu, accept the service agreement, ensure **Use the WSL 2 based engine** is enabled in Settings, and wait until the status bar says **Engine running**.

**Verify:**
```powershell
docker --version
docker compose version
docker info
```

---

### Step 6: PostgreSQL 16 & Redis 7 Setup

#### Option A: Recommended — Docker Compose (PostgreSQL 16 + Redis 7)
No manual Windows service installers needed once Docker Desktop is running:
```powershell
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai
docker compose -f infrastructure/docker-compose.yml up -d postgres redis
```

**Verify containers are healthy:**
```powershell
docker compose -f infrastructure/docker-compose.yml ps
docker exec -it refresh_ai_postgres pg_isready -U refresh_ai -d refresh_ai
docker exec -it refresh_ai_redis redis-cli ping
# Expected: PONG
```

#### Option B: Native Windows Installation (Without Docker)
Use this only if you cannot run Docker Desktop:

1. **PostgreSQL 16**:
```powershell
winget install --id PostgreSQL.PostgreSQL.16 --accept-package-agreements --accept-source-agreements
```
Add `C:\Program Files\PostgreSQL\16\bin` to User `PATH`, open a new terminal, and create the `refresh_ai` role and database:
```powershell
psql -U postgres -h localhost -c "CREATE USER refresh_ai WITH PASSWORD 'refresh_ai_dev';"
psql -U postgres -h localhost -c "CREATE DATABASE refresh_ai OWNER refresh_ai;"
```

2. **Redis on Windows**:
Official Redis does not ship native Windows `.msi` binaries; install **Memurai** (Redis-compatible Windows server) or run Redis inside WSL (`sudo apt install redis-server`):
```powershell
winget install --id Memurai.MemuraiDeveloper --accept-package-agreements --accept-source-agreements
```
*(Or leave `REDIS_URL=` empty in `.env` for single-process local development; REFRESH AI falls back automatically to `InMemorySlidingWindowRateLimiter`.)*

> [!NOTE]
> **Temporary Offline Fallback Only (SQLite):** If neither Docker nor native PostgreSQL is installed yet, you can test Alembic + FastAPI briefly against SQLite by setting `$env:DATABASE_URL = "sqlite+aiosqlite:///./refresh_ai_local.db"` in PowerShell. Do **not** put SQLite into `.env` permanently; PostgreSQL remains the canonical database.

---

### Step 7: Install Firebase CLI & FlutterFire CLI

`node` and `npm` are already installed, so install the Firebase tools globally:
```powershell
npm install -g firebase-tools
dart pub global activate flutterfire_cli
```
Add Dart's global pub cache bin folder to User `PATH` if `flutterfire` is not recognized:
```powershell
$pubBin = "$env:LOCALAPPDATA\Pub\Cache\bin"
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($userPath -notlike "*$pubBin*") {
  [Environment]::SetEnvironmentVariable("Path", "$userPath;$pubBin", "User")
}
```

**Verify:**
```powershell
firebase --version
flutterfire --version
```

---

## 3. Configure Environment Secrets, Gemini API & Firebase

### 3.1 Backend `.env` & Gemini API Key
Create `.env` from [.env.example](file:///C:/Users/arjun/.gemini/antigravity/scratch/refresh_ai/.env.example):
```powershell
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai
Copy-Item .env.example .env
```

Edit `C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\.env` and populate:
1. `GEMINI_API_KEY=<your-real-google-ai-studio-key>` (strictly backend-only; never placed in Flutter)
2. `GEMINI_MODEL=gemini-2.5-flash` (configurable via env; verified compatible with `google-genai 3.6.1` Interactions API)
3. `DATABASE_URL=postgresql+asyncpg://refresh_ai:refresh_ai_dev@localhost:5432/refresh_ai`
4. `REDIS_URL=redis://localhost:6379/0` (or blank if running without Redis)
5. `FIREBASE_PROJECT_ID=<your-firebase-project-id>`
6. Either:
   - `FIREBASE_CREDENTIALS_PATH=C:\path\to\service-account.json` (downloaded from Firebase Console -> Project Settings -> Service accounts -> Generate new private key; keep outside git!), **OR**
   - `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` for offline Firebase Auth Emulator testing.

### 3.2 Run Database Migrations Against PostgreSQL
```powershell
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\backend
.\.venv\Scripts\alembic.exe upgrade head
```
Expected migration applied: `20261128_0001 -> Initial REFRESH AI database schema` creating `users`, `conversations`, `messages`, `memories`, `user_preferences`, `tool_executions`, `usage_records`, `feedback`.

### 3.3 Firebase Project, Android & Web Client Setup
1. In the **Firebase Console**, create/select your project and enable **Authentication -> Sign-in method -> Email/Password**.
2. **Android Client** (Package name / Application ID: `com.refresh.ai.refresh_ai_flutter`):
   - Register an Android app in Firebase Console with package name `com.refresh.ai.refresh_ai_flutter`.
   - Download `google-services.json` and save it to:
     `C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\apps\refresh_ai_flutter\android\app\google-services.json`
   - [build.gradle.kts](file:///C:/Users/arjun/.gemini/antigravity/scratch/refresh_ai/apps/refresh_ai_flutter/android/app/build.gradle.kts) is pre-configured to apply `com.google.gms.google-services` (`4.4.2` declared in [settings.gradle.kts](file:///C:/Users/arjun/.gemini/antigravity/scratch/refresh_ai/apps/refresh_ai_flutter/android/settings.gradle.kts)) automatically whenever `google-services.json` exists.
3. **Web Client**:
   - Register a Web app in Firebase Console to get `apiKey`, `appId`, `messagingSenderId`, `projectId`, and `authDomain`.
   - `firebase_core_web` automatically loads the Firebase JS SDK (no manual `<script>` tags needed in `web/index.html`).
   - Pass those public Web SDK parameters using `--dart-define` when running/building Flutter Web (or generate `lib/firebase_options.dart` via `flutterfire configure` and pass it in `main.dart`).

---

## 4. Run REFRESH AI Locally (All 3 Components)

### 4.1 Start FastAPI Backend
```powershell
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\backend
.\.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
```
*(Or via Docker Compose full stack once `.env` has Linux container paths or ADC: `docker compose -f infrastructure/docker-compose.yml up --build`.)*

**Verify Backend Readiness (requires PostgreSQL + `GEMINI_API_KEY` + Firebase):**
```powershell
Invoke-RestMethod http://127.0.0.1:8000/ready
```
Confirm `"status": "ok"`, `"database": "ok"`, `"provider_configured": true`, and `"firebase_configured": true`.

### 4.2 Run Flutter Web Locally (Chrome)
```powershell
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\apps\refresh_ai_flutter
flutter run -d chrome `
  --dart-define=REFRESH_AI_API_URL=http://127.0.0.1:8000 `
  --dart-define=FIREBASE_API_KEY=<web-api-key> `
  --dart-define=FIREBASE_APP_ID=<web-app-id> `
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=<sender-id> `
  --dart-define=FIREBASE_PROJECT_ID=<project-id> `
  --dart-define=FIREBASE_AUTH_DOMAIN=<project-id>.firebaseapp.com
```
*(Local development CORS in FastAPI automatically accepts `http://localhost:<any-port>` and `http://127.0.0.1:<any-port>` when `ENVIRONMENT=development`.)*

### 4.3 Run Flutter Android Locally (Emulator or Physical Phone)
Make sure `google-services.json` is in `apps\refresh_ai_flutter\android\app\google-services.json` and your emulator/device appears in `adb devices`:
```powershell
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\apps\refresh_ai_flutter
flutter run --dart-define=REFRESH_AI_API_URL=http://10.0.2.2:8000
```
*(`network_security_config.xml` allows cleartext HTTP strictly to `10.0.2.2`, `127.0.0.1`, and `localhost` so the Android emulator reaches your local FastAPI server safely while keeping HTTPS enforced for remote hosts.)*

**Verified Release APK Output Path:**
- Pre-built APK already generated on disk (`58,706,001` bytes / `56.0 MB`):  
  `C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\apps\refresh_ai_flutter\build\app\outputs\flutter-apk\app-release.apk`
- Rebuild & install to an attached device/emulator anytime with:
```powershell
flutter build apk --release
adb install -r "C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\apps\refresh_ai_flutter\build\app\outputs\flutter-apk\app-release.apk"
```

---

## 5. Complete Local Verification Commands

```powershell
# 1. Backend lint & tests (unit/API suite using mocked providers & SQLite test DB)
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\backend
.\.venv\Scripts\ruff.exe check app tests
.\.venv\Scripts\pytest.exe -v

# 2. PostgreSQL Alembic migration check (requires Docker/local PostgreSQL running)
.\.venv\Scripts\alembic.exe upgrade head

# 3. Flutter static analysis, widget tests & integration tests
cd C:\Users\arjun\.gemini\antigravity\scratch\refresh_ai\apps\refresh_ai_flutter
flutter pub get
flutter analyze
flutter test test/refresh_ai_widget_test.dart --reporter expanded

# Chrome integration test (requires Step 4 ChromeDriver installed)
flutter test integration_test/app_flow_test.dart -d chrome

# Android integration test (requires Step 3 Emulator or USB device attached)
flutter test integration_test/app_flow_test.dart -d emulator-5554

# 4. Live end-to-end Gemini & Firebase smoke check:
# Sign up in the running Flutter Web/Android UI, send a real chat prompt,
# approve a suggested memory, inspect Postgres tables, and confirm telemetry in Usage.
```

---

## 6. Troubleshooting Guide

| Symptom | Cause | Fix |
|---|---|---|
| `adb` / `sdkmanager` / `emulator` not recognized | `ANDROID_HOME` and SDK subfolders missing from Windows `PATH` | Run Step 2 commands and open a **new** PowerShell window |
| `flutter doctor` shows `! Some Android licenses not accepted` | SDK platform licenses not yet accepted | Run `flutter doctor --android-licenses` and accept all prompts |
| `Warning: This version only understands SDK XML versions up to 3` | Older `cmdline-tools` reading newer `android-36/37` package XML | Harmless warning; update cmdline-tools with `sdkmanager --update` if desired |
| Android emulator fails to boot (`HAXM` / `WHPX` error) | Windows Hypervisor Platform not enabled or BIOS virtualization disabled | Enable `HypervisorPlatform` + `VirtualMachinePlatform` (Step 3) and enable Intel VT-x / AMD-V in BIOS |
| `chromedriver` error when running `integration_test -d chrome` | ChromeDriver missing or major version differs from Chrome `157` | Re-run Step 4 script to install matching ChromeDriver `157.x` |
| `docker compose up` fails or hangs | WSL 2 not installed or Docker Desktop engine not started | Run `wsl --install`, reboot, start Docker Desktop GUI, wait for Engine running |
| `/ready` returns `"database": "error"` | PostgreSQL not started or `.env` `DATABASE_URL` mismatch | Start `docker compose -f infrastructure/docker-compose.yml up -d postgres` and verify port `5432` |
| `503 auth_not_configured` on `/api/v1/*` | `FIREBASE_PROJECT_ID` / `FIREBASE_CREDENTIALS_PATH` unset in `.env` | Configure Firebase project ID + Admin service account JSON (or `FIREBASE_AUTH_EMULATOR_HOST`) and restart Uvicorn |
| Flutter AuthScreen shows `Firebase Configuration Required` | `google-services.json` (Android) or `--dart-define=FIREBASE_*` (Web) missing | Add `google-services.json` (Section 3.3) or pass Web `--dart-define` flags |
| `503 provider_not_configured` or ConnectionBanner warning about `GEMINI_API_KEY` | `GEMINI_API_KEY` missing in `.env` | Set a real Google AI Studio key in `.env` and restart Uvicorn |
| Android cannot reach `http://10.0.2.2:8000` | Backend bound only to `127.0.0.1` instead of `0.0.0.0`, or remote `http://` URL used | Start Uvicorn with `--host 0.0.0.0 --port 8000` and use `http://10.0.2.2:8000` on emulator |
| Web browser logs CORS error talking to FastAPI | `ENVIRONMENT=production` without Web origin in `ALLOWED_ORIGINS` | Use `ENVIRONMENT=development` locally or add exact Web origin URL to `ALLOWED_ORIGINS` |

