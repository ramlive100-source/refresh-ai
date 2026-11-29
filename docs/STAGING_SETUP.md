# REFRESH AI staging setup

This setup is deliberately separate from production. The checked-in production
Blueprint is `infrastructure/deployment/render.yaml`; do not use it to create a
staging service. Use `infrastructure/deployment/render-staging.yaml` and keep
the production Render service, Neon project, and Firebase project unchanged.

## Resources

Create these external resources before syncing the staging Blueprint:

1. **Neon:** create a separate project named `refresh-ai-staging`; use its
   default branch and create a database named `refresh_ai_staging`. Do not use
   project `refresh-ai`, branch `production`, database `neondb`, or any
   connection string copied from production. Use the staging project's pooled
   PostgreSQL connection string with TLS required.
2. **Firebase:** use the separate project named `refresh-ai-staging`. The actual
   project ID must be read from Firebase Project settings; a project display
   name is not a project ID. Enable Email/Password Authentication and register
   the Android app with package ID `com.refresh.ai.refresh_ai_flutter`. Keep its
   `google-services.json` outside Git. Create a Firebase Admin service account
   for this staging project only.
3. **Gemini:** create or select a staging API key. Do not copy the production
   key into staging.
4. **Render environment group:** create a group named
   `refresh-ai-staging-secrets` before syncing the Blueprint. Add these
   environment variables to that group in the Render Dashboard:

   | Name | Value/source |
   | --- | --- |
   | `DATABASE_URL` | Neon staging project's pooled TLS URL; keep it in Render only |
   | `GEMINI_API_KEY` | Staging Gemini API key; keep it in Render only |
   | `FIREBASE_PROJECT_ID` | Actual Firebase staging project ID |

   Add a **Secret File** to the same environment group named
   `firebase-adminsdk-staging.json`, containing the Firebase Admin JSON from the
   staging Firebase project. Render mounts it at
   `/etc/secrets/firebase-adminsdk-staging.json`, matching the Blueprint. Never
   add either Firebase JSON file or its contents to Git or chat.

The Blueprint sets `ENVIRONMENT=production` because the backend's Render startup
guard requires that value for every Render service. The staging service still
uses only staging credentials and data. `RUN_MIGRATIONS_ON_START=true` applies
Alembic migrations to the fresh staging database at startup; this setting exists
only in the staging Blueprint. Production remains unchanged and keeps its
existing migration policy.

`TRUSTED_HOSTS` is empty in the staging Blueprint so the backend can add Render's
injected `RENDER_EXTERNAL_HOSTNAME`. `ALLOWED_ORIGINS` is empty for native
Android testing. If a browser client is tested, set it to that exact staging
web origin in the staging environment group; do not use `*`.

## Blueprint and deployment boundary

The staging Blueprint references the environment group above. Keep
`autoDeployTrigger: off`; this prevents deploys triggered by later commits. A
new service may still perform an initial deploy when the Blueprint is applied.
Do not apply/sync it until you explicitly want that staging deployment. No
staging or production service is created or deployed by these repository files.

## Automated staging E2E runner

`backend/scripts/staging_e2e.py` exercises staging Firebase sign-up/sign-in,
backend token verification, health/readiness, Gemini generation, conversation
and memory CRUD, and the global 20-device cap. It generates a temporary Firebase
user and random installation IDs itself, requires a staging-only host and
Firebase client config, checks that the staging database has zero active
devices, pauses for the backend's 10/min enrollment limit, and removes its test
user and associated rows afterward. Device audit rows are retained by the
application's audit design.

The runner refuses the known production Firebase project and production Render
host, checks that the Firebase Android config's `project_id` matches the local
`STAGING_FIREBASE_PROJECT_ID`, and asks for the exact confirmation
`STAGING DATABASE` before writing. It does not print API keys, passwords, ID
tokens, or request bodies. It cannot independently inspect the Render service's
database URL, so verify in Render that `DATABASE_URL` belongs to the separate
staging Neon project before running it.

After the staging service is configured and deployed, set these local variables
in the shell used to run the script:

```powershell
$env:STAGING_API_BASE_URL = "https://<refresh-ai-staging-render-host>"
$env:STAGING_FIREBASE_PROJECT_ID = "<actual-staging-project-id>"
$env:STAGING_GOOGLE_SERVICES_FILE = "<path-to-staging-google-services.json-outside-the-repository>"
Set-Location backend
python -m scripts.staging_e2e
```

The script uses the API key from that Firebase JSON only after checking its
project ID and Android package ID. Do not point these variables at production.
The production service hostname and Firebase project ID are rejected by the
runner.

The repository's existing `backend/tests/test_device_cap_and_quotas.py` tests
the cap, revocation, blocked devices, and concurrent final-slot allocation
against an isolated local test database with fake auth/AI providers. The live
runner is a separate, explicit staging-only check; it is not run by `pytest`.
