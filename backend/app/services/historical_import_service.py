import collections
import logging
import threading
from typing import Dict, List, Optional, Set, Tuple
from datetime import date
from decimal import Decimal
from sqlalchemy.orm import Session
from sqlalchemy import or_, text
from sqlalchemy.exc import IntegrityError, OperationalError
from fastapi import HTTPException, status

from app.core.currency import (
    DEFAULT_CURRENCY,
    quantize_monetary,
    to_minor_units,
    validate_currency_code,
)
from app.models.models import (
    User,
    Category,
    PaymentMethod,
    Budget,
    Transaction,
    CategoryType,
    TransactionType,
)
from app.schemas.historical_import import (
    HistoricalImportRequest,
    HistoricalImportResponse,
    EntityImportSummary,
)

logger = logging.getLogger(__name__)

# In-process per-user synchronization lock.
# LIMITATION NOTE: This in-process lock only synchronizes threads within a single Python process.
# In multi-process production deployments (e.g. multi-worker Uvicorn or Gunicorn), this lock does
# not coordinate across process boundaries.
#
# Cross-process concurrency protection:
# - SQLite: We issue 'BEGIN IMMEDIATE' at the start of the transaction. This immediately acquires
#   a reserved write lock on the SQLite database file before reading existing records, serializing
#   transactions at the database level and preventing concurrent imports from inserting duplicates.
# - PostgreSQL / MySQL: We execute 'SELECT ... FOR UPDATE' on the User row to serialize concurrent
#   imports for the same user account. If row locking fails, the session is safely rolled back and
#   the operation fails explicitly.
_import_locks_guard = threading.Lock()
_user_import_locks: Dict[int, threading.Lock] = {}


def _get_user_import_lock(user_id: int) -> threading.Lock:
    with _import_locks_guard:
        if user_id not in _user_import_locks:
            _user_import_locks[user_id] = threading.Lock()
        return _user_import_locks[user_id]


def _resolve_import_currency(
    item_currency: Optional[str],
    payload: HistoricalImportRequest,
    current_user: User,
    item_label: str,
) -> str:
    """Resolve an imported record's currency without silently guessing."""
    if item_currency:
        return validate_currency_code(item_currency)
    if payload.default_currency:
        return validate_currency_code(payload.default_currency)
    if payload.use_display_currency_for_missing:
        return validate_currency_code(current_user.display_currency or DEFAULT_CURRENCY)
    raise HTTPException(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        detail=(
            f"Missing currency for {item_label}. Provide an explicit item currency, "
            "a top-level default_currency, or confirm use_display_currency_for_missing."
        ),
    )


def _make_transaction_fingerprint(
    tx_date: date,
    category_id: int,
    amount_minor_units: int,
    currency: str,
    tx_type: TransactionType,
    payment_method_id: Optional[int],
    description: Optional[str],
    notes: Optional[str],
) -> Tuple[date, int, int, str, TransactionType, Optional[int], str, str]:
    """
    Generate a stable, deterministic fingerprint tuple for duplicate detection.

    Duplicate Policy:
    A transaction is considered an exact duplicate if and only if all of the following match:
    1. date
    2. category_id
    3. amount (in integer minor units for the currency)
    4. currency (3-letter ISO code)
    5. transaction_type (EXPENSE or INCOME)
    6. payment_method_id (same resolved payment method, including None)
    7. description (trimmed, case-insensitive)
    8. notes (trimmed, case-insensitive)

    Transactions differing in currency, payment method, or notes are preserved as distinct transactions.
    """
    norm_desc = (description or "").strip().lower()
    norm_notes = (notes or "").strip().lower()
    norm_currency = validate_currency_code(currency or DEFAULT_CURRENCY)
    return (
        tx_date,
        category_id,
        amount_minor_units,
        norm_currency,
        tx_type,
        payment_method_id,
        norm_desc,
        norm_notes,
    )


