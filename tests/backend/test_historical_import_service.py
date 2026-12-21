import pytest
from datetime import date
from decimal import Decimal
import threading
from pydantic import ValidationError
from fastapi import HTTPException
from sqlalchemy import create_engine
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.exc import OperationalError, IntegrityError
from sqlalchemy.orm import Query

from app.models.models import (
    Base,
    User,
    Category,
    Budget,
    Transaction,
    CategoryType,
    TransactionType,
    PaymentMethod,
)
from app.schemas.historical_import import (
    HistoricalImportRequest,
    ImportCategoryItem,
    ImportBudgetItem,
    ImportTransactionItem,
)
from app.services.historical_import_service import import_historical_data


@pytest.fixture
def test_user(db: Session) -> User:
    user = User(
        username="import_user",
        email="import_user@example.com",
        password_hash="fake_hash",
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def another_user(db: Session) -> User:
    user = User(
        username="another_user",
        email="another@example.com",
        password_hash="fake_hash",
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


# =============================================================================
# 1. Decimal Validation & Quantization Tests
# =============================================================================

@pytest.mark.parametrize(
    "raw_amount, expected_decimal, should_pass",
    [
        ("0.004", None, False),                      # rounds to 0.00 -> explicitly rejected
        ("0.005", Decimal("0.01"), True),             # rounds to 0.01 -> accepted
        ("0.01", Decimal("0.01"), True),              # minimum valid cent -> accepted
        ("1.005", Decimal("1.01"), True),             # rounds half up -> accepted
        ("999999.99", Decimal("999999.99"), True),   # valid large value -> accepted
        ("-0.01", None, False),                      # negative -> rejected
        ("0.00", None, False),                       # zero -> rejected
    ],
)
def test_decimal_validation_amounts_transaction(raw_amount, expected_decimal, should_pass):
    payload = {
        "date": "2023-11-01",
        "amount": raw_amount,
        "category_name": "Groceries",
    }
    if should_pass:
        item = ImportTransactionItem.model_validate(payload)
        assert item.amount == expected_decimal
    else:
        with pytest.raises(ValidationError):
            ImportTransactionItem.model_validate(payload)


@pytest.mark.parametrize(
    "raw_amount, expected_decimal, should_pass",
    [
        ("0.004", None, False),
        ("0.005", Decimal("0.01"), True),
        ("0.01", Decimal("0.01"), True),
        ("1.005", Decimal("1.01"), True),
        ("999999.99", Decimal("999999.99"), True),
        ("-10.00", None, False),
        ("0.00", None, False),
    ],
)
def test_decimal_validation_amounts_budget(raw_amount, expected_decimal, should_pass):
    payload = {
        "category_name": "Groceries",
        "amount": raw_amount,
        "month": 5,
        "year": 2024,
    }
    if should_pass:
        item = ImportBudgetItem.model_validate(payload)
        assert item.amount == expected_decimal
    else:
        with pytest.raises(ValidationError):
            ImportBudgetItem.model_validate(payload)


# =============================================================================
# 2. Category Identity, Resolution, and Immediate Map Updates
# =============================================================================

def test_category_resolution_supports_identical_names_with_different_types(db: Session, test_user: User):
    # Both "Refund" (EXPENSE) and "Refund" (INCOME) in the same import
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[
            ImportCategoryItem(name="Refund", type=CategoryType.EXPENSE),
            ImportCategoryItem(name="Refund", type=CategoryType.INCOME),
        ],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 1),
                amount=Decimal("25.00"),
                transaction_type=TransactionType.EXPENSE,
                category_name="Refund",
                description="Returned item fee",
            ),
            ImportTransactionItem(
                date=date(2023, 10, 2),
                amount=Decimal("150.00"),
                transaction_type=TransactionType.INCOME,
                category_name="Refund",
                description="Vendor reimbursement",
            ),
        ],
    )

    response = import_historical_data(db, test_user, request)
    assert response.success is True
    # Both categories created because they have different types
    assert response.categories.created == 2
    assert response.transactions.created == 2

    # Verify both exist in DB
    expense_cat = db.query(Category).filter(
        Category.user_id == test_user.id,
        Category.name == "Refund",
        Category.type == CategoryType.EXPENSE,
    ).first()
    income_cat = db.query(Category).filter(
        Category.user_id == test_user.id,
        Category.name == "Refund",
        Category.type == CategoryType.INCOME,
    ).first()

    assert expense_cat is not None
    assert income_cat is not None
    assert expense_cat.id != income_cat.id

    # Verify transactions are mapped to the correct category type
    expense_tx = db.query(Transaction).filter(Transaction.description == "Returned item fee").first()
    income_tx = db.query(Transaction).filter(Transaction.description == "Vendor reimbursement").first()

    assert expense_tx.category_id == expense_cat.id
    assert income_tx.category_id == income_cat.id


