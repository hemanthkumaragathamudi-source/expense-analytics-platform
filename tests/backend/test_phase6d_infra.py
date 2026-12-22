import glob
import io
import json
import logging
import os
from pathlib import Path
import subprocess
import sys

from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from pydantic import ValidationError
import pytest
from sqlalchemy import create_engine, text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session, sessionmaker
import yaml

from app.core import security
from app.core.config import Settings
from app.core.database import get_db
from app.core.logging_config import JsonLogFormatter
from app.main import create_app
from app.models.models import PaymentMethod, User
from app.services.seed_service import DEFAULT_SYSTEM_PAYMENT_METHODS, seed_system_payment_methods

REPO_ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = REPO_ROOT / "backend"
ALEMBIC_INI_PATH = BACKEND_DIR / "alembic.ini"


def test_settings_environment_validation():
    dev = Settings(
        ENVIRONMENT="development",
        SECRET_KEY="dev-key",
        DATABASE_URL=None,
    )
    assert dev.DATABASE_URL == "sqlite:///./dev.db"
    assert dev.docs_enabled is True

    # Staging & production reject missing DB URL, SQLite DB URL, and short SECRET_KEY
    with pytest.raises(ValidationError):
        Settings(
            ENVIRONMENT="staging",
            DATABASE_URL="sqlite:///./staging.db",
            SECRET_KEY="x" * 32,
        )

    with pytest.raises(ValidationError):
        Settings(
            ENVIRONMENT="production",
            DATABASE_URL="",
            SECRET_KEY="x" * 32,
        )

    with pytest.raises(ValidationError):
        Settings(
            ENVIRONMENT="production",
            DATABASE_URL="postgresql+psycopg://u:p@db.example.com:5432/prod",
            SECRET_KEY="short",
        )

    with pytest.raises(ValidationError):
        Settings(
            ENVIRONMENT="production",
            DATABASE_URL="postgresql+psycopg://u:p@db.example.com:5432/prod",
            SECRET_KEY="x" * 32,
            ALLOWED_ORIGINS="*",
        )

    prod = Settings(
        ENVIRONMENT="production",
        DATABASE_URL="postgresql+psycopg://u:p@db.example.com:5432/prod",
        SECRET_KEY="p" * 40,
        ALLOWED_ORIGINS="https://app.example.com,https://admin.example.com/",
    )
    assert prod.docs_enabled is False
    assert prod.cors_origins == ["https://app.example.com", "https://admin.example.com"]
    assert prod.cors_allow_credentials is True


def test_cors_and_wildcard_credentials_safety(monkeypatch, db: Session):
    from app.main import settings as live_settings

    monkeypatch.setattr(live_settings, "ENVIRONMENT", "staging")
    monkeypatch.setattr(live_settings, "ALLOWED_ORIGINS", "https://staging.example.com")
    monkeypatch.setattr(live_settings, "SECRET_KEY", "s" * 36)

    test_app = create_app()
    test_app.dependency_overrides[get_db] = lambda: db
    client = TestClient(test_app)

    allowed = client.options(
        "/api/health",
        headers={
            "Origin": "https://staging.example.com",
            "Access-Control-Request-Method": "GET",
        },
    )
    assert allowed.headers.get("access-control-allow-origin") == "https://staging.example.com"
    assert allowed.headers.get("access-control-allow-credentials") == "true"

    disallowed = client.options(
        "/api/health",
        headers={
            "Origin": "https://evil.example.com",
            "Access-Control-Request-Method": "GET",
        },
    )
    assert "access-control-allow-origin" not in disallowed.headers

    # Wildcard in staging/dev must never pair with allow_credentials=True
    monkeypatch.setattr(live_settings, "ALLOWED_ORIGINS", "*")
    assert live_settings.cors_allow_credentials is False


def test_staging_jwt_rejected_with_different_production_secret(monkeypatch, db: Session):
    from app.api.deps import settings as deps_settings

    user = User(
        username="iso_user",
        email="iso@example.com",
        password_hash=security.get_password_hash("StrongPass!123"),
    )
    db.add(user)
    db.commit()
    db.refresh(user)

    monkeypatch.setattr(security.settings, "SECRET_KEY", "staging-secret-key-minimum-32-chars!!")
    staging_token = security.create_access_token(user.id)

    monkeypatch.setattr(deps_settings, "SECRET_KEY", "production-secret-key-different-32chars!")
    test_app = create_app()
    test_app.dependency_overrides[get_db] = lambda: db
    client = TestClient(test_app)

    resp = client.get(
        "/api/auth/me",
        headers={"Authorization": f"Bearer {staging_token}"},
    )
    assert resp.status_code == 403


def test_health_and_readiness_endpoints(db: Session, tmp_path):
    test_app = create_app()
    test_app.dependency_overrides[get_db] = lambda: db
    client = TestClient(test_app)

    health_resp = client.get("/api/health")
    assert health_resp.status_code == 200
    assert health_resp.json() == {"status": "ok"}
    assert "X-Request-ID" in health_resp.headers

    ready_resp = client.get("/api/ready")
    assert ready_resp.status_code == 200
    assert ready_resp.json()["status"] == "ready"
    assert ready_resp.json()["database"] == "connected"

    # Uninitialized DB without users table returns 503
    empty_file = tmp_path / "empty_unmigrated.db"
    empty_engine = create_engine(f"sqlite:///{empty_file.as_posix()}")
    EmptySession = sessionmaker(bind=empty_engine)
    empty_sess = EmptySession()
    test_app.dependency_overrides[get_db] = lambda: empty_sess
    try:
        uninit_resp = client.get("/api/ready")
        assert uninit_resp.status_code == 503
        assert uninit_resp.json()["migrations"] == "schema_missing"

        # Simulated post-downgrade DB with empty alembic_version and users table returns 503
        empty_sess.execute(text("CREATE TABLE users (id INTEGER PRIMARY KEY)"))
        empty_sess.execute(text("CREATE TABLE alembic_version (version_num VARCHAR(32) NOT NULL)"))
        empty_sess.commit()
        pending_resp = client.get("/api/ready")
        assert pending_resp.status_code == 503
        assert pending_resp.json()["migrations"] == "pending"
    finally:
        empty_sess.close()
        empty_engine.dispose()

    # Broken DB connection returns 503 without exposing secrets
    class BrokenSession:
        def execute(self, *args, **kwargs):
            raise OperationalError("postgresql://user:supersecret@db/prod down", None, None)

    test_app.dependency_overrides[get_db] = lambda: BrokenSession()
    broken_resp = client.get("/api/ready")
    assert broken_resp.status_code == 503
    assert broken_resp.json() == {"status": "not_ready", "database": "unavailable"}
    assert "supersecret" not in broken_resp.text


