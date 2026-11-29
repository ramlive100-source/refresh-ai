# REFRESH AI Build & Deployment Guide

## 1. Local & CI Verification Commands

### Backend
```bash
cd backend
.\.venv\Scripts\pytest.exe -v
.\.venv\Scripts\ruff.exe check app tests
alembic upgrade head
```

### Flutter Analysis & Tests
```bash
cd apps/refresh_ai_flutter
flutter pub get
flutter analyze
flutter test
```

## 2. Building Android APK & App Bundle

```bash
cd apps/refresh_ai_flutter
# Debug / verification APK:
flutter build apk --release \
  --dart-define=REFRESH_AI_API_URL=https://api.your-refresh-ai-domain.com

# Play Store App Bundle (.aab) — configure release keystore in android/key.properties first:
flutter build appbundle --release \
  --dart-define=REFRESH_AI_API_URL=https://api.your-refresh-ai-domain.com
```

Outputs:
- APK: `apps/refresh_ai_flutter/build/app/outputs/flutter-apk/app-release.apk`
- App Bundle: `apps/refresh_ai_flutter/build/app/outputs/bundle/release/app-release.aab`

## 3. Building Flutter Web Dashboard

```bash
cd apps/refresh_ai_flutter
flutter build web --release \
  --dart-define=REFRESH_AI_API_URL=https://api.your-refresh-ai-domain.com \
  --dart-define=FIREBASE_API_KEY=<web-api-key> \
  --dart-define=FIREBASE_APP_ID=<web-app-id> \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=<sender-id> \
  --dart-define=FIREBASE_PROJECT_ID=<project-id> \
  --dart-define=FIREBASE_AUTH_DOMAIN=<project-id>.firebaseapp.com
```

Output directory: `apps/refresh_ai_flutter/build/web/`

## 4. Production Deployment (Google Cloud Run + Cloud SQL + Secret Manager)

1. **Create Secrets in Google Secret Manager**:
   ```bash
   gcloud secrets create gemini-api-key --data-file=-
   gcloud secrets create refresh-ai-db-url --data-file=-
   ```
2. **Build & Push Backend Container**:
   ```bash
   gcloud builds submit backend \
     --tag gcr.io/<PROJECT_ID>/refresh-ai-backend:latest
   ```
3. **Run Database Migrations** (Cloud Run Job or private VPC connector):
   ```bash
   alembic upgrade head
   ```
4. **Deploy to Cloud Run**:
   ```bash
   gcloud run deploy refresh-ai-backend \
     --image gcr.io/<PROJECT_ID>/refresh-ai-backend:latest \
     --region us-central1 \
     --platform managed \
     --allow-unauthenticated \
     --add-cloudsql-instances <PROJECT_ID>:<REGION>:<INSTANCE_NAME> \
     --set-env-vars ENVIRONMENT=production,GEMINI_MODEL=gemini-2.5-flash,FIREBASE_PROJECT_ID=<PROJECT_ID>,ALLOWED_ORIGINS=https://<WEB_HOST> \
     --set-secrets GEMINI_API_KEY=gemini-api-key:latest,DATABASE_URL=refresh-ai-db-url:latest
   ```

## 5. Deploying Web Dashboard (Firebase Hosting)

Use `infrastructure/deployment/firebase.json`:
```bash
firebase deploy --only hosting --config infrastructure/deployment/firebase.json
```

