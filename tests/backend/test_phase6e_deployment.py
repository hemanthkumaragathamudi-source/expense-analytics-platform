from pathlib import Path
from unittest.mock import MagicMock, patch

from fastapi.testclient import TestClient
from pydantic import ValidationError
import pytest
from sqlalchemy.orm import Session
import yaml

from app.core import database as db_module
from app.core.config import Settings
from app.core.database import get_db
from app.core.rate_limit import SlidingWindowRateLimiter
from app.main import create_app

REPO_ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = REPO_ROOT / "backend"


def test_timeout_and_rate_limit_settings_validation():
    cfg = Settings(
        ENVIRONMENT="production",
        DATABASE_URL="postgresql+psycopg://u:p@db.example.com:5432/prod?sslmode=require",
        SECRET_KEY="p" * 40,
        DB_CONNECT_TIMEOUT_SECONDS=10,
        DB_STATEMENT_TIMEOUT_MS=30000,
        RATE_LIMIT_ENABLED=True,
        RATE_LIMIT_WINDOW_SECONDS=60,
        AUTH_RATE_LIMIT_PER_WINDOW=15,
        WRITE_HEAVY_RATE_LIMIT_PER_WINDOW=10,
    )
    assert cfg.DB_CONNECT_TIMEOUT_SECONDS == 10
    assert cfg.DB_STATEMENT_TIMEOUT_MS == 30000
    assert cfg.RATE_LIMIT_ENABLED is True

    with pytest.raises(ValidationError):
        Settings(ENVIRONMENT="development", DB_CONNECT_TIMEOUT_SECONDS=0)

    with pytest.raises(ValidationError):
        Settings(ENVIRONMENT="development", DB_STATEMENT_TIMEOUT_MS=0)

    with pytest.raises(ValidationError):
        Settings(ENVIRONMENT="development", AUTH_RATE_LIMIT_PER_WINDOW=0)


def test_postgres_engine_applies_optional_connect_and_statement_timeouts():
    url = db_module.normalize_database_url(
        "postgresql+psycopg://user:secret@db.example.com:5432/etracker?sslmode=require"
    )
    kwargs = db_module.build_engine_kwargs(
        url,
        connect_timeout_seconds=10,
        statement_timeout_ms=30000,
    )
    assert kwargs["connect_args"] == {
        "connect_timeout": 10,
        "options": "-c statement_timeout=30000",
    }

    mock_engine = MagicMock()
    with patch.object(db_module, "create_engine", return_value=mock_engine) as mocked_create:
        db_module.create_database_engine(
            "postgresql+psycopg://user:secret@db.example.com:5432/etracker?sslmode=require",
            connect_timeout_seconds=12,
            statement_timeout_ms=15000,
        )
    called_kwargs = mocked_create.call_args.kwargs
    assert called_kwargs["connect_args"] == {
        "connect_timeout": 12,
        "options": "-c statement_timeout=15000",
    }


def test_app_startup_refuses_missing_secret_key(monkeypatch, db: Session):
    from app.main import settings as live_settings

    monkeypatch.setattr(live_settings, "SECRET_KEY", None)
    test_app = create_app()
    test_app.dependency_overrides[get_db] = lambda: db

    with pytest.raises(RuntimeError, match="SECRET_KEY"):
        with TestClient(test_app):
            pass


def test_sliding_window_rate_limiter_enforces_quota_and_resets():
    limiter = SlidingWindowRateLimiter(max_buckets=2)
    assert limiter.check_and_record("auth", "1.2.3.4", limit=2, window_seconds=60, now=10.0) == (True, 0)
    assert limiter.check_and_record("auth", "1.2.3.4", limit=2, window_seconds=60, now=20.0) == (True, 0)
    allowed, retry_after = limiter.check_and_record("auth", "1.2.3.4", limit=2, window_seconds=60, now=30.0)
    assert allowed is False
    assert retry_after >= 1

    # Window advances past oldest timestamp
    assert limiter.check_and_record("auth", "1.2.3.4", limit=2, window_seconds=60, now=71.0) == (True, 0)


