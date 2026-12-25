from decimal import Decimal
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from typing import List

from app.core.currency import quantize_monetary
from app.core.database import get_db
from app.models.models import Budget, User, Category
from app.schemas.budget import BudgetCreate, BudgetResponse, BudgetUpdate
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
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Category not found",
        )
    return category


@router.post("/", response_model=BudgetResponse, status_code=status.HTTP_201_CREATED)
def create_budget(
    budget: BudgetCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    # Global categories are not supported; category must exist and belong to the authenticated user.
    _get_owned_category(db, budget.category_id, current_user.id)

    # Verify uniqueness: user_id, category_id, month, year
    existing_budget = db.query(Budget).filter(
        Budget.user_id == current_user.id,
        Budget.category_id == budget.category_id,
        Budget.month == budget.month,
        Budget.year == budget.year
    ).first()

    if existing_budget:
        raise HTTPException(
            status_code=400,
            detail="A budget for this category, month, and year already exists"
        )

    resolved_currency = budget.currency or current_user.display_currency
    try:
        quantized_amount = quantize_monetary(budget.amount, resolved_currency)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from None
    if quantized_amount <= Decimal("0"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"Budget amount must be positive after rounding for {resolved_currency}",
        )

    db_budget = Budget(
        user_id=current_user.id,
        category_id=budget.category_id,
        amount=quantized_amount,
        currency=resolved_currency,
        month=budget.month,
        year=budget.year
    )
    db.add(db_budget)
    db.commit()
    db.refresh(db_budget)
    return db_budget

@router.get("/", response_model=List[BudgetResponse])
def list_budgets(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    budgets = db.query(Budget).filter(Budget.user_id == current_user.id).order_by(Budget.year.desc(), Budget.month.desc()).all()
    return budgets

@router.get("/{budget_id}", response_model=BudgetResponse)
def get_budget(
    budget_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    budget = db.query(Budget).filter(Budget.id == budget_id).first()
    if not budget:
        raise HTTPException(status_code=404, detail="Budget not found")
    if budget.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="Not authorized to access this budget")

    return budget

@router.put("/{budget_id}", response_model=BudgetResponse)
def update_budget(
    budget_id: int,
    budget_update: BudgetUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_budget = db.query(Budget).filter(Budget.id == budget_id).first()
    if not db_budget:
        raise HTTPException(status_code=404, detail="Budget not found")
    if db_budget.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="Not authorized to update this budget")

    update_data = budget_update.model_dump(exclude_unset=True)

    if "category_id" in update_data:
        if update_data["category_id"] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="Category ID cannot be null",
            )
        _get_owned_category(db, update_data["category_id"], current_user.id)

    for non_null_field in ("amount", "currency", "month", "year"):
        if non_null_field in update_data and update_data[non_null_field] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=f"{non_null_field} cannot be null",
            )

    effective_currency = update_data.get("currency", db_budget.currency)
    if "amount" in update_data or "currency" in update_data:
        raw_amount = update_data.get("amount", db_budget.amount)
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
                detail=f"Budget amount must be positive after rounding for {effective_currency}",
            )
        update_data["amount"] = quantized_amount

    # Check uniqueness if category_id, month, or year are being updated
    new_category_id = update_data.get("category_id", db_budget.category_id)
    new_month = update_data.get("month", db_budget.month)
    new_year = update_data.get("year", db_budget.year)

    if (new_category_id != db_budget.category_id or
        new_month != db_budget.month or
        new_year != db_budget.year):

        existing_budget = db.query(Budget).filter(
            Budget.user_id == current_user.id,
            Budget.category_id == new_category_id,
            Budget.month == new_month,
            Budget.year == new_year,
            Budget.id != budget_id
        ).first()

        if existing_budget:
            raise HTTPException(
                status_code=400,
                detail="A budget for this category, month, and year already exists"
            )

    for key, value in update_data.items():
        setattr(db_budget, key, value)

    db.commit()
    db.refresh(db_budget)
    return db_budget

@router.delete("/{budget_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_budget(
    budget_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_budget = db.query(Budget).filter(Budget.id == budget_id).first()
    if not db_budget:
        raise HTTPException(status_code=404, detail="Budget not found")
    if db_budget.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="Not authorized to delete this budget")

    db.delete(db_budget)
    db.commit()
    return None
