from datetime import date as DateType, datetime
from decimal import Decimal
from typing import Annotated, Optional

from pydantic import BaseModel, ConfigDict, Field, PlainSerializer, field_validator

from app.core.currency import validate_currency_code
from app.models.models import TransactionType

NumericFloat = Annotated[Decimal, PlainSerializer(lambda v: float(v), return_type=float)]


class TransactionBase(BaseModel):
    date: DateType
    category_id: int
    description: Optional[str] = None
    amount: Decimal = Field(..., gt=Decimal("0"), description="Amount must be greater than 0")
    transaction_type: TransactionType
    payment_method_id: Optional[int] = None
    notes: Optional[str] = None


class TransactionCreate(TransactionBase):
    user_id: int
    currency: Optional[str] = None

    @field_validator("currency", mode="before")
    @classmethod
    def normalize_currency(cls, value: object) -> Optional[str]:
        if value is None:
            return None
        return validate_currency_code(value)


class TransactionUpdate(BaseModel):
    date: Optional[DateType] = None
    category_id: Optional[int] = None
    description: Optional[str] = None
    amount: Optional[Decimal] = Field(None, gt=Decimal("0"), description="Amount must be greater than 0")
    currency: Optional[str] = None
    transaction_type: Optional[TransactionType] = None
    payment_method_id: Optional[int] = None
    notes: Optional[str] = None

    @field_validator("currency", mode="before")
    @classmethod
    def normalize_currency(cls, value: object) -> Optional[str]:
        if value is None:
            return None
        return validate_currency_code(value)


class TransactionResponse(BaseModel):
    id: int
    user_id: int
    date: DateType
    category_id: int
    description: Optional[str] = None
    amount: NumericFloat
    currency: str
    transaction_type: TransactionType
    payment_method_id: Optional[int] = None
    notes: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)