def test_category_resolution_prevents_duplicate_creation_on_repeated_declarations(db: Session, test_user: User):
    # Repeated identical category declarations within a single import
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[
            ImportCategoryItem(name="Travel", type=CategoryType.EXPENSE),
            ImportCategoryItem(name="Travel", type=CategoryType.EXPENSE),  # Exact duplicate
            ImportCategoryItem(name="TRAVEL ", type=CategoryType.EXPENSE), # Whitespace / case variant
        ],
    )

    response = import_historical_data(db, test_user, request)
    assert response.success is True
    assert response.categories.created == 1
    assert response.categories.skipped == 2

    cats = db.query(Category).filter(Category.user_id == test_user.id, Category.name == "Travel").all()
    assert len(cats) == 1


# =============================================================================
# 3. Duplicate Fingerprint Policy Tests (Payment Method & Notes)
# =============================================================================

def test_transactions_differing_only_in_payment_method_are_not_discarded(db: Session, test_user: User):
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[ImportCategoryItem(name="Transport", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 10),
                amount=Decimal("15.00"),
                category_name="Transport",
                payment_method_name="Cash",
                description="Metro ticket",
            ),
            ImportTransactionItem(
                date=date(2023, 10, 10),
                amount=Decimal("15.00"),
                category_name="Transport",
                payment_method_name="Card",
                description="Metro ticket",
            ),
        ],
    )

    response = import_historical_data(db, test_user, request)
    assert response.success is True
    # Both transactions are distinct and preserved
    assert response.transactions.created == 2
    assert response.transactions.skipped == 0
    assert db.query(Transaction).filter(Transaction.user_id == test_user.id).count() == 2


def test_transactions_differing_only_in_notes_are_not_discarded(db: Session, test_user: User):
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[ImportCategoryItem(name="Lunch", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 10),
                amount=Decimal("20.00"),
                category_name="Lunch",
                payment_method_name="Card",
                description="Sandwich",
                notes="Morning meeting lunch",
            ),
            ImportTransactionItem(
                date=date(2023, 10, 10),
                amount=Decimal("20.00"),
                category_name="Lunch",
                payment_method_name="Card",
                description="Sandwich",
                notes="Afternoon client lunch",
            ),
        ],
    )

    response = import_historical_data(db, test_user, request)
    assert response.success is True
    assert response.transactions.created == 2
    assert response.transactions.skipped == 0
    assert db.query(Transaction).filter(Transaction.user_id == test_user.id).count() == 2


def test_transactions_identical_in_all_attributes_are_detected_as_duplicates(db: Session, test_user: User):
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[ImportCategoryItem(name="Utilities", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 1),
                amount=Decimal("75.00"),
                category_name="Utilities",
                payment_method_name="Bank Transfer",
                description="Electric Bill",
                notes="October 2023",
            ),
        ],
    )

    resp1 = import_historical_data(db, test_user, request)
    assert resp1.transactions.created == 1
    assert resp1.transactions.skipped == 0

    resp2 = import_historical_data(db, test_user, request)
    assert resp2.transactions.created == 0
    assert resp2.transactions.skipped == 1


# =============================================================================
# 4. Concurrency & Independent Session Race Condition Test
# =============================================================================

