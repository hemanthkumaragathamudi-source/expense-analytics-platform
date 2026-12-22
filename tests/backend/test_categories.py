import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.models.models import User, Category, Transaction, CategoryType, TransactionType
from app.core.database import get_db
from app.api.deps import get_current_user
from datetime import date
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

@pytest.fixture(scope="function")
def test_user(db):
    user = User(username="testuser", email="test@example.com", password_hash="hash")
    db.add(user)
    db.commit()
    db.refresh(user)
    return user

@pytest.fixture(scope="function")
def test_user2(db):
    user = User(username="testuser2", email="test2@example.com", password_hash="hash")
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
def client_with_db_user2(db, test_user2):
    def override_get_db():
        yield db
    def override_get_current_user():
        return test_user2
    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_current_user] = override_get_current_user
    yield TestClient(app)
    app.dependency_overrides.clear()


def test_create_category(client_with_db):
    response = client_with_db.post(
        "/api/categories/",
        json={"name": "Groceries", "type": "EXPENSE"}
    )
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == "Groceries"
    assert data["type"] == "EXPENSE"
    assert "id" in data
    assert "user_id" in data

def test_create_category_duplicate_same_name_and_type_rejected(client_with_db):
    first = client_with_db.post(
        "/api/categories/",
        json={"name": "Duplicate", "type": "EXPENSE"}
    )
    assert first.status_code == 201

    duplicate = client_with_db.post(
        "/api/categories/",
        json={"name": "Duplicate", "type": "EXPENSE"}
    )
    assert duplicate.status_code == 400


def test_create_category_same_name_different_type_succeeds(client_with_db):
    expense_resp = client_with_db.post(
        "/api/categories/",
        json={"name": "Other", "type": "EXPENSE"}
    )
    assert expense_resp.status_code == 201

    income_resp = client_with_db.post(
        "/api/categories/",
        json={"name": "Other", "type": "INCOME"}
    )
    assert income_resp.status_code == 201
    assert income_resp.json()["id"] != expense_resp.json()["id"]
    assert income_resp.json()["name"] == "Other"
    assert income_resp.json()["type"] == "INCOME"

def test_create_category_unauthorized(db):
    def override_get_db():
        yield db
    app.dependency_overrides[get_db] = override_get_db
    # Not overriding get_current_user means it requires valid token, we supply none
    client = TestClient(app)
    response = client.post(
        "/api/categories/",
        json={"name": "Groceries", "type": "EXPENSE"}
    )
    assert response.status_code == 401
    app.dependency_overrides.clear()

def test_list_categories(client_with_db, test_user2, test_user):
    client_with_db.post("/api/categories/", json={"name": "Cat1", "type": "EXPENSE"})

    # Temporarily switch user
    app.dependency_overrides[get_current_user] = lambda: test_user2
    client_with_db.post("/api/categories/", json={"name": "Cat2", "type": "INCOME"})

    # Switch back to test_user
    app.dependency_overrides[get_current_user] = lambda: test_user

    response = client_with_db.get("/api/categories/")
    assert response.status_code == 200
    data = response.json()
    assert len(data) == 1
    assert data[0]["name"] == "Cat1"

def test_get_category(client_with_db):
    create_response = client_with_db.post(
        "/api/categories/",
        json={"name": "GetTest", "type": "EXPENSE"}
    )
    cat_id = create_response.json()["id"]

    response = client_with_db.get(f"/api/categories/{cat_id}")
    assert response.status_code == 200
    assert response.json()["name"] == "GetTest"

def test_get_category_not_found(client_with_db):
    response = client_with_db.get("/api/categories/9999")
    assert response.status_code == 404

def test_get_category_other_user(client_with_db, test_user2, test_user):
    create_response = client_with_db.post(
        "/api/categories/",
        json={"name": "User1Cat", "type": "EXPENSE"}
    )
    cat_id = create_response.json()["id"]

    app.dependency_overrides[get_current_user] = lambda: test_user2
    response = client_with_db.get(f"/api/categories/{cat_id}")
    app.dependency_overrides[get_current_user] = lambda: test_user
    assert response.status_code == 404

def test_update_category(client_with_db):
    create_response = client_with_db.post(
        "/api/categories/",
        json={"name": "OldName", "type": "EXPENSE"}
    )
    cat_id = create_response.json()["id"]

    response = client_with_db.put(
        f"/api/categories/{cat_id}",
        json={"name": "NewName"}
    )
    assert response.status_code == 200
    assert response.json()["name"] == "NewName"
    assert response.json()["type"] == "EXPENSE"

def test_update_category_other_user(client_with_db, test_user2, test_user):
    create_response = client_with_db.post(
        "/api/categories/",
        json={"name": "User1CatUpdate", "type": "EXPENSE"}
    )
    cat_id = create_response.json()["id"]

    app.dependency_overrides[get_current_user] = lambda: test_user2
    response = client_with_db.put(
        f"/api/categories/{cat_id}",
        json={"name": "HackedName"}
    )
    app.dependency_overrides[get_current_user] = lambda: test_user
    assert response.status_code == 404

def test_delete_category(client_with_db):
    create_response = client_with_db.post(
        "/api/categories/",
        json={"name": "ToDelete", "type": "EXPENSE"}
    )
    cat_id = create_response.json()["id"]

    response = client_with_db.delete(f"/api/categories/{cat_id}")
    assert response.status_code == 204

    get_response = client_with_db.get(f"/api/categories/{cat_id}")
    assert get_response.status_code == 404

