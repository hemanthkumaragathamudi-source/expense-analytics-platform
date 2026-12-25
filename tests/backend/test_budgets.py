import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.api.deps import get_current_user
from app.models.models import Budget, Category, User, CategoryType

def create_test_category(db, user_id, name="Test Category", type=CategoryType.EXPENSE):
    category = Category(user_id=user_id, name=name, type=type)
    db.add(category)
    db.commit()
    db.refresh(category)
    return category

def create_test_budget(db, user_id, category_id, amount=100.0, month=1, year=2024):
    budget = Budget(user_id=user_id, category_id=category_id, amount=amount, month=month, year=year)
    db.add(budget)
    db.commit()
    db.refresh(budget)
    return budget

@pytest.fixture
def other_user(db):
    user = User(username="otheruser", email="otheruser@example.com", password_hash="hashed")
    db.add(user)
    db.commit()
    db.refresh(user)
    return user

@pytest.fixture
def test_user(db):
    user = User(username="testuser_budget", email="testuser_budget@example.com", password_hash="hashed")
    db.add(user)
    db.commit()
    db.refresh(user)
    return user

@pytest.fixture
def client():
    return TestClient(app)

@pytest.fixture
def authorized_client(db, test_user):
    from app.core.database import get_db
    def override_get_db():
        yield db
    def override_get_current_user():
        return test_user
    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_current_user] = override_get_current_user
    yield TestClient(app)
    app.dependency_overrides.clear()

def test_unauthenticated_access(client: TestClient):
    response = client.post("/api/budgets/", json={"category_id": 1, "amount": 100, "month": 1, "year": 2024})
    assert response.status_code == 401

    response = client.get("/api/budgets/")
    assert response.status_code == 401

    response = client.get("/api/budgets/1")
    assert response.status_code == 401

    response = client.put("/api/budgets/1", json={"amount": 200})
    assert response.status_code == 401

    response = client.delete("/api/budgets/1")
    assert response.status_code == 401

