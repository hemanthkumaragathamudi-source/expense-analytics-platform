import argparse
import os
import sys

from sqlalchemy.orm import sessionmaker

from app.core.database import create_database_engine
from app.services.seed_service import seed_system_payment_methods


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        description="Idempotently seed system-shared payment methods into a target database."
    )
    parser.add_argument(
        "--database-url",
        default=os.environ.get("DATABASE_URL"),
        help="Target database URL (defaults to DATABASE_URL env var).",
    )
    args = parser.parse_args(argv)

    if not args.database_url:
        print(
            "Error: Provide --database-url or set DATABASE_URL explicitly.",
            file=sys.stderr,
        )
        return 1

    engine = create_database_engine(args.database_url)
    SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = SessionLocal()
    try:
        summary = seed_system_payment_methods(db)
        print(
            f"Seeded system payment methods: created={summary['created']}, "
            f"existing={summary['existing']}, total={summary['total_defaults']}"
        )
        return 0
    finally:
        db.close()
        engine.dispose()


if __name__ == "__main__":
    raise SystemExit(main())