def test_structured_logging_excludes_sensitive_headers(db: Session):
    stream = io.StringIO()
    handler = logging.StreamHandler(stream)
    handler.setFormatter(JsonLogFormatter())
    logger = logging.getLogger("etracker")
    logger.addHandler(handler)
    try:
        test_app = create_app()
        test_app.dependency_overrides[get_db] = lambda: db
        client = TestClient(test_app)

        resp = client.get(
            "/api/health",
            headers={
                "X-Request-ID": "req-audit-123",
                "Authorization": "Bearer super-secret-jwt-token",
            },
        )
        assert resp.status_code == 200
        assert resp.headers["X-Request-ID"] == "req-audit-123"
    finally:
        logger.removeHandler(handler)

    lines = [line for line in stream.getvalue().strip().splitlines() if line]
    assert lines
    parsed = json.loads(lines[-1])
    assert parsed["request_id"] == "req-audit-123"
    assert parsed["status_code"] == 200
    assert "super-secret-jwt-token" not in stream.getvalue()


def test_seed_system_payment_methods_idempotent_and_preserves_user_rows(db: Session):
    # Clear fixture pre-seeded methods to test seeding from empty DB
    db.query(PaymentMethod).delete()
    db.commit()

    user = User(username="pmseed", email="pmseed@example.com", password_hash="hash")
    db.add(user)
    db.commit()
    db.refresh(user)

    user_pm = PaymentMethod(user_id=user.id, name="Cash")
    db.add(user_pm)
    db.commit()
    db.refresh(user_pm)

    first = seed_system_payment_methods(db)
    assert first["created"] == len(DEFAULT_SYSTEM_PAYMENT_METHODS)
    assert first["existing"] == 0

    system_ids_before = {
        pm.name: pm.id
        for pm in db.query(PaymentMethod).filter(PaymentMethod.user_id.is_(None)).all()
    }
    assert set(system_ids_before.keys()) == set(DEFAULT_SYSTEM_PAYMENT_METHODS)

    # Re-running preserves existing IDs and creates 0 duplicates
    second = seed_system_payment_methods(db)
    assert second["created"] == 0
    assert second["existing"] == len(DEFAULT_SYSTEM_PAYMENT_METHODS)

    system_ids_after = {
        pm.name: pm.id
        for pm in db.query(PaymentMethod).filter(PaymentMethod.user_id.is_(None)).all()
    }
    assert system_ids_before == system_ids_after
    assert db.query(PaymentMethod).filter(PaymentMethod.id == user_pm.id).one().user_id == user.id


def test_alembic_runs_without_secret_key_set(tmp_path):
    db_file = tmp_path / "alembic_no_secret.db"
    env = dict(os.environ)
    env.pop("SECRET_KEY", None)
    env["ENVIRONMENT"] = "development"
    env["DATABASE_URL"] = f"sqlite:///{db_file.as_posix()}"

    upgrade_proc = subprocess.run(
        [sys.executable, "-m", "alembic", "-c", str(ALEMBIC_INI_PATH), "upgrade", "head"],
        cwd=str(BACKEND_DIR),
        env=env,
        capture_output=True,
        text=True,
    )
    assert upgrade_proc.returncode == 0, upgrade_proc.stderr

    check_proc = subprocess.run(
        [sys.executable, "-m", "alembic", "-c", str(ALEMBIC_INI_PATH), "check"],
        cwd=str(BACKEND_DIR),
        env=env,
        capture_output=True,
        text=True,
    )
    assert check_proc.returncode == 0, check_proc.stderr


def test_github_workflows_valid_yaml_and_security_controls():
    workflow_files = sorted(glob.glob(str(REPO_ROOT / ".github" / "workflows" / "*.yml")))
    assert len(workflow_files) == 3

    for wf_path in workflow_files:
        with open(wf_path, "r", encoding="utf-8") as fh:
            wf = yaml.safe_load(fh)

        assert wf["permissions"] == {"contents": "read"}, wf_path
        triggers = wf.get("on", wf.get(True, {}))
        assert "pull_request_target" not in triggers, wf_path

    with open(REPO_ROOT / ".github" / "workflows" / "staging-deploy.yml", "r", encoding="utf-8") as fh:
        staging_wf = yaml.safe_load(fh)
    assert staging_wf["jobs"]["deploy-staging"]["environment"] == "staging"

    with open(REPO_ROOT / ".github" / "workflows" / "production-deploy.yml", "r", encoding="utf-8") as fh:
        prod_wf = yaml.safe_load(fh)
    prod_triggers = prod_wf.get("on", prod_wf.get(True, {}))
    assert list(prod_triggers.keys()) == ["workflow_dispatch"]
    assert prod_wf["jobs"]["deploy-production"]["environment"] == "production"
