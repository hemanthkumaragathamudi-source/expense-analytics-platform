import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.models.models import PaymentMethod, Transaction, TransactionType, Category, CategoryType, User
from app.core.database import get_db
from app.core.security import create_access_token
from app.api.deps import get_current_user
from datetime import date

@pytest.fixture(scope="function")
def test_user(db):
    user = User(username="testuser_pm", email="testpm@example.com", password_hash="hash")
    db.add(user)
    db.commit()
    db.refresh(user)
    return user

@pytest.fixture(scope="function")
def test_user2(db):
    user = User(username="testuser2_pm", email="testpm2@example.com", password_hash="hash")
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
def jwt_client(db):
    def override_get_db():
        yield db

    app.dependency_overrides[get_db] = override_get_db
    yield TestClient(app)
    app.dependency_overrides.clear()

@pytest.fixture(scope="function")
def client_with_db_user2(db, test_user2):
    def override_get_db():
        yield db
    def override_get_current_user():
        return test_user2
    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_current_user] = override_get_current_user
    yield TestClient(app)
    app.dependency_overrides.clear()


@pytest.fixture(scope="function")
def jwt_client(db):
    def override_get_db():
        yield db

    app.dependency_overrides[get_db] = override_get_db
    yield TestClient(app)
    app.dependency_overrides.clear()


def test_create_payment_method(client_with_db, test_user):
    response = client_with_db.post(
        "/api/payment-methods/",
        json={"name": "Credit Card Test"}
    )
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == "Credit Card Test"
    assert data["user_id"] == test_user.id
    assert "id" in data

def test_create_payment_method_duplicate(client_with_db):
    client_with_db.post(
        "/api/payment-methods/",
        json={"name": "Cash Test"}
    )

    response = client_with_db.post(
        "/api/payment-methods/",
        json={"name": "Cash Test"}
    )
    assert response.status_code == 400

def test_create_payment_method_unauthenticated(db):
    def override_get_db():
        yield db
    app.dependency_overrides[get_db] = override_get_db
    client = TestClient(app)
    response = client.post(
        "/api/payment-methods/",
        json={"name": "Bitcoin Test"}
    )
    assert response.status_code == 401
    app.dependency_overrides.clear()

def test_list_payment_methods(jwt_client, test_user, test_user2):
    headers1 = {"Authorization": f"Bearer {create_access_token(test_user.id)}"}
    headers2 = {"Authorization": f"Bearer {create_access_token(test_user2.id)}"}

    jwt_client.post("/api/payment-methods/", json={"name": "PM1"}, headers=headers1)
    jwt_client.post("/api/payment-methods/", json={"name": "PM2"}, headers=headers2)

    response1 = jwt_client.get("/api/payment-methods/", headers=headers1)
    assert response1.status_code == 200
    names1 = [pm["name"] for pm in response1.json()]
    assert "PM1" in names1
    assert "PM2" not in names1
    # System-shared seeded defaults remain visible to all authenticated users
    assert "Cash" in names1

    response2 = jwt_client.get("/api/payment-methods/", headers=headers2)
    assert response2.status_code == 200
    names2 = [pm["name"] for pm in response2.json()]
    assert "PM2" in names2
    assert "PM1" not in names2
    assert "Cash" in names2

def test_get_payment_method(client_with_db):
    create_response = client_with_db.post(
        "/api/payment-methods/",
        json={"name": "GetMe Test"}
    )
    pm_id = create_response.json()["id"]

    response = client_with_db.get(f"/api/payment-methods/{pm_id}")
    assert response.status_code == 200
    assert response.json()["name"] == "GetMe Test"

def test_update_payment_method(client_with_db):
    create_response = client_with_db.post(
        "/api/payment-methods/",
        json={"name": "OldPMName"}
    )
    pm_id = create_response.json()["id"]

    response = client_with_db.put(
        f"/api/payment-methods/{pm_id}",
        json={"name": "NewPMName"}
    )
    assert response.status_code == 200
    assert response.json()["name"] == "NewPMName"

def test_delete_payment_method(client_with_db):
    create_response = client_with_db.post(
        "/api/payment-methods/",
        json={"name": "DeleteMe"}
    )
    pm_id = create_response.json()["id"]

    response = client_with_db.delete(f"/api/payment-methods/{pm_id}")
    assert response.status_code == 204

    get_response = client_with_db.get(f"/api/payment-methods/{pm_id}")
    assert get_response.status_code == 404

