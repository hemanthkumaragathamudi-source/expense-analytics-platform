from decimal import Decimal
from typing import Annotated, Optional

from pydantic import BaseModel, ConfigDict, Field, PlainSerializer, field_validator

from app.core.currency import validate_currency_code

NumericFloat = Annotated[Decimal, PlainSerializer(lambda v: float(v), return_type=float)]


class BudgetBase(BaseModel):
    category_id: int
    amount: Decimal = Field(..., gt=Decimal("0.0"), description="Budget amount must be positive")
    month: int = Field(..., ge=1, le=12, description="Month must be between 1 and 12")
    year: int = Field(..., ge=1900, le=9999, description="Year must be a valid four-digit year")


class BudgetCreate(BudgetBase):
    currency: Optional[str] = None

    @field_validator("currency", mode="before")
    @classmethod
    def normalize_currency(cls, value: object) -> Optional[str]:
        if value is None:
            return None
        return validate_currency_code(value)


class BudgetUpdate(BaseModel):
    category_id: Optional[int] = None
    amount: Optional[Decimal] = Field(None, gt=Decimal("0.0"), description="Budget amount must be positive")
    currency: Optional[str] = None
    month: Optional[int] = Field(None, ge=1, le=12, description="Month must be between 1 and 12")
    year: Optional[int] = Field(None, ge=1900, le=9999, description="Year must be a valid four-digit year")

    @field_validator("currency", mode="before")
    @classmethod
    def normalize_currency(cls, value: object) -> Optional[str]:
        if value is None:
            return None
        return validate_currency_code(value)


class BudgetResponse(BaseModel):
    id: int
    user_id: int
    category_id: int
    amount: NumericFloat
    currency: str
    month: int
    year: int

    model_config = ConfigDict(from_attributes=True)
