from datetime import date as DateType, datetime
from decimal import Decimal
from typing import Annotated, List, Optional

from pydantic import BaseModel, ConfigDict, Field, PlainSerializer, field_validator, model_validator

from app.core.currency import validate_currency_code

NumericFloat = Annotated[Decimal, PlainSerializer(lambda v: float(v), return_type=float)]


class CurrencyInfoResponse(BaseModel):
    code: str
    name: str
    symbol: str
    decimal_digits: int


class ExchangeRateResponse(BaseModel):
    id: int
    user_id: Optional[int] = None
    base_currency: str
    quote_currency: str
    rate: NumericFloat
    rate_date: DateType
    source: str
    fetched_at: datetime

    model_config = ConfigDict(from_attributes=True)


class ManualExchangeRateCreate(BaseModel):
    base_currency: str
    quote_currency: str
    rate: Decimal = Field(..., gt=Decimal("0"), description="Exchange rate must be greater than 0")
    rate_date: DateType

    @field_validator("base_currency", "quote_currency", mode="before")
    @classmethod
    def normalize_currency(cls, value: object) -> str:
        return validate_currency_code(value)

    @model_validator(mode="after")
    def validate_distinct_currencies(self):
        if self.base_currency == self.quote_currency:
            raise ValueError("base_currency and quote_currency must be different")
        return self


class ExchangeRateSyncRequest(BaseModel):
    base_currency: str = Field(default="INR")
    target_currencies: Optional[List[str]] = None
    rate_date: Optional[DateType] = None

    @field_validator("base_currency", mode="before")
    @classmethod
    def normalize_base(cls, value: object) -> str:
        return validate_currency_code(value)

    @field_validator("target_currencies", mode="before")
    @classmethod
    def normalize_targets(cls, value: Optional[List[object]]) -> Optional[List[str]]:
        if value is None:
            return None
        return [validate_currency_code(item) for item in value]


class ExchangeRateSyncResponse(BaseModel):
    base_currency: str
    rate_date: DateType
    synced_count: int
    source: str
    rates: List[ExchangeRateResponse]


class CurrencyConversionResponse(BaseModel):
    amount: float
    from_currency: str
    to_currency: str
    converted_amount: float
    rate: float
    rate_date: DateType
    source: str