def test_delete_payment_method_with_transactions(client_with_db, db, test_user):
    pm_response = client_with_db.post(
        "/api/payment-methods/",
        json={"name": "TxPM"}
    )
    pm_id = pm_response.json()["id"]
    user_id = test_user.id

    cat = Category(user_id=user_id, name="TempCat", type=CategoryType.EXPENSE)
    db.add(cat)
    db.commit()

    tx = Transaction(
        user_id=user_id,
        category_id=cat.id,
        payment_method_id=pm_id,
        date=date(2023, 1, 1),
        amount=100.0,
        transaction_type=TransactionType.EXPENSE,
        description="Test Tx PM"
    )
    db.add(tx)
    db.commit()

    delete_response = client_with_db.delete(f"/api/payment-methods/{pm_id}")
    assert delete_response.status_code == 400
    assert "referenced" in delete_response.json()["detail"].lower()


def test_users_can_create_same_private_name_without_cross_user_collision(
    jwt_client, test_user, test_user2
):
    headers1 = {"Authorization": f"Bearer {create_access_token(test_user.id)}"}
    headers2 = {"Authorization": f"Bearer {create_access_token(test_user2.id)}"}

    resp1 = jwt_client.post("/api/payment-methods/", json={"name": "Revolut"}, headers=headers1)
    resp2 = jwt_client.post("/api/payment-methods/", json={"name": "Revolut"}, headers=headers2)
    assert resp1.status_code == 201
    assert resp2.status_code == 201
    assert resp1.json()["id"] != resp2.json()["id"]
    assert resp1.json()["user_id"] == test_user.id
    assert resp2.json()["user_id"] == test_user2.id


def test_create_payment_method_colliding_with_system_method_rejected(client_with_db):
    response = client_with_db.post("/api/payment-methods/", json={"name": "Cash"})
    assert response.status_code == 400


def test_cross_user_get_update_delete_rejected_indistinguishably(
    jwt_client, test_user, test_user2, db
):
    headers1 = {"Authorization": f"Bearer {create_access_token(test_user.id)}"}
    headers2 = {"Authorization": f"Bearer {create_access_token(test_user2.id)}"}

    create_resp = jwt_client.post(
        "/api/payment-methods/", json={"name": "User1 Private Wallet"}, headers=headers1
    )
    assert create_resp.status_code == 201
    pm_id = create_resp.json()["id"]

    # User 2 cannot get, update, or delete User 1's private payment method,
    # and responses are indistinguishable from nonexistent IDs.
    get_other = jwt_client.get(f"/api/payment-methods/{pm_id}", headers=headers2)
    get_missing = jwt_client.get("/api/payment-methods/999999", headers=headers2)
    assert get_other.status_code == get_missing.status_code == 404
    assert get_other.json() == get_missing.json() == {"detail": "Payment method not found"}

    put_other = jwt_client.put(
        f"/api/payment-methods/{pm_id}", json={"name": "Hijacked Wallet"}, headers=headers2
    )
    put_missing = jwt_client.put(
        "/api/payment-methods/999999", json={"name": "Hijacked Wallet"}, headers=headers2
    )
    assert put_other.status_code == put_missing.status_code == 404
    assert put_other.json() == put_missing.json() == {"detail": "Payment method not found"}

    del_other = jwt_client.delete(f"/api/payment-methods/{pm_id}", headers=headers2)
    del_missing = jwt_client.delete("/api/payment-methods/999999", headers=headers2)
    assert del_other.status_code == del_missing.status_code == 404
    assert del_other.json() == del_missing.json() == {"detail": "Payment method not found"}

    # Confirm original private record was never mutated or deleted
    db.expire_all()
    saved = db.query(PaymentMethod).filter(PaymentMethod.id == pm_id).first()
    assert saved is not None
    assert saved.name == "User1 Private Wallet"


def test_system_payment_method_cannot_be_updated_or_deleted(client_with_db, db):
    system_pm = db.query(PaymentMethod).filter(
        PaymentMethod.name == "Cash", PaymentMethod.user_id.is_(None)
    ).first()
    assert system_pm is not None

    get_resp = client_with_db.get(f"/api/payment-methods/{system_pm.id}")
    assert get_resp.status_code == 200
    assert get_resp.json()["name"] == "Cash"
    assert get_resp.json()["user_id"] is None

    put_resp = client_with_db.put(
        f"/api/payment-methods/{system_pm.id}", json={"name": "Renamed Cash"}
    )
    assert put_resp.status_code == 403

    del_resp = client_with_db.delete(f"/api/payment-methods/{system_pm.id}")
    assert del_resp.status_code == 403

    db.expire_all()
    refreshed = db.query(PaymentMethod).filter(PaymentMethod.id == system_pm.id).first()
    assert refreshed is not None
    assert refreshed.name == "Cash"


def test_update_payment_method_explicit_null_name_rejected(client_with_db, db):
    create_resp = client_with_db.post("/api/payment-methods/", json={"name": "CustomCard"})
    pm_id = create_resp.json()["id"]

    resp = client_with_db.put(f"/api/payment-methods/{pm_id}", json={"name": None})
    assert resp.status_code == 422

    db.expire_all()
    saved = db.query(PaymentMethod).filter(PaymentMethod.id == pm_id).first()
    assert saved.name == "CustomCard"
