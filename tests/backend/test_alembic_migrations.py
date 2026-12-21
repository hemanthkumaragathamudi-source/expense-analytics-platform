from io import StringIO
from pathlib import Path

from alembic import command
from alembic.config import Config
from alembic.script import ScriptDirectory
import pytest
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.exc import IntegrityError

REPO_ROOT = Path(__file__).resolve().parents[2]
ALEMBIC_INI_PATH = REPO_ROOT / "backend" / "alembic.ini"
DEV_DB_PATH = REPO_ROOT / "backend" / "dev.db"
INITIAL_REVISION = "6eea9e996896"
PM_OWNERSHIP_REVISION = "58f9e21e0fd1"
HEAD_REVISION = "f90ff8e0d09a"


def _make_alembic_config(sqlalchemy_url: str, output_buffer: StringIO | None = None) -> Config:
    cfg = Config(str(ALEMBIC_INI_PATH), output_buffer=output_buffer)
    cfg.set_main_option("sqlalchemy.url", sqlalchemy_url)
    return cfg


def test_alembic_config_loads_without_hardcoded_credentials():
    raw_cfg = Config(str(ALEMBIC_INI_PATH))
    configured_url = raw_cfg.get_main_option("sqlalchemy.url")
    assert configured_url in (None, "")

    scripts = ScriptDirectory.from_config(raw_cfg)
    heads = scripts.get_heads()
    assert heads == [HEAD_REVISION]


def test_sqlite_upgrade_check_downgrade_and_reupgrade(tmp_path):
    dev_db_existed_before = DEV_DB_PATH.exists()
    db_file = tmp_path / "disposable_migrations.db"
    db_url = f"sqlite:///{db_file.as_posix()}"
    cfg = _make_alembic_config(db_url)

    command.upgrade(cfg, "head")
    command.check(cfg)

    engine = create_engine(db_url)
    try:
        inspector = inspect(engine)
        table_names = set(inspector.get_table_names())
        assert table_names == {
            "alembic_version",
            "users",
            "categories",
            "payment_methods",
            "transactions",
            "budgets",
            "exchange_rates",
        }

        with engine.connect() as conn:
            versions = conn.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            assert versions == [HEAD_REVISION]

        pm_columns = {col["name"]: col for col in inspector.get_columns("payment_methods")}
        assert "user_id" in pm_columns
        assert pm_columns["user_id"]["nullable"] is True

        pm_fks = inspector.get_foreign_keys("payment_methods")
        assert any(
            fk["referred_table"] == "users"
            and fk["constrained_columns"] == ["user_id"]
            and fk.get("options", {}).get("ondelete") == "CASCADE"
            for fk in pm_fks
        )
        pm_indexes = {idx["name"] for idx in inspector.get_indexes("payment_methods")}
        assert {"ix_payment_methods_id", "ix_payment_methods_user_id", "uq_system_payment_method_name"}.issubset(
            pm_indexes
        )
        pm_uniques = {uc["name"] for uc in inspector.get_unique_constraints("payment_methods")}
        assert "uix_user_payment_method_name" in pm_uniques

        category_fks = inspector.get_foreign_keys("categories")
        assert any(
            fk["referred_table"] == "users" and fk.get("options", {}).get("ondelete") == "CASCADE"
            for fk in category_fks
        )
        category_uniques = {uc["name"] for uc in inspector.get_unique_constraints("categories")}
        assert "uix_user_category_name_type" in category_uniques

        transaction_fks = inspector.get_foreign_keys("transactions")
        assert any(
            fk["referred_table"] == "users" and fk.get("options", {}).get("ondelete") == "CASCADE"
            for fk in transaction_fks
        )
        assert any(
            fk["referred_table"] == "categories"
            and fk.get("options", {}).get("ondelete") == "RESTRICT"
            for fk in transaction_fks
        )
        assert any(
            fk["referred_table"] == "payment_methods"
            and fk.get("options", {}).get("ondelete") == "RESTRICT"
            for fk in transaction_fks
        )

        tx_indexes = {idx["name"] for idx in inspector.get_indexes("transactions")}
        assert {
            "ix_transactions_id",
            "ix_transactions_user_id_date",
            "ix_transactions_user_id_category_id",
        }.issubset(tx_indexes)

        tx_checks = {ck["name"] for ck in inspector.get_check_constraints("transactions")}
        assert "chk_transaction_amount_positive" in tx_checks

        budget_indexes = {idx["name"] for idx in inspector.get_indexes("budgets")}
        assert {"ix_budgets_id", "ix_budgets_user_id_month_year"}.issubset(budget_indexes)
        budget_uniques = {uc["name"] for uc in inspector.get_unique_constraints("budgets")}
        assert "uix_user_category_month_year" in budget_uniques
        budget_checks = {ck["name"] for ck in inspector.get_check_constraints("budgets")}
        assert {"chk_budget_amount_non_negative", "chk_budget_month_range"}.issubset(budget_checks)
    finally:
        engine.dispose()

    command.downgrade(cfg, "base")

    engine = create_engine(db_url)
    try:
        inspector = inspect(engine)
        assert set(inspector.get_table_names()) == {"alembic_version"}
        with engine.connect() as conn:
            versions = conn.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            assert versions == []
    finally:
        engine.dispose()

    command.upgrade(cfg, "head")

    engine = create_engine(db_url)
    try:
        inspector = inspect(engine)
        assert {
            "users",
            "categories",
            "payment_methods",
            "transactions",
            "budgets",
            "exchange_rates",
        }.issubset(set(inspector.get_table_names()))
        with engine.connect() as conn:
            versions = conn.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            assert versions == [HEAD_REVISION]
    finally:
        engine.dispose()

    assert DEV_DB_PATH.exists() == dev_db_existed_before


