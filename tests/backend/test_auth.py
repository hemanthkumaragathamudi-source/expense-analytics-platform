from datetime import datetime, timedelta, timezone
from unittest.mock import MagicMock

import jwt
import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from pydantic import ValidationError

from app.api.deps import get_current_user
from app.core.config import settings
from app.core.database import get_db
from app.core.security import create_access_token
from app.main import app
from app.models.models import User
from app.schemas.user import TokenPayload

@pytest.fixture(scope="function")
def client_with_db(db):
    def override_get_db():
        yield db
    app.dependency_overrides[get_db] = override_get_db
    yield TestClient(app)
    app.dependency_overrides.clear()

def test_register_user(client_with_db):
    response = client_with_db.post("/api/auth/register", json={
        "username": "newuser",
        "email": "newuser@example.com",
        "password": "strongpassword"
    })
    assert response.status_code == 201
    data = response.json()
    assert data["username"] == "newuser"
    assert data["email"] == "newuser@example.com"
    assert "id" in data

def test_register_existing_user(client_with_db):
    client_with_db.post("/api/auth/register", json={
        "username": "existinguser",
        "email": "existinguser@example.com",
        "password": "strongpassword"
    })
    response = client_with_db.post("/api/auth/register", json={
        "username": "existinguser",
        "email": "existinguser@example.com",
        "password": "strongpassword"
    })
    assert response.status_code == 400

def test_login_user(client_with_db):
    client_with_db.post("/api/auth/register", json={
        "username": "loginuser",
        "email": "loginuser@example.com",
        "password": "strongpassword"
    })
    response = client_with_db.post("/api/auth/login", data={
        "username": "loginuser",
        "password": "strongpassword"
    })
    assert response.status_code == 200
    data = response.json()
    assert "access_token" in data
    assert data["token_type"] == "bearer"

def test_login_invalid_credentials(client_with_db):
    response = client_with_db.post("/api/auth/login", data={
        "username": "nonexistent",
        "password": "badpassword"
    })
    assert response.status_code == 401

def test_get_current_user(client_with_db):
    client_with_db.post("/api/auth/register", json={
        "username": "meuser",
        "email": "meuser@example.com",
        "password": "strongpassword"
    })
    login_resp = client_with_db.post("/api/auth/login", data={
        "username": "meuser",
        "password": "strongpassword"
    })
    token = login_resp.json()["access_token"]

    response = client_with_db.get("/api/auth/me", headers={
        "Authorization": f"Bearer {token}"
    })
    assert response.status_code == 200
    assert response.json()["username"] == "meuser"

def test_protected_route_without_token(client_with_db):
    response = client_with_db.get("/api/transactions/")
    assert response.status_code == 401


def _mint_token(payload: dict, secret: str = settings.SECRET_KEY) -> str:
    return jwt.encode(payload, secret, algorithm="HS256")


def test_token_payload_validates_positive_int_subject():
    from_str = TokenPayload(sub="42")
    assert from_str.sub == 42
    assert isinstance(from_str.sub, int)

    from_int = TokenPayload(sub=42)
    assert from_int.sub == 42
    assert isinstance(from_int.sub, int)


@pytest.mark.parametrize(
    "invalid_payload",
    [
        {},
        {"sub": None},
        {"sub": ""},
        {"sub": "   "},
        {"sub": " 1 "},
        {"sub": "abc"},
        {"sub": "1.5"},
        {"sub": 1.5},
        {"sub": True},
        {"sub": False},
        {"sub": "0"},
        {"sub": 0},
        {"sub": "-1"},
        {"sub": -1},
        {"sub": "+1"},
    ],
)
def test_token_payload_rejects_invalid_subjects(invalid_payload):
    with pytest.raises(ValidationError):
        TokenPayload(**invalid_payload)


