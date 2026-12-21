from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
import logging
from typing import List, Optional, Tuple

from fastapi import HTTPException, status
import httpx
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.core.currency import SUPPORTED_CURRENCIES, quantize_monetary, validate_currency_code
from app.models.models import ExchangeRate

logger = logging.getLogger(__name__)

FRANKFURTER_API_BASE_URL = "https://api.frankfurter.dev/v1"
MAX_RATE_STALENESS_DAYS = 14
RATE_QUANTUM = Decimal("0.00000001")


@dataclass(frozen=True)
class ConversionQuote:
    rate: Decimal
    rate_date: date
    source: str


@dataclass(frozen=True)
class ConversionOutcome:
    converted_amount: Optional[Decimal]
    quote: Optional[ConversionQuote]
    missing_reason: Optional[str] = None


def _row_to_decimal(rate_val: object) -> Decimal:
    return rate_val if isinstance(rate_val, Decimal) else Decimal(str(rate_val))


def _query_candidates(
    db: Session,
    from_currency: str,
    to_currency: str,
    target_date: date,
    user_id: Optional[int],
    max_staleness_days: int,
) -> List[ExchangeRate]:
    earliest_date = target_date - timedelta(days=max_staleness_days)
    query = db.query(ExchangeRate).filter(
        ExchangeRate.rate_date <= target_date,
        ExchangeRate.rate_date >= earliest_date,
        or_(
            (ExchangeRate.base_currency == from_currency)
            & (ExchangeRate.quote_currency == to_currency),
            (ExchangeRate.base_currency == to_currency)
            & (ExchangeRate.quote_currency == from_currency),
        ),
    )
    if user_id is not None:
        query = query.filter(
            or_(ExchangeRate.user_id.is_(None), ExchangeRate.user_id == user_id)
        )
    else:
        query = query.filter(ExchangeRate.user_id.is_(None))
    return query.all()


def _select_direct_or_inverse_quote(
    db: Session,
    from_currency: str,
    to_currency: str,
    target_date: date,
    user_id: Optional[int],
    max_staleness_days: int,
) -> Optional[ConversionQuote]:
    rows = _query_candidates(
        db=db,
        from_currency=from_currency,
        to_currency=to_currency,
        target_date=target_date,
        user_id=user_id,
        max_staleness_days=max_staleness_days,
    )
    if not rows:
        return None

    def priority_key(row: ExchangeRate) -> Tuple[date, int, int, int, int]:
        is_direct = 1 if row.base_currency == from_currency else 0
        is_user_override = 1 if row.user_id is not None else 0
        is_manual = 1 if row.source == "manual" else 0
        return (row.rate_date, is_user_override, is_manual, is_direct, row.id)

    best = max(rows, key=priority_key)
    raw_rate = _row_to_decimal(best.rate)
    if raw_rate <= Decimal("0"):
        return None

    if best.base_currency == from_currency and best.quote_currency == to_currency:
        effective_rate = raw_rate.quantize(RATE_QUANTUM, rounding=ROUND_HALF_UP)
    else:
        effective_rate = (Decimal("1") / raw_rate).quantize(
            RATE_QUANTUM, rounding=ROUND_HALF_UP
        )

    return ConversionQuote(
        rate=effective_rate,
        rate_date=best.rate_date,
        source=best.source,
    )


def lookup_exchange_rate(
    db: Session,
    from_currency: str,
    to_currency: str,
    target_date: date,
    user_id: Optional[int] = None,
    max_staleness_days: int = MAX_RATE_STALENESS_DAYS,
) -> Optional[ConversionQuote]:
    """
    Look up the most recent applicable rate on or before `target_date` within `max_staleness_days`.

    Resolution order:
    1. Identity conversion (rate = 1) when from_currency == to_currency.
    2. Direct or inverse pair from database cache (preferring freshest date, then user manual fallback).
    3. Single-hop triangulation via EUR or USD when both legs exist within the staleness window.
    Returns None when no valid non-stale rate exists (never returns a fabricated 1.0 fallback).
    """
    src = validate_currency_code(from_currency)
    dst = validate_currency_code(to_currency)
    if src == dst:
        return ConversionQuote(rate=Decimal("1"), rate_date=target_date, source="identity")

    direct_or_inverse = _select_direct_or_inverse_quote(
        db=db,
        from_currency=src,
        to_currency=dst,
        target_date=target_date,
        user_id=user_id,
        max_staleness_days=max_staleness_days,
    )
    if direct_or_inverse is not None:
        return direct_or_inverse

    for pivot in ("EUR", "USD"):
        if pivot in (src, dst):
            continue
        leg1 = _select_direct_or_inverse_quote(
            db=db,
            from_currency=src,
            to_currency=pivot,
            target_date=target_date,
            user_id=user_id,
            max_staleness_days=max_staleness_days,
        )
        leg2 = _select_direct_or_inverse_quote(
            db=db,
            from_currency=pivot,
            to_currency=dst,
            target_date=target_date,
            user_id=user_id,
            max_staleness_days=max_staleness_days,
        )
        if leg1 is not None and leg2 is not None:
            combined_rate = (leg1.rate * leg2.rate).quantize(
                RATE_QUANTUM, rounding=ROUND_HALF_UP
            )
            effective_date = min(leg1.rate_date, leg2.rate_date)
            combined_source = (
                leg1.source if leg1.source == leg2.source else f"{leg1.source}+{leg2.source}"
            )
            return ConversionQuote(
                rate=combined_rate,
                rate_date=effective_date,
                source=combined_source,
            )

    return None