def test_create_budget_success(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    payload = {
        "category_id": category.id,
        "amount": 150.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 201
    data = response.json()
    assert data["amount"] == 150.0
    assert data["month"] == 5
    assert data["year"] == 2024
    assert data["category_id"] == category.id
    assert data["user_id"] == test_user.id
    assert "id" in data

def test_create_budget_invalid_amount(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    payload = {
        "category_id": category.id,
        "amount": -10.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 422

def test_create_budget_invalid_month(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    payload = {
        "category_id": category.id,
        "amount": 100.0,
        "month": 13,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 422

def test_create_budget_nonexistent_category(authorized_client, db, test_user):
    initial_count = db.query(Budget).count()
    payload = {
        "category_id": 9999,
        "amount": 100.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 404
    assert response.json() == {"detail": "Category not found"}
    assert db.query(Budget).count() == initial_count

def test_create_budget_other_user_category(authorized_client, db, other_user):
    category = create_test_category(db, other_user.id, name="Other Private Cat")
    initial_count = db.query(Budget).count()
    payload = {
        "category_id": category.id,
        "amount": 100.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 404
    assert response.json() == {"detail": "Category not found"}
    assert "Other Private Cat" not in response.text
    assert db.query(Budget).count() == initial_count

def test_create_budget_duplicate(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    create_test_budget(db, test_user.id, category.id, 100.0, 5, 2024)
    payload = {
        "category_id": category.id,
        "amount": 200.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 400

def test_list_budgets(authorized_client, db, test_user, other_user):
    category1 = create_test_category(db, test_user.id, "Cat 1")
    category2 = create_test_category(db, test_user.id, "Cat 2")
    other_category = create_test_category(db, other_user.id, "Other Cat")

    create_test_budget(db, test_user.id, category1.id, 100, 1, 2024)
    create_test_budget(db, test_user.id, category2.id, 200, 2, 2024)
    create_test_budget(db, other_user.id, other_category.id, 300, 1, 2024)

    response = authorized_client.get("/api/budgets/")
    assert response.status_code == 200
    data = response.json()
    assert len(data) == 2
    assert all(b["user_id"] == test_user.id for b in data)

def test_get_budget(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id)

    response = authorized_client.get(f"/api/budgets/{budget.id}")
    assert response.status_code == 200
    assert response.json()["id"] == budget.id

def test_get_other_user_budget(authorized_client, db, other_user):
    category = create_test_category(db, other_user.id)
    budget = create_test_budget(db, other_user.id, category.id)

    response = authorized_client.get(f"/api/budgets/{budget.id}")
    assert response.status_code == 403

def test_get_nonexistent_budget(authorized_client):
    response = authorized_client.get("/api/budgets/9999")
    assert response.status_code == 404

def test_update_budget_success(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)

    payload = {
        "amount": 150.0,
        "month": 2
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 200
    data = response.json()
    assert data["amount"] == 150.0
    assert data["month"] == 2
    assert data["year"] == 2024

def test_update_budget_invalid_amount(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id)

    payload = {
        "amount": -50.0
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 422

def test_update_budget_other_user_category(authorized_client, db, test_user, other_user):
    category1 = create_test_category(db, test_user.id)
    other_category = create_test_category(db, other_user.id, "Other Cat")
    budget = create_test_budget(db, test_user.id, category1.id, amount=100.0, month=1, year=2024)

    payload = {
        "category_id": other_category.id,
        "amount": 999.0,
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 404
    assert response.json() == {"detail": "Category not found"}
    assert "Other Cat" not in response.text

    db.expire_all()
    saved = db.query(Budget).filter(Budget.id == budget.id).first()
    assert saved.category_id == category1.id
    assert saved.amount == 100.0

def test_update_other_user_budget(authorized_client, db, other_user):
    category = create_test_category(db, other_user.id)
    budget = create_test_budget(db, other_user.id, category.id)

    payload = {
        "amount": 200.0
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 403

def test_update_budget_duplicate(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)
    budget2 = create_test_budget(db, test_user.id, category.id, 200.0, 2, 2024)

    payload = {
        "month": 1
    }
    response = authorized_client.put(f"/api/budgets/{budget2.id}", json=payload)
    assert response.status_code == 400

def test_delete_budget_success(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id)

    response = authorized_client.delete(f"/api/budgets/{budget.id}")
    assert response.status_code == 204

    # Verify it's deleted
    response = authorized_client.get(f"/api/budgets/{budget.id}")
    assert response.status_code == 404

def test_delete_other_user_budget(authorized_client, db, other_user):
    category = create_test_category(db, other_user.id)
    budget = create_test_budget(db, other_user.id, category.id)

    response = authorized_client.delete(f"/api/budgets/{budget.id}")
    assert response.status_code == 403

def test_delete_nonexistent_budget(authorized_client):
    response = authorized_client.delete("/api/budgets/9999")
    assert response.status_code == 404


def test_create_budget_zero_amount(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    payload = {
        "category_id": category.id,
        "amount": 0.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 422

def test_update_budget_zero_amount(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)
    payload = {
        "amount": 0.0
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 422

def test_create_budget_invalid_year_too_large(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    payload = {
        "category_id": category.id,
        "amount": 100.0,
        "month": 5,
        "year": 10000
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 422

def test_update_budget_invalid_year_too_large(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)
    payload = {
        "year": 10000
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 422

def test_create_budget_global_category_rejected(authorized_client, db, test_user):
    # A category with user_id=None
    category = create_test_category(db, None, "Global Category")
    initial_count = db.query(Budget).count()
    payload = {
        "category_id": category.id,
        "amount": 100.0,
        "month": 5,
        "year": 2024
    }
    response = authorized_client.post("/api/budgets/", json=payload)
    assert response.status_code == 404
    assert response.json() == {"detail": "Category not found"}
    assert db.query(Budget).count() == initial_count

def test_update_budget_global_category_rejected(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)

    global_category = create_test_category(db, None, "Global Category")

    payload = {
        "category_id": global_category.id,
        "amount": 500.0,
    }
    response = authorized_client.put(f"/api/budgets/{budget.id}", json=payload)
    assert response.status_code == 404
    assert response.json() == {"detail": "Category not found"}

    db.expire_all()
    saved = db.query(Budget).filter(Budget.id == budget.id).first()
    assert saved.category_id == category.id
    assert saved.amount == 100.0


def test_update_budget_nonexistent_category_rejected_without_mutation(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)

    response = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"category_id": 999999, "amount": 500.0, "month": 6},
    )
    assert response.status_code == 404
    assert response.json() == {"detail": "Category not found"}

    db.expire_all()
    saved = db.query(Budget).filter(Budget.id == budget.id).first()
    assert saved.category_id == category.id
    assert saved.amount == 100.0
    assert saved.month == 1


def test_update_budget_explicit_null_category_rejected_without_mutation(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id)
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)

    response = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"category_id": None, "amount": 400.0},
    )
    assert response.status_code == 422

    db.expire_all()
    saved = db.query(Budget).filter(Budget.id == budget.id).first()
    assert saved.category_id == category.id
    assert saved.amount == 100.0


def test_update_budget_omitted_category_preserves_existing_category(authorized_client, db, test_user):
    category = create_test_category(db, test_user.id, "Groceries")
    budget = create_test_budget(db, test_user.id, category.id, 100.0, 1, 2024)

    response = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"amount": 250.0},
    )
    assert response.status_code == 200
    assert response.json()["category_id"] == category.id
    assert response.json()["amount"] == 250.0


def test_update_budget_owned_category_succeeds(authorized_client, db, test_user):
    cat1 = create_test_category(db, test_user.id, "Food")
    cat2 = create_test_category(db, test_user.id, "Travel")
    budget = create_test_budget(db, test_user.id, cat1.id, 100.0, 1, 2024)

    response = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"category_id": cat2.id},
    )
    assert response.status_code == 200
    assert response.json()["category_id"] == cat2.id


def test_unauthorized_and_nonexistent_category_responses_indistinguishable(
    authorized_client, db, test_user, other_user
):
    owned_cat = create_test_category(db, test_user.id, "Owned")
    other_cat = create_test_category(db, other_user.id, "Secret Other")
    global_cat = create_test_category(db, None, "Unsupported Global")
    budget = create_test_budget(db, test_user.id, owned_cat.id, 100.0, 1, 2024)

    create_other = authorized_client.post(
        "/api/budgets/",
        json={"category_id": other_cat.id, "amount": 50.0, "month": 3, "year": 2024},
    )
    create_global = authorized_client.post(
        "/api/budgets/",
        json={"category_id": global_cat.id, "amount": 50.0, "month": 3, "year": 2024},
    )
    create_missing = authorized_client.post(
        "/api/budgets/",
        json={"category_id": 888888, "amount": 50.0, "month": 3, "year": 2024},
    )
    assert create_other.status_code == create_global.status_code == create_missing.status_code == 404
    assert create_other.json() == create_global.json() == create_missing.json()

    update_other = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"category_id": other_cat.id},
    )
    update_global = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"category_id": global_cat.id},
    )
    update_missing = authorized_client.put(
        f"/api/budgets/{budget.id}",
        json={"category_id": 888888},
    )
    assert update_other.status_code == update_global.status_code == update_missing.status_code == 404
    assert update_other.json() == update_global.json() == update_missing.json()


def test_budget_multi_currency_create_update_and_validation(authorized_client, db, test_user):
    test_user.display_currency = "GBP"
    db.commit()
    cat = create_test_category(db, test_user.id, "Holidays")

    # Defaults to user's display_currency when omitted
    create_default = authorized_client.post(
        "/api/budgets/",
        json={"category_id": cat.id, "amount": 400.0, "month": 7, "year": 2024},
    )
    assert create_default.status_code == 201
    budget_id = create_default.json()["id"]
    assert create_default.json()["currency"] == "GBP"

    # Update currency to EUR
    upd_eur = authorized_client.put(
        f"/api/budgets/{budget_id}",
        json={"currency": "EUR", "amount": 450.50},
    )
    assert upd_eur.status_code == 200
    assert upd_eur.json()["currency"] == "EUR"
    assert upd_eur.json()["amount"] == 450.5

    # Explicit null currency is rejected with 422
    bad_null = authorized_client.put(
        f"/api/budgets/{budget_id}",
        json={"currency": None},
    )
    assert bad_null.status_code == 422
