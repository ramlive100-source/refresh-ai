# REFRESH AI

**YOUR AI. YOUR MEMORY. YOUR SYSTEM.**

REFRESH AI is a production-oriented personal AI assistant built with a **Flutter Android & Web** client, a **FastAPI + PostgreSQL** cloud backend, **Firebase Authentication** verification, user-controlled **long-term memory**, controlled **backend tools**, and the **Google Gen AI SDK (`google-genai`) Gemini Interactions API**.

> [!NOTE]
> **Product Identity**: REFRESH AI is the standalone personal AI product. Google Gemini is the external intelligence provider behind `AIProvider` / `GeminiInteractionsAdapter`. Secrets (`GEMINI_API_KEY`, database credentials, service accounts) reside strictly on the backend.

## Repository Layout

```text
refresh_ai/
├── apps/
│   └── refresh_ai_flutter/     # Flutter Android & responsive Web application
├── backend/                    # FastAPI, SQLAlchemy 2.0, Alembic, Gemini Interactions API
├── docs/                       # Architecture, API, DB schema, security, dev & deployment docs
├── infrastructure/
│   ├── docker-compose.yml      # Local PostgreSQL 16, Redis 7, and backend service
│   └── deployment/             # Cloud Run & Firebase Hosting deployment templates
├── .env.example                # Environment variable template (no real secrets)
├── .gitignore
└── README.md
```

## Quick Start

1. **Configure environment**:
   ```bash
   cp .env.example .env
   # Set GEMINI_API_KEY, GEMINI_MODEL, FIREBASE_PROJECT_ID, DATABASE_URL, ALLOWED_ORIGINS
   ```
2. **Start local PostgreSQL + Redis** (`infrastructure/docker-compose.yml`):
   ```bash
   docker compose -f infrastructure/docker-compose.yml up -d postgres redis
   ```
3. **Run backend migrations & API server**:
   ```bash
   cd backend
   python -m venv .venv
   # Activate venv (.venv\Scripts\activate on Windows or source .venv/bin/activate on Linux/macOS)
   pip install -r requirements.txt
   alembic upgrade head
   uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
   ```
4. **Run Flutter Web or Android**:
   ```bash
   cd apps/refresh_ai_flutter
   flutter pub get
   flutter run -d chrome --dart-define=REFRESH_AI_API_URL=http://127.0.0.1:8000
   # Or on Android emulator:
   flutter run --dart-define=REFRESH_AI_API_URL=http://10.0.2.2:8000
   ```

## Documentation

- [Windows Local Setup Guide](WINDOWS_SETUP_GUIDE.md)
- [Architecture](docs/ARCHITECTURE.md)
- [API Reference](docs/API_REFERENCE.md)
- [Database Schema](docs/DATABASE_SCHEMA.md)
- [Security & Threat Model](docs/SECURITY.md)
- [Development Guide](docs/DEVELOPMENT.md)
- [Build & Deployment Guide](docs/DEPLOYMENT.md)

