from datetime import date
from decimal import Decimal
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.currency import list_supported_currencies, validate_currency_code
from app.core.database import get_db
from app.models.models import ExchangeRate, User
from app.schemas.exchange_rate import (
    CurrencyConversionResponse,
    CurrencyInfoResponse,
    ExchangeRateResponse,
    ExchangeRateSyncRequest,
    ExchangeRateSyncResponse,
    ManualExchangeRateCreate,
)
from app.services.exchange_rate_service import (
    convert_amount,
    sync_frankfurter_rates,
    upsert_manual_rate,
)

router = APIRouter()


@router.get("/currencies", response_model=List[CurrencyInfoResponse])
def get_supported_currencies(current_user: User = Depends(get_current_user)):
    return [
        CurrencyInfoResponse(
            code=spec.code,
            name=spec.name,
            symbol=spec.symbol,
            decimal_digits=spec.decimal_digits,
        )
        for spec in list_supported_currencies()
    ]


@router.get("/", response_model=List[ExchangeRateResponse])
def list_exchange_rates(
    base_currency: Optional[str] = Query(default=None),
    quote_currency: Optional[str] = Query(default=None),
    rate_date: Optional[date] = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    query = db.query(ExchangeRate).filter(
        or_(ExchangeRate.user_id.is_(None), ExchangeRate.user_id == current_user.id)
    )
    if base_currency is not None:
        try:
            query = query.filter(
                ExchangeRate.base_currency == validate_currency_code(base_currency)
            )
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from None
    if quote_currency is not None:
        try:
            query = query.filter(
                ExchangeRate.quote_currency == validate_currency_code(quote_currency)
            )
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from None
    if rate_date is not None:
        query = query.filter(ExchangeRate.rate_date == rate_date)

    return query.order_by(
        ExchangeRate.rate_date.desc(),
        ExchangeRate.base_currency.asc(),
        ExchangeRate.quote_currency.asc(),
    ).all()


@router.get("/convert", response_model=CurrencyConversionResponse)
def convert_currency_preview(
    amount: Decimal = Query(..., gt=Decimal("0")),
    from_currency: str = Query(...),
    to_currency: str = Query(...),
    rate_date: Optional[date] = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    try:
        src = validate_currency_code(from_currency)
        dst = validate_currency_code(to_currency)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from None

    effective_date = rate_date or date.today()
    outcome = convert_amount(
        db=db,
        amount=amount,
        from_currency=src,
        to_currency=dst,
        target_date=effective_date,
        user_id=current_user.id,
    )
    if outcome.converted_amount is None or outcome.quote is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=outcome.missing_reason or f"Exchange rate unavailable for {src} -> {dst}",
        )

    return CurrencyConversionResponse(
        amount=float(amount),
        from_currency=src,
        to_currency=dst,
        converted_amount=float(outcome.converted_amount),
        rate=float(outcome.quote.rate),
        rate_date=outcome.quote.rate_date,
        source=outcome.quote.source,
    )


@router.post("/manual", response_model=ExchangeRateResponse, status_code=status.HTTP_201_CREATED)
def create_or_update_manual_exchange_rate(
    payload: ManualExchangeRateCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return upsert_manual_rate(
        db=db,
        user_id=current_user.id,
        base_currency=payload.base_currency,
        quote_currency=payload.quote_currency,
        rate=payload.rate,
        rate_date=payload.rate_date,
    )


@router.post("/sync", response_model=ExchangeRateSyncResponse)
def sync_exchange_rates_endpoint(
    payload: ExchangeRateSyncRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    effective_date, rates = sync_frankfurter_rates(
        db=db,
        base_currency=payload.base_currency,
        target_currencies=payload.target_currencies,
        rate_date=payload.rate_date,
    )
    return ExchangeRateSyncResponse(
        base_currency=payload.base_currency,
        rate_date=effective_date,
        synced_count=len(rates),
        source="frankfurter",
        rates=rates,
    )
