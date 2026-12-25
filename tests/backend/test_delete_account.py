from datetime import date
from decimal import Decimal

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.core import security
from app.core.database import get_db
from app.main import app
from app.models.models import (
    Budget,
    Category,
    CategoryType,
    ExchangeRate,
    PaymentMethod,
    Transaction,
    TransactionType,
    User,
)


@pytest.fixture(scope="function")
def client_with_db(db):
    def override_get_db():
        yield db

    app.dependency_overrides[get_db] = override_get_db
    yield TestClient(app)
    app.dependency_overrides.clear()


def _create_user_with_graph(db, username: str, password: str, seed_tag: str):
    user = User(
        username=username,
        email=f"{username}@example.com",
        password_hash=security.get_password_hash(password),
    )
    db.add(user)
    db.commit()
    db.refresh(user)

    category = Category(
        user_id=user.id,
        name=f"CustomCat_{seed_tag}",
        type=CategoryType.EXPENSE,
    )
    payment_method = PaymentMethod(
        user_id=user.id,
        name=f"CustomCard_{seed_tag}",
    )
    db.add_all([category, payment_method])
    db.commit()
    db.refresh(category)
    db.refresh(payment_method)

    system_pm = db.query(PaymentMethod).filter(PaymentMethod.user_id.is_(None)).first()
    assert system_pm is not None

    tx_custom = Transaction(
        user_id=user.id,
        date=date(2026, 2, 1),
        category_id=category.id,
        payment_method_id=payment_method.id,
        description=f"tx_{seed_tag}",
        amount=Decimal("125.50"),
        currency="INR",
        transaction_type=TransactionType.EXPENSE,
    )
    tx_system = Transaction(
        user_id=user.id,
        date=date(2026, 2, 2),
        category_id=category.id,
        payment_method_id=system_pm.id,
        description=f"tx_sys_{seed_tag}",
        amount=Decimal("50.00"),
        currency="INR",
        transaction_type=TransactionType.EXPENSE,
    )
    budget = Budget(
        user_id=user.id,
        category_id=category.id,
        amount=Decimal("500.00"),
        currency="INR",
        month=2,
        year=2026,
    )
    fx_rate = ExchangeRate(
        user_id=user.id,
        base_currency="USD",
        quote_currency="INR",
        rate=Decimal("84.12340000"),
        rate_date=date(2026, 2, 1),
        source="manual",
    )
    db.add_all([tx_custom, tx_system, budget, fx_rate])
    db.commit()
    return user


def test_delete_account_requires_authentication(client_with_db):
    response = client_with_db.post("/api/auth/me/delete", json={"password": "any"})
    assert response.status_code == 401


