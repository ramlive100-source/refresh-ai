# REFRESH AI Architecture

## System Overview

REFRESH AI separates client presentation, Firebase identity verification, atomic 20-device access control, canonical PostgreSQL persistence, controlled tool execution, and server-side Gemini inference.

```mermaid
flowchart LR
    APP["Flutter Release APK (Android 4G/5G/Wi-Fi)"] -->|"HTTPS + Bearer JWT + X-Device-Install-Id"| API["Render Free Web Service (Singapore) - FastAPI"]
    APP -.->|"Email/Password Sign-In"| FB["Firebase Auth Spark Plan (refresh-ai-9f85c)"]
    API -->|"Verify ID Token (Render Secret File)"| FB
    API -->|"TLS Pooler (<=5 conns) + 20-Slot Cap"| PG[("Neon Free PostgreSQL 16 (Singapore)")]
    API -->|"HTTPS + Server GEMINI_API_KEY (Free Tier Bounded)"| GEM["Google Gemini Interactions API (gemini-3.5-flash-lite)"]
```

## Component Responsibilities

1. **Flutter Client (`apps/refresh_ai_flutter`)**:
   - Single codebase targeting Android (`com.refresh.ai.refresh_ai_flutter`) and Web.
   - `AppConfig` enforces `--dart-define=REFRESH_AI_API_URL=https://...` in `kReleaseMode` and blocks private LAN IPs or `http://` in release builds. `src/main/res/xml/network_security_config.xml` strictly forbids cleartext traffic (`cleartextTrafficPermitted="false"`), keeping LAN debug rules in `src/debug/res/xml/`.
   - `FlutterSecureDeviceIdStore` persists a cryptographically random installation UUID in Android Keystore-backed `flutter_secure_storage` and attaches `X-Device-Install-Id` / `X-Device-Id` on authenticated calls.
   - Handles cold starts (~30–60s wakeup timeouts and `SERVICE_STARTING` / `503`), `401` single token refresh retry (including `openStream`), `DEVICE_LIMIT_REACHED` self-revocation recovery, and real-time SSE streaming.

2. **FastAPI Backend (`backend/app`)**:
   - **Security & Middleware**: `RequestContextMiddleware` (`X-Request-Id`, security headers, conditional HSTS, `MAX_REQUEST_BYTES`), `TrustedHostMiddleware`, and `CORSMiddleware`. OpenAPI `/docs` and `/redoc` are disabled when `ENVIRONMENT=production`.
   - **Auth & Device Gate**: `FirebaseTokenVerifier` validates ID tokens and syncs `is_admin` from `ADMIN_FIREBASE_UIDS`. `DeviceRepository` enforces the global 20-slot limit; `require_active_device` protects all `/conversations`, `/memories`, `/settings`, `/tools`, `/usage`, and `/feedback` endpoints.
   - **AI Quota & Streaming Pipeline**: `enforce_ai_generation_limits` checks `AI_DEVICE_RPM=10`, `AI_USER_DAILY_LIMIT=50`, and `AI_MAX_CONCURRENT_STREAMS=3`. `ChatService.stream_message` streams Gemini output with periodic `: keepalive` comments and atomic message/usage persistence.
   - **Canonical Database (`PostgreSQL 16`)**: Managed Alembic schema (`20261128_0001`, `20261129_0002`), bounded pool (`pool_size=3, max_overflow=2`) with TLS normalization (`prepare_async_database_url`).

## Authentication & Chat Flows

1. **Auth & Device Enrollment Flow**: Sign in via Firebase Auth -> acquire Firebase ID token -> `POST /api/v1/auth/sync` -> `POST /api/v1/devices/enroll` -> receive active `device_id` + `slot_number` (`1..20`), or transition cleanly to `DEVICE_LIMIT_REACHED` / `DEVICE_REVOKED` recovery UI.
2. **SSE Chat Flow**: `POST /api/v1/conversations/{id}/stream` -> validate Firebase JWT + active device + device RPM + daily user cap + concurrent stream semaphore -> persist user prompt & streaming assistant draft -> stream `message_start`, `token`, `: keepalive`, `tool_call`/`tool_result`, `message_done` -> record exact token usage -> commit.
