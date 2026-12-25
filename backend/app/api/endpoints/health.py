from pathlib import Path
from typing import Optional

from alembic.config import Config as AlembicConfig
from alembic.script import ScriptDirectory
from fastapi import APIRouter, Depends, status
from fastapi.responses import JSONResponse
from sqlalchemy import inspect, text
from sqlalchemy.orm import Session

from app.core.database import get_db

router = APIRouter()

ALEMBIC_INI_PATH = Path(__file__).resolve().parents[3] / "alembic.ini"


def _expected_alembic_head() -> Optional[str]:
    if not ALEMBIC_INI_PATH.exists():
        return None
    cfg = AlembicConfig(str(ALEMBIC_INI_PATH))
    scripts = ScriptDirectory.from_config(cfg)
    heads = scripts.get_heads()
    return heads[0] if heads else None


@router.get("/health")
def health_check():
    return {"status": "ok"}


@router.get("/ready")
def readiness_check(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))
        bind = db.get_bind()
        inspector = inspect(bind)
        has_users_table = inspector.has_table("users")
        if not has_users_table:
            return JSONResponse(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                content={
                    "status": "not_ready",
                    "database": "connected",
                    "migrations": "schema_missing",
                },
            )

        migration_status = "untracked"
        if inspector.has_table("alembic_version"):
            current_revs = db.execute(
                text("SELECT version_num FROM alembic_version")
            ).scalars().all()
            expected_head = _expected_alembic_head()
            if not current_revs or (expected_head and expected_head not in current_revs):
                return JSONResponse(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    content={
                        "status": "not_ready",
                        "database": "connected",
                        "migrations": "pending",
                    },
                )
            migration_status = "up_to_date"

        return {
            "status": "ready",
            "database": "connected",
            "migrations": migration_status,
        }
    except Exception:
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={
                "status": "not_ready",
                "database": "unavailable",
            },
        )
