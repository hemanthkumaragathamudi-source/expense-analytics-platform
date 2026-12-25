# E-TRACK (`expense-analytics-platform`)

A full-stack personal expense management, multi-currency analytics, and historical data import platform built with **FastAPI + SQLAlchemy + Alembic + PostgreSQL** (`backend/`) and **Flutter** (`frontend/`).

## Features

- **Authentication & Account Management:** JWT authentication, registration, login, and password-confirmed **Delete Account** (`POST /api/auth/me/delete`) with atomic dependency-ordered cleanup scoped to the authenticated user.
- **Expense & Income Tracking:** Full CRUD for transactions, custom categories, and user-owned or seeded system payment methods.
- **Budgets & Analytics:** Monthly category budgets, dashboard financial summaries, spending breakdown charts, and cash flow analytics.
- **Multi-Currency & Exchange Rates:** Configurable display and reporting currencies with synced or manual fallback exchange rates.
- **Historical Data Import:** Validate and import historical JSON exports (template provided in `historical_data_template.json`).
- **Android-First Monochrome UI:** Material 3 light/dark/system themes, bundled **IBM Plex Sans** & **IBM Plex Mono** (`frontend/assets/fonts/`, SIL OFL 1.1), custom adaptive **E-TRACK** icon, and `#000000` native splash screen (light, dark, and Android 12+).

## Stack Overview

- **Backend (`backend/`):** Python 3.13+ container target, FastAPI, SQLAlchemy ORM, Alembic migrations, JWT authentication, SQLite (local dev/unit tests), and PostgreSQL 16 (`psycopg[binary]`, Docker/staging/production).
- **Frontend (`frontend/`):** Flutter & Dart (Android-first) with `go_router`, `fl_chart`, `flutter_secure_storage`, HTTPS enforcement in release builds (`kReleaseMode`), and compile-time `--dart-define=API_BASE_URL` configuration.
- **CI/CD & Containerization:** GitHub Actions (`.github/workflows/ci.yml`, `staging-deploy.yml`, `production-deploy.yml`), Dependabot, `backend/Dockerfile`, and `docker-compose.yml`.

## Local Development Quickstart (Free / Self-Hosted)

### Option 1: Docker Compose (PostgreSQL 16 + FastAPI Backend)
Starts PostgreSQL 16, runs Alembic migrations + system payment-method seeding, and serves the API at `http://localhost:8000`:

```bash
cp backend/.env.example backend/.env
docker compose up --build
```

### Option 2: Local Backend (Python venv + Tests)

```bash
cp backend/.env.example backend/.env
python -m venv backend/.venv
# Activate venv, then:
pip install -r backend/requirements-dev.txt
python -m pytest tests/backend -v
```

### Frontend (Flutter)

```bash
cd frontend
flutter pub get
flutter analyze
flutter test
# Debug run against local backend (Android emulator default is http://10.0.2.2:8000):
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

> Release Android builds require an **HTTPS** `API_BASE_URL` (`--dart-define=API_BASE_URL=https://<your-backend-host>`) and your own signing keystore (kept out of Git).

## Deployment & Release Documentation

- [CI/CD, Staging & Production Overview](docs/DEPLOYMENT_AND_STAGING.md)
- [Architecture & Security Boundaries](docs/deployment/README.md)
- [Environment Variables & Secrets Reference](docs/deployment/ENVIRONMENT_VARIABLES.md)
- [Database Migrations & Backups](docs/deployment/DATABASE_MIGRATIONS.md)
- [Rollback & Recovery Runbook](docs/deployment/ROLLBACK.md)
- [Staging & Production Readiness Checklist](docs/deployment/PRODUCTION_CHECKLIST.md)
- [India-Relevant Hosting Comparison](docs/deployment/HOSTING_COMPARISON.md)