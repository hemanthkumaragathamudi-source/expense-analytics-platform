# E TRACKER Staging & Production Readiness Checklist

Checklists are divided into three explicit gates so staging verification is never confused with production readiness.

---

## Gate A: Ready for Staging Preparation (Codebase & CI Baseline)

- [x] `Settings` rejects missing `SECRET_KEY`, rejects SQLite in staging/prod, disables `/docs` in production, and blocks wildcard `*` CORS in production.
- [x] PostgreSQL driver (`psycopg[binary]`) and connection pool + optional connect/statement timeouts implemented and unit-tested.
- [x] Alembic initial schema, payment-method ownership, multi-currency migrations, and `alembic check` configured cleanly without requiring `SECRET_KEY`.
- [x] `/api/health` (liveness) and `/api/ready` (DB + Alembic `head` parity) endpoints implemented and tested.
- [x] Structured JSON logging with `X-Request-ID` propagation and no credential/header leakage.
- [x] `backend/Dockerfile` runs as non-root `appuser` with `--proxy-headers` and `--timeout-graceful-shutdown 30`.
- [x] Flutter `ApiClient` enforces HTTPS in `kReleaseMode` and 15s request timeouts; cleartext HTTP is isolated to `src/debug/AndroidManifest.xml`.
- [x] Official IBM Plex Sans & Mono fonts and SIL OFL 1.1 license (`frontend/assets/fonts/LICENSE.txt`) are bundled offline with zero runtime font network fetching.
- [x] CI workflows (`ci.yml`, `staging-deploy.yml`, `production-deploy.yml`) split PR validation from staging/production deploys and use least-privilege permissions.

---

## Gate B: Ready for Staging Deployment (Before Deploying to Staging Host)

- [ ] Provision managed staging PostgreSQL 16 database and verify TLS (`?sslmode=require`).
- [ ] Provision staging container hosting (e.g. Mumbai/Singapore PaaS or Cloud Run) and set all runtime env vars (`ENVIRONMENT=staging`, `DATABASE_URL`, `SECRET_KEY`, timeouts, `RATE_LIMIT_ENABLED=true`).
- [ ] Configure GitHub `staging` environment variables (`STAGING_DEPLOY_ENABLED=true`, `STAGING_API_URL`) and secrets (`STAGING_DATABASE_URL`, `STAGING_SECRET_KEY`, `STAGING_DEPLOY_HOOK_URL`, optional `STAGING_BACKUP_HOOK_URL`).
- [ ] Run Docker verification on a Docker-enabled host (`docker compose config`, `docker build ./backend`, `docker compose up --build -d`, `curl -fsS http://127.0.0.1:8000/api/ready`, `docker compose down`).
- [ ] Run initial `alembic upgrade head` -> `alembic check` -> `python -m app.scripts.seed_payment_methods` against staging PostgreSQL.
- [ ] Push to a PR/branch on GitHub and verify remote `CI Validation` passes (`backend-sqlite-ci`, `backend-postgres-ci`, `flutter-ci`, `security-ci` / TruffleHog, `docker-build-ci`).
- [ ] Run `python -m app.scripts.staging_smoke_test --base-url https://<staging-api-url>`.
- [ ] Build Android staging APK (`flutter build apk --release --dart-define=API_BASE_URL=https://<staging-api-url>`, signed with staging/upload test key) and complete Android E2E test on emulator/device (login, offline IBM Plex typography, light/dark themes, multi-currency FX sync + historical import).

---

## Gate C: Ready for Production Deployment (Go-Live Gate)

- [ ] Provision isolated production PostgreSQL 16 (automated daily snapshots + Point-In-Time Recovery enabled; restricted ingress/allowlist).
- [ ] Provision production backend hosting with custom HTTPS domain, TLS 1.2+, and **reverse-proxy / WAF rate limiting** in front of Uvicorn.
- [ ] Configure GitHub `production` environment with **1+ Required Reviewer** and branch restriction to `main`.
- [ ] Generate a fresh `SECRET_KEY` (`>= 32` chars) used **only** in production; verify `ENVIRONMENT=production`, `ENABLE_DOCS=false`, `RATE_LIMIT_ENABLED=true`, `DB_CONNECT_TIMEOUT_SECONDS=10`, `DB_STATEMENT_TIMEOUT_MS=30000`.
- [ ] Generate and securely back up the Android release upload keystore (never committed); store `PROD_ANDROID_KEYSTORE_*` secrets in the protected `production` GitHub environment.
- [ ] Complete one pre-production PostgreSQL backup & restore test drill (`ROLLBACK.md`).
- [ ] Enable uptime alerts on `GET /api/health` and `GET /api/ready`, error-rate alerts on HTTP `5xx`, and DB disk/connection alerts.
- [ ] Run `production-deploy.yml` with `confirm_pre_migration_snapshot=YES`, confirm `/api/ready == 200`, and install/verify the signed release build against production API with a test account before public rollout.