def test_payment_method_ownership_migration_preserves_existing_data_and_fks(tmp_path):
    db_file = tmp_path / "upgrade_preserve_pm.db"
    db_url = f"sqlite:///{db_file.as_posix()}"
    cfg = _make_alembic_config(db_url)

    # Start at initial schema before PaymentMethod ownership existed
    command.upgrade(cfg, INITIAL_REVISION)

    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO users (id, username, email, password_hash) "
                    "VALUES (1, 'legacy1', 'legacy1@example.com', 'hash'), "
                    "(2, 'legacy2', 'legacy2@example.com', 'hash')"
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
                    "INSERT INTO payment_methods (id, name) VALUES (100, 'Cash'), (101, 'Card')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, transaction_type, payment_method_id) "
                    "VALUES (500, 1, '2024-01-10', 10, 42.5, 'EXPENSE', 101)"
                )
            )
    finally:
        engine.dispose()

    # Upgrade to head and verify existing records and constraints
    command.upgrade(cfg, "head")
    command.check(cfg)

    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            pm_rows = conn.execute(
                text("SELECT id, name, user_id FROM payment_methods ORDER BY id")
            ).fetchall()
            assert pm_rows == [(100, "Cash", None), (101, "Card", None)]

            tx_pm_id = conn.execute(
                text("SELECT payment_method_id FROM transactions WHERE id = 500")
            ).scalar()
            assert tx_pm_id == 101

            # Two users can each create private methods with the same name
            conn.execute(
                text("INSERT INTO payment_methods (user_id, name) VALUES (1, 'Revolut'), (2, 'Revolut')")
            )

            # Same user cannot duplicate their own payment method name
            with pytest.raises(IntegrityError):
                conn.execute(
                    text("INSERT INTO payment_methods (user_id, name) VALUES (1, 'Revolut')")
                )

        # System methods (user_id IS NULL) remain globally unique
        with engine.begin() as conn:
            with pytest.raises(IntegrityError):
                conn.execute(
                    text("INSERT INTO payment_methods (user_id, name) VALUES (NULL, 'Cash')")
                )
    finally:
        engine.dispose()


@pytest.mark.parametrize(
    "pg_url",
    [
        "postgresql://dbuser:secretpw@db.example.com:5432/etracker",
        "postgres://dbuser:secretpw@db.example.com:5432/etracker",
        "postgresql+psycopg://dbuser:secretpw@db.example.com:5432/etracker",
    ],
)
def test_postgresql_offline_sql_generation(pg_url):
    upgrade_buf = StringIO()
    upgrade_cfg = _make_alembic_config(pg_url, output_buffer=upgrade_buf)
    command.upgrade(upgrade_cfg, "head", sql=True)
    upgrade_sql = upgrade_buf.getvalue()

    assert "CREATE TABLE users" in upgrade_sql
    assert "CREATE TABLE categories" in upgrade_sql
    assert "CREATE TABLE payment_methods" in upgrade_sql
    assert "CREATE TABLE transactions" in upgrade_sql
    assert "CREATE TABLE budgets" in upgrade_sql
    assert "CREATE TYPE categorytype AS ENUM" in upgrade_sql
    assert "CREATE TYPE transactiontype AS ENUM" in upgrade_sql
    assert "ALTER TABLE payment_methods ADD COLUMN user_id INTEGER" in upgrade_sql
    assert "fk_payment_methods_user_id_users" in upgrade_sql
    assert "uix_user_payment_method_name" in upgrade_sql
    assert "uq_system_payment_method_name" in upgrade_sql
    assert "secretpw" not in upgrade_sql

    downgrade_buf = StringIO()
    downgrade_cfg = _make_alembic_config(pg_url, output_buffer=downgrade_buf)
    command.downgrade(downgrade_cfg, f"{HEAD_REVISION}:base", sql=True)
    downgrade_sql = downgrade_buf.getvalue()

    assert "DROP INDEX uq_system_payment_method_name" in downgrade_sql
    assert "DROP CONSTRAINT fk_payment_methods_user_id_users" in downgrade_sql
    assert "DROP TABLE transactions" in downgrade_sql
    assert "DROP TABLE budgets" in downgrade_sql
    assert "DROP TYPE transactiontype" in downgrade_sql
    assert "DROP TYPE categorytype" in downgrade_sql
    assert "secretpw" not in downgrade_sql