def test_concurrent_imports_with_independent_sessions(tmp_path):
    """
    Test that two concurrent import attempts using independent database sessions
    and separate connection threads cannot silently permit duplicate transactions.
    """
    db_file = tmp_path / "concurrent_test.db"
    file_engine = create_engine(
        f"sqlite:///{db_file}",
        connect_args={"timeout": 10},
    )
    Base.metadata.create_all(bind=file_engine)
    FileSessionLocal = sessionmaker(bind=file_engine)

    init_session = FileSessionLocal()
    init_user = User(
        username="concurrent_user",
        email="concurrent@example.com",
        password_hash="fake_hash",
    )
    init_session.add(init_user)
    # Add standard payment method
    init_session.add(PaymentMethod(name="Card"))
    init_session.commit()
    user_id = init_user.id
    init_session.close()

    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[ImportCategoryItem(name="Subscriptions", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 5),
                amount=Decimal("14.99"),
                category_name="Subscriptions",
                payment_method_name="Card",
                description="Music Streaming",
            ),
            ImportTransactionItem(
                date=date(2023, 10, 5),
                amount=Decimal("9.99"),
                category_name="Subscriptions",
                payment_method_name="Card",
                description="Cloud Storage",
            ),
        ],
    )

    results = []
    errors = []

    def run_import():
        session = FileSessionLocal()
        try:
            user = session.query(User).filter(User.id == user_id).first()
            resp = import_historical_data(session, user, request)
            results.append(resp)
        except HTTPException as he:
            errors.append(he)
        except Exception as e:
            errors.append(e)
        finally:
            session.close()

    thread1 = threading.Thread(target=run_import)
    thread2 = threading.Thread(target=run_import)

    thread1.start()
    thread2.start()
    thread1.join()
    thread2.join()

    # Verify duplicate detection behavior under concurrency:
    # Exactly 2 transactions must be persisted in the database; zero duplicates allowed.
    check_session = FileSessionLocal()
    total_tx_in_db = check_session.query(Transaction).filter(Transaction.user_id == user_id).count()
    check_session.close()
    file_engine.dispose()

    assert total_tx_in_db == 2
    assert len(results) == 2
    # One thread creates 2, other thread detects duplicates and skips 2
    total_created = sum(r.transactions.created for r in results)
    total_skipped = sum(r.transactions.skipped for r in results)
    assert total_created == 2
    assert total_skipped == 2


# =============================================================================
# 5. Non-SQLite Row Lock Failure Test
# =============================================================================

def test_non_sqlite_row_lock_failure_aborts_explicitly(monkeypatch, db: Session, test_user: User):
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[ImportCategoryItem(name="Health", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 1),
                amount=Decimal("30.00"),
                category_name="Health",
                description="Vitamins",
            ),
        ],
    )

    monkeypatch.setattr(db.bind.dialect, "name", "postgresql")

    def failing_with_for_update(self):
        raise OperationalError("Simulated row deadlock", params=None, orig=Exception("Deadlock"))

    monkeypatch.setattr(Query, "with_for_update", failing_with_for_update)

    with pytest.raises(HTTPException) as exc_info:
        import_historical_data(db, test_user, request)

    # Must fail explicitly with 500 and not continue with a broken session
    assert exc_info.value.status_code == 500
    assert "Failed to acquire concurrency lock" in exc_info.value.detail


# =============================================================================
# 6. Commit Rollback Test
# =============================================================================

