# REFRESH AI Test & Verification Report

Date: **2026-11-29**

## 1. Automated Checks Executed (Post-Final-Edit)

| Check / Command | Scope | Outcome | Details |
| :--- | :--- | :--- | :--- |
| `backend\.venv\Scripts\ruff.exe check app tests` | Backend linter across all app & test files | **PASSED** (`exit 0`) | `All checks passed!` |
| `backend\.venv\Scripts\pytest.exe -v` | Backend unit, integration, Alembic, Gemini adapter, 20-device cap, concurrency, & quota tests (isolated SQLite + `MockAIProvider` + `FakeTokenVerifier`) | **21 PASSED / 0 FAILED** (`6.83s`) | Covers Bearer auth errors, cross-user `404` isolation, SSE streaming + idempotency, 20-slot limit (`DEVICE_LIMIT_REACHED`), 6-way concurrent final-slot race test, Option A self-revocation + Admin revoke/block + audit logs, unregistered/revoked blocking on all private routes, `AI_DEVICE_RPM`, `AI_USER_DAILY_LIMIT`, `AI_MAX_CONCURRENT_STREAMS`, `/ready` HTTP `503` on DB failure, Render internal health probe Host bypass + `TrustedHostMiddleware`, Neon TLS URL parsing, prod validation, Alembic `20261129_0002` upgrade/downgrade |
| `flutter analyze` | Static analysis across all Flutter `lib/` and `test/` Dart files | **PASSED** (`exit 0`) | `No issues found! (3.7s)` (verified on current Dart codebase) |
| `flutter test` | Widget & unit tests (`test/refresh_ai_widget_test.dart` using `_FakeAuthRepository`, `_FakeBackendHttpClient`, `InMemoryDeviceIdStore`) | **9 PASSED / 0 FAILED** | Covers AuthScreen, 5-tab chat/memory/tools/settings workflow, desktop sidebar, dev `AppConfig` rules, production `AppConfig` rejecting empty/HTTP/LAN URLs, `DEVICE_LIMIT_REACHED` UI blocking -> self-revocation -> retry enrollment, `openStream` `401` single token refresh retry, `BackendEndpointController` stale-URL migration |

## 2. Live Provider & Local Backup Verifications

| Check | Outcome | Observed Result |
| :--- | :--- | :--- |
| Live Gemini Free-Tier Verification (`gemini-3.5-flash-lite`) | **PASSED** | Returned `OK` (`16` input / `1` output tokens, `4907ms`) using configured `.env` key (key never printed/logged). |
| Live Gemini Model Check (`gemini-2.5-flash-lite`) | **UNAVAILABLE (`404`)** | Provider returned `404 not_found`: *"This model models/gemini-2.5-flash-lite is no longer available to new users."* Kept `gemini-3.5-flash-lite` as primary. |
| Local PostgreSQL 16 Backup (`pg_dump -Fc --no-owner --no-privileges`) | **PASSED** | Saved at artifact scratch path (`29,311` bytes, `61` TOC entries verified via `pg_restore -l`, `SHA256: bc7356563d66f6ab67dafe5f7239b8edfb096909bc37056fe48c9a8180266736`). Local DB rows verified untouched (`users=3, conversations=6, messages=22`, revision `20261128_0001`). |

## 3. Cloud & Physical Android Tests Still Required (Phases 5 & 7)

The following tests have **NOT** been run yet (`[NOT VERIFIED]` / `[BLOCKED]` until Phase 5 cloud provisioning and Phase 7 release APK build):

- [ ] Neon Free PostgreSQL (`aws-ap-southeast-1`) live `alembic upgrade head` & concurrent slot race against real PostgreSQL.
- [ ] Render Free Web Service (`singapore`) HTTPS deployment & public `https://<service>.onrender.com/ready` probe (`200 OK`, `/api/v1/docs` returns `404`).
- [ ] Release Android APK (`flutter build apk --release --dart-define=REFRESH_AI_API_URL=https://...`) signed with release keystore & SHA-1 registered in Firebase `refresh-ai-9f85c`.
- [ ] Physical Android phone test on **4G/5G Mobile Data** (Wi-Fi off): sign up, sign in, password reset, device enrollment (`1/20`), real Gemini SSE chat streaming, history persistence across force-close, memory save/approve/disable, Option A self-revocation, Admin revocation, and quota-limit error handling.
- [ ] Physical Android phone test on **a different Wi-Fi network** and with **developer PC powered off**.
