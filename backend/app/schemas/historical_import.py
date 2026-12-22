import datetime
from decimal import Decimal
from typing import Any, List, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.core.currency import quantize_monetary, validate_currency_code
from app.models.models import CategoryType, TransactionType


class StrictBaseSchema(BaseModel):
    model_config = ConfigDict(extra="forbid")


class ImportCategoryItem(StrictBaseSchema):
    name: str = Field(..., min_length=1, max_length=100, description="Category name")
    type: CategoryType = Field(default=CategoryType.EXPENSE, description="Category type (EXPENSE or INCOME)")

    @field_validator("name", mode="after")
    @classmethod
    def clean_name(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("Category name cannot be empty or whitespace only")
        return cleaned


class ImportBudgetItem(StrictBaseSchema):
    category_name: str = Field(..., min_length=1, max_length=100, description="Target category name")
    amount: Decimal = Field(..., gt=Decimal("0.00"), description="Budget amount, must be positive")
    month: int = Field(..., ge=1, le=12, description="Month (1-12)")
    year: int = Field(..., ge=1900, le=9999, description="Four-digit year")
    currency: Optional[str] = Field(default=None, description="Optional ISO 4217 currency code")

    @field_validator("category_name", mode="after")
    @classmethod
    def clean_category_name(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("Category name cannot be empty or whitespace only")
        return cleaned

    @field_validator("currency", mode="before")
    @classmethod
    def normalize_currency(cls, v: Any) -> Optional[str]:
        if v is None:
            return None
        return validate_currency_code(v)

    @model_validator(mode="after")
    def validate_amount_precision(self):
        target_currency = self.currency or "USD"
        quantized = quantize_monetary(self.amount, target_currency)
        if quantized <= Decimal("0"):
            raise ValueError("Amount must be positive after rounding to currency precision")
        self.amount = quantized
        return self


class ImportTransactionItem(StrictBaseSchema):
    date: datetime.date = Field(..., description="Transaction date (YYYY-MM-DD)")
    amount: Decimal = Field(..., gt=Decimal("0.00"), description="Transaction amount, must be positive")
    transaction_type: TransactionType = Field(default=TransactionType.EXPENSE, description="EXPENSE or INCOME")
    category_name: str = Field(..., min_length=1, max_length=100, description="Associated category name")
    currency: Optional[str] = Field(default=None, description="Optional ISO 4217 currency code")
    payment_method_name: Optional[str] = Field(default=None, description="Optional payment method name")
    description: Optional[str] = Field(default=None, max_length=255, description="Optional transaction description")
    notes: Optional[str] = Field(default=None, max_length=1000, description="Optional transaction notes")

    @field_validator("category_name", mode="after")
    @classmethod
    def clean_category_name(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("Category name cannot be empty or whitespace only")
        return cleaned

    @field_validator("currency", mode="before")
    @classmethod
    def normalize_currency(cls, v: Any) -> Optional[str]:
        if v is None:
            return None
        return validate_currency_code(v)

    @field_validator("payment_method_name", mode="after")
    @classmethod
    def clean_payment_method_name(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        cleaned = v.strip()
        return cleaned if cleaned else None

    @model_validator(mode="after")
    def validate_amount_precision(self):
        target_currency = self.currency or "USD"
        quantized = quantize_monetary(self.amount, target_currency)
        if quantized <= Decimal("0"):
            raise ValueError("Amount must be positive after rounding to currency precision")
        self.amount = quantized
        return self


class HistoricalImportRequest(StrictBaseSchema):
    default_currency: Optional[str] = Field(
        default=None,
        description="Optional fallback ISO 4217 currency code for records omitting currency",
    )
    use_display_currency_for_missing: bool = Field(
        default=False,
        description="Explicit user confirmation to assign display_currency to legacy records omitting currency",
    )
    categories: List[ImportCategoryItem] = Field(default_factory=list, description="Categories to import")
    budgets: List[ImportBudgetItem] = Field(default_factory=list, description="Budgets to import")
    transactions: List[ImportTransactionItem] = Field(default_factory=list, description="Transactions to import")

    @field_validator("default_currency", mode="before")
    @classmethod
    def normalize_default_currency(cls, v: Any) -> Optional[str]:
        if v is None:
            return None
        return validate_currency_code(v)

    @model_validator(mode="before")
    @classmethod
    def reject_unsupported_sections(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "users" in data:
                raise ValueError(
                    "The 'users' section is unsupported. Authenticated imports are strictly scoped to the logged-in user."
                )
            if "payment_methods" in data:
                raise ValueError(
                    "The 'payment_methods' section is unsupported. System payment methods cannot be created via import."
                )
        return data


class EntityImportSummary(StrictBaseSchema):
    processed: int = 0
    created: int = 0
    skipped: int = 0


class HistoricalImportResponse(StrictBaseSchema):
    success: bool = True
    message: str
    categories: EntityImportSummary = Field(default_factory=EntityImportSummary)
    budgets: EntityImportSummary = Field(default_factory=EntityImportSummary)
    transactions: EntityImportSummary = Field(default_factory=EntityImportSummary)
    warnings: List[str] = Field(default_factory=list)
