# REFRESH AI Operations Runbook (`INR 0` Stack)

## Health & Readiness Checks

- **Liveness:** `GET /health` -> HTTP `200`, checks process health without touching DB.
- **Readiness:** `GET /ready` -> runs `SELECT 1` on PostgreSQL and reports `provider_configured`, `firebase_configured`, `device_cap_enabled`, and `max_registered_devices`. Returns **HTTP `503`** (`status: "degraded"`, `database: "error"`) when DB is unreachable.
- **Cold Starts:** Expect ~30–60s wakeup when Render Free resumes from 15-minute idle sleep and ~1–2s when Neon Free resumes from 5-minute idle auto-suspend. App displays `SERVICE_STARTING` guidance without faking completion.

## Logs Inspection

- **Render Logs:** Render Dashboard -> `refresh-ai-backend` -> **Logs** (JSON lines including `timestamp`, `level`, `request_id`, `message`; no private chat prompts, tokens, or API keys).
- **Neon Telemetry:** Neon Console -> Monitoring (track CU-hours out of `100/mo`, disk out of `1 GB`, egress out of `5 GB/mo`).
- **Gemini Quota:** Google AI Studio -> API Keys / Usage dashboard (watch RPD/RPM before midnight PT reset).

## Quota Exhaustion Behavior

- **Gemini Free Quota / App Daily Cap (`429 AI_QUOTA_EXCEEDED`):** Returns *"REFRESH AI has reached its current free AI usage limit. Please try again later."* Assistant draft is saved as `failed` (never fake `completed`); users retry manually after cooldown.
- **Device Cap (`403 DEVICE_LIMIT_REACHED`):** Existing active devices continue working; new devices prompt the user to revoke an unused device (`DELETE /api/v1/devices/{id}`) or contact admin (`/api/v1/admin/devices`).
- **Neon Storage (`>1.1 GB`) / CU-hr Limit:** Clear old usage/abandoned data or wait for monthly reset; Neon preserves data and allows reads/`pg_dump`.

## Backup & Restore

- **Backup (Direct Neon TLS URL — never `-pooler` for `pg_dump`):**
  ```bash
  pg_dump -Fc --no-owner --no-privileges -f refresh_ai_backup.dump "postgresql://<user>:<pass>@<neon-direct-host>/<db>?sslmode=require"
  ```
- **Verify Backup:** `pg_restore -l refresh_ai_backup.dump`
- **Restore to Fresh DB:** Run `pg_restore --clean --if-exists --no-owner --no-privileges --single-transaction -d "<target-direct-url>" refresh_ai_backup.dump` and run `alembic current`. Keep encrypted backups offline; never commit `.dump` files.

