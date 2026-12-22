# CI/CD, Staging & Production Deployment Foundation

> **Detailed Deployment Documentation:** Full operational runbooks live under [`docs/deployment/`](deployment/README.md):
> - [Architecture & Security Overview](deployment/README.md)
> - [Environment Variables & Secrets Reference](deployment/ENVIRONMENT_VARIABLES.md)
> - [Database Migrations & Backups](deployment/DATABASE_MIGRATIONS.md)
> - [Rollback Runbook](deployment/ROLLBACK.md)
> - [Staging & Production Readiness Checklist](deployment/PRODUCTION_CHECKLIST.md)
> - [India-Relevant Hosting Comparison](deployment/HOSTING_COMPARISON.md)

## 1. Branch & Release Conventions

- **Integration / Staging branch:** `develop`
- **Production release branch:** `main`
- **Pull requests:** Trigger validation workflows only (`backend-sqlite-ci`, `backend-postgres-ci`, `flutter-ci`, `security-ci`, `docker-build-ci`). No deployment secrets are exposed to pull request jobs.
- **Pushes to `develop`:** Trigger full CI validation; when `CI Validation` succeeds on `develop`, `Staging Deploy` runs in the `staging` GitHub Environment.
- **Production deployments:** Triggered manually via `workflow_dispatch` in the `production` GitHub Environment, which requires manual reviewer approval.

---

## 2. Required GitHub Repository Configuration

### GitHub Environments

1. **`staging` environment**
   - Variables:
     - `STAGING_DEPLOY_ENABLED`: `'true'` once a hosting provider and registry are configured.
     - `STAGING_API_URL`: HTTPS base URL for automated post-deploy smoke tests (e.g. `https://staging-api.example.com`).
     - `CONTAINER_REGISTRY_IMAGE` (optional override, defaults to `ghcr.io/<owner>/etracker-backend`).
   - Secrets:
     - `STAGING_DATABASE_URL`: PostgreSQL URL (`postgresql+psycopg://...`) dedicated strictly to staging.
     - `STAGING_SECRET_KEY`: Stored in the `staging` hosting runtime as `SECRET_KEY` (and rotated alongside `staging` environment secrets). Never reuse in production.
     - `STAGING_BACKUP_HOOK_URL` (optional): Webhook/API endpoint to trigger a pre-migration database snapshot.
     - `STAGING_DEPLOY_HOOK_URL`: Provider deployment webhook triggered after Alembic migrations succeed.
   - *(Note: Configure `ENVIRONMENT`, `DATABASE_URL`, `SECRET_KEY`, `DB_CONNECT_TIMEOUT_SECONDS`, `DB_STATEMENT_TIMEOUT_MS`, `RATE_LIMIT_ENABLED`, and `ENABLE_DOCS` directly in the staging container host runtime.)*

2. **`production` environment (Required Reviewers MUST be enabled)**
   - Protection rules: Require **1+ manual reviewer approval** and restrict deployment branches to `main`.
   - Variables:
     - `PROD_DEPLOY_ENABLED`: `'true'` once production hosting is provisioned.
     - `PROD_API_URL`: HTTPS base URL for post-deploy verification.
   - Secrets:
     - `PROD_DATABASE_URL`: Production PostgreSQL URL (`postgresql+psycopg://...`).
     - `PROD_SECRET_KEY`: Stored in the `production` container runtime as `SECRET_KEY` (`>= 32` chars, isolated to production).
     - `PROD_BACKUP_HOOK_URL`: Pre-migration snapshot hook.
     - `PROD_DEPLOY_HOOK_URL`: Production rollout trigger accepting commit SHA / image tag.
     - `PROD_ANDROID_KEYSTORE_BASE64`, `PROD_ANDROID_KEYSTORE_PASSWORD`, `PROD_ANDROID_KEY_ALIAS`, `PROD_ANDROID_KEY_PASSWORD` (only for signed release APK generation after `deploy-production` succeeds).

---

## 3. Database Migration, Seeding & Rollback Strategy

### Pre-deploy Release Step

Migrations never execute automatically inside concurrent web worker startup:

1. Take a pre-migration database snapshot/backup via your hosting provider.
2. Run `alembic -c backend/alembic.ini upgrade head` with `ENVIRONMENT=staging` (or `production`) and explicit `DATABASE_URL`.
3. Run `python -m app.scripts.seed_payment_methods` (idempotent; preserves existing IDs and user-owned records).

### Rollback & Recovery Procedure

- Preserve the previous backend container image digest printed in deploy logs (`previous_digest` / `ghcr.io/...:sha-<prev>`).
- Migrations `58f9e21e0fd1` and `f90ff8e0d09a` intentionally **refuse unsafe `downgrade()`** when user-owned payment methods, exchange rates, or non-INR currency data exist, preventing silent financial data loss.
- If a release fails after an irreversible schema migration:
  1. Halt traffic / revert the backend container service to the previous known-good image tag (`sha-<previous>`).
  2. Restore the PostgreSQL database from the pre-migration snapshot taken prior to `alembic upgrade head`.
  3. Verify `/api/health` and `/api/ready` return HTTP `200` before resuming traffic.
