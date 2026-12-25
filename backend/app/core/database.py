from typing import Any, Optional

from sqlalchemy import Engine, create_engine
from sqlalchemy.engine import URL, make_url
from sqlalchemy.exc import ArgumentError
from sqlalchemy.orm import declarative_base, sessionmaker

from app.core.config import settings

POSTGRES_POOL_SIZE = 5
POSTGRES_MAX_OVERFLOW = 10
POSTGRES_POOL_RECYCLE_SECONDS = 1800
_UNSET = object()


def normalize_database_url(database_url: str) -> URL:
    """Validate DATABASE_URL and normalize PostgreSQL URLs to the psycopg dialect."""
    if not isinstance(database_url, str) or not database_url.strip():
        raise ValueError("Invalid DATABASE_URL configuration: URL must be a non-empty string.")

    try:
        url = make_url(database_url.strip())
    except ArgumentError:
        raise ValueError("Invalid DATABASE_URL configuration.") from None

    if url.drivername in ("postgres", "postgresql"):
        return url.set(drivername="postgresql+psycopg")

    backend = url.get_backend_name()
    if backend == "postgresql":
        if url.drivername != "postgresql+psycopg":
            raise ValueError(
                f"Unsupported PostgreSQL driver '{url.drivername}'. Expected 'postgresql+psycopg' or 'postgresql'."
            )
        return url

    if backend == "sqlite":
        if url.drivername not in ("sqlite", "sqlite+pysqlite"):
            raise ValueError(
                f"Unsupported SQLite driver '{url.drivername}'. Expected 'sqlite' or 'sqlite+pysqlite'."
            )
        return url

    raise ValueError(f"Unsupported database backend '{backend}'. Expected SQLite or PostgreSQL.")


def build_engine_kwargs(
    url: URL,
    connect_timeout_seconds: Optional[int] = None,
    statement_timeout_ms: Optional[int] = None,
) -> dict[str, Any]:
    """Build backend-appropriate SQLAlchemy engine keyword arguments."""
    backend = url.get_backend_name()
    if backend == "sqlite":
        # In SQLite, multiple threads can share a connection if check_same_thread is disabled.
        return {"connect_args": {"check_same_thread": False}}
    if backend == "postgresql":
        kwargs: dict[str, Any] = {
            "pool_pre_ping": True,
            "pool_size": POSTGRES_POOL_SIZE,
            "max_overflow": POSTGRES_MAX_OVERFLOW,
            "pool_recycle": POSTGRES_POOL_RECYCLE_SECONDS,
        }
        connect_args: dict[str, Any] = {}
        if connect_timeout_seconds is not None:
            connect_args["connect_timeout"] = int(connect_timeout_seconds)
        if statement_timeout_ms is not None:
            connect_args["options"] = f"-c statement_timeout={int(statement_timeout_ms)}"
        if connect_args:
            kwargs["connect_args"] = connect_args
        return kwargs
    raise ValueError(f"Unsupported database backend '{backend}'. Expected SQLite or PostgreSQL.")


def create_database_engine(
    database_url: str,
    connect_timeout_seconds: Any = _UNSET,
    statement_timeout_ms: Any = _UNSET,
) -> Engine:
    """Create a configured SQLAlchemy Engine for SQLite or PostgreSQL."""
    resolved_connect_timeout = (
        settings.DB_CONNECT_TIMEOUT_SECONDS
        if connect_timeout_seconds is _UNSET
        else connect_timeout_seconds
    )
    resolved_statement_timeout = (
        settings.DB_STATEMENT_TIMEOUT_MS
        if statement_timeout_ms is _UNSET
        else statement_timeout_ms
    )
    url = normalize_database_url(database_url)
    engine_kwargs = build_engine_kwargs(
        url,
        connect_timeout_seconds=resolved_connect_timeout,
        statement_timeout_ms=resolved_statement_timeout,
    )
    return create_engine(url, **engine_kwargs)


engine = create_database_engine(settings.DATABASE_URL)

SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

Base = declarative_base()


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
