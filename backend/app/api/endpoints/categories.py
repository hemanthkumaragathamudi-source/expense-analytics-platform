from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError
from typing import List, Optional
from sqlalchemy import delete

from app.core.database import get_db
from app.models.models import Category, CategoryType, User
from app.schemas.category import CategoryCreate, CategoryResponse, CategoryUpdate
from app.api.deps import get_current_user

router = APIRouter()


def _ensure_unique_category(
    db: Session,
    user_id: int,
    name: str,
    cat_type: CategoryType,
    exclude_category_id: Optional[int] = None,
) -> None:
    """Enforce (user_id, name, type) uniqueness matching uix_user_category_name_type."""
    query = db.query(Category).filter(
        Category.user_id == user_id,
        Category.name == name,
        Category.type == cat_type,
    )
    if exclude_category_id is not None:
        query = query.filter(Category.id != exclude_category_id)
    if query.first():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Category with this name and type already exists for this user",
        )


@router.post("/", response_model=CategoryResponse, status_code=status.HTTP_201_CREATED)
def create_category(
    category: CategoryCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    _ensure_unique_category(db, current_user.id, category.name, category.type)

    db_category = Category(
        **category.model_dump(),
        user_id=current_user.id
    )
    db.add(db_category)
    db.commit()
    db.refresh(db_category)
    return db_category

@router.get("/", response_model=List[CategoryResponse])
def list_categories(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    return db.query(Category).filter(Category.user_id == current_user.id).order_by(Category.name).all()

@router.get("/{category_id}", response_model=CategoryResponse)
def get_category(
    category_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    category = db.query(Category).filter(Category.id == category_id, Category.user_id == current_user.id).first()
    if not category:
        raise HTTPException(status_code=404, detail="Category not found")
    return category

@router.put("/{category_id}", response_model=CategoryResponse)
def update_category(
    category_id: int,
    category_update: CategoryUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_category = db.query(Category).filter(Category.id == category_id, Category.user_id == current_user.id).first()
    if not db_category:
        raise HTTPException(status_code=404, detail="Category not found")

    update_data = category_update.model_dump(exclude_unset=True)

    if "name" in update_data and update_data["name"] is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Category name cannot be null",
        )
    if "type" in update_data and update_data["type"] is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Category type cannot be null",
        )

    new_name = update_data.get("name", db_category.name)
    new_type = update_data.get("type", db_category.type)

    # Check (user_id, name, type) uniqueness when name or type changes, excluding current record
    if new_name != db_category.name or new_type != db_category.type:
        _ensure_unique_category(
            db,
            current_user.id,
            new_name,
            new_type,
            exclude_category_id=category_id,
        )

    for key, value in update_data.items():
        setattr(db_category, key, value)

    db.commit()
    db.refresh(db_category)
    return db_category

@router.delete("/{category_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_category(
    category_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db_category = db.query(Category).filter(Category.id == category_id, Category.user_id == current_user.id).first()
    if not db_category:
        raise HTTPException(status_code=404, detail="Category not found")

    try:
        # Use direct DB execution to avoid ORM automatic foreign key nulling
        # This properly tests and triggers database-level ON DELETE RESTRICT constraints
        db.execute(delete(Category).where(Category.id == category_id))
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot delete category because it is referenced by one or more transactions"
        )
    return None
