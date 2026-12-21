import pytest
from datetime import date
from fastapi.testclient import TestClient
from app.main import app
from app.models.models import User, Category, PaymentMethod, Transaction, CategoryType, TransactionType
from app.core.database import Base

from app.core.database import get_db
from app.api.deps import get_current_user

@pytest.fixture(scope="function")
def test_user(db):
    user = User(username="testuser", email="test@example.com", password_hash="hash")
    db.add(user)
    db.commit()
    db.refresh(user)
    return user

@pytest.fixture(scope="function")
def client_with_db(db, test_user):
    def override_get_db():
        yield db
    def override_get_current_user():
        return test_user
    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_current_user] = override_get_current_user
    yield TestClient(app)
    app.dependency_overrides.clear()

@pytest.fixture(scope="function")
def setup_data(db, test_user):
    category = Category(user_id=test_user.id, name="Food", type=CategoryType.EXPENSE)
    db.add(category)
    db.commit()
    db.refresh(category)

    payment_method = db.query(PaymentMethod).first()

    return {
        "user_id": test_user.id,
        "category_id": category.id,
        "payment_method_id": payment_method.id
    }

def test_create_transaction(client_with_db, setup_data):
    response = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "payment_method_id": setup_data["payment_method_id"],
        "amount": 100.5,
        "date": "2023-10-01",
        "description": "Lunch",
        "transaction_type": "EXPENSE"
    })
    assert response.status_code == 201
    data = response.json()
    assert data["amount"] == 100.5
    assert data["description"] == "Lunch"
    assert data["transaction_type"] == "EXPENSE"
    assert "id" in data

def test_get_transaction(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE"
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.get(f"/api/transactions/{tx_id}")
    assert response.status_code == 200
    data = response.json()
    assert data["id"] == tx_id
    assert data["amount"] == 50.0

def test_get_transaction_not_found(client_with_db):
    response = client_with_db.get("/api/transactions/9999")
    assert response.status_code == 404

def test_update_transaction(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE"
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "amount": 75.0,
        "description": "Dinner"
    })
    assert response.status_code == 200
    data = response.json()
    assert data["amount"] == 75.0
    assert data["description"] == "Dinner"

def test_delete_transaction(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE"
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.delete(f"/api/transactions/{tx_id}")
    assert response.status_code == 204

    response_get = client_with_db.get(f"/api/transactions/{tx_id}")
    assert response_get.status_code == 404

def test_create_transaction_invalid_amount(client_with_db, setup_data):
    response = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": -10.0,
        "date": "2023-10-01",
        "transaction_type": "EXPENSE"
    })
    assert response.status_code == 422  # Pydantic validation error

def test_create_transaction_invalid_user(client_with_db, setup_data):
    response = client_with_db.post("/api/transactions/", json={
        "user_id": 9999,
        "category_id": setup_data["category_id"],
        "amount": 10.0,
        "date": "2023-10-01",
        "transaction_type": "EXPENSE"
    })
    assert response.status_code == 403
    assert response.json()["detail"] == "Not authorized to create transaction for another user"

def test_list_transactions(client_with_db, setup_data):
    # Create some transactions
    client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 10.0,
        "date": "2023-10-01",
        "transaction_type": "EXPENSE"
    })
    client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 20.0,
        "date": "2023-10-05",
        "transaction_type": "INCOME"
    })

    # List all
    response = client_with_db.get("/api/transactions/")
    assert response.status_code == 200
    assert len(response.json()) >= 2

    # Filter by user_id
    response = client_with_db.get(f"/api/transactions/?user_id={setup_data['user_id']}")
    assert response.status_code == 200
    assert len(response.json()) >= 2

    # Filter by type
    response = client_with_db.get("/api/transactions/?transaction_type=INCOME")
    assert response.status_code == 200
    assert all(tx["transaction_type"] == "INCOME" for tx in response.json())

    # Filter by date range
    response = client_with_db.get("/api/transactions/?start_date=2023-10-02&end_date=2023-10-10")
    assert response.status_code == 200
    assert len(response.json()) >= 1
    assert response.json()[0]["amount"] == 20.0  # The one on 2023-10-05

    # Check ordering (date desc)
    response = client_with_db.get(f"/api/transactions/?user_id={setup_data['user_id']}")
    dates = [tx["date"] for tx in response.json()]
    # Assuming only the two we added
    assert dates[0] >= dates[1]

def test_update_transaction_invalid_category(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE"
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "category_id": 9999
    })
    assert response.status_code == 404
    assert response.json()["detail"] == "Category not found"


def test_update_transaction_with_valid_date(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE",
        "description": "Lunch",
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "date": "2023-10-15",
        "amount": 75.5,
        "description": "Updated Lunch",
    })
    assert response.status_code == 200
    data = response.json()
    assert data["date"] == "2023-10-15"
    assert data["amount"] == 75.5
    assert data["description"] == "Updated Lunch"


