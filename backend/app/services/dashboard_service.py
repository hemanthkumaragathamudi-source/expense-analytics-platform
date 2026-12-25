import calendar
from collections import defaultdict
from datetime import date
from decimal import Decimal
from typing import Dict, List, Optional, Set

from sqlalchemy import desc, extract
from sqlalchemy.orm import Session

from app.core.currency import (
    DEFAULT_CURRENCY,
    get_currency_decimal_digits,
    quantize_monetary,
    validate_currency_code,
)
from app.models.models import Budget, Category, Transaction, TransactionType, User
from app.schemas.dashboard import (
    CategorySpending,
    DashboardBudget,
    DashboardBudgetItem,
    DashboardInsight,
    DashboardRecentTransaction,
    DashboardResponse,
    DashboardSummary,
)
from app.services.exchange_rate_service import convert_amount


def _format_insight_amount(amount: Decimal, currency: str) -> str:
    digits = get_currency_decimal_digits(currency)
    if digits == 0 or amount == amount.to_integral_value():
        return f"{amount:,.0f} {currency}"
    return f"{amount:,.{digits}f} {currency}"


def get_dashboard_data(
    db: Session,
    user_id: int,
    month: int,
    year: int,
    reporting_currency: Optional[str] = None,
) -> DashboardResponse:
    user = db.query(User).filter(User.id == user_id).first()
    display_currency = user.display_currency if user else DEFAULT_CURRENCY
    effective_reporting_currency = (
        validate_currency_code(reporting_currency)
        if reporting_currency is not None
        else ((user.reporting_currency or user.display_currency) if user else DEFAULT_CURRENCY)
    )

    # 1. Fetch transactions for the given user, month, and year
    transactions = (
        db.query(Transaction)
        .filter(
            Transaction.user_id == user_id,
            extract("month", Transaction.date) == month,
            extract("year", Transaction.date) == year,
        )
        .order_by(desc(Transaction.date), desc(Transaction.id))
        .all()
    )

    # 2. Convert and aggregate summary in Decimal
    income_dec = Decimal("0")
    expenses_dec = Decimal("0")
    transaction_count = len(transactions)
    converted_transaction_count = 0
    unconverted_transaction_count = 0
    missing_rate_currencies: Set[str] = set()
    unconverted_totals: Dict[str, Dict[str, Decimal]] = {}

    category_totals_dec: Dict[int, Decimal] = defaultdict(lambda: Decimal("0"))
    category_missing_reporting: Dict[int, Set[str]] = defaultdict(set)
    tx_converted_map: Dict[int, Optional[Decimal]] = {}

    for t in transactions:
        outcome = convert_amount(
            db=db,
            amount=t.amount,
            from_currency=t.currency,
            to_currency=effective_reporting_currency,
            target_date=t.date,
            user_id=user_id,
        )
        if outcome.converted_amount is None:
            tx_converted_map[t.id] = None
            unconverted_transaction_count += 1
            missing_rate_currencies.add(t.currency)
            raw_dec = quantize_monetary(t.amount, t.currency)
            bucket = unconverted_totals.setdefault(
                t.currency, {"EXPENSE": Decimal("0"), "INCOME": Decimal("0")}
            )
            bucket[t.transaction_type.value] += raw_dec
            if t.transaction_type == TransactionType.EXPENSE:
                category_missing_reporting[t.category_id].add(t.currency)
            continue

        converted_val = outcome.converted_amount
        tx_converted_map[t.id] = converted_val
        converted_transaction_count += 1

        if t.transaction_type == TransactionType.INCOME:
            income_dec += converted_val
        elif t.transaction_type == TransactionType.EXPENSE:
            expenses_dec += converted_val
            category_totals_dec[t.category_id] += converted_val

    balance_dec = income_dec - expenses_dec
    zero_dec = Decimal("0")

    # 3. Category spending (converted expenses only)
    budgets = (
        db.query(Budget)
        .filter(
            Budget.user_id == user_id,
            Budget.month == month,
            Budget.year == year,
        )
        .all()
    )

    recent_txs = transactions[:5]
    all_needed_cat_ids = (
        set(category_totals_dec.keys())
        | {b.category_id for b in budgets}
        | {t.category_id for t in recent_txs}
    )
    if all_needed_cat_ids:
        categories = (
            db.query(Category)
            .filter(
                Category.id.in_(list(all_needed_cat_ids)),
                Category.user_id == user_id,
            )
            .all()
        )
        category_map = {c.id: c.name for c in categories}
    else:
        category_map = {}

    spending_list = []
    if category_totals_dec:
        for cat_id, amount_dec in category_totals_dec.items():
            cat_name = category_map.get(cat_id, "Unknown")
            percentage = (
                round(float((amount_dec / expenses_dec) * Decimal("100")), 2)
                if expenses_dec > zero_dec
                else 0.0
            )
            spending_list.append(
                {
                    "category_id": cat_id,
                    "category_name": cat_name,
                    "amount": float(amount_dec),
                    "percentage": percentage,
                }
            )

        spending_list.sort(key=lambda x: x["amount"], reverse=True)

        if len(spending_list) > 5:
            top_5 = spending_list[:5]
            other_amount_dec = sum(
                (Decimal(str(item["amount"])) for item in spending_list[5:]),
                Decimal("0"),
            )
            other_percentage = (
                round(float((other_amount_dec / expenses_dec) * Decimal("100")), 2)
                if expenses_dec > zero_dec
                else 0.0
            )
            top_5.append(
                {
                    "category_id": None,
                    "category_name": "Other",
                    "amount": float(other_amount_dec),
                    "percentage": other_percentage,
                }
            )
            spending_list = top_5

    # 4. Budgets & per-budget exact spending conversion
    # Budget conversion-date policy: end of the budget's month, capped at today for active/future months.
    month_end_day = calendar.monthrange(year, month)[1]
    budget_target_date = min(date(year, month, month_end_day), date.today())

    expense_txs_by_cat: Dict[int, List[Transaction]] = defaultdict(list)
    for t in transactions:
        if t.transaction_type == TransactionType.EXPENSE:
            expense_txs_by_cat[t.category_id].append(t)

    total_budget_dec = Decimal("0")
    unconverted_budget_count = 0
    budget_breakdown: List[DashboardBudgetItem] = []

    for b in budgets:
        orig_budget_dec = quantize_monetary(b.amount, b.currency)
        b_outcome = convert_amount(
            db=db,
            amount=orig_budget_dec,
            from_currency=b.currency,
            to_currency=effective_reporting_currency,
            target_date=budget_target_date,
            user_id=user_id,
        )
        b_missing_currencies: Set[str] = set()
        if b_outcome.converted_amount is not None:
            total_budget_dec += b_outcome.converted_amount
        else:
            unconverted_budget_count += 1
            missing_rate_currencies.add(b.currency)
            b_missing_currencies.add(b.currency)

        # Compute exact spending in the budget's own currency across all matching expenses
        spent_budget_cur_dec = Decimal("0")
        spent_budget_missing = False
        cat_expenses = expense_txs_by_cat.get(b.category_id, [])
        for tx in cat_expenses:
            tx_to_budget = convert_amount(
                db=db,
                amount=tx.amount,
                from_currency=tx.currency,
                to_currency=b.currency,
                target_date=tx.date,
                user_id=user_id,
            )
            if tx_to_budget.converted_amount is None:
                spent_budget_missing = True
                b_missing_currencies.add(tx.currency)
                missing_rate_currencies.add(tx.currency)
            else:
                spent_budget_cur_dec += tx_to_budget.converted_amount

        cat_missing_rep = category_missing_reporting.get(b.category_id, set())
        if cat_missing_rep:
            b_missing_currencies.update(cat_missing_rep)
        spent_reporting_cur_dec = (
            None
            if cat_missing_rep
            else category_totals_dec.get(b.category_id, Decimal("0"))
        )

        spent_budget_cur_val = (
            None
            if spent_budget_missing
            else float(quantize_monetary(spent_budget_cur_dec, b.currency))
        )
        pct_used: Optional[float] = None
        over_budget: Optional[bool] = None
        if spent_budget_cur_val is not None:
            if orig_budget_dec > zero_dec:
                pct_used = round(
                    float((spent_budget_cur_dec / orig_budget_dec) * Decimal("100")),
                    2,
                )
                over_budget = spent_budget_cur_dec > orig_budget_dec
            else:
                pct_used = 0.0
                over_budget = False

        budget_breakdown.append(
            DashboardBudgetItem(
                budget_id=b.id,
                category_id=b.category_id,
                category_name=category_map.get(b.category_id, "Unknown"),
                currency=b.currency,
                original_amount=float(orig_budget_dec),
                converted_amount=(
                    float(b_outcome.converted_amount)
                    if b_outcome.converted_amount is not None
                    else None
                ),
                spent_in_budget_currency=spent_budget_cur_val,
                converted_spent_amount=(
                    float(spent_reporting_cur_dec)
                    if spent_reporting_cur_dec is not None
                    else None
                ),
                percentage_used=pct_used,
                is_over_budget=over_budget,
                conversion_missing=bool(b_missing_currencies or b_outcome.converted_amount is None),
                missing_rate_currencies=sorted(b_missing_currencies),
            )
        )

    remaining_dec = total_budget_dec - expenses_dec
    if total_budget_dec > zero_dec:
        percentage_used = round(
            float((expenses_dec / total_budget_dec) * Decimal("100")), 2
        )
        is_over_budget = expenses_dec > total_budget_dec
    else:
        percentage_used = 0.0
        is_over_budget = False

    # 5. Recent transactions (preserve original amount & currency, include converted value)
    recent_transaction_list = []
    for t in recent_txs:
        cat_name = category_map.get(t.category_id, "Unknown")
        orig_amt = float(quantize_monetary(t.amount, t.currency))
        conv_dec = tx_converted_map.get(t.id)
        recent_transaction_list.append(
            DashboardRecentTransaction(
                id=t.id,
                category_id=t.category_id,
                category_name=cat_name,
                description=t.description,
                date=t.date,
                amount=orig_amt,
                currency=t.currency,
                converted_amount=float(conv_dec) if conv_dec is not None else None,
                reporting_currency=effective_reporting_currency,
                conversion_missing=conv_dec is None,
                transaction_type=t.transaction_type,
            )
        )

    # 6. Insight (currency-aware, zero hardcoded ₹/$ symbols)
    has_missing_rates = (
        unconverted_transaction_count > 0
        or unconverted_budget_count > 0
        or len(missing_rate_currencies) > 0
    )
    insight_type = "none"
    insight_title = None
    insight_desc = None

    if spending_list and spending_list[0]["category_name"] != "Other" and expenses_dec > zero_dec:
        largest = spending_list[0]
        largest_dec = quantize_monetary(largest["amount"], effective_reporting_currency)
        insight_type = "largest_category"
        insight_title = f"{largest['category_name']} is your largest spending category"
        insight_desc = (
            f"You spent {_format_insight_amount(largest_dec, effective_reporting_currency)} "
            f"on {largest['category_name']} this month."
        )
    elif total_budget_dec > zero_dec:
        insight_type = "budget_status"
        if is_over_budget:
            insight_title = "You are over budget"
            insight_desc = (
                f"You have exceeded your total budget by "
                f"{_format_insight_amount(abs(remaining_dec), effective_reporting_currency)}."
            )
        else:
            insight_title = "You are within budget"
            insight_desc = (
                f"You have {_format_insight_amount(remaining_dec, effective_reporting_currency)} "
                f"remaining for the rest of the month."
            )

    if has_missing_rates and insight_desc is not None:
        missing_list = ", ".join(sorted(missing_rate_currencies))
        insight_desc = f"{insight_desc} Missing exchange rates excluded: {missing_list}."
    elif has_missing_rates and insight_type == "none":
        missing_list = ", ".join(sorted(missing_rate_currencies))
        insight_type = "missing_rates"
        insight_title = "Exchange rates required"
        insight_desc = (
            f"Amounts in {missing_list} could not be converted to "
            f"{effective_reporting_currency}."
        )

    unconverted_serialized = {
        cur: {k: float(quantize_monetary(v, cur)) for k, v in totals.items() if v > zero_dec}
        for cur, totals in sorted(unconverted_totals.items())
    }

    return DashboardResponse(
        month=month,
        year=year,
        reporting_currency=effective_reporting_currency,
        display_currency=display_currency,
        has_missing_rates=has_missing_rates,
        missing_rate_currencies=sorted(missing_rate_currencies),
        unconverted_transaction_count=unconverted_transaction_count,
        unconverted_budget_count=unconverted_budget_count,
        unconverted_totals_by_currency=unconverted_serialized,
        summary=DashboardSummary(
            income=float(quantize_monetary(income_dec, effective_reporting_currency)),
            expenses=float(quantize_monetary(expenses_dec, effective_reporting_currency)),
            balance=float(quantize_monetary(balance_dec, effective_reporting_currency)),
            transaction_count=transaction_count,
            converted_transaction_count=converted_transaction_count,
        ),
        spending_by_category=[CategorySpending(**item) for item in spending_list],
        budget=DashboardBudget(
            total_budget=float(quantize_monetary(total_budget_dec, effective_reporting_currency)),
            total_expenses=float(quantize_monetary(expenses_dec, effective_reporting_currency)),
            remaining=float(quantize_monetary(remaining_dec, effective_reporting_currency)),
            percentage_used=percentage_used,
            is_over_budget=is_over_budget,
        ),
        budget_breakdown=budget_breakdown,
        recent_transactions=recent_transaction_list,
        insight=DashboardInsight(
            type=insight_type,
            title=insight_title,
            description=insight_desc,
        ),
    )
