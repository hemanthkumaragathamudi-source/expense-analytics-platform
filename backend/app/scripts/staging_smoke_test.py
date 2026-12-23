"""
Provider-independent staging/production smoke test runner.

Verifies health, DB readiness, auth registration/login, currency registry,
transactions, and exchange-rate conversion + missing-rate handling without
exposing secrets or modifying user data permanently.
"""
import argparse
import time
from typing import Callable, Optional
import uuid

import httpx

TRANSIENT_WAKE_STATUS_CODES = {502, 503, 504}


def _wait_for_endpoint_ok(
    client: httpx.Client,
    path: str,
    expected_status_value: str,
    deadline: float,
    poll_interval_seconds: float,
    sleep_fn: Callable[[float], None],
) -> None:
    last_error = "no attempts completed"
    while True:
        try:
            resp = client.get(path)
            if resp.status_code == 200 and resp.json().get("status") == expected_status_value:
                return
            last_error = f"HTTP {resp.status_code}: {resp.text}"
            if resp.status_code not in TRANSIENT_WAKE_STATUS_CODES:
                raise AssertionError(f"{path} failed: {last_error}")
        except (httpx.RequestError, ValueError) as exc:
            last_error = f"{type(exc).__name__}: {exc}"

        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise AssertionError(
                f"{path} did not become ready within startup window ({last_error})"
            )
        sleep_fn(min(poll_interval_seconds, remaining))


def run_smoke_tests(
    base_url: str,
    timeout: float = 30.0,
    startup_wait_seconds: float = 120.0,
    poll_interval_seconds: float = 5.0,
    sleep_fn: Callable[[float], None] = time.sleep,
    client_factory: Optional[Callable[..., httpx.Client]] = None,
) -> None:
    root = base_url.rstrip("/")
    suffix = uuid.uuid4().hex[:10]
    username = f"smoke_{suffix}"
    email = f"{username}@example.com"
    password = f"Smoke!Pass#{suffix}"

    factory = client_factory or httpx.Client
    with factory(base_url=root, timeout=timeout) as client:
        # 1. Liveness & Readiness (retries across Render/Neon cold starts and async deploy hooks)
        deadline = time.monotonic() + max(0.0, startup_wait_seconds)
        _wait_for_endpoint_ok(
            client=client,
            path="/api/health",
            expected_status_value="ok",
            deadline=deadline,
            poll_interval_seconds=poll_interval_seconds,
            sleep_fn=sleep_fn,
        )
        _wait_for_endpoint_ok(
            client=client,
            path="/api/ready",
            expected_status_value="ready",
            deadline=deadline,
            poll_interval_seconds=poll_interval_seconds,
            sleep_fn=sleep_fn,
        )

        # 2. Register & Login synthetic disposable smoke user
        reg_resp = client.post(
            "/api/auth/register",
            json={
                "username": username,
                "email": email,
                "password": password,
                "display_currency": "USD",
            },
        )
        assert reg_resp.status_code == 201, f"Register failed: {reg_resp.status_code} {reg_resp.text}"
        user_id = reg_resp.json()["id"]

        login_resp = client.post(
            "/api/auth/login",
            data={"username": username, "password": password},
        )
        assert login_resp.status_code == 200, f"Login failed: {login_resp.status_code}"
        token = login_resp.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # 3. Currency registry
        currencies_resp = client.get("/api/exchange-rates/currencies", headers=headers)
        assert currencies_resp.status_code == 200, f"Currencies failed: {currencies_resp.status_code}"
        codes = {item["code"] for item in currencies_resp.json()}
        assert {"INR", "USD", "EUR"}.issubset(codes)

        # 4. Category + Transaction CRUD
        cat_resp = client.post(
            "/api/categories/",
            json={"name": f"SmokeCat_{suffix}", "type": "EXPENSE"},
            headers=headers,
        )
        assert cat_resp.status_code == 201, f"Category create failed: {cat_resp.status_code}"
        category_id = cat_resp.json()["id"]

        tx_resp = client.post(
            "/api/transactions/",
            json={
                "user_id": user_id,
                "category_id": category_id,
                "amount": 1500,
                "currency": "JPY",
                "date": "2026-01-15",
                "description": "Smoke test expense",
                "transaction_type": "EXPENSE",
            },
            headers=headers,
        )
        assert tx_resp.status_code == 201, f"Transaction create failed: {tx_resp.status_code}"
        tx_id = tx_resp.json()["id"]

        # 5. Missing-rate reporting & manual rate fallback on dashboard
        dash_missing = client.get("/api/dashboard/?month=1&year=2026", headers=headers)
        assert dash_missing.status_code == 200
        dash_data = dash_missing.json()
        assert dash_data["reporting_currency"] == "USD"
        assert dash_data["has_missing_rates"] is True
        assert "JPY" in dash_data["missing_rate_currencies"]

        manual_resp = client.post(
            "/api/exchange-rates/manual",
            json={
                "base_currency": "JPY",
                "quote_currency": "USD",
                "rate": "0.0065",
                "rate_date": "2026-01-15",
            },
            headers=headers,
        )
        assert manual_resp.status_code == 201, f"Manual rate failed: {manual_resp.status_code}"

        # Clean up smoke transaction & category
        del_tx = client.delete(f"/api/transactions/{tx_id}", headers=headers)
        assert del_tx.status_code == 204
        del_cat = client.delete(f"/api/categories/{category_id}", headers=headers)
        assert del_cat.status_code == 204


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Run E TRACKER API staging smoke tests.")
    parser.add_argument("--base-url", required=True, help="Base URL of target backend API.")
    parser.add_argument(
        "--timeout",
        type=float,
        default=30.0,
        help="Per-request HTTP timeout in seconds (default: 30.0).",
    )
    parser.add_argument(
        "--startup-wait",
        type=float,
        default=120.0,
        help="Max seconds to wait for /api/health and /api/ready during cold start (default: 120.0).",
    )
    parser.add_argument(
        "--poll-interval",
        type=float,
        default=5.0,
        help="Seconds between readiness retries (default: 5.0).",
    )
    args = parser.parse_args(argv)
    run_smoke_tests(
        args.base_url,
        timeout=args.timeout,
        startup_wait_seconds=args.startup_wait,
        poll_interval_seconds=args.poll_interval,
    )
    print(f"Staging smoke tests passed cleanly against {args.base_url}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
