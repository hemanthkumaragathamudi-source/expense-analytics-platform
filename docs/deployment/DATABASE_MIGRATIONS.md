# Database Migrations, Seeding & Backup Strategy

E TRACKER uses **Alembic** (`backend/alembic/`) with SQLAlchemy models for PostgreSQL 16 (staging/production) and SQLite (development/unit testing).

## 1. Current Revision Chain

1. `6eea9e996896` — Initial schema (`users`, `categories`, `payment_methods`, `transactions`, `budgets`).
2. `58f9e21e0fd1` — Hybrid Payment Method ownership (`payment_methods.user_id`, `(user_id, name)` + partial system index).
3. `f90ff8e0d09a` — Multi-currency support (`display_currency`, `reporting_currency`, `currency` columns, `exchange_rates` table, INR backfill).

## 2. Clean PostgreSQL Provisioning Procedure

Run migrations as an isolated release step **before** starting new application containers:

1. **Pre-Migration Snapshot (Existing Environments):**
   Trigger a managed PostgreSQL snapshot or `pg_dump` before any schema upgrade:
   ```bash
   pg_dump "$DATABASE_URL" --format=custom --file="etracker_pre_migration_$(date -u +%Y%m%dT%H%M%SZ).dump"
   ```
2. **Verify Environment Variables:**
   ```bash
   export ENVIRONMENT=staging   # or production
   export DATABASE_URL="postgresql+psycopg://USER:PASSWORD@HOST:5432/DBNAME?sslmode=require"
   ```
   *(Note: `alembic` intentionally does not require `SECRET_KEY`, as verified by CI and `test_alembic_runs_without_secret_key_set`.)*
3. **Inspect Pending SQL (Optional Audit):**
   ```bash
   cd backend
   alembic upgrade head --sql
   ```
4. **Apply Schema Migrations:**
   ```bash
   cd backend
   alembic upgrade head
   ```
5. **Check Model/Migration Parity:**
   ```bash
   cd backend
   alembic check
   ```
6. **Seed System Payment Methods (Idempotent):**
   ```bash
   cd backend
   python -m app.scripts.seed_payment_methods
   ```
   Seeds default `user_id = NULL` payment methods without modifying existing IDs or user-owned records.
7. **Start Backend & Verify Readiness:**
   Confirm `GET /api/ready` returns HTTP `200`:
   ```json
   {"status": "ready", "database": "connected", "migrations": "up_to_date"}
   ```

## 3. Why `alembic downgrade` Is Not an Automatic Data Rollback

Both data-bearing migrations enforce safety guards in `downgrade()`:
- `58f9e21e0fd1` aborts `downgrade()` if any `payment_methods` row has `user_id IS NOT NULL`.
- `f90ff8e0d09a` aborts `downgrade()` if `exchange_rates` rows exist or any non-`INR` transaction/budget/user currency preference exists.

**Implication:** Do not rely on `alembic downgrade` to undo a failed production rollout once live user data has been written under newer schema features. Restore from the pre-migration PostgreSQL backup/PITR instead (see [ROLLBACK.md](ROLLBACK.md)).

## 4. Backup & Recovery Verification

- **Automated Daily Snapshots & PITR:** Enable managed automated daily backups + Point-In-Time Recovery (>= 7 days staging, >= 14–30 days production).
- **Quarterly Restore Drill:** Restore a staging snapshot into a disposable PostgreSQL database and run `/api/ready` + smoke queries against it to confirm backups are readable and uncorrupted.
- **Retention Rule:** Always take and verify an on-demand backup immediately before promoting a schema migration to production.

## 5. Multi-Currency Schema Precision Note

- All 26 currencies currently enabled in `SUPPORTED_CURRENCIES` (`backend/app/core/currency.py`) use `0` (`JPY`, `KRW`) or `2` decimal places, which fit cleanly within `Transaction.amount = Numeric(14, 2)` and `Budget.amount = Numeric(14, 2)` (and `ExchangeRate.rate = Numeric(18, 8)`).
- **Future 3-Decimal Currency Extension:** Currencies with `3` decimal places (e.g., `KWD`, `BHD`, `OMR`, `JOD`, `TND`) are intentionally not enabled yet because `Numeric(14, 2)` in PostgreSQL rounds the 3rd decimal place. Before adding any 3-decimal currency to `SUPPORTED_CURRENCIES`, author a dedicated Alembic migration altering `transactions.amount` and `budgets.amount` to `Numeric(15, 3)` (and updating historical import precision checks where applicable) after taking a pre-migration snapshot.

## 6. Reproducible PostgreSQL 16 Verification Commands

When PostgreSQL 16 (or Docker Compose) is available, verify against an **isolated disposable database** (never `dev.db` or live user data):

```bash
# 1. PostgreSQL integration & downgrade-guard suite
export ENVIRONMENT=staging
export DATABASE_URL="postgresql+psycopg://USER:PASS@localhost:5432/etracker_test"
export TEST_DATABASE_URL="$DATABASE_URL"
export SECRET_KEY="postgres-local-test-secret-key-at-least-32-chars"
python -m pytest tests/backend/test_postgres_integration.py -v

# 2. Full backend suite against PostgreSQL 16
python -m pytest tests/backend -v

# 3. Clean Alembic & idempotent seed verification
cd backend
alembic upgrade head
alembic check
python -m app.scripts.seed_payment_methods
python -m app.scripts.seed_payment_methods
```
