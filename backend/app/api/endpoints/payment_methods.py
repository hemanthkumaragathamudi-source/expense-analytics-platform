from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import delete, or_
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from typing import List

from app.api.deps import get_current_user
from app.core.database import get_db
from app.models.models import PaymentMethod, User
from app.schemas.payment_method import PaymentMethodCreate, PaymentMethodResponse, PaymentMethodUpdate

router = APIRouter()


def _accessible_filter(user_id: int):
    return or_(PaymentMethod.user_id.is_(None), PaymentMethod.user_id == user_id)


def _get_owned_mutable_payment_method(
    db: Session, payment_method_id: int, user_id: int, action: str
) -> PaymentMethod:
    """Return a user-owned PaymentMethod; raise 403 for system methods and 404 otherwise."""
    db_payment_method = (
        db.query(PaymentMethod).filter(PaymentMethod.id == payment_method_id).first()
    )
    if not db_payment_method or (
        db_payment_method.user_id is not None and db_payment_method.user_id != user_id
    ):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Payment method not found",
        )
    if db_payment_method.user_id is None:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"System payment methods cannot be {action}",
        )
    return db_payment_method


@router.post("/", response_model=PaymentMethodResponse, status_code=status.HTTP_201_CREATED)
def create_payment_method(
    payment_method: PaymentMethodCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    # Prevent collisions with system-shared methods or the user's own methods without probing other users.
    existing_pm = (
        db.query(PaymentMethod)
        .filter(
            _accessible_filter(current_user.id),
            PaymentMethod.name == payment_method.name,
        )
        .first()
    )

    if existing_pm:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Payment method with this name already exists"
        )

    db_payment_method = PaymentMethod(
        **payment_method.model_dump(),
        user_id=current_user.id,
    )
    db.add(db_payment_method)
    db.commit()
    db.refresh(db_payment_method)
    return db_payment_method

@router.get("/", response_model=List[PaymentMethodResponse])
def list_payment_methods(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    return (
        db.query(PaymentMethod)
        .filter(_accessible_filter(current_user.id))
        .order_by(PaymentMethod.name)
        .all()
    )

@router.get("/{payment_method_id}", response_model=PaymentMethodResponse)
def get_payment_method(
    payment_method_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    payment_method = (
        db.query(PaymentMethod)
        .filter(
            PaymentMethod.id == payment_method_id,
            _accessible_filter(current_user.id),
        )
        .first()
    )
    if not payment_method:
        raise HTTPException(status_code=404, detail="Payment method not found")
    return payment_method

@router.put("/{payment_method_id}", response_model=PaymentMethodResponse)
def update_payment_method(
    payment_method_id: int,
    payment_method_update: PaymentMethodUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_payment_method = _get_owned_mutable_payment_method(
        db, payment_method_id, current_user.id, action="modified"
    )

    update_data = payment_method_update.model_dump(exclude_unset=True)

    if "name" in update_data:
        if update_data["name"] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="Payment method name cannot be null",
            )
        if update_data["name"] != db_payment_method.name:
            existing_pm = (
                db.query(PaymentMethod)
                .filter(
                    _accessible_filter(current_user.id),
                    PaymentMethod.name == update_data["name"],
                    PaymentMethod.id != payment_method_id,
                )
                .first()
            )

            if existing_pm:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Payment method with this name already exists"
                )

    for key, value in update_data.items():
        setattr(db_payment_method, key, value)

    db.commit()
    db.refresh(db_payment_method)
    return db_payment_method

@router.delete("/{payment_method_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_payment_method(
    payment_method_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    _get_owned_mutable_payment_method(
        db, payment_method_id, current_user.id, action="deleted"
    )

    try:
        # Use direct DB execution to avoid ORM automatic foreign key nulling
        # This properly tests and triggers database-level ON DELETE RESTRICT constraints
        db.execute(
            delete(PaymentMethod).where(
                PaymentMethod.id == payment_method_id,
                PaymentMethod.user_id == current_user.id,
            )
        )
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot delete payment method because it is referenced by one or more transactions"
        )
    return None