def test_alembic_rejects_invalid_database_url_without_sqlite_fallback(tmp_path):
    cfg = _make_alembic_config("mysql://dbuser:supersecret123@db.example.com:3306/etracker")
    with pytest.raises(ValueError) as exc_info:
        command.upgrade(cfg, "head")

    assert "supersecret123" not in str(exc_info.value)
    assert not (tmp_path / "dev.db").exists()


def test_downgrade_succeeds_with_system_shared_records_and_reupgrades(tmp_path):
    db_file = tmp_path / "downgrade_system_only.db"
    db_url = f"sqlite:///{db_file.as_posix()}"
    cfg = _make_alembic_config(db_url)

    command.upgrade(cfg, "head")

    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO users (id, username, email, password_hash) "
                    "VALUES (1, 'sysuser', 'sysuser@example.com', 'hash')"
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
                    "INSERT INTO payment_methods (id, user_id, name) "
                    "VALUES (100, NULL, 'Cash'), (101, NULL, 'Card')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, transaction_type, payment_method_id) "
                    "VALUES (500, 1, '2024-02-01', 10, 19.99, 'EXPENSE', 101)"
                )
            )
    finally:
        engine.dispose()

    # All records are system-shared (user_id IS NULL): downgrade to PM revision and initial must succeed
    command.downgrade(cfg, PM_OWNERSHIP_REVISION)
    command.downgrade(cfg, INITIAL_REVISION)

    engine = create_engine(db_url)
    try:
        inspector = inspect(engine)
        pm_columns = {col["name"] for col in inspector.get_columns("payment_methods")}
        assert "user_id" not in pm_columns

        with engine.connect() as conn:
            versions = conn.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            assert versions == [INITIAL_REVISION]

            pm_rows = conn.execute(
                text("SELECT id, name FROM payment_methods ORDER BY id")
            ).fetchall()
            assert pm_rows == [(100, "Cash"), (101, "Card")]

            tx_pm_id = conn.execute(
                text("SELECT payment_method_id FROM transactions WHERE id = 500")
            ).scalar()
            assert tx_pm_id == 101

        # Original global unique-name constraint is restored
        with engine.begin() as conn:
            with pytest.raises(IntegrityError):
                conn.execute(text("INSERT INTO payment_methods (name) VALUES ('Cash')"))
    finally:
        engine.dispose()

    # Re-upgrading back to head succeeds and preserves data + FK
    command.upgrade(cfg, "head")
    command.check(cfg)

    engine = create_engine(db_url)
    try:
        with engine.connect() as conn:
            versions = conn.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            assert versions == [HEAD_REVISION]
            pm_rows = conn.execute(
                text("SELECT id, user_id, name FROM payment_methods ORDER BY id")
            ).fetchall()
            assert pm_rows == [(100, None, "Cash"), (101, None, "Card")]
            tx_pm_id = conn.execute(
                text("SELECT payment_method_id FROM transactions WHERE id = 500")
            ).scalar()
            assert tx_pm_id == 101
    finally:
        engine.dispose()


