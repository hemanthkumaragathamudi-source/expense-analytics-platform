import pytest
from datetime import date
from decimal import Decimal
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session
from sqlalchemy.exc import OperationalError

from app.main import app
from app.models.models import User, Category, Budget, Transaction, CategoryType, TransactionType, PaymentMethod
from app.core.database import get_db
from app.api.deps import get_current_user
from app.core import security


@pytest.fixture
def test_user(db: Session) -> User:
    user = User(
        username="api_user",
        email="api_user@example.com",
        password_hash=security.get_password_hash("password123"),
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def other_user(db: Session) -> User:
    user = User(
        username="other_api_user",
        email="other@example.com",
        password_hash=security.get_password_hash("password123"),
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def client_with_db(db: Session, test_user: User):
    def override_get_db():
        yield db

    def override_get_current_user():
        return test_user

    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_current_user] = override_get_current_user
    yield TestClient(app)
    app.dependency_overrides.clear()


@pytest.fixture
def unauthenticated_client(db: Session):
    def override_get_db():
        yield db

    app.dependency_overrides[get_db] = override_get_db
    yield TestClient(app)
    app.dependency_overrides.clear()


# =============================================================================
# 1. Successful Authenticated Import & Structured Response
# =============================================================================

def test_api_import_success_authenticated(client_with_db: TestClient, db: Session, test_user: User):
    payload = {
        "default_currency": "INR",
        "categories": [
            {"name": "Groceries", "type": "EXPENSE"},
            {"name": "Salary", "type": "INCOME"},
        ],
        "budgets": [
            {"category_name": "Groceries", "amount": 500.00, "month": 10, "year": 2023},
        ],
        "transactions": [
            {
                "date": "2023-10-15",
                "amount": 75.50,
                "transaction_type": "EXPENSE",
                "category_name": "Groceries",
                "payment_method_name": "Card",
                "description": "Weekly shopping",
                "notes": "Organic produce",
            },
            {
                "date": "2023-10-01",
                "amount": 4500.00,
                "transaction_type": "INCOME",
                "category_name": "Salary",
                "description": "October salary",
            },
        ],
    }

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 200
    data = response.json()

    assert data["success"] is True
    assert "imported successfully" in data["message"]
    assert data["categories"]["created"] == 2
    assert data["budgets"]["created"] == 1
    assert data["transactions"]["created"] == 2
    assert data["warnings"] == []

    # Verify database persistence
    cats = db.query(Category).filter(Category.user_id == test_user.id).all()
    assert len(cats) == 2

    budget = db.query(Budget).filter(Budget.user_id == test_user.id).first()
    assert budget is not None
    assert budget.amount == 500.0

    txs = db.query(Transaction).filter(Transaction.user_id == test_user.id).all()
    assert len(txs) == 2


# =============================================================================
# 2. Unauthenticated Request Rejection
# =============================================================================

def test_api_import_unauthenticated_rejected(unauthenticated_client: TestClient):
    payload = {
        "default_currency": "INR",
        "categories": [{"name": "Food", "type": "EXPENSE"}],
        "transactions": [],
    }
    response = unauthenticated_client.post("/api/historical-data/import", json=payload)
    assert response.status_code == 401


# =============================================================================
# 3. Invalid and Unsupported Payloads
# =============================================================================

def test_api_import_rejects_unsupported_users_section(client_with_db: TestClient):
    payload = {
        "users": [{"username": "target_user", "email": "target@example.com"}],
        "categories": [],
        "transactions": [],
    }
    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 422
    assert "users" in response.text
    assert "unsupported" in response.text


def test_api_import_rejects_unsupported_payment_methods_section(client_with_db: TestClient):
    payload = {
        "payment_methods": [{"name": "CustomCrypto"}],
        "categories": [],
        "transactions": [],
    }
    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 422
    assert "payment_methods" in response.text
    assert "unsupported" in response.text


def test_api_import_rejects_unexpected_fields(client_with_db: TestClient):
    # Attempting to inject user_id or username
    payload = {
        "default_currency": "INR",
        "categories": [
            {"name": "Dining", "type": "EXPENSE", "user_id": 123},
        ],
    }
    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 422


def test_api_import_rejects_zero_or_negative_amounts(client_with_db: TestClient):
    # 0.004 rounds to 0.00, which must be rejected
    payload = {
        "transactions": [
            {
                "date": "2023-10-15",
                "amount": 0.004,
                "category_name": "Groceries",
            }
        ]
    }
    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 422


# =============================================================================
# 4. Cross-User Data Isolation
# =============================================================================

def test_api_import_cross_user_isolation(
    unauthenticated_client: TestClient,
    db: Session,
    test_user: User,
    other_user: User,
):
    # Generate real JWT tokens for both users
    token1 = security.create_access_token(test_user.id)
    token2 = security.create_access_token(other_user.id)

    payload = {
        "default_currency": "INR",
        "categories": [{"name": "PrivateNotes", "type": "EXPENSE"}],
        "transactions": [
            {
                "date": "2023-10-15",
                "amount": 100.00,
                "category_name": "PrivateNotes",
                "description": "User1 confidential purchase",
            }
        ],
    }

    # User 1 imports
    res1 = unauthenticated_client.post(
        "/api/historical-data/import",
        json=payload,
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert res1.status_code == 200

    # User 2 imports their own transactions with the same category name
    res2 = unauthenticated_client.post(
        "/api/historical-data/import",
        json={
            "default_currency": "INR",
            "categories": [{"name": "PrivateNotes", "type": "EXPENSE"}],
            "transactions": [
                {
                    "date": "2023-10-15",
                    "amount": 200.00,
                    "category_name": "PrivateNotes",
                    "description": "User2 purchase",
                }
            ],
        },
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert res2.status_code == 200

    # Check isolation in database
    u1_txs = db.query(Transaction).filter(Transaction.user_id == test_user.id).all()
    u2_txs = db.query(Transaction).filter(Transaction.user_id == other_user.id).all()

    assert len(u1_txs) == 1
    assert u1_txs[0].amount == 100.0
    assert u1_txs[0].description == "User1 confidential purchase"

    assert len(u2_txs) == 1
    assert u2_txs[0].amount == 200.0
    assert u2_txs[0].description == "User2 purchase"


# =============================================================================
# 5. Duplicate Imports
# =============================================================================

def test_api_import_exact_reimport_idempotent(client_with_db: TestClient):
    payload = {
        "default_currency": "INR",
        "categories": [{"name": "Utilities", "type": "EXPENSE"}],
        "budgets": [{"category_name": "Utilities", "amount": 150.00, "month": 11, "year": 2023}],
        "transactions": [
            {
                "date": "2023-11-05",
                "amount": 75.00,
                "category_name": "Utilities",
                "description": "Water bill",
            }
        ],
    }

    # First import
    res1 = client_with_db.post("/api/historical-data/import", json=payload)
    assert res1.status_code == 200
    d1 = res1.json()
    assert d1["categories"]["created"] == 1
    assert d1["budgets"]["created"] == 1
    assert d1["transactions"]["created"] == 1

    # Exact duplicate import
    res2 = client_with_db.post("/api/historical-data/import", json=payload)
    assert res2.status_code == 200
    d2 = res2.json()
    assert d2["categories"]["created"] == 0
    assert d2["categories"]["skipped"] == 1
    assert d2["budgets"]["created"] == 0
    assert d2["budgets"]["skipped"] == 1
    assert d2["transactions"]["created"] == 0
    assert d2["transactions"]["skipped"] == 1


# =============================================================================
# 6. Category and Budget Handling
# =============================================================================

def test_api_import_dual_type_category_and_budget(client_with_db: TestClient, db: Session, test_user: User):
    payload = {
        "default_currency": "INR",
        "categories": [
            {"name": "Gifts", "type": "EXPENSE"},
            {"name": "Gifts", "type": "INCOME"},
        ],
        "budgets": [
            {"category_name": "Gifts", "amount": 250.00, "month": 12, "year": 2023},
        ],
        "transactions": [
            {
                "date": "2023-12-25",
                "amount": 50.00,
                "transaction_type": "EXPENSE",
                "category_name": "Gifts",
                "description": "Holiday presents",
            },
            {
                "date": "2023-12-26",
                "amount": 100.00,
                "transaction_type": "INCOME",
                "category_name": "Gifts",
                "description": "Cash gift received",
            },
        ],
    }

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 200
    data = response.json()

    assert data["categories"]["created"] == 2
    assert data["budgets"]["created"] == 1
    assert data["transactions"]["created"] == 2

    # Verify both categories exist with same name and different types
    expense_cat = db.query(Category).filter(
        Category.user_id == test_user.id, Category.name == "Gifts", Category.type == CategoryType.EXPENSE
    ).first()
    income_cat = db.query(Category).filter(
        Category.user_id == test_user.id, Category.name == "Gifts", Category.type == CategoryType.INCOME
    ).first()

    assert expense_cat is not None
    assert income_cat is not None
    assert expense_cat.id != income_cat.id


# =============================================================================
# 7. Payment-Method Warnings
# =============================================================================

def test_api_import_payment_method_warnings(client_with_db: TestClient):
    payload = {
        "default_currency": "INR",
        "transactions": [
            {
                "date": "2023-10-15",
                "amount": 25.00,
                "category_name": "Books",
                "payment_method_name": "BitcoinPayment",
                "description": "Novel",
            }
        ]
    }

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 200
    data = response.json()

    assert data["transactions"]["created"] == 1
    assert len(data["warnings"]) == 1
    assert "BitcoinPayment" in data["warnings"][0]


def test_api_import_payment_method_ownership_resolution(
    client_with_db: TestClient, db: Session, test_user: User, other_user: User
):
    own_pm = PaymentMethod(user_id=test_user.id, name="My Private Wallet")
    other_pm = PaymentMethod(user_id=other_user.id, name="Other Secret Wallet")
    db.add_all([own_pm, other_pm])
    db.commit()
    db.refresh(own_pm)
    db.refresh(other_pm)

    card_pm = db.query(PaymentMethod).filter(
        PaymentMethod.name == "Card", PaymentMethod.user_id.is_(None)
    ).first()
    assert card_pm is not None

    payload = {
        "default_currency": "INR",
        "transactions": [
            {
                "date": "2023-10-15",
                "amount": 10.00,
                "category_name": "Dining",
                "payment_method_name": "card",
                "description": "Shared card",
            },
            {
                "date": "2023-10-16",
                "amount": 20.00,
                "category_name": "Dining",
                "payment_method_name": "my private wallet",
                "description": "Own wallet",
            },
            {
                "date": "2023-10-17",
                "amount": 30.00,
                "category_name": "Dining",
                "payment_method_name": "Other Secret Wallet",
                "description": "Should not match other user",
            },
        ]
    }

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 200
    data = response.json()
    assert data["transactions"]["created"] == 3
    assert len(data["warnings"]) == 1
    assert "Other Secret Wallet" in data["warnings"][0]

    txs = (
        db.query(Transaction)
        .filter(Transaction.user_id == test_user.id)
        .order_by(Transaction.date.asc())
        .all()
    )
    assert [t.payment_method_id for t in txs] == [card_pm.id, own_pm.id, None]


# =============================================================================
# 8. Atomic Rollback on Failure
# =============================================================================

def test_api_import_atomic_rollback(client_with_db: TestClient, monkeypatch, db: Session):
    initial_cat_count = db.query(Category).count()
    initial_tx_count = db.query(Transaction).count()

    payload = {
        "default_currency": "INR",
        "categories": [{"name": "RollbackTestCat", "type": "EXPENSE"}],
        "transactions": [
            {
                "date": "2023-10-15",
                "amount": 50.00,
                "category_name": "RollbackTestCat",
                "description": "Should be rolled back",
            }
        ],
    }

    # Simulate commit failure
    def failing_commit():
        raise OperationalError("Simulated disk error during commit", params=None, orig=Exception("Disk error"))

    monkeypatch.setattr(db, "commit", failing_commit)

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 500
    data = response.json()
    assert "All changes have been rolled back" in data["detail"]
    assert "Simulated disk error" not in data["detail"]

    # Verify zero persistence
    assert db.query(Category).count() == initial_cat_count
    assert db.query(Transaction).count() == initial_tx_count


# =============================================================================
# 9. SQLite Busy / Locked Response (HTTP 409)
# =============================================================================

@pytest.mark.sqlite_only
def test_api_import_sqlite_busy_locked_409(client_with_db: TestClient, monkeypatch):
    from sqlalchemy.orm import Session as SASession

    def failing_execute(self, *args, **kwargs):
        raise OperationalError("database is locked", params=None, orig=Exception("database is locked"))

    monkeypatch.setattr(SASession, "execute", failing_execute)

    payload = {
        "default_currency": "INR",
        "categories": [{"name": "Coffee", "type": "EXPENSE"}],
    }

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 409
    data = response.json()
    assert "Database is busy" in data["detail"]


# =============================================================================
# 10. Real Authentication Dependency Combined with BEGIN IMMEDIATE
# =============================================================================

def test_api_real_auth_dependency_combined_with_begin_immediate(
    unauthenticated_client: TestClient,
    test_user: User,
    db: Session,
):
    """
    Verify that real JWT authentication (which executes db.query(User) inside get_current_user)
    combines seamlessly with BEGIN IMMEDIATE in the service without InvalidRequestError.
    """
    token = security.create_access_token(test_user.id)

    payload = {
        "default_currency": "INR",
        "categories": [{"name": "Gym", "type": "EXPENSE"}],
        "transactions": [
            {
                "date": "2023-10-01",
                "amount": 40.00,
                "category_name": "Gym",
                "payment_method_name": "Card",
                "description": "Monthly gym membership",
            }
        ],
    }

    response = unauthenticated_client.post(
        "/api/historical-data/import",
        json=payload,
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["success"] is True
    assert data["categories"]["created"] == 1
    assert data["transactions"]["created"] == 1

    tx = db.query(Transaction).filter(Transaction.user_id == test_user.id, Transaction.description == "Monthly gym membership").first()
    assert tx is not None
    assert tx.amount == 40.0


# =============================================================================
# 11. Multi-Currency Import API Tests
# =============================================================================


def test_api_import_rejects_missing_currency_without_confirmation(client_with_db: TestClient):
    payload = {
        "categories": [{"name": "Dining", "type": "EXPENSE"}],
        "transactions": [
            {
                "date": "2024-01-10",
                "amount": 25.00,
                "category_name": "Dining",
                "description": "No currency provided",
            }
        ],
    }
    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 422
    assert "Missing currency" in response.json()["detail"]


def test_api_import_mixed_currencies_and_display_currency_confirmation(
    client_with_db: TestClient, db: Session, test_user: User
):
    test_user.display_currency = "EUR"
    db.commit()

    payload = {
        "use_display_currency_for_missing": True,
        "categories": [{"name": "Travel", "type": "EXPENSE"}],
        "budgets": [
            {"category_name": "Travel", "amount": 500.00, "month": 1, "year": 2024}
        ],
        "transactions": [
            {
                "date": "2024-01-05",
                "amount": 120.00,
                "category_name": "Travel",
                "description": "Train ticket",
            },
            {
                "date": "2024-01-06",
                "amount": 80.00,
                "currency": "USD",
                "category_name": "Travel",
                "description": "Hotel",
            },
        ],
    }

    response = client_with_db.post("/api/historical-data/import", json=payload)
    assert response.status_code == 200
    data = response.json()
    assert data["budgets"]["created"] == 1
    assert data["transactions"]["created"] == 2

    budget = db.query(Budget).filter(Budget.user_id == test_user.id).one()
    assert budget.currency == "EUR"
    tx_currencies = [
        t.currency
        for t in db.query(Transaction)
        .filter(Transaction.user_id == test_user.id)
        .order_by(Transaction.date.asc())
        .all()
    ]
    assert tx_currencies == ["EUR", "USD"]