def test_update_transaction_without_date_preserves_existing_date(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 40.0,
        "date": "2023-10-05",
        "transaction_type": "EXPENSE",
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "amount": 60.0,
    })
    assert response.status_code == 200
    data = response.json()
    assert data["date"] == "2023-10-05"
    assert data["amount"] == 60.0


def test_update_transaction_other_fields(client_with_db, db, setup_data):
    income_cat = Category(user_id=setup_data["user_id"], name="Salary", type=CategoryType.INCOME)
    other_pm = PaymentMethod(name="Updated PM")
    db.add_all([income_cat, other_pm])
    db.commit()
    db.refresh(income_cat)
    db.refresh(other_pm)

    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "payment_method_id": setup_data["payment_method_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE",
        "notes": "Old note",
    })
    tx_id = create_resp.json()["id"]

    response = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "category_id": income_cat.id,
        "payment_method_id": other_pm.id,
        "transaction_type": "INCOME",
        "notes": "Updated note",
    })
    assert response.status_code == 200
    data = response.json()
    assert data["category_id"] == income_cat.id
    assert data["payment_method_id"] == other_pm.id
    assert data["transaction_type"] == "INCOME"
    assert data["notes"] == "Updated note"
    assert data["date"] == "2023-10-02"


def test_update_transaction_invalid_date_rejected(client_with_db, setup_data):
    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE",
    })
    tx_id = create_resp.json()["id"]

    for invalid_date in ["not-a-date", "2023-02-30"]:
        response = client_with_db.put(f"/api/transactions/{tx_id}", json={
            "date": invalid_date,
        })
        assert response.status_code == 422


def test_update_transaction_user_isolation(client_with_db, db, setup_data):
    other_user = User(username="other_tx_user", email="other_tx@example.com", password_hash="hash")
    db.add(other_user)
    db.commit()
    db.refresh(other_user)

    other_cat = Category(user_id=other_user.id, name="Other Food", type=CategoryType.EXPENSE)
    db.add(other_cat)
    db.commit()
    db.refresh(other_cat)

    other_tx = Transaction(
        user_id=other_user.id,
        category_id=other_cat.id,
        amount=99.0,
        date=date(2023, 10, 1),
        transaction_type=TransactionType.EXPENSE,
        description="Private other user tx",
    )
    db.add(other_tx)
    db.commit()
    db.refresh(other_tx)

    response = client_with_db.put(f"/api/transactions/{other_tx.id}", json={
        "amount": 1.0,
        "description": "Hijacked",
    })
    assert response.status_code == 404
    db.refresh(other_tx)
    assert other_tx.amount == 99.0
    assert other_tx.description == "Private other user tx"


def test_create_transaction_rejects_other_users_and_nonexistent_category(client_with_db, db, setup_data):
    other_user = User(username="cat_owner_b", email="cat_owner_b@example.com", password_hash="hash")
    db.add(other_user)
    db.commit()
    db.refresh(other_user)

    other_cat = Category(user_id=other_user.id, name="Secret B Category", type=CategoryType.EXPENSE)
    orphan_global_cat = Category(user_id=None, name="Unsupported Global", type=CategoryType.EXPENSE)
    db.add_all([other_cat, orphan_global_cat])
    db.commit()
    db.refresh(other_cat)
    db.refresh(orphan_global_cat)

    initial_count = db.query(Transaction).count()

    resp_other = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": other_cat.id,
        "amount": 25.0,
        "date": "2023-10-05",
        "transaction_type": "EXPENSE",
    })
    resp_missing = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": 999999,
        "amount": 25.0,
        "date": "2023-10-05",
        "transaction_type": "EXPENSE",
    })
    resp_global = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": orphan_global_cat.id,
        "amount": 25.0,
        "date": "2023-10-05",
        "transaction_type": "EXPENSE",
    })

    # Other user's category and nonexistent category must return identical 404 response
    assert resp_other.status_code == 404
    assert resp_missing.status_code == 404
    assert resp_global.status_code == 404
    assert resp_other.json() == resp_missing.json() == resp_global.json() == {"detail": "Category not found"}
    assert "Secret B Category" not in resp_other.text
    assert db.query(Transaction).count() == initial_count


def test_update_transaction_rejects_other_users_category_without_mutation(client_with_db, db, setup_data):
    other_user = User(username="cat_owner_c", email="cat_owner_c@example.com", password_hash="hash")
    db.add(other_user)
    db.commit()
    db.refresh(other_user)

    other_cat = Category(user_id=other_user.id, name="Private C Category", type=CategoryType.EXPENSE)
    db.add(other_cat)
    db.commit()
    db.refresh(other_cat)

    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 50.0,
        "date": "2023-10-02",
        "transaction_type": "EXPENSE",
        "description": "Original Desc",
        "notes": "Original Note",
    })
    assert create_resp.status_code == 201
    tx_id = create_resp.json()["id"]

    # Reject reassigning to another user's category alongside other field updates
    reject_resp = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "category_id": other_cat.id,
        "amount": 999.0,
        "description": "Tampered Desc",
        "notes": "Tampered Note",
    })
    assert reject_resp.status_code == 404
    assert reject_resp.json() == {"detail": "Category not found"}
    assert "Private C Category" not in reject_resp.text

    # Reject explicit null category_id cleanly
    null_resp = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "category_id": None,
        "amount": 888.0,
    })
    assert null_resp.status_code == 422

    # Confirm existing record remains completely unchanged
    db.expire_all()
    saved_tx = db.query(Transaction).filter(Transaction.id == tx_id).first()
    assert saved_tx is not None
    assert saved_tx.category_id == setup_data["category_id"]
    assert saved_tx.amount == 50.0
    assert saved_tx.description == "Original Desc"
    assert saved_tx.notes == "Original Note"


