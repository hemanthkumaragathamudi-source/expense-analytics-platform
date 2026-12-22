# E TRACKER (`expense-analytics-platform`)

A personal expense management, multi-currency analytics, and historical data import application built with **FastAPI + SQLAlchemy + Alembic** (`backend/`) and **Flutter** (`frontend/`).

## Stack Overview

- **Backend (`backend/`):** Python 3.13+ container target, FastAPI, SQLAlchemy ORM, Alembic migrations, JWT authentication, SQLite (local dev/unit tests), and PostgreSQL 16 (`psycopg[binary]`, staging/production).
- **Frontend (`frontend/`):** Flutter & Dart (Android-first UI) using Material 3 monochrome themes, offline bundled **IBM Plex Sans** & **IBM Plex Mono** (`assets/fonts/`, SIL OFL 1.1), HTTPS enforcement in release builds (`kReleaseMode`), and compile-time `--dart-define=API_BASE_URL` configuration.
- **CI/CD & Containerization:** GitHub Actions (`.github/workflows/ci.yml`, `staging-deploy.yml`, `production-deploy.yml`), Dependabot, `backend/Dockerfile`, and `docker-compose.yml`.

## Local Development Quickstart

### Backend
```bash
cp backend/.env.example backend/.env
python -m venv backend/.venv
# Activate venv, then:
pip install -r backend/requirements-dev.txt
python -m pytest tests/backend -v
```

### Frontend
```bash
cd frontend
flutter pub get
flutter analyze
flutter test
```

## Deployment & Release Documentation

- [CI/CD, Staging & Production Overview](docs/DEPLOYMENT_AND_STAGING.md)
- [Architecture & Security Boundaries](docs/deployment/README.md)
- [Environment Variables & Secrets Reference](docs/deployment/ENVIRONMENT_VARIABLES.md)
- [Database Migrations & Backups](docs/deployment/DATABASE_MIGRATIONS.md)
- [Rollback & Recovery Runbook](docs/deployment/ROLLBACK.md)
- [Staging & Production Readiness Checklist](docs/deployment/PRODUCTION_CHECKLIST.md)
- [India-Relevant Hosting Comparison](docs/deployment/HOSTING_COMPARISON.md)
