import os
from pathlib import Path

# Set dummy secret key for testing before any app imports
os.environ.setdefault("SECRET_KEY", "test-secret-key-12345678901234567890123456789012")

import pytest
from sqlalchemy import create_engine, event, text
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.core.database import Base, create_database_engine, normalize_database_url
from app.services.seed_service import seed_system_payment_methods


def _resolve_test_engine():
    test_db_url = (os.environ.get("TEST_DATABASE_URL") or "").strip()
    if not test_db_url:
        sqlite_engine = create_engine(
            "sqlite:///:memory:",
            connect_args={"check_same_thread": False},
            poolclass=StaticPool,
        )

        @event.listens_for(sqlite_engine, "connect")
        def set_sqlite_pragma(dbapi_connection, connection_record):
            cursor = dbapi_connection.cursor()
            cursor.execute("PRAGMA foreign_keys=ON")
            cursor.close()

        return sqlite_engine

    normalized = normalize_database_url(test_db_url)
    if normalized.get_backend_name() == "sqlite":
        db_name = Path(normalized.database or "").name.lower()
        if db_name == "dev.db":
            raise RuntimeError("Refusing to execute automated tests against dev.db.")
    return create_database_engine(test_db_url)


engine = _resolve_test_engine()
TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)


def pytest_collection_modifyitems(config, items):
    dialect = engine.dialect.name
    for item in items:
        if "sqlite_only" in item.keywords and dialect != "sqlite":
            item.add_marker(
                pytest.mark.skip(reason=f"SQLite-specific test skipped on {dialect}")
            )
        if "postgres_only" in item.keywords and dialect != "postgresql":
            item.add_marker(
                pytest.mark.skip(reason=f"PostgreSQL integration test skipped on {dialect}")
            )


@pytest.fixture(scope="function")
def db():
    Base.metadata.drop_all(bind=engine)
    with engine.begin() as conn:
        conn.execute(text("DROP TABLE IF EXISTS alembic_version"))
    Base.metadata.create_all(bind=engine)
    db_session = TestingSessionLocal()

    # Pre-populate global lookup values for system payment methods idempotently
    seed_system_payment_methods(db_session)

    try:
        yield db_session
    finally:
        db_session.rollback()
        db_session.close()
        Base.metadata.drop_all(bind=engine)