def import_historical_data(
    db: Session,
    current_user: User,
    payload: HistoricalImportRequest,
) -> HistoricalImportResponse:
    """
    Import historical categories, budgets, and transactions for the authenticated user.
    """
    # Pre-validate currencies and quantized amounts before acquiring DB locks or writing
    resolved_budget_currencies: List[Tuple[str, Decimal]] = []
    for idx, b_item in enumerate(payload.budgets):
        b_currency = _resolve_import_currency(
            b_item.currency,
            payload,
            current_user,
            f"budget '{b_item.category_name}' ({b_item.year}-{b_item.month:02d})",
        )
        quantized_b = quantize_monetary(b_item.amount, b_currency)
        if quantized_b <= Decimal("0"):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Budget '{b_item.category_name}' amount rounds to zero for {b_currency}.",
            )
        resolved_budget_currencies.append((b_currency, quantized_b))

    resolved_tx_currencies: List[Tuple[str, Decimal]] = []
    for t_item in payload.transactions:
        t_currency = _resolve_import_currency(
            t_item.currency,
            payload,
            current_user,
            f"transaction '{t_item.description or t_item.category_name}' ({t_item.date})",
        )
        quantized_t = quantize_monetary(t_item.amount, t_currency)
        if quantized_t <= Decimal("0"):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Transaction '{t_item.description or t_item.category_name}' amount rounds to zero for {t_currency}.",
            )
        resolved_tx_currencies.append((t_currency, quantized_t))

    user_lock = _get_user_import_lock(current_user.id)

    with user_lock:
        # -----------------------------------------------------------------
        # Concurrency & Database Lock Acquisition
        # -----------------------------------------------------------------
        if db.bind is not None:
            if db.bind.dialect.name == "sqlite":
                try:
                    # BEGIN IMMEDIATE reserves a write lock on the SQLite file immediately.
                    # This serializes concurrent import transactions across all processes,
                    # ensuring duplicate pre-fetches observe newly committed data.
                    db.execute(text("BEGIN IMMEDIATE"))
                except (OperationalError, Exception) as lock_exc:
                    db.rollback()
                    logger.warning("SQLite immediate write lock acquisition failed: %s", lock_exc)
                    raise HTTPException(
                        status_code=status.HTTP_409_CONFLICT,
                        detail="Database is busy with another operation. Please retry the import.",
                    )
            else:
                try:
                    locked_user = (
                        db.query(User)
                        .filter(User.id == current_user.id)
                        .with_for_update()
                        .first()
                    )
                    if not locked_user:
                        db.rollback()
                        raise HTTPException(
                            status_code=status.HTTP_404_NOT_FOUND,
                            detail="User account not found for locking.",
                        )
                except HTTPException:
                    db.rollback()
                    raise
                except Exception as lock_exc:
                    db.rollback()
                    logger.error(
                        "Non-SQLite row lock acquisition failed: %s",
                        lock_exc,
                        exc_info=True,
                    )
                    raise HTTPException(
                        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                        detail="Failed to acquire concurrency lock on user account. Operation aborted.",
                    )

        categories_summary = EntityImportSummary(processed=len(payload.categories))
        budgets_summary = EntityImportSummary(processed=len(payload.budgets))
        transactions_summary = EntityImportSummary(processed=len(payload.transactions))
        warnings: List[str] = []

        try:
            # -------------------------------------------------------------
            # 1. Category Resolution & Staging
            # Category Identity: (normalized_name, CategoryType)
            # -------------------------------------------------------------
            existing_categories = (
                db.query(Category)
                .filter(Category.user_id == current_user.id)
                .all()
            )
            cat_map: Dict[Tuple[str, CategoryType], int] = {
                (c.name.strip().lower(), c.type): c.id for c in existing_categories
            }

            for cat_item in payload.categories:
                norm_name = cat_item.name.strip().lower()
                cat_key = (norm_name, cat_item.type)

                if cat_key in cat_map:
                    # Duplicate declaration within file or already in DB: skip
                    categories_summary.skipped += 1
                else:
                    new_category = Category(
                        user_id=current_user.id,
                        name=cat_item.name.strip(),
                        type=cat_item.type,
                    )
                    db.add(new_category)
                    db.flush()  # Flush immediately to populate new_category.id
                    cat_map[cat_key] = new_category.id  # Update lookup map immediately
                    categories_summary.created += 1

            def get_or_create_category_id(cat_name: str, cat_type: CategoryType) -> int:
                norm = cat_name.strip().lower()
                cat_key = (norm, cat_type)
                if cat_key in cat_map:
                    return cat_map[cat_key]
                # Auto-create missing category for the user
                auto_cat = Category(
                    user_id=current_user.id,
                    name=cat_name.strip(),
                    type=cat_type,
                )
                db.add(auto_cat)
                db.flush()
                cat_map[cat_key] = auto_cat.id
                categories_summary.created += 1
                return auto_cat.id

            # -------------------------------------------------------------
            # 2. Payment Method Resolution (system-shared + current user)
            # -------------------------------------------------------------
            accessible_payment_methods = (
                db.query(PaymentMethod)
                .filter(
                    or_(
                        PaymentMethod.user_id.is_(None),
                        PaymentMethod.user_id == current_user.id,
                    )
                )
                .order_by(PaymentMethod.user_id.is_(None).desc(), PaymentMethod.id.asc())
                .all()
            )
            pm_map: Dict[str, int] = {
                pm.name.strip().lower(): pm.id for pm in accessible_payment_methods
            }

            # -------------------------------------------------------------
            # 3. Budget Staging & Idempotency
            # -------------------------------------------------------------
            existing_budgets = (
                db.query(Budget)
                .filter(Budget.user_id == current_user.id)
                .all()
            )
            existing_budget_keys: Set[Tuple[int, int, int]] = {
                (b.category_id, b.month, b.year) for b in existing_budgets
            }

            for b_item, (b_currency, b_amount) in zip(payload.budgets, resolved_budget_currencies):
                category_id = get_or_create_category_id(
                    b_item.category_name, CategoryType.EXPENSE
                )
                b_key = (category_id, b_item.month, b_item.year)

                if b_key in existing_budget_keys:
                    budgets_summary.skipped += 1
                else:
                    new_budget = Budget(
                        user_id=current_user.id,
                        category_id=category_id,
                        amount=b_amount,
                        currency=b_currency,
                        month=b_item.month,
                        year=b_item.year,
                    )
                    db.add(new_budget)
                    existing_budget_keys.add(b_key)
                    budgets_summary.created += 1

            # -------------------------------------------------------------
            # 4. Transaction Staging & Multiplicity-Aware Duplicate Detection
            # -------------------------------------------------------------
            if payload.transactions:
                min_date = min(t.date for t in payload.transactions)
                max_date = max(t.date for t in payload.transactions)

                existing_txs = (
                    db.query(Transaction)
                    .filter(
                        Transaction.user_id == current_user.id,
                        Transaction.date >= min_date,
                        Transaction.date <= max_date,
                    )
                    .all()
                )

                # Frequency counter including currency, payment_method_id, and notes
                existing_tx_counter = collections.Counter(
                    _make_transaction_fingerprint(
                        tx.date,
                        tx.category_id,
                        to_minor_units(tx.amount, tx.currency or DEFAULT_CURRENCY),
                        tx.currency or DEFAULT_CURRENCY,
                        tx.transaction_type,
                        tx.payment_method_id,
                        tx.description,
                        tx.notes,
                    )
                    for tx in existing_txs
                )

                for t_item, (t_currency, t_amount) in zip(payload.transactions, resolved_tx_currencies):
                    tx_cat_type = (
                        CategoryType.INCOME
                        if t_item.transaction_type == TransactionType.INCOME
                        else CategoryType.EXPENSE
                    )
                    category_id = get_or_create_category_id(
                        t_item.category_name, tx_cat_type
                    )

                    # Payment method matching
                    pm_id: Optional[int] = None
                    if t_item.payment_method_name:
                        pm_norm = t_item.payment_method_name.strip().lower()
                        if pm_norm in pm_map:
                            pm_id = pm_map[pm_norm]
                        else:
                            warnings.append(
                                f"Payment method '{t_item.payment_method_name}' on transaction "
                                f"'{t_item.description or ''}' ({t_item.date}) was not found and set to unassigned."
                            )

                    # Multiplicity check with full 8-attribute fingerprint
                    amount_minor_units = to_minor_units(t_amount, t_currency)
                    fp = _make_transaction_fingerprint(
                        t_item.date,
                        category_id,
                        amount_minor_units,
                        t_currency,
                        t_item.transaction_type,
                        pm_id,
                        t_item.description,
                        t_item.notes,
                    )

                    if existing_tx_counter[fp] > 0:
                        existing_tx_counter[fp] -= 1
                        transactions_summary.skipped += 1
                    else:
                        new_tx = Transaction(
                            user_id=current_user.id,
                            date=t_item.date,
                            category_id=category_id,
                            amount=t_amount,
                            currency=t_currency,
                            transaction_type=t_item.transaction_type,
                            payment_method_id=pm_id,
                            description=t_item.description,
                            notes=t_item.notes,
                        )
                        db.add(new_tx)
                        transactions_summary.created += 1

            # Final flush and atomic single commit
            db.flush()
            db.commit()

            return HistoricalImportResponse(
                success=True,
                message="Historical data imported successfully",
                categories=categories_summary,
                budgets=budgets_summary,
                transactions=transactions_summary,
                warnings=warnings,
            )

        except IntegrityError as exc:
            db.rollback()
            logger.warning(
                "Integrity error during historical import for user %s: %s",
                current_user.id,
                exc,
            )
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Import failed due to a database constraint violation. All changes have been rolled back.",
            )
        except HTTPException:
            db.rollback()
            raise
        except Exception as exc:
            db.rollback()
            logger.error(
                "Unexpected error during historical import for user %s: %s",
                current_user.id,
                exc,
                exc_info=True,
            )
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="An internal error occurred while processing the import. All changes have been rolled back.",
            )