@pytest.mark.parametrize("payload", [{}, {"password": ""}])
def test_delete_account_rejects_missing_or_empty_password(client_with_db, db, payload):
    user = User(
        username="emptycheck",
        email="emptycheck@example.com",
        password_hash=security.get_password_hash("StrongPass!1"),
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    token = security.create_access_token(user.id)

    response = client_with_db.post(
        "/api/auth/me/delete",
        json=payload,
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 422
    assert db.query(User).filter(User.id == user.id).first() is not None


def test_delete_account_wrong_password_returns_403_and_preserves_data(client_with_db, db):
    user = _create_user_with_graph(db, "wrongpw_user", "CorrectPass!123", "wrongpw")
    token = security.create_access_token(user.id)

    response = client_with_db.post(
        "/api/auth/me/delete",
        json={"password": "WrongPassword!"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 403
    assert response.json()["detail"] == "Incorrect password"

    assert db.query(User).filter(User.id == user.id).count() == 1
    assert db.query(Transaction).filter(Transaction.user_id == user.id).count() == 2
    assert db.query(Budget).filter(Budget.user_id == user.id).count() == 1
    assert db.query(Category).filter(Category.user_id == user.id).count() == 1
    assert db.query(PaymentMethod).filter(PaymentMethod.user_id == user.id).count() == 1
    assert db.query(ExchangeRate).filter(ExchangeRate.user_id == user.id).count() == 1


def test_delete_account_preserves_untrimmed_password_verification(client_with_db, db):
    raw_password = "  SpacedPass!123  "
    user = _create_user_with_graph(db, "spacepw_user", raw_password, "spacepw")
    user_id = user.id
    token = security.create_access_token(user_id)

    trimmed_resp = client_with_db.post(
        "/api/auth/me/delete",
        json={"password": raw_password.strip()},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert trimmed_resp.status_code == 403
    assert db.query(User).filter(User.id == user_id).count() == 1

    exact_resp = client_with_db.post(
        "/api/auth/me/delete",
        json={"password": raw_password},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert exact_resp.status_code == 204
    assert db.query(User).filter(User.id == user_id).count() == 0


def test_delete_account_removes_full_user_graph_and_preserves_system_and_other_users(
    client_with_db, db
):
    if db.bind.dialect.name == "sqlite":
        assert db.execute(text("PRAGMA foreign_keys")).scalar() == 1

    system_fx = ExchangeRate(
        user_id=None,
        base_currency="EUR",
        quote_currency="INR",
        rate=Decimal("90.50000000"),
        rate_date=date(2026, 2, 1),
        source="frankfurter",
    )
    db.add(system_fx)
    db.commit()

    system_pm_count_before = (
        db.query(PaymentMethod).filter(PaymentMethod.user_id.is_(None)).count()
    )
    assert system_pm_count_before >= 1

    target_user = _create_user_with_graph(db, "delete_me", "DeleteMe!123", "del1")
    other_user = _create_user_with_graph(db, "keep_me", "KeepMe!123", "keep1")
    target_id = target_user.id
    other_id = other_user.id

    target_token = security.create_access_token(target_id)
    other_token = security.create_access_token(other_id)

    response = client_with_db.post(
        "/api/auth/me/delete",
        json={"password": "DeleteMe!123"},
        headers={"Authorization": f"Bearer {target_token}"},
    )
    assert response.status_code == 204
    assert response.content == b""

    # Target user and every dependent row removed
    assert db.query(User).filter(User.id == target_id).count() == 0
    assert db.query(Transaction).filter(Transaction.user_id == target_id).count() == 0
    assert db.query(Budget).filter(Budget.user_id == target_id).count() == 0
    assert db.query(Category).filter(Category.user_id == target_id).count() == 0
    assert db.query(PaymentMethod).filter(PaymentMethod.user_id == target_id).count() == 0
    assert db.query(ExchangeRate).filter(ExchangeRate.user_id == target_id).count() == 0

    # Deleted user's old JWT is rejected on /api/auth/me (existing deps.py returns 404 for unknown user ID)
    me_after = client_with_db.get(
        "/api/auth/me",
        headers={"Authorization": f"Bearer {target_token}"},
    )
    assert me_after.status_code == 404

    # System-shared records and second user's graph remain untouched
    assert (
        db.query(PaymentMethod).filter(PaymentMethod.user_id.is_(None)).count()
        == system_pm_count_before
    )
    assert db.query(ExchangeRate).filter(ExchangeRate.user_id.is_(None)).count() == 1

    assert db.query(User).filter(User.id == other_id).count() == 1
    assert db.query(Transaction).filter(Transaction.user_id == other_id).count() == 2
    assert db.query(Budget).filter(Budget.user_id == other_id).count() == 1
    assert db.query(Category).filter(Category.user_id == other_id).count() == 1
    assert db.query(PaymentMethod).filter(PaymentMethod.user_id == other_id).count() == 1
    assert db.query(ExchangeRate).filter(ExchangeRate.user_id == other_id).count() == 1

    other_me = client_with_db.get(
        "/api/auth/me",
        headers={"Authorization": f"Bearer {other_token}"},
    )
    assert other_me.status_code == 200
    assert other_me.json()["username"] == "keep_me"


def test_delete_account_rolls_back_atomically_on_commit_error(monkeypatch, client_with_db, db):
    user = _create_user_with_graph(db, "rollback_user", "Rollback!123", "rb1")
    token = security.create_access_token(user.id)

    def failing_commit():
        raise RuntimeError("simulated DB failure")

    monkeypatch.setattr(db, "commit", failing_commit)

    with pytest.raises(RuntimeError, match="simulated DB failure"):
        client_with_db.post(
            "/api/auth/me/delete",
            json={"password": "Rollback!123"},
            headers={"Authorization": f"Bearer {token}"},
        )

    assert db.query(User).filter(User.id == user.id).count() == 1
    assert db.query(Transaction).filter(Transaction.user_id == user.id).count() == 2
    assert db.query(Budget).filter(Budget.user_id == user.id).count() == 1
    assert db.query(Category).filter(Category.user_id == user.id).count() == 1
    assert db.query(PaymentMethod).filter(PaymentMethod.user_id == user.id).count() == 1
    assert db.query(ExchangeRate).filter(ExchangeRate.user_id == user.id).count() == 1
