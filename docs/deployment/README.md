# E TRACKER Deployment Architecture

This guide defines the provider-independent staging and production deployment architecture for **E TRACKER** (FastAPI backend, PostgreSQL 16 database, and Flutter Android application).

## 1. Architecture Overview

```mermaid
flowchart LR
    Mobile["Android App (Release APK / AAB)\nHTTPS enforced (kReleaseMode)"] --> Edge["Reverse Proxy / Edge\nTLS 1.2+, Rate Limiting, WAF"]
    Edge --> API["FastAPI Backend Container\nUvicorn (--proxy-headers,\n--timeout-graceful-shutdown 30)"]
    API --> PG[("Managed PostgreSQL 16\nsslmode=require, Private/Allowlisted")]
    API --> FX["Frankfurter / ECB API\nHTTPS On-Demand FX Sync"]
```

### Runtime Components
1. **Flutter Android Client (`frontend/`):**
   - Compiled with `--dart-define=API_BASE_URL=https://...` so staging and production builds target separate HTTPS origins.
   - `ApiClient` (`frontend/lib/core/api/api_client.dart`) forces HTTPS when `kReleaseMode == true`, rejects non-HTTP(S) schemes, and applies a 15-second request timeout.
   - `frontend/android/app/src/main/AndroidManifest.xml` grants only `INTERNET` permission and omits `usesCleartextTraffic`. Cleartext HTTP is restricted strictly to `src/debug/AndroidManifest.xml`.
2. **FastAPI Backend (`backend/`):**
   - Runs as non-root `appuser` inside `python:3.13-slim` (`backend/Dockerfile`), exposed on port `8000` with `--proxy-headers` and `--timeout-graceful-shutdown 30`.
   - Emits single-line JSON logs to `stdout` (`backend/app/core/logging_config.py`) including `request_id` (`X-Request-ID`), `method`, `path`, `status_code`, `duration_ms`, and `environment`. Authorization tokens and credentials are never logged.
   - Exposes `/api/health` (process liveness) and `/api/ready` (DB connectivity + schema + Alembic `head` verification).
   - Uses SQLAlchemy (`backend/app/core/database.py`) with `postgresql+psycopg`, `pool_pre_ping=True`, `pool_size=5`, `max_overflow=10`, `pool_recycle=1800`, and configurable `DB_CONNECT_TIMEOUT_SECONDS` / `DB_STATEMENT_TIMEOUT_MS`.
3. **Managed PostgreSQL 16:**
   - Separate database instances/logical databases for staging and production with unique credentials.
   - TLS/SSL required (`?sslmode=require` or `verify-full`).
   - Database migrations (`alembic upgrade head`) and idempotent seeding (`python -m app.scripts.seed_payment_methods`) always execute as a dedicated release job prior to serving web traffic—never inside concurrent web worker startup.

## 2. Security Boundaries

- **JWT Isolation:** `Settings.require_secret_key()` refuses startup when `SECRET_KEY` is missing, and staging/production require `SECRET_KEY` length `>= 32`. Staging and production must never share a `SECRET_KEY`.
- **Environment Enforcement:** `Settings` rejects `sqlite://` URLs in `staging` and `production`, disables Swagger/OpenAPI (`/docs`, `/redoc`, `/openapi.json`) by default in `production` (`ENABLE_DOCS=false`), and rejects wildcard `*` CORS origins in `production`.
- **CORS Policy:** The primary client is an Android mobile app (which does not enforce browser CORS). Leave `ALLOWED_ORIGINS` empty unless deploying a web dashboard/frontend, in which case specify explicit `https://` origins only.
- **Database Networking:** Restrict PostgreSQL ingress to the backend VPC/private subnet or explicit static egress IPs. Never expose PostgreSQL port `5432` to `0.0.0.0/0` without mutual TLS/allowlisting.
- **Rate Limiting:**
  - Setting `RATE_LIMIT_ENABLED=true` activates the built-in single-process sliding-window rate limiter (`backend/app/core/rate_limit.py`) on `/api/auth/login`, `/api/auth/register`, `/api/historical-data/import`, and `/api/exchange-rates/sync`.
  - **Multi-worker / Production Note:** In-memory rate limiting is per worker process. Multi-worker or auto-scaled production deployments must also configure edge/reverse-proxy rate limiting (e.g., Cloudflare, Nginx `limit_req`, or AWS WAF) alongside Uvicorn's `--proxy-headers`.

## 3. Health, Readiness & Monitoring

| Endpoint | Purpose | Success | Failure |
| :--- | :--- | :--- | :--- |
| `GET /api/health` | Container liveness probe (process responsive) | `200 {"status": "ok"}` | Process unreachable / restart |
| `GET /api/ready` | Load balancer readiness probe (DB reachable + schema at Alembic `head`) | `200 {"status": "ready", "database": "connected", "migrations": "up_to_date"}` | `503` without leaking DB URLs or credentials |

Configure external uptime monitoring against `/api/health` and `/api/ready`, log aggregation on container `stdout` JSON logs, and PostgreSQL CPU/storage/connection-count alerts.

## 4. Android Production Connectivity & Offline Fonts

- **Release Signing:** `frontend/android/app/build.gradle.kts` reads signing credentials strictly from `ANDROID_KEYSTORE_*` environment variables or `key.properties` and fails fast if partial signing inputs or a missing keystore file are provided. Release builds never fall back to a debug keystore.
- **Versioning:** Managed in `frontend/pubspec.yaml` (`version: 1.0.0+1` -> Android `versionName` + `versionCode`). Increment `versionCode` for every Play Store / distribution release.
- **Offline Fonts & Licensing:** `frontend/lib/core/theme/app_typography.dart` renders completely offline using official bundled TrueType assets for `IBMPlexSans` (`@ibm/plex-sans@1.3.6`, weights `400`, `500`, `600`, `700`) and `IBMPlexMono` (`@ibm/plex-mono@2.5.0`, weights `400`, `500`, `600`, `700`) stored under `frontend/assets/fonts/` with `sans-serif` / `monospace` fallbacks and zero runtime network font fetching. These fonts are licensed under the **SIL Open Font License, Version 1.1** (`Copyright © 2017 IBM Corp. with Reserved Font Name "Plex"`), bundled with the app at `frontend/assets/fonts/LICENSE.txt`.

## 5. Additional Deployment Guides

- [ENVIRONMENT_VARIABLES.md](ENVIRONMENT_VARIABLES.md) — Backend, GitHub Actions, and Flutter configuration reference.
- [DATABASE_MIGRATIONS.md](DATABASE_MIGRATIONS.md) — Empty PostgreSQL setup, Alembic lifecycle, seeding, and backups.
- [ROLLBACK.md](ROLLBACK.md) — Code-only vs schema-coupled rollback runbook.
- [PRODUCTION_CHECKLIST.md](PRODUCTION_CHECKLIST.md) — Staged readiness checklist (Preparation -> Staging -> Production).
- [HOSTING_COMPARISON.md](HOSTING_COMPARISON.md) — Region, cost, and free-tier comparison (India context).
