from typing import Dict, Tuple

from sqlalchemy.orm import Session

from app.models.models import PaymentMethod

DEFAULT_SYSTEM_PAYMENT_METHODS: Tuple[str, ...] = (
    "Cash",
    "UPI",
    "Card",
    "Bank Transfer",
    "Other",
)


def seed_system_payment_methods(db: Session) -> Dict[str, int]:
    """
    Idempotently seed default system-shared payment methods (user_id IS NULL).

    Preserves existing records and IDs without creating duplicates or mutating
    user-owned payment methods.
    """
    existing_system = (
        db.query(PaymentMethod)
        .filter(PaymentMethod.user_id.is_(None))
        .all()
    )
    existing_names = {pm.name.strip().lower() for pm in existing_system}

    created = 0
    existing = 0

    try:
        for name in DEFAULT_SYSTEM_PAYMENT_METHODS:
            norm = name.strip().lower()
            if norm in existing_names:
                existing += 1
                continue
            db.add(PaymentMethod(user_id=None, name=name))
            existing_names.add(norm)
            created += 1

        if created > 0:
            db.commit()
    except Exception:
        db.rollback()
        raise

    return {
        "created": created,
        "existing": existing,
        "total_defaults": len(DEFAULT_SYSTEM_PAYMENT_METHODS),
    }