def test_valid_integer_jwt_subject_authenticates_and_resolves_correct_user(client_with_db, db):
    user1 = User(username="alice", email="alice@example.com", password_hash="hash")
    user2 = User(username="bob", email="bob@example.com", password_hash="hash")
    db.add_all([user1, user2])
    db.commit()
    db.refresh(user1)
    db.refresh(user2)

    token1 = create_access_token(user1.id)
    token2 = create_access_token(user2.id)

    resp1 = client_with_db.get("/api/auth/me", headers={"Authorization": f"Bearer {token1}"})
    assert resp1.status_code == 200
    assert resp1.json()["id"] == user1.id
    assert resp1.json()["username"] == "alice"

    resp2 = client_with_db.get("/api/auth/me", headers={"Authorization": f"Bearer {token2}"})
    assert resp2.status_code == 200
    assert resp2.json()["id"] == user2.id
    assert resp2.json()["username"] == "bob"


def test_get_current_user_queries_with_integer_id(db):
    user = User(username="intcheck", email="intcheck@example.com", password_hash="hash")
    db.add(user)
    db.commit()
    db.refresh(user)

    token = create_access_token(user.id)
    current = get_current_user(db=db, token=token)
    assert current.id == user.id
    assert isinstance(current.id, int)


@pytest.mark.parametrize(
    "claims",
    [
        {"exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": "", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": "   ", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": "abc", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": "1.5", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": "0", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": 0, "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": "-5", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": -5, "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": None, "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        {"sub": True, "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
    ],
)
def test_invalid_jwt_subject_rejected_before_db_query(client_with_db, claims):
    token = _mint_token(claims)
    spy_db = MagicMock()

    with pytest.raises(HTTPException) as exc_info:
        get_current_user(db=spy_db, token=token)

    assert exc_info.value.status_code == 403
    assert exc_info.value.detail == "Could not validate credentials"
    spy_db.query.assert_not_called()

    response = client_with_db.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert response.status_code == 403
    assert response.json()["detail"] == "Could not validate credentials"


def test_unknown_positive_user_id_rejected(client_with_db):
    token = _mint_token(
        {
            "sub": "999999",
            "exp": datetime.now(timezone.utc) + timedelta(minutes=5),
        }
    )
    response = client_with_db.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert response.status_code == 404
    assert response.json()["detail"] == "User not found"


def test_invalid_jwt_signature_rejected(client_with_db):
    token = _mint_token(
        {
            "sub": "1",
            "exp": datetime.now(timezone.utc) + timedelta(minutes=5),
        },
        secret="wrong-secret-key-012345678901234567890123",
    )
    response = client_with_db.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert response.status_code == 403
    assert response.json()["detail"] == "Could not validate credentials"


def test_expired_jwt_rejected(client_with_db, db):
    user = User(username="expireduser", email="expired@example.com", password_hash="hash")
    db.add(user)
    db.commit()
    db.refresh(user)

    token = _mint_token(
        {
            "sub": str(user.id),
            "exp": datetime.now(timezone.utc) - timedelta(minutes=5),
        }
    )
    response = client_with_db.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert response.status_code == 403
    assert response.json()["detail"] == "Could not validate credentials"


def test_user_isolation_preserved_with_real_jwt_auth(client_with_db, db):
    user1 = User(username="isolated1", email="isolated1@example.com", password_hash="hash")
    user2 = User(username="isolated2", email="isolated2@example.com", password_hash="hash")
    db.add_all([user1, user2])
    db.commit()
    db.refresh(user1)
    db.refresh(user2)

    token1 = create_access_token(user1.id)
    token2 = create_access_token(user2.id)

    create_resp = client_with_db.post(
        "/api/categories/",
        json={"name": "User1PrivateCategory", "type": "EXPENSE"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert create_resp.status_code == 201
    cat_id = create_resp.json()["id"]

    list_resp_user2 = client_with_db.get(
        "/api/categories/",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert list_resp_user2.status_code == 200
    assert list_resp_user2.json() == []

    get_resp_user2 = client_with_db.get(
        f"/api/categories/{cat_id}",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert get_resp_user2.status_code == 404
