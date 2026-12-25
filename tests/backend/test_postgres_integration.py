from datetime import date
from decimal import Decimal
import os
from pathlib import Path

from alembic import command
from alembic.config import Config
import pytest
from sqlalchemy import create_engine, inspect, text

from app.core import security
from app.models.models import Category, CategoryType, ExchangeRate, Transaction, TransactionType, User
from app.schemas.historical_import import (
    HistoricalImportRequest,
    ImportCategoryItem,
    ImportTransactionItem,
)
from app.services.historical_import_service import import_historical_data
from app.services.seed_service import DEFAULT_SYSTEM_PAYMENT_METHODS, seed_system_payment_methods

REPO_ROOT = Path(__file__).resolve().parents[2]
ALEMBIC_INI_PATH = REPO_ROOT / "backend" / "alembic.ini"


@pytest.mark.postgres_only
def test_postgres_alembic_migrations_numeric_and_seed_roundtrip():
    db_url = os.environ["TEST_DATABASE_URL"]
    cfg = Config(str(ALEMBIC_INI_PATH))
    cfg.set_main_option("sqlalchemy.url", db_url)

    # Clean slate for full PostgreSQL migration verification
    command.downgrade(cfg, "base")
    command.upgrade(cfg, "6eea9e996896")

    pg_engine = create_engine(db_url)
    try:
        with pg_engine.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO users (id, username, email, password_hash) "
                    "VALUES (1, 'pg_legacy', 'pg_legacy@example.com', 'hash')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO payment_methods (id, name) VALUES (10, 'Cash')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO categories (id, user_id, name, type) "
                    "VALUES (10, 1, 'Food', 'EXPENSE')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, transaction_type, payment_method_id) "
                    "VALUES (100, 1, '2025-01-05', 10, 123.456, 'EXPENSE', 10)"
                )
            )

        # Upgrade through payment-method ownership + multi-currency on real PostgreSQL
        command.upgrade(cfg, "head")
        command.check(cfg)

        inspector = inspect(pg_engine)
        tx_cols = {c["name"]: c for c in inspector.get_columns("transactions")}
        assert tx_cols["currency"]["nullable"] is False

        with pg_engine.begin() as conn:
            currency = conn.execute(
                text("SELECT currency FROM transactions WHERE id = 100")
            ).scalar()
            amount = conn.execute(
                text("SELECT amount FROM transactions WHERE id = 100")
            ).scalar()
            assert currency == "INR"
            assert amount == Decimal("123.46")

            # Verify multi-currency downgrade safety guard on PostgreSQL
            conn.execute(
                text(
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, currency, transaction_type) "
                    "VALUES (101, 1, '2025-01-06', 10, 20.00, 'USD', 'EXPENSE')"
                )
            )

        with pytest.raises(RuntimeError):
            command.downgrade(cfg, "58f9e21e0fd1")

        # Clean up multi-currency row and downgrade all the way to base cleanly
        with pg_engine.begin() as conn:
            conn.execute(text("DELETE FROM transactions WHERE id = 101"))

        command.downgrade(cfg, "58f9e21e0fd1")
        command.downgrade(cfg, "base")
        command.upgrade(cfg, "head")
    finally:
        pg_engine.dispose()


@pytest.mark.postgres_only
def test_postgres_for_update_locking_and_system_seed(db):
    # Verify idempotent system payment-method seeding inside PostgreSQL transaction
    summary = seed_system_payment_methods(db)
    assert summary["total_defaults"] == len(DEFAULT_SYSTEM_PAYMENT_METHODS)

    user = User(
        username="pg_import_user",
        email="pg_import@example.com",
        password_hash=security.get_password_hash("password123"),
        display_currency="USD",
    )
    db.add(user)
    db.commit()
    db.refresh(user)

    # Exercises PostgreSQL SELECT ... FOR UPDATE branch in import_historical_data
    payload = HistoricalImportRequest(
        categories=[ImportCategoryItem(name="Travel", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2025, 2, 1),
                amount=Decimal("99.95"),
                currency="USD",
                category_name="Travel",
                payment_method_name="Card",
                description="Train ticket",
            )
        ],
    )
    resp = import_historical_data(db, user, payload)
    assert resp.transactions.created == 1

    # Re-import hits duplicate check cleanly on PostgreSQL
    resp2 = import_historical_data(db, user, payload)
    assert resp2.transactions.skipped == 1
