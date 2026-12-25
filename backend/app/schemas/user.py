from datetime import datetime
from typing import Any, Optional
from pydantic import BaseModel, ConfigDict, EmailStr, Field, computed_field, field_validator

from app.core.currency import DEFAULT_CURRENCY, validate_currency_code


class UserBase(BaseModel):
    username: str
    email: EmailStr


class UserCreate(UserBase):
    password: str
    display_currency: str = DEFAULT_CURRENCY
    reporting_currency: Optional[str] = None

    @field_validator("display_currency", mode="before")
    @classmethod
    def validate_display_currency(cls, value: Any) -> str:
        if value is None:
            return DEFAULT_CURRENCY
        return validate_currency_code(value)

    @field_validator("reporting_currency", mode="before")
    @classmethod
    def validate_reporting_currency(cls, value: Any) -> Optional[str]:
        if value is None:
            return None
        return validate_currency_code(value)


class UserCurrencyPreferencesUpdate(BaseModel):
    display_currency: Optional[str] = None
    reporting_currency: Optional[str] = None

    @field_validator("display_currency", "reporting_currency", mode="before")
    @classmethod
    def validate_optional_currency(cls, value: Any) -> Optional[str]:
        if value is None:
            return None
        return validate_currency_code(value)


class UserResponse(UserBase):
    id: int
    display_currency: str = DEFAULT_CURRENCY
    reporting_currency: Optional[str] = None
    created_at: datetime

    @computed_field
    @property
    def effective_reporting_currency(self) -> str:
        return self.reporting_currency or self.display_currency

    model_config = ConfigDict(from_attributes=True)


class Token(BaseModel):
    access_token: str
    token_type: str


class AccountDeleteRequest(BaseModel):
    password: str = Field(..., min_length=1)


class TokenPayload(BaseModel):
    sub: int

    @field_validator("sub", mode="before")
    @classmethod
    def validate_positive_int_sub(cls, value: Any) -> int:
        if isinstance(value, bool):
            raise ValueError("JWT subject must be a positive integer")
        if isinstance(value, int):
            parsed = value
        elif isinstance(value, str):
            if not value.isascii() or not value.isdigit():
                raise ValueError("JWT subject must be a positive integer")
            parsed = int(value)
        else:
            raise ValueError("JWT subject must be a positive integer")

        if parsed <= 0:
            raise ValueError("JWT subject must be a positive integer")
        return parsed