def test_update_transaction_to_another_owned_category_succeeds(client_with_db, db, setup_data):
    second_owned_cat = Category(
        user_id=setup_data["user_id"],
        name="Transport",
        type=CategoryType.EXPENSE,
    )
    db.add(second_owned_cat)
    db.commit()
    db.refresh(second_owned_cat)

    create_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": 35.0,
        "date": "2023-10-03",
        "transaction_type": "EXPENSE",
        "description": "Cab",
    })
    assert create_resp.status_code == 201
    tx_id = create_resp.json()["id"]

    update_resp = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "category_id": second_owned_cat.id,
    })
    assert update_resp.status_code == 200
    assert update_resp.json()["category_id"] == second_owned_cat.id
    assert update_resp.json()["description"] == "Cab"


def test_transaction_payment_method_ownership_enforcement(client_with_db, db, setup_data):
    other_user = User(username="pm_owner_other", email="pm_owner_other@example.com", password_hash="hash")
    db.add(other_user)
    db.commit()
    db.refresh(other_user)

    owned_pm = PaymentMethod(user_id=setup_data["user_id"], name="User Owned Wallet")
    other_pm = PaymentMethod(user_id=other_user.id, name="Other User Private Wallet")
    db.add_all([owned_pm, other_pm])
    db.commit()
    db.refresh(owned_pm)
    db.refresh(other_pm)

    # Assigning a system-shared payment method succeeds
    system_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "payment_method_id": setup_data["payment_method_id"],
        "amount": 20.0,
        "date": "2023-10-04",
        "transaction_type": "EXPENSE",
    })
    assert system_resp.status_code == 201

    # Assigning own private payment method succeeds
    own_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "payment_method_id": owned_pm.id,
        "amount": 30.0,
        "date": "2023-10-04",
        "transaction_type": "EXPENSE",
        "description": "Own Wallet Purchase",
    })
    assert own_resp.status_code == 201
    tx_id = own_resp.json()["id"]

    # Assigning another user's private payment method on create is rejected indistinguishably
    reject_other_create = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "payment_method_id": other_pm.id,
        "amount": 40.0,
        "date": "2023-10-04",
        "transaction_type": "EXPENSE",
    })
    reject_missing_create = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "payment_method_id": 999999,
        "amount": 40.0,
        "date": "2023-10-04",
        "transaction_type": "EXPENSE",
    })
    assert reject_other_create.status_code == reject_missing_create.status_code == 404
    assert reject_other_create.json() == reject_missing_create.json() == {"detail": "Payment method not found"}

    # Updating to another user's private payment method is rejected without mutating record
    reject_other_update = client_with_db.put(f"/api/transactions/{tx_id}", json={
        "payment_method_id": other_pm.id,
        "amount": 777.0,
    })
    assert reject_other_update.status_code == 404
    assert reject_other_update.json() == {"detail": "Payment method not found"}

    db.expire_all()
    saved = db.query(Transaction).filter(Transaction.id == tx_id).first()
    assert saved.payment_method_id == owned_pm.id
    assert saved.amount == 30.0


def test_transaction_multi_currency_create_filter_and_validation(client_with_db, db, test_user, setup_data):
    test_user.display_currency = "EUR"
    db.commit()

    # Omitting currency defaults to user's display_currency
    default_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": "25.55",
        "date": "2024-03-01",
        "description": "Euro coffee",
        "transaction_type": "EXPENSE",
    })
    assert default_resp.status_code == 201
    assert default_resp.json()["currency"] == "EUR"
    assert default_resp.json()["amount"] == 25.55

    # Explicit USD transaction stays USD
    usd_resp = client_with_db.post("/api/transactions/", json={
        "user_id": setup_data["user_id"],
        "category_id": setup_data["category_id"],
        "amount": "12.00",
        "currency": "USD",
        "date": "2024-03-02",
        "description": "US software",
        "transaction_type": "EXPENSE",
    })
    assert usd_resp.status_code == 201
    usd_id = usd_resp.json()["id"]
    assert usd_resp.json()["currency"] == "USD"

    # Currency filter returns only matching records
    filtered = client_with_db.get("/api/transactions/?currency=USD")
    assert filtered.status_code == 200
    assert [t["id"] for t in filtered.json()] == [usd_id]

    # Explicit null currency on update is rejected with 422
    null_update = client_with_db.put(f"/api/transactions/{usd_id}", json={"currency": None})
    assert null_update.status_code == 422