def test_service_atomic_rollback_on_commit_failure(monkeypatch, db: Session, test_user: User):
    request = HistoricalImportRequest(
        default_currency="INR",
        categories=[ImportCategoryItem(name="CommitRollbackCat", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2023, 10, 1),
                amount=Decimal("15.00"),
                category_name="CommitRollbackCat",
                description="Valid tx before commit fail",
            ),
        ],
    )

    initial_cat_count = db.query(Category).count()
    initial_tx_count = db.query(Transaction).count()

    def failing_commit():
        raise OperationalError("Simulated commit disk I/O failure", params=None, orig=Exception("Disk full"))

    monkeypatch.setattr(db, "commit", failing_commit)

    with pytest.raises(HTTPException) as exc_info:
        import_historical_data(db, test_user, request)

    assert exc_info.value.status_code == 500
    assert "All changes have been rolled back" in exc_info.value.detail
    # Must NOT expose raw database exception strings
    assert "Simulated commit disk I/O failure" not in exc_info.value.detail

    # Verify complete rollback: zero categories or transactions were retained in DB
    assert db.query(Category).count() == initial_cat_count
    assert db.query(Transaction).count() == initial_tx_count


# =============================================================================
# 7. Multi-Currency Import & Duplicate Fingerprint Tests
# =============================================================================


def test_import_rejects_missing_currency_without_confirmation(db: Session, test_user: User):
    test_user.display_currency = "USD"
    db.commit()

    request = HistoricalImportRequest(
        categories=[ImportCategoryItem(name="Travel", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2024, 1, 15),
                amount=Decimal("45.00"),
                category_name="Travel",
                description="Airport cab",
            )
        ],
    )

    with pytest.raises(HTTPException) as exc_info:
        import_historical_data(db, test_user, request)

    assert exc_info.value.status_code == 422
    assert "Missing currency" in exc_info.value.detail
    assert db.query(Category).filter(Category.user_id == test_user.id).count() == 0
    assert db.query(Transaction).filter(Transaction.user_id == test_user.id).count() == 0


def test_import_uses_display_currency_when_explicitly_confirmed(db: Session, test_user: User):
    test_user.display_currency = "USD"
    db.commit()

    request = HistoricalImportRequest(
        use_display_currency_for_missing=True,
        categories=[ImportCategoryItem(name="Food", type=CategoryType.EXPENSE)],
        budgets=[
            ImportBudgetItem(category_name="Food", amount=Decimal("300.00"), month=1, year=2024),
        ],
        transactions=[
            ImportTransactionItem(
                date=date(2024, 1, 15),
                amount=Decimal("25.00"),
                category_name="Food",
                description="Dinner",
            ),
            ImportTransactionItem(
                date=date(2024, 1, 16),
                amount=Decimal("1200.00"),
                currency="INR",
                category_name="Food",
                description="Local snacks",
            ),
        ],
    )

    resp = import_historical_data(db, test_user, request)
    assert resp.budgets.created == 1
    assert resp.transactions.created == 2

    budget = db.query(Budget).filter(Budget.user_id == test_user.id).one()
    assert budget.currency == "USD"

    txs = (
        db.query(Transaction)
        .filter(Transaction.user_id == test_user.id)
        .order_by(Transaction.date.asc())
        .all()
    )
    assert [(t.currency, t.amount) for t in txs] == [
        ("USD", Decimal("25.00")),
        ("INR", Decimal("1200.00")),
    ]


def test_transactions_differing_only_in_currency_are_not_discarded(db: Session, test_user: User):
    request = HistoricalImportRequest(
        categories=[ImportCategoryItem(name="Coffee", type=CategoryType.EXPENSE)],
        transactions=[
            ImportTransactionItem(
                date=date(2024, 2, 1),
                amount=Decimal("15.00"),
                currency="USD",
                category_name="Coffee",
                description="Cafe",
            ),
            ImportTransactionItem(
                date=date(2024, 2, 1),
                amount=Decimal("15.00"),
                currency="EUR",
                category_name="Coffee",
                description="Cafe",
            ),
        ],
    )

    resp = import_historical_data(db, test_user, request)
    assert resp.transactions.created == 2
    assert resp.transactions.skipped == 0


def test_import_rejects_zero_decimal_currency_sub_unit_amount():
    with pytest.raises(ValidationError) as exc_info:
        ImportTransactionItem(
            date=date(2024, 2, 1),
            amount=Decimal("0.40"),
            currency="JPY",
            category_name="Tea",
            description="Sub-yen fee",
        )

    assert "positive after rounding" in str(exc_info.value)