def test_delete_category_other_user(client_with_db, test_user2, test_user):
    create_response = client_with_db.post(
        "/api/categories/",
        json={"name": "User1CatDelete", "type": "EXPENSE"}
    )
    cat_id = create_response.json()["id"]

    app.dependency_overrides[get_current_user] = lambda: test_user2
    response = client_with_db.delete(f"/api/categories/{cat_id}")
    app.dependency_overrides[get_current_user] = lambda: test_user
    assert response.status_code == 404

def test_delete_category_with_transactions(client_with_db, db):
    cat_response = client_with_db.post(
        "/api/categories/",
        json={"name": "CatWithTx", "type": "EXPENSE"}
    )
    cat_id = cat_response.json()["id"]
    user_id = cat_response.json()["user_id"]

    tx = Transaction(
        user_id=user_id,
        category_id=cat_id,
        date=date(2023, 1, 1),
        amount=100.0,
        transaction_type=TransactionType.EXPENSE,
        description="Test Tx"
    )
    db.add(tx)
    db.commit()

    delete_response = client_with_db.delete(f"/api/categories/{cat_id}")
    assert delete_response.status_code == 400
    assert "referenced" in delete_response.json()["detail"].lower()


def test_update_category_excludes_self_from_duplicate_check(client_with_db):
    create_resp = client_with_db.post(
        "/api/categories/",
        json={"name": "SelfCheck", "type": "EXPENSE"},
    )
    cat_id = create_resp.json()["id"]

    # Updating with the exact same name and type must succeed
    update_resp = client_with_db.put(
        f"/api/categories/{cat_id}",
        json={"name": "SelfCheck", "type": "EXPENSE"},
    )
    assert update_resp.status_code == 200
    assert update_resp.json()["name"] == "SelfCheck"
    assert update_resp.json()["type"] == "EXPENSE"


def test_update_category_name_conflict_same_type_rejected_and_different_type_allowed(client_with_db, db):
    cat_a_expense = client_with_db.post(
        "/api/categories/",
        json={"name": "Alpha", "type": "EXPENSE"},
    ).json()
    cat_b_expense = client_with_db.post(
        "/api/categories/",
        json={"name": "Beta", "type": "EXPENSE"},
    ).json()
    cat_c_income = client_with_db.post(
        "/api/categories/",
        json={"name": "Gamma", "type": "INCOME"},
    ).json()

    # Renaming Beta(EXPENSE) -> Alpha(EXPENSE) conflicts with existing Alpha(EXPENSE)
    conflict_resp = client_with_db.put(
        f"/api/categories/{cat_b_expense['id']}",
        json={"name": "Alpha"},
    )
    assert conflict_resp.status_code == 400

    db.expire_all()
    unchanged = db.query(Category).filter(Category.id == cat_b_expense["id"]).first()
    assert unchanged.name == "Beta"
    assert unchanged.type == CategoryType.EXPENSE

    # Renaming Gamma(INCOME) -> Alpha(INCOME) succeeds despite Alpha(EXPENSE) existing
    allowed_resp = client_with_db.put(
        f"/api/categories/{cat_c_income['id']}",
        json={"name": "Alpha"},
    )
    assert allowed_resp.status_code == 200
    assert allowed_resp.json()["name"] == "Alpha"
    assert allowed_resp.json()["type"] == "INCOME"


def test_update_category_type_change_duplicate_rejected_and_unique_allowed(client_with_db, db):
    cat_expense = client_with_db.post(
        "/api/categories/",
        json={"name": "Bonus", "type": "EXPENSE"},
    ).json()
    client_with_db.post(
        "/api/categories/",
        json={"name": "Bonus", "type": "INCOME"},
    )
    cat_unique = client_with_db.post(
        "/api/categories/",
        json={"name": "Refund", "type": "EXPENSE"},
    ).json()

    # Changing Bonus(EXPENSE) -> INCOME must be rejected cleanly with 400 (not 500 IntegrityError)
    conflict_resp = client_with_db.put(
        f"/api/categories/{cat_expense['id']}",
        json={"type": "INCOME"},
    )
    assert conflict_resp.status_code == 400

    db.expire_all()
    unchanged = db.query(Category).filter(Category.id == cat_expense["id"]).first()
    assert unchanged.type == CategoryType.EXPENSE

    # Changing Refund(EXPENSE) -> INCOME when no Refund(INCOME) exists succeeds
    ok_resp = client_with_db.put(
        f"/api/categories/{cat_unique['id']}",
        json={"type": "INCOME"},
    )
    assert ok_resp.status_code == 200
    assert ok_resp.json()["name"] == "Refund"
    assert ok_resp.json()["type"] == "INCOME"


def test_update_category_explicit_null_name_or_type_rejected(client_with_db, db):
    cat_id = client_with_db.post(
        "/api/categories/",
        json={"name": "Utilities", "type": "EXPENSE"},
    ).json()["id"]

    null_name = client_with_db.put(f"/api/categories/{cat_id}", json={"name": None})
    assert null_name.status_code == 422

    null_type = client_with_db.put(f"/api/categories/{cat_id}", json={"type": None})
    assert null_type.status_code == 422

    db.expire_all()
    saved = db.query(Category).filter(Category.id == cat_id).first()
    assert saved.name == "Utilities"
    assert saved.type == CategoryType.EXPENSE


def test_different_users_can_create_same_name_and_type(client_with_db, test_user, test_user2):
    r1 = client_with_db.post(
        "/api/categories/",
        json={"name": "SharedCatName", "type": "EXPENSE"},
    )
    assert r1.status_code == 201

    app.dependency_overrides[get_current_user] = lambda: test_user2
    r2 = client_with_db.post(
        "/api/categories/",
        json={"name": "SharedCatName", "type": "EXPENSE"},
    )
    app.dependency_overrides[get_current_user] = lambda: test_user
    assert r2.status_code == 201
    assert r2.json()["id"] != r1.json()["id"]
