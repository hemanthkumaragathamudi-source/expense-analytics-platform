from datetime import date, timedelta
from decimal import Decimal
import httpx
import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core import security
from app.core.currency import (
    DEFAULT_CURRENCY,
    get_currency_decimal_digits,
    quantize_monetary,
    to_minor_units,
    validate_currency_code,
)
from app.core.database import get_db
from app.main import app
from app.models.models import Category, CategoryType, ExchangeRate, Transaction, TransactionType, User
from app.services.exchange_rate_service import (
    convert_amount,
    lookup_exchange_rate,
    sync_frankfurter_rates,
    upsert_manual_rate,
)


@pytest.fixture
def primary_user(db: Session) -> User:
    user = User(
        username="fx_primary",
        email="fx_primary@example.com",
        password_hash=security.get_password_hash("password123"),
        display_currency="USD",
        reporting_currency=None,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def secondary_user(db: Session) -> User:
    user = User(
        username="fx_secondary",
        email="fx_secondary@example.com",
        password_hash=security.get_password_hash("password123"),
        display_currency="INR",
        reporting_currency="EUR",
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def authed_client(db: Session, primary_user: User):
    def override_get_db():
        yield db

    def override_get_current_user():
        return primary_user

    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_current_user] = override_get_current_user
    yield TestClient(app)
    app.dependency_overrides.clear()


def test_currency_registry_and_quantization():
    assert DEFAULT_CURRENCY == "INR"
    assert validate_currency_code(" usd ") == "USD"
    assert get_currency_decimal_digits("INR") == 2
    assert get_currency_decimal_digits("JPY") == 0
    assert quantize_monetary("12.345", "USD") == Decimal("12.35")
    assert quantize_monetary("123.6", "JPY") == Decimal("124")
    assert to_minor_units("12.34", "USD") == 1234
    assert to_minor_units("124", "JPY") == 124

    with pytest.raises(ValueError):
        validate_currency_code("ZZZ")


def test_fx_lookup_direct_inverse_pivot_staleness_and_missing(db: Session):
    db.add_all(
        [
            ExchangeRate(
                user_id=None,
                base_currency="USD",
                quote_currency="INR",
                rate=Decimal("84.00000000"),
                rate_date=date(2025, 1, 10),
                source="frankfurter",
            ),
            ExchangeRate(
                user_id=None,
                base_currency="USD",
                quote_currency="EUR",
                rate=Decimal("0.92000000"),
                rate_date=date(2025, 1, 10),
                source="frankfurter",
            ),
        ]
    )
    db.commit()

    # Identity
    identity = lookup_exchange_rate(db, "INR", "INR", date(2025, 1, 12))
    assert identity is not None
    assert identity.rate == Decimal("1")

    # Direct historical lookup within 14-day window
    direct = lookup_exchange_rate(db, "USD", "INR", date(2025, 1, 15))
    assert direct is not None
    assert direct.rate == Decimal("84.00000000")

    # Inverse lookup
    inverse_out = convert_amount(db, Decimal("840.00"), "INR", "USD", date(2025, 1, 15))
    assert inverse_out.missing_reason is None
    assert inverse_out.converted_amount == Decimal("10.00")

    # Pivot lookup via USD (EUR -> INR)
    pivot_out = convert_amount(db, Decimal("92.00"), "EUR", "INR", date(2025, 1, 15))
    assert pivot_out.missing_reason is None
    assert pivot_out.converted_amount == Decimal("8400.00")

    # Future rate is not used for earlier dates; stale (> 14 days old) is rejected
    before_rate = lookup_exchange_rate(db, "USD", "INR", date(2025, 1, 9))
    assert before_rate is None
    stale_rate = lookup_exchange_rate(db, "USD", "INR", date(2025, 1, 10) + timedelta(days=20))
    assert stale_rate is None

    # Unconvertible currency never fabricates 1.0
    missing_out = convert_amount(db, Decimal("500.00"), "JPY", "INR", date(2025, 1, 15))
    assert missing_out.missing_reason is not None
    assert missing_out.converted_amount is None


def test_manual_rates_are_strictly_user_scoped(db: Session, primary_user: User, secondary_user: User):
    db.add(
        ExchangeRate(
            user_id=None,
            base_currency="USD",
            quote_currency="INR",
            rate=Decimal("84.00000000"),
            rate_date=date(2025, 2, 1),
            source="frankfurter",
        )
    )
    db.commit()

    upsert_manual_rate(
        db=db,
        user_id=primary_user.id,
        base_currency="USD",
        quote_currency="INR",
        rate=Decimal("90.00"),
        rate_date=date(2025, 2, 1),
    )

    primary_quote = lookup_exchange_rate(db, "USD", "INR", date(2025, 2, 2), user_id=primary_user.id)
    secondary_quote = lookup_exchange_rate(db, "USD", "INR", date(2025, 2, 2), user_id=secondary_user.id)
    assert primary_quote is not None and primary_quote.rate == Decimal("90.00000000")
    assert secondary_quote is not None and secondary_quote.rate == Decimal("84.00000000")


def test_sync_frankfurter_rates_upserts_and_handles_provider_failure(db: Session):
    def ok_handler(request: httpx.Request) -> httpx.Response:
        assert str(request.url).startswith("https://api.frankfurter.dev/v1/")
        return httpx.Response(
            200,
            json={
                "base": "INR",
                "date": "2025-03-10",
                "rates": {"USD": 0.0115, "EUR": 0.0106},
            },
        )

    client = httpx.Client(transport=httpx.MockTransport(ok_handler))
    resolved_date, rows = sync_frankfurter_rates(
        db, base_currency="INR", target_currencies=["USD", "EUR"], client=client
    )
    assert resolved_date == date(2025, 3, 10)
    assert len(rows) == 2

    # Second sync for same date updates existing rows without creating duplicates
    resolved_date2, rows2 = sync_frankfurter_rates(
        db, base_currency="INR", target_currencies=["USD", "EUR"], client=client
    )
    assert resolved_date2 == date(2025, 3, 10)
    assert len(rows2) == 2
    assert db.query(ExchangeRate).filter(ExchangeRate.source == "frankfurter").count() == 2

    def fail_handler(_: httpx.Request) -> httpx.Response:
        return httpx.Response(503, json={"error": "upstream unavailable"})

    fail_client = httpx.Client(transport=httpx.MockTransport(fail_handler))
    with pytest.raises(HTTPException) as exc_info:
        sync_frankfurter_rates(db, base_currency="INR", client=fail_client)
    assert exc_info.value.status_code == 502


def test_currency_preference_endpoints_preserve_existing_records(
    authed_client: TestClient, db: Session, primary_user: User
):
    cat = Category(user_id=primary_user.id, name="Groceries", type=CategoryType.EXPENSE)
    db.add(cat)
    db.commit()
    db.refresh(cat)

    tx = Transaction(
        user_id=primary_user.id,
        category_id=cat.id,
        date=date(2025, 2, 10),
        amount=Decimal("42.50"),
        currency="USD",
        transaction_type=TransactionType.EXPENSE,
    )
    db.add(tx)
    db.commit()

    # Initial user state: reporting defaults to display_currency (USD)
    me_resp = authed_client.get("/api/auth/me")
    assert me_resp.status_code == 200
    assert me_resp.json()["display_currency"] == "USD"
    assert me_resp.json()["reporting_currency"] is None
    assert me_resp.json()["effective_reporting_currency"] == "USD"

    # Update display to EUR and reporting independently to INR
    patch_resp = authed_client.patch(
        "/api/auth/me/preferences",
        json={"display_currency": "eur", "reporting_currency": "inr"},
    )
    assert patch_resp.status_code == 200
    body = patch_resp.json()
    assert body["display_currency"] == "EUR"
    assert body["reporting_currency"] == "INR"
    assert body["effective_reporting_currency"] == "INR"

    # Clear reporting_currency back to default (follows display_currency)
    clear_resp = authed_client.put(
        "/api/auth/me/preferences",
        json={"reporting_currency": None},
    )
    assert clear_resp.status_code == 200
    assert clear_resp.json()["effective_reporting_currency"] == "EUR"

    # Historical transaction retains original amount & USD currency
    db.expire_all()
    saved_tx = db.query(Transaction).filter(Transaction.id == tx.id).one()
    assert saved_tx.amount == Decimal("42.50")
    assert saved_tx.currency == "USD"

    # Unsupported currency rejected
    bad_resp = authed_client.patch(
        "/api/auth/me/preferences",
        json={"display_currency": "ZZZ"},
    )
    assert bad_resp.status_code == 422


def test_exchange_rate_endpoints_end_to_end(authed_client: TestClient, db: Session, secondary_user: User):
    currencies_resp = authed_client.get("/api/exchange-rates/currencies")
    assert currencies_resp.status_code == 200
    codes = {c["code"] for c in currencies_resp.json()}
    assert {"INR", "USD", "EUR", "GBP", "JPY"}.issubset(codes)

    manual_resp = authed_client.post(
        "/api/exchange-rates/manual",
        json={
            "base_currency": "USD",
            "quote_currency": "INR",
            "rate": "85.50",
            "rate_date": "2025-03-01",
        },
    )
    assert manual_resp.status_code == 201
    assert manual_resp.json()["source"] == "manual"

    # Same currency base/quote must fail validation
    same_resp = authed_client.post(
        "/api/exchange-rates/manual",
        json={
            "base_currency": "INR",
            "quote_currency": "INR",
            "rate": "1.0",
            "rate_date": "2025-03-01",
        },
    )
    assert same_resp.status_code == 422

    # Convert endpoint returns rate & converted amount
    conv_resp = authed_client.get(
        "/api/exchange-rates/convert",
        params={
            "amount": "10.00",
            "from_currency": "USD",
            "to_currency": "INR",
            "rate_date": "2025-03-05",
        },
    )
    assert conv_resp.status_code == 200
    conv = conv_resp.json()
    assert conv["converted_amount"] == 855.0
    assert conv["source"] == "manual"

    # List excludes other users' manual rates
    other_rate = ExchangeRate(
        user_id=secondary_user.id,
        base_currency="EUR",
        quote_currency="INR",
        rate=Decimal("91.00000000"),
        rate_date=date(2025, 3, 1),
        source="manual",
    )
    db.add(other_rate)
    db.commit()

    list_resp = authed_client.get("/api/exchange-rates/")
    assert list_resp.status_code == 200
    listed_pairs = {(r["base_currency"], r["quote_currency"]) for r in list_resp.json()}
    assert ("USD", "INR") in listed_pairs
    assert ("EUR", "INR") not in listed_pairs
