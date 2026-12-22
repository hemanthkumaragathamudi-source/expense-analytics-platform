# Deployment Rollback Runbook

Use this decision framework when a staging or production deployment degrades `/api/health`, `/api/ready`, error rates, or latency.

## 1. Rollback Decision Matrix

| Failure Type | Did `alembic upgrade head` Modify Live Schema? | Recovery Action |
| :--- | :--- | :--- |
| Application bug / crash / bad env config | No | **Code-Only Rollback** (redeploy previous image digest) |
| Migration failed before completion | Partial / transactional abort | Confirm schema intact via `alembic current`; restore pre-migration snapshot if inconsistent |
| New schema deployed cleanly, but new code must be reverted | Yes | **Schema-Coupled Rollback** (halt traffic -> revert image -> restore pre-migration DB snapshot/PITR) |
| Bad Android APK build | Backend healthy | Pause rollout / upload fixed build with incremented `versionCode` |

## 2. Case A: Code-Only Rollback (No Incompatible Schema Change)

1. Identify the last known-good container image digest from the previous successful run of `Staging Deploy` or `Production Deploy` (`previous_image_manifest.json` / `sha-<previous>`).
2. Trigger your hosting provider to deploy `ghcr.io/<owner>/etracker-backend:sha-<previous>` (never rely on floating `:latest` tags).
3. Verify:
   - `GET /api/health` -> `200 {"status": "ok"}`
   - `GET /api/ready` -> `200 {"status": "ready", ...}`
   - Re-run `python -m app.scripts.staging_smoke_test --base-url <API_URL>` (only using synthetic test accounts, cleaning up or on staging).

## 3. Case B: Schema-Coupled Rollback (After Schema Migration)

Because migrations `58f9e21e0fd1` and `f90ff8e0d09a` intentionally block lossy `downgrade()` paths, never attempt destructive `alembic downgrade` in production.

1. **Halt API Traffic:** Scale backend service instances to `0` or enable maintenance mode so no partial writes hit the database during recovery.
2. **Restore PostgreSQL Snapshot / PITR:** Restore the pre-migration snapshot captured before `alembic upgrade head` ran (or PITR to the timestamp immediately preceding migration start).
3. **Revert Backend Container Image:** Deploy the previous verified image tag `sha-<previous>`.
4. **Verify Alembic Revision & Readiness:**
   - Confirm `alembic -c backend/alembic.ini current` matches the restored image's expected schema revision.
   - Start backend service and verify `/api/ready` returns `200`.
5. **Resume Traffic & Inspect JSON Logs:** Monitor `stdout` structured JSON logs (`status_code`, `request_id`, `duration_ms`) for clean recovery.

## 4. Incident Response & Triage Quick Reference

| Signal | Likely Cause | Immediate Check |
| :--- | :--- | :--- |
| `/api/health` fails / restarts | Container crash, missing `SECRET_KEY`, bad deploy | Inspect container startup stderr logs; verify `SECRET_KEY` and `DATABASE_URL` |
| `/api/ready` returns `503 schema_missing` or `pending` | Database empty or un-migrated | Run `alembic upgrade head`, `alembic check`, and `seed_payment_methods` |
| `/api/ready` returns `503 database: unavailable` | PostgreSQL unreachable, firewall/SSL mismatch | Check PG instance health, VPC/allowlist, `?sslmode=require`, and `DB_CONNECT_TIMEOUT_SECONDS` |
| Elevated `429` responses on auth/import | Rate limiter or brute-force traffic | Correlate client IPs and `Retry-After` in JSON logs; tune proxy/WAF limits |
| `502` on `/api/exchange-rates/sync` | Frankfurter/ECB upstream timeout or outage | Verify outbound HTTPS; existing rates and `/api/exchange-rates/manual` remain unaffected |

Always correlate incidents using the `X-Request-ID` response header against structured JSON `stdout` logs.

## 5. Case C: Android Client Rollback Notes

Mobile clients cannot automatically downgrade already-installed APKs on user devices.
- Maintain API backward compatibility whenever possible when evolving endpoints.
- Before wide distribution, validate signed release builds against staging (`staging` API + HTTPS).
- If a bad build ships, halt staged rollout on Play Console immediately and release a patched build with an incremented `+versionCode` in `frontend/pubspec.yaml`.