def test_rate_limit_middleware_protects_auth_and_import_routes_when_enabled(monkeypatch, db: Session):
    from app.main import settings as live_settings

    monkeypatch.setattr(live_settings, "SECRET_KEY", "t" * 36)
    monkeypatch.setattr(live_settings, "RATE_LIMIT_ENABLED", True)
    monkeypatch.setattr(live_settings, "RATE_LIMIT_WINDOW_SECONDS", 60)
    monkeypatch.setattr(live_settings, "AUTH_RATE_LIMIT_PER_WINDOW", 2)
    monkeypatch.setattr(live_settings, "WRITE_HEAVY_RATE_LIMIT_PER_WINDOW", 1)

    test_app = create_app()
    test_app.dependency_overrides[get_db] = lambda: db

    with TestClient(test_app) as client:
        for _ in range(2):
            resp = client.post("/api/auth/login", data={"username": "missing", "password": "wrong"})
            assert resp.status_code == 401

        blocked = client.post("/api/auth/login", data={"username": "missing", "password": "wrong"})
        assert blocked.status_code == 429
        assert "Retry-After" in blocked.headers
        assert blocked.json() == {"detail": "Too many requests. Please try again later."}
        assert "X-Request-ID" in blocked.headers

        # Expensive endpoint bucket uses its own separate quota
        import_1 = client.post("/api/historical-data/import", json={})
        assert import_1.status_code == 401
        import_blocked = client.post("/api/historical-data/import", json={})
        assert import_blocked.status_code == 429

        # Health endpoint stays available
        assert client.get("/api/health").status_code == 200


def test_unhandled_exceptions_do_not_leak_stack_trace_or_secrets(monkeypatch, db: Session):
    from app.main import settings as live_settings

    monkeypatch.setattr(live_settings, "SECRET_KEY", "t" * 36)
    test_app = create_app()
    test_app.dependency_overrides[get_db] = lambda: db

    @test_app.get("/_test_boom")
    def _boom():
        raise RuntimeError("postgresql://secret_user:super_secret_pw@db/prod crashed")

    with TestClient(test_app, raise_server_exceptions=False) as client:
        resp = client.get("/_test_boom")
        assert resp.status_code == 500
        assert "super_secret_pw" not in resp.text
        assert "Traceback" not in resp.text


def test_env_templates_and_docker_compose_valid():
    env_files = [
        BACKEND_DIR / ".env.example",
        BACKEND_DIR / ".env.staging.example",
        BACKEND_DIR / ".env.production.example",
    ]
    for path in env_files:
        assert path.exists(), f"Missing {path}"
        content = path.read_text(encoding="utf-8")
        assert "postgres_password" not in content.lower()
        assert "SECRET_KEY=" in content
        assert "DATABASE_URL=" in content

    staging_text = (BACKEND_DIR / ".env.staging.example").read_text(encoding="utf-8")
    assert "ENVIRONMENT=staging" in staging_text
    assert "ENABLE_DOCS=true" in staging_text

    prod_text = (BACKEND_DIR / ".env.production.example").read_text(encoding="utf-8")
    assert "ENVIRONMENT=production" in prod_text
    assert "ENABLE_DOCS=false" in prod_text

    compose_path = REPO_ROOT / "docker-compose.yml"
    compose = yaml.safe_load(compose_path.read_text(encoding="utf-8"))
    services = compose["services"]
    assert "postgres" in services
    assert "migrate" in services
    assert "backend" in services
    assert services["backend"]["depends_on"]["migrate"]["condition"] == "service_completed_successfully"

    prod_wf = yaml.safe_load((REPO_ROOT / ".github" / "workflows" / "production-deploy.yml").read_text(encoding="utf-8"))
    assert prod_wf["jobs"]["android-production-release"]["needs"] == "deploy-production"