def convert_amount(
    db: Session,
    amount: Decimal | float | int | str,
    from_currency: str,
    to_currency: str,
    target_date: date,
    user_id: Optional[int] = None,
    max_staleness_days: int = MAX_RATE_STALENESS_DAYS,
) -> ConversionOutcome:
    """Convert a monetary amount using Decimal precision and target-currency minor units."""
    src = validate_currency_code(from_currency)
    dst = validate_currency_code(to_currency)
    dec_amount = quantize_monetary(amount, src)

    quote = lookup_exchange_rate(
        db=db,
        from_currency=src,
        to_currency=dst,
        target_date=target_date,
        user_id=user_id,
        max_staleness_days=max_staleness_days,
    )
    if quote is None:
        return ConversionOutcome(
            converted_amount=None,
            quote=None,
            missing_reason=(
                f"No non-stale exchange rate found for {src} -> {dst} "
                f"within {max_staleness_days} days on or before {target_date.isoformat()}."
            ),
        )

    converted = quantize_monetary(dec_amount * quote.rate, dst)
    return ConversionOutcome(converted_amount=converted, quote=quote)


def upsert_manual_rate(
    db: Session,
    user_id: int,
    base_currency: str,
    quote_currency: str,
    rate: Decimal,
    rate_date: date,
) -> ExchangeRate:
    """Create or update a user-scoped manual fallback exchange rate."""
    base = validate_currency_code(base_currency)
    quote = validate_currency_code(quote_currency)
    if base == quote:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="base_currency and quote_currency must be different",
        )
    quantized_rate = rate.quantize(RATE_QUANTUM, rounding=ROUND_HALF_UP)
    if quantized_rate <= Decimal("0"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Exchange rate must be positive",
        )

    existing = (
        db.query(ExchangeRate)
        .filter(
            ExchangeRate.user_id == user_id,
            ExchangeRate.base_currency == base,
            ExchangeRate.quote_currency == quote,
            ExchangeRate.rate_date == rate_date,
            ExchangeRate.source == "manual",
        )
        .first()
    )
    if existing:
        existing.rate = quantized_rate
        db.commit()
        db.refresh(existing)
        return existing

    entry = ExchangeRate(
        user_id=user_id,
        base_currency=base,
        quote_currency=quote,
        rate=quantized_rate,
        rate_date=rate_date,
        source="manual",
    )
    db.add(entry)
    db.commit()
    db.refresh(entry)
    return entry


def sync_frankfurter_rates(
    db: Session,
    base_currency: str = "INR",
    target_currencies: Optional[List[str]] = None,
    rate_date: Optional[date] = None,
    client: Optional[httpx.Client] = None,
) -> Tuple[date, List[ExchangeRate]]:
    """
    Fetch rates from the fixed Frankfurter/ECB API and cache them in `exchange_rates`.

    SSRF safety: base URL is fixed (`FRANKFURTER_API_BASE_URL`); only validated ISO 4217 codes
    and ISO dates are transmitted as parameters.
    """
    base = validate_currency_code(base_currency)
    symbols: Optional[List[str]] = None
    if target_currencies is not None:
        symbols = sorted({validate_currency_code(c) for c in target_currencies if validate_currency_code(c) != base})
        if not symbols:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="target_currencies must include at least one currency different from base_currency",
            )

    date_segment = rate_date.isoformat() if rate_date is not None else "latest"
    params = {"base": base}
    if symbols:
        params["symbols"] = ",".join(symbols)

    owns_client = client is None
    http_client = client or httpx.Client(timeout=10.0)
    try:
        response = http_client.get(f"{FRANKFURTER_API_BASE_URL}/{date_segment}", params=params)
        if response.status_code != 200:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=f"Exchange-rate provider returned HTTP {response.status_code}.",
            )
        payload = response.json()
    except HTTPException:
        raise
    except (httpx.HTTPError, ValueError) as exc:
        logger.warning("Exchange-rate provider sync failed: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Unable to fetch exchange rates from provider.",
        ) from None
    finally:
        if owns_client:
            http_client.close()

    if not isinstance(payload, dict) or not isinstance(payload.get("rates"), dict):
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Unexpected response format from exchange-rate provider.",
        )

    try:
        effective_date = date.fromisoformat(str(payload["date"]))
    except (KeyError, ValueError) as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Exchange-rate provider returned an invalid rate date.",
        ) from exc

    saved_rates: List[ExchangeRate] = []
    for raw_quote, raw_value in sorted(payload["rates"].items()):
        quote_upper = str(raw_quote).strip().upper()
        if quote_upper not in SUPPORTED_CURRENCIES or quote_upper == base:
            continue
        try:
            dec_rate = Decimal(str(raw_value)).quantize(RATE_QUANTUM, rounding=ROUND_HALF_UP)
        except (InvalidOperation, ValueError):
            continue
        if dec_rate <= Decimal("0"):
            continue

        existing = (
            db.query(ExchangeRate)
            .filter(
                ExchangeRate.user_id.is_(None),
                ExchangeRate.base_currency == base,
                ExchangeRate.quote_currency == quote_upper,
                ExchangeRate.rate_date == effective_date,
                ExchangeRate.source == "frankfurter",
            )
            .first()
        )
        if existing:
            existing.rate = dec_rate
            saved_rates.append(existing)
        else:
            row = ExchangeRate(
                user_id=None,
                base_currency=base,
                quote_currency=quote_upper,
                rate=dec_rate,
                rate_date=effective_date,
                source="frankfurter",
            )
            db.add(row)
            saved_rates.append(row)

    db.commit()
    for row in saved_rates:
        db.refresh(row)
    return effective_date, saved_rates
