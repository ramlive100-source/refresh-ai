# REFRESH AI Zero-Budget Global Cloud Deployment Guide (`INR 0`)

Last verified against official documentation: **2026-11-29**.

## Approved Zero-Cost Stack

| Layer | Provider & Plan | Region | Credit Card Required | Auto-Charge Risk | Key Free Limits |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Backend API** | Render Web Service — **Free** | Singapore | No | None (service suspends on limit without card) | 512 MB RAM, <1 vCPU, 750 instance hrs/mo, 100-min HTTP timeout, Docker + Secret Files |
| **Database** | Neon Postgres — **Free** | AWS Singapore (`aws-ap-southeast-1`) | No | None (compute pauses on CU limit; no 30-day expiry) | 1 GB storage/project, 100 CU-hrs/mo, 5 GB egress/mo, 112 direct / 10k pooled conns, 6h PITR |
| **Auth** | Firebase Auth — **Spark** | Global (`refresh-ai-9f85c`) | No | None (no Blaze billing linked) | 50k MAU/mo Email/Password (3,000 DAU/day Spark cap) |
| **AI Model** | Gemini API — **Free of Charge** | Global | No (billing unlinked) | None (returns `429 RESOURCE_EXHAUSTED`) | `gemini-3.5-flash-lite` verified live `OK` (`2026-11-29`); `gemini-2.5-flash-lite` returned `404` for this project |

## Operational Limitations Disclosed Honestly

- **Cold Starts:** Render Free spins down after **15 minutes** of inactivity (~30–60s first-request wakeup). Neon Free auto-suspends compute after **5 minutes** of inactivity (~0.5–2s DB wakeup). Do **not** run artificial keep-alive ping loops that waste 750h/100 CU-hr pools.
- **Gemini Privacy Policy (Free Tier):** Google AI Studio's Free of Charge tier permits prompt/response review for product improvement. Never store secrets in memory (`detect_sensitive_content` rejects them) and inform beta users.
- **Gemini Model Availability:** Live test on `2026-11-29` confirmed `gemini-3.5-flash-lite` responds `OK`. `gemini-2.5-flash-lite` returned HTTP `404 not_found` (*"no longer available to new users"*). Keep `GEMINI_MODEL=gemini-3.5-flash-lite` as primary and treat `gemini-2.5-flash-lite` only as an explicit manual env override if enabled on a future account.

## Phase 5 Cloud Provisioning Steps (Zero Billing)

1. **Create Neon Free Project (`aws-ap-southeast-1` Singapore):**
   - Sign up without adding any card. Create project `refresh-ai-prod` in Singapore.
   - Copy the **direct** URL (`postgresql://...`) for Alembic migration and the **`-pooler`** URL (`?sslmode=require`) for Render `DATABASE_URL`.
2. **Apply Schema Migration (Fresh Cloud DB Only — Do Not Migrate Local Data Unless Approved):**
   ```bash
   cd backend
   set DATABASE_URL=postgresql+psycopg://<neon-direct-user>:<pass>@<neon-direct-host>/<db>?sslmode=require
   .\.venv\Scripts\alembic.exe upgrade head
   ```
3. **Create Render Free Web Service (`Singapore`):**
   - Connect private/clean GitHub repository containing REFRESH AI (`backend/Dockerfile`).
   - Select **Plan: Free** (do NOT enter payment info), **Region: Singapore**, **Health Check Path: `/ready`**.
   - Upload Firebase service account file under **Secret Files** as `/etc/secrets/firebase-adminsdk-service-account.json`.
   - Enter required env vars cleanly in Render Dashboard (`ENVIRONMENT=production`, `GEMINI_API_KEY`, `DATABASE_URL` = Neon `-pooler` TLS URL, `DEVICE_ID_HASH_SECRET` random 32+ hex, `ADMIN_FIREBASE_UIDS=<your-firebase-uid>`, `FIREBASE_PROJECT_ID=refresh-ai-9f85c`, `FIREBASE_CREDENTIALS_PATH=/etc/secrets/firebase-adminsdk-service-account.json`, `GEMINI_MODEL=gemini-3.5-flash-lite`, `AI_MAX_OUTPUT_TOKENS=2048`, `AI_MAX_CONCURRENT_STREAMS=3`, `AI_DEVICE_RPM=10`, `AI_USER_DAILY_LIMIT=50`, `MAX_REGISTERED_DEVICES=20`, `ALLOWED_ORIGINS=https://<your-render-service>.onrender.com`, `TRUSTED_HOSTS=<your-render-service>.onrender.com`).
4. **Verify Public Readiness & OpenAPI Disabled:**
   - `curl https://<your-render-service>.onrender.com/ready` -> HTTP `200`, `database: "ok"`, `device_cap_enabled: true`.
   - `/api/v1/docs` returns `404`.
5. **Build Production Android APK (Public HTTPS Only):**
   ```bash
   cd apps/refresh_ai_flutter
   flutter build apk --release --dart-define=REFRESH_AI_API_URL=https://<your-render-service>.onrender.com
   ```
   *(Configure `android/key.properties` for release keystore signing and add release SHA-1/SHA-256 in Firebase Console `refresh-ai-9f85c`.)*

## Rollback

- **Code:** Render Dashboard -> Events / Deploys -> **Rollback / Redeploy previous passing commit** (`RUN_MIGRATIONS_ON_START=false` keeps schema safe).
- **Database:** Restore Neon branch from the 6-hour PITR window or `pg_restore` from encrypted logical dump without modifying local PC data.

