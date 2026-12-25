# Environment Variables & Secrets Reference

Never commit real `.env` files, database credentials, JWT secrets, or Android keystores to Git. Sample templates live in:
- `backend/.env.example` (Development)
- `backend/.env.staging.example` (Staging template)
- `backend/.env.production.example` (Production template)

## 1. Backend Runtime Variables (`backend/app/core/config.py`)

| Variable | Required | Dev Default | Staging Recommended | Production Recommended | Validation & Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ENVIRONMENT` | Yes (non-dev) | `development` | `staging` | `production` | Normalized lowercase (`development`, `staging`, `production`) |
| `DATABASE_URL` | Yes | `sqlite:///./dev.db` | `postgresql+psycopg://...` | `postgresql+psycopg://...` | SQLite rejected in staging/prod; include `?sslmode=require` on managed PG |
| `SECRET_KEY` | Yes (app start) | Set locally | Random `>= 32` chars | Separate random `>= 32` chars | API startup refuses if empty; Alembic CLI may omit it during migration runs |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | No | `11520` (8 days) | `1440` (24 hours) | `1440` (24 hours) | Balance security with mobile re-login cadence |
| `ALLOWED_ORIGINS` | No | `""` | `""` or explicit `https://` | `""` or explicit `https://` | Wildcard `*` rejected in `production`; empty disables browser CORS |
| `LOG_LEVEL` | No | `INFO` | `INFO` | `INFO` | `DEBUG`, `INFO`, `WARNING`, `ERROR`, `CRITICAL` |
| `ENABLE_DOCS` | No | `true` | `true` (optional) | `false` | Defaults to `false` when `ENVIRONMENT=production` |
| `DB_CONNECT_TIMEOUT_SECONDS` | No | unset | `10` | `10` | Positive integer passed to PostgreSQL `connect_args["connect_timeout"]` |
| `DB_STATEMENT_TIMEOUT_MS` | No | unset | `30000` | `30000` | Positive integer passed as `-c statement_timeout=<ms>` |
| `RATE_LIMIT_ENABLED` | No | `false` | `true` | `true` | Enables single-worker sliding-window protection; pair with WAF/proxy limits |
| `RATE_LIMIT_WINDOW_SECONDS` | No | `60` | `60` | `60` | Positive integer window in seconds |
| `AUTH_RATE_LIMIT_PER_WINDOW` | No | `20` | `20` | `15` | Per-IP POST limit on `/api/auth/login` and `/api/auth/register` |
| `WRITE_HEAVY_RATE_LIMIT_PER_WINDOW` | No | `10` | `10` | `10` | Per-IP POST limit on `/api/historical-data/import` and `/api/exchange-rates/sync` |
| `TEST_DATABASE_URL` | CI / PG tests only | unset | isolated PG only | **Never set** | Used exclusively by `@pytest.mark.postgres_only` integration tests |

*(Configure all runtime application variables, including `SECRET_KEY`, `DATABASE_URL`, `ENVIRONMENT`, timeouts, and `RATE_LIMIT_ENABLED`, inside the container host environment — GitHub deployment webhooks only pass image metadata.)*

### Generating Strong Secrets
Run locally (never reuse the output across environments):
```bash
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

## 2. GitHub Repository Environments (CI/CD)

Pull requests only trigger `.github/workflows/ci.yml` and receive zero deployment secrets.

### `staging` Environment (`.github/workflows/staging-deploy.yml`)
- **Variables:**
  - `STAGING_DEPLOY_ENABLED`: Set to `"true"` once hosting is ready.
  - `STAGING_API_URL`: Public HTTPS URL of staging API (e.g., `https://staging-api.example.com`).
  - `CONTAINER_REGISTRY_IMAGE` *(optional)*: Defaults to `ghcr.io/<owner>/etracker-backend`.
- **Secrets:**
  - `STAGING_DATABASE_URL`: PostgreSQL URL dedicated strictly to staging.
  - `STAGING_SECRET_KEY`: Random `>= 32` char JWT secret (also configured in staging host runtime).
  - `STAGING_BACKUP_HOOK_URL` *(optional)*: Provider webhook/API to trigger a pre-migration snapshot.
  - `STAGING_DEPLOY_HOOK_URL`: Provider deployment hook receiving JSON `{"image": ..., "sha": ...}`.

### `production` Environment (`.github/workflows/production-deploy.yml`)
Configure **Required Reviewers (1+)** and limit deployment branch policy to `main`.
- **Variables:**
  - `PROD_DEPLOY_ENABLED`: Set to `"true"` once production hosting is provisioned.
  - `PROD_API_URL`: Public HTTPS URL of production API (e.g., `https://api.example.com`).
  - `CONTAINER_REGISTRY_IMAGE` *(optional)*: Override registry path.
- **Secrets:**
  - `PROD_DATABASE_URL`: Production PostgreSQL URL.
  - `PROD_SECRET_KEY`: Unique production JWT secret (`>= 32` chars).
  - `PROD_BACKUP_HOOK_URL` *(recommended)*: Automated pre-migration DB snapshot trigger.
  - `PROD_DEPLOY_HOOK_URL`: Production container rollout hook.
  - `PROD_ANDROID_KEYSTORE_BASE64`, `PROD_ANDROID_KEYSTORE_PASSWORD`, `PROD_ANDROID_KEY_ALIAS`, `PROD_ANDROID_KEY_PASSWORD` *(for signed APK/AAB release builds)*.

## 3. Flutter & Android Build Configuration (`frontend/`)

- **`API_BASE_URL` (compile-time Dart define):**
  - Default (debug/emulator): `http://10.0.2.2:8000`
  - Staging / Production build: `flutter build apk --release --dart-define=API_BASE_URL=https://api.example.com`
  - `ApiClient` throws `StateError` at startup if a release build is compiled with an `http://` URL.
- **Android Release Signing (`frontend/android/app/build.gradle.kts`):**
  - Supply all 4 environment variables (`ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) or `frontend/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`).
  - Supplying only 1–3 signing fields or a non-existent keystore path aborts Gradle with `GradleException`.
