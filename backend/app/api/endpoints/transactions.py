from decimal import Decimal
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import or_
from sqlalchemy.orm import Session
from typing import List

from app.core.currency import quantize_monetary, validate_currency_code
from app.core.database import get_db
from app.models.models import Transaction, User, Category, PaymentMethod
from datetime import date
from typing import Optional

from app.models.models import TransactionType
from app.schemas.transaction import TransactionCreate, TransactionResponse, TransactionUpdate
from app.api.deps import get_current_user

router = APIRouter()


def _get_owned_category(db: Session, category_id: int, user_id: int) -> Category:
    """Return a category owned by user_id or raise 404 without disclosing other users' IDs."""
    category = (
        db.query(Category)
        .filter(Category.id == category_id, Category.user_id == user_id)
        .first()
    )
    if not category:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Category not found")
    return category


def _get_accessible_payment_method(
    db: Session, payment_method_id: int, user_id: int
) -> PaymentMethod:
    """Return a system-shared or user-owned payment method, or raise 404 without disclosing private IDs."""
    payment_method = (
        db.query(PaymentMethod)
        .filter(
            PaymentMethod.id == payment_method_id,
            or_(PaymentMethod.user_id.is_(None), PaymentMethod.user_id == user_id),
        )
        .first()
    )
    if not payment_method:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Payment method not found"
        )
    return payment_method


@router.post("/", response_model=TransactionResponse, status_code=status.HTTP_201_CREATED)
def create_transaction(
    transaction: TransactionCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    if transaction.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="Not authorized to create transaction for another user")

    # Check if user exists
    user = db.query(User).filter(User.id == current_user.id).first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    # Global categories are not supported; category must exist and belong to the authenticated user.
    _get_owned_category(db, transaction.category_id, current_user.id)

    # Check if payment method exists and is system-shared or owned by user (if provided)
    if transaction.payment_method_id is not None:
        _get_accessible_payment_method(db, transaction.payment_method_id, current_user.id)

    resolved_currency = transaction.currency or current_user.display_currency
    try:
        quantized_amount = quantize_monetary(transaction.amount, resolved_currency)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from None
    if quantized_amount <= Decimal("0"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"Amount must be positive after rounding for {resolved_currency}",
        )

    payload_data = transaction.model_dump(exclude={"user_id", "amount", "currency"})
    db_transaction = Transaction(
        **payload_data,
        user_id=current_user.id,
        amount=quantized_amount,
        currency=resolved_currency,
    )
    db.add(db_transaction)
    db.commit()
    db.refresh(db_transaction)
    return db_transaction

@router.get("/{transaction_id}", response_model=TransactionResponse)
def get_transaction(
    transaction_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    transaction = db.query(Transaction).filter(Transaction.id == transaction_id, Transaction.user_id == current_user.id).first()
    if not transaction:
        raise HTTPException(status_code=404, detail="Transaction not found")
    return transaction

@router.get("/", response_model=List[TransactionResponse])
def list_transactions(
    user_id: Optional[int] = None,
    category_id: Optional[int] = None,
    transaction_type: Optional[TransactionType] = None,
    currency: Optional[str] = Query(default=None),
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    query = db.query(Transaction).filter(Transaction.user_id == current_user.id)

    if user_id is not None and user_id != current_user.id:
        raise HTTPException(status_code=403, detail="Not authorized to access transactions of another user")
    if category_id is not None:
        query = query.filter(Transaction.category_id == category_id)
    if transaction_type is not None:
        query = query.filter(Transaction.transaction_type == transaction_type)
    if currency is not None:
        try:
            normalized_currency = validate_currency_code(currency)
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from None
        query = query.filter(Transaction.currency == normalized_currency)
    if start_date is not None:
        query = query.filter(Transaction.date >= start_date)
    if end_date is not None:
        query = query.filter(Transaction.date <= end_date)

    query = query.order_by(Transaction.date.desc(), Transaction.id.desc())
    return query.all()

@router.put("/{transaction_id}", response_model=TransactionResponse)
def update_transaction(
    transaction_id: int,
    transaction_update: TransactionUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_transaction = db.query(Transaction).filter(Transaction.id == transaction_id, Transaction.user_id == current_user.id).first()
    if not db_transaction:
        raise HTTPException(status_code=404, detail="Transaction not found")

    update_data = transaction_update.model_dump(exclude_unset=True)

    if "category_id" in update_data:
        if update_data["category_id"] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="Category ID cannot be null",
            )
        _get_owned_category(db, update_data["category_id"], current_user.id)

    if "payment_method_id" in update_data and update_data["payment_method_id"] is not None:
        _get_accessible_payment_method(db, update_data["payment_method_id"], current_user.id)

    for non_null_field in ("date", "amount", "currency", "transaction_type"):
        if non_null_field in update_data and update_data[non_null_field] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=f"{non_null_field} cannot be null",
            )

    effective_currency = update_data.get("currency", db_transaction.currency)
    if "amount" in update_data or "currency" in update_data:
        raw_amount = update_data.get("amount", db_transaction.amount)
        try:
            quantized_amount = quantize_monetary(raw_amount, effective_currency)
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from None
        if quantized_amount <= Decimal("0"):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=f"Amount must be positive after rounding for {effective_currency}",
            )
        update_data["amount"] = quantized_amount

    for key, value in update_data.items():
        setattr(db_transaction, key, value)

    db.commit()
    db.refresh(db_transaction)
    return db_transaction

@router.delete("/{transaction_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_transaction(
    transaction_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_transaction = db.query(Transaction).filter(Transaction.id == transaction_id, Transaction.user_id == current_user.id).first()
    if not db_transaction:
        raise HTTPException(status_code=404, detail="Transaction not found")

    db.delete(db_transaction)
    db.commit()
    return None