def test_downgrade_refuses_when_user_owned_payment_methods_exist(tmp_path):
    db_file = tmp_path / "downgrade_refuse_user_owned.db"
    db_url = f"sqlite:///{db_file.as_posix()}"
    cfg = _make_alembic_config(db_url)

    command.upgrade(cfg, PM_OWNERSHIP_REVISION)

    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO users (id, username, email, password_hash) "
                    "VALUES (1, 'owner1', 'owner1@example.com', 'hash'), "
                    "(2, 'owner2', 'owner2@example.com', 'hash')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO categories (id, user_id, name, type) "
                    "VALUES (10, 1, 'Travel', 'EXPENSE')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO payment_methods (id, user_id, name) "
                    "VALUES (100, NULL, 'Cash'), (200, 1, 'Revolut'), (201, 2, 'Revolut')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, transaction_type, payment_method_id) "
                    "VALUES (600, 1, '2024-03-15', 10, 75.0, 'EXPENSE', 200)"
                )
            )
    finally:
        engine.dispose()

    with pytest.raises(RuntimeError) as exc_info:
        command.downgrade(cfg, INITIAL_REVISION)

    assert "user-owned" in str(exc_info.value).lower()
    assert "user_id IS NOT NULL" in str(exc_info.value)

    # Verify failed downgrade left schema, revision, ownership, and transaction FK completely intact
    engine = create_engine(db_url)
    try:
        inspector = inspect(engine)
        pm_columns = {col["name"] for col in inspector.get_columns("payment_methods")}
        assert "user_id" in pm_columns
        pm_indexes = {idx["name"] for idx in inspector.get_indexes("payment_methods")}
        assert {"ix_payment_methods_user_id", "uq_system_payment_method_name"}.issubset(pm_indexes)
        pm_uniques = {uc["name"] for uc in inspector.get_unique_constraints("payment_methods")}
        assert "uix_user_payment_method_name" in pm_uniques

        with engine.connect() as conn:
            versions = conn.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            assert versions == [PM_OWNERSHIP_REVISION]

            pm_rows = conn.execute(
                text("SELECT id, user_id, name FROM payment_methods ORDER BY id")
            ).fetchall()
            assert pm_rows == [(100, None, "Cash"), (200, 1, "Revolut"), (201, 2, "Revolut")]

            tx_pm_id = conn.execute(
                text("SELECT payment_method_id FROM transactions WHERE id = 600")
            ).scalar()
            assert tx_pm_id == 200
    finally:
        engine.dispose()


def test_multi_currency_migration_backfills_inr_and_refuses_unsafe_downgrade(tmp_path):
    db_file = tmp_path / "multicurrency_migration.db"
    db_url = f"sqlite:///{db_file.as_posix()}"
    cfg = _make_alembic_config(db_url)

    # Start at PM ownership revision before multi-currency existed
    command.upgrade(cfg, PM_OWNERSHIP_REVISION)

    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO users (id, username, email, password_hash) "
                    "VALUES (1, 'legacy_u', 'legacy_u@example.com', 'hash')"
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
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, transaction_type) "
                    "VALUES (500, 1, '2024-01-10', 10, 250.75, 'EXPENSE')"
                )
            )
            conn.execute(
                text(
                    "INSERT INTO budgets (id, user_id, category_id, amount, month, year) "
                    "VALUES (600, 1, 10, 5000.0, 1, 2024)"
                )
            )
    finally:
        engine.dispose()

    # Upgrade to head backfills INR on users, transactions, budgets and creates exchange_rates
    command.upgrade(cfg, "head")
    command.check(cfg)

    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            assert conn.execute(text("SELECT display_currency FROM users WHERE id = 1")).scalar() == "INR"
            assert conn.execute(text("SELECT reporting_currency FROM users WHERE id = 1")).scalar() is None
            assert conn.execute(text("SELECT currency FROM transactions WHERE id = 500")).scalar() == "INR"
            assert conn.execute(text("SELECT currency FROM budgets WHERE id = 600")).scalar() == "INR"

            # Insert non-INR transaction to test downgrade safety guard
            conn.execute(
                text(
                    "INSERT INTO transactions (id, user_id, date, category_id, amount, currency, transaction_type) "
                    "VALUES (501, 1, '2024-01-11', 10, 25.00, 'USD', 'EXPENSE')"
                )
            )
    finally:
        engine.dispose()

    with pytest.raises(RuntimeError) as exc_info:
        command.downgrade(cfg, PM_OWNERSHIP_REVISION)
    assert "multi-currency data exists" in str(exc_info.value)

    # Removing non-INR data allows clean downgrade back to PM_OWNERSHIP_REVISION
    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            conn.execute(text("DELETE FROM transactions WHERE id = 501"))
    finally:
        engine.dispose()

    command.downgrade(cfg, PM_OWNERSHIP_REVISION)
    command.upgrade(cfg, "head")
    command.check(cfg)
