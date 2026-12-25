from fastapi import APIRouter, Depends, HTTPException, Response, status
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy.orm import Session
from datetime import timedelta
from typing import Any

from app.core.database import get_db
from app.core import security
from app.core.config import settings
from app.models.models import Budget, Category, ExchangeRate, PaymentMethod, Transaction, User
from app.schemas.user import (
    AccountDeleteRequest,
    Token,
    UserCreate,
    UserCurrencyPreferencesUpdate,
    UserResponse,
)
from app.api.deps import get_current_user

router = APIRouter()

@router.post("/register", response_model=UserResponse, status_code=status.HTTP_201_CREATED)
def register(user_in: UserCreate, db: Session = Depends(get_db)) -> Any:
    user = db.query(User).filter(User.email == user_in.email).first()
    if user:
        raise HTTPException(
            status_code=400,
            detail="The user with this email already exists in the system.",
        )
    user_by_username = db.query(User).filter(User.username == user_in.username).first()
    if user_by_username:
        raise HTTPException(
            status_code=400,
            detail="The user with this username already exists in the system.",
        )
    user = User(
        email=user_in.email,
        username=user_in.username,
        password_hash=security.get_password_hash(user_in.password),
        display_currency=user_in.display_currency,
        reporting_currency=user_in.reporting_currency,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user

@router.post("/login", response_model=Token)
def login(
    db: Session = Depends(get_db), form_data: OAuth2PasswordRequestForm = Depends()
) -> Any:
    user = db.query(User).filter(User.username == form_data.username).first()
    if not user:
        user = db.query(User).filter(User.email == form_data.username).first()

    if not user or not security.verify_password(form_data.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect username or password",
            headers={"WWW-Authenticate": "Bearer"},
        )
    access_token_expires = timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)

    return {
        "access_token": security.create_access_token(
            user.id, expires_delta=access_token_expires
        ),
        "token_type": "bearer",
    }

@router.get("/me", response_model=UserResponse)
def read_users_me(current_user: User = Depends(get_current_user)) -> Any:
    """
    Get current user.
    """
    return current_user


def _apply_currency_preferences(
    preferences: UserCurrencyPreferencesUpdate,
    db: Session,
    current_user: User,
) -> User:
    update_data = preferences.model_dump(exclude_unset=True)
    if "display_currency" in update_data:
        if update_data["display_currency"] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="display_currency cannot be null",
            )
        current_user.display_currency = update_data["display_currency"]

    if "reporting_currency" in update_data:
        current_user.reporting_currency = update_data["reporting_currency"]

    db.commit()
    db.refresh(current_user)
    return current_user


@router.patch("/me/preferences", response_model=UserResponse)
def patch_user_preferences(
    preferences: UserCurrencyPreferencesUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Any:
    """Update display and/or reporting currency preferences for the authenticated user."""
    return _apply_currency_preferences(preferences, db, current_user)


@router.put("/me/preferences", response_model=UserResponse)
def put_user_preferences(
    preferences: UserCurrencyPreferencesUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Any:
    """Update display and/or reporting currency preferences for the authenticated user."""
    return _apply_currency_preferences(preferences, db, current_user)


@router.post("/me/delete", status_code=status.HTTP_204_NO_CONTENT)
def delete_current_user_account(
    payload: AccountDeleteRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    """Re-authenticate and atomically delete the current user and all owned data."""
    if not security.verify_password(payload.password, current_user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Incorrect password",
        )

    user_id = current_user.id
    try:
        db.query(Transaction).filter(Transaction.user_id == user_id).delete(
            synchronize_session=False
        )
        db.query(Budget).filter(Budget.user_id == user_id).delete(
            synchronize_session=False
        )
        db.query(Category).filter(Category.user_id == user_id).delete(
            synchronize_session=False
        )
        db.query(PaymentMethod).filter(PaymentMethod.user_id == user_id).delete(
            synchronize_session=False
        )
        db.query(ExchangeRate).filter(ExchangeRate.user_id == user_id).delete(
            synchronize_session=False
        )
        db.query(User).filter(User.id == user_id).delete(
            synchronize_session=False
        )
        db.commit()
    except Exception:
        db.rollback()
        raise

    return Response(status_code=status.HTTP_204_NO_CONTENT)
