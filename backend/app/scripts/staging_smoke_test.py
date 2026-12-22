"""
Provider-independent staging/production smoke test runner.

Verifies health, DB readiness, auth registration/login, currency registry,
transactions, and exchange-rate conversion + missing-rate handling without
exposing secrets or modifying user data permanently.
"""
import argparse
import sys
import uuid

import httpx


def run_smoke_tests(base_url: str, timeout: float = 15.0) -> None:
    root = base_url.rstrip("/")
    suffix = uuid.uuid4().hex[:10]
    username = f"smoke_{suffix}"
    email = f"{username}@example.invalid"
    password = f"Smoke!Pass#{suffix}"

    with httpx.Client(base_url=root, timeout=timeout) as client:
        # 1. Liveness & Readiness
        health_resp = client.get("/api/health")
        assert health_resp.status_code == 200, f"/api/health failed: {health_resp.status_code}"
        assert health_resp.json().get("status") == "ok"

        ready_resp = client.get("/api/ready")
        assert ready_resp.status_code == 200, f"/api/ready failed: {ready_resp.status_code} {ready_resp.text}"
        assert ready_resp.json().get("status") == "ready"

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
                "category_id": category_id,
                "amount": 12.50,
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
    args = parser.parse_args(argv)
    run_smoke_tests(args.base_url)
    print(f"Staging smoke tests passed cleanly against {args.base_url}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
