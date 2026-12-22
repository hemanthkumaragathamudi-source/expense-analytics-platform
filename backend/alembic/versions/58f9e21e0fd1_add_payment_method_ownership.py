"""add_payment_method_ownership

Revision ID: 58f9e21e0fd1
Revises: 6eea9e996896
Create Date: 2026-12-10 15:23:03.114797

"""
from typing import Sequence, Union

from alembic import context, op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '58f9e21e0fd1'
down_revision: Union[str, Sequence[str], None] = '6eea9e996896'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    bind = op.get_bind()
    naming_convention = {
        "uq": "uq_%(table_name)s_%(column_0_name)s",
    }

    if bind.dialect.name == "sqlite":
        with op.batch_alter_table(
            "payment_methods",
            naming_convention=naming_convention,
            recreate="always",
        ) as batch_op:
            batch_op.drop_constraint("uq_payment_methods_name", type_="unique")
            batch_op.add_column(sa.Column("user_id", sa.Integer(), nullable=True))
            batch_op.create_foreign_key(
                "fk_payment_methods_user_id_users",
                "users",
                ["user_id"],
                ["id"],
                ondelete="CASCADE",
            )
            batch_op.create_index("ix_payment_methods_user_id", ["user_id"], unique=False)
            batch_op.create_unique_constraint(
                "uix_user_payment_method_name", ["user_id", "name"]
            )
            batch_op.create_index(
                "uq_system_payment_method_name",
                ["name"],
                unique=True,
                sqlite_where=sa.text("user_id IS NULL"),
                postgresql_where=sa.text("user_id IS NULL"),
            )
    else:
        op.drop_constraint("payment_methods_name_key", "payment_methods", type_="unique")
        op.add_column("payment_methods", sa.Column("user_id", sa.Integer(), nullable=True))
        op.create_foreign_key(
            "fk_payment_methods_user_id_users",
            "payment_methods",
            "users",
            ["user_id"],
            ["id"],
            ondelete="CASCADE",
        )
        op.create_index("ix_payment_methods_user_id", "payment_methods", ["user_id"], unique=False)
        op.create_unique_constraint(
            "uix_user_payment_method_name", "payment_methods", ["user_id", "name"]
        )
        op.create_index(
            "uq_system_payment_method_name",
            "payment_methods",
            ["name"],
            unique=True,
            sqlite_where=sa.text("user_id IS NULL"),
            postgresql_where=sa.text("user_id IS NULL"),
        )


def downgrade() -> None:
    """Downgrade schema."""
    bind = op.get_bind()

    if not context.is_offline_mode():
        user_owned_count = (
            bind.execute(
                sa.text(
                    "SELECT COUNT(1) FROM payment_methods WHERE user_id IS NOT NULL"
                )
            ).scalar()
            or 0
        )
        if user_owned_count > 0:
            raise RuntimeError(
                f"Cannot downgrade revision {revision}: {user_owned_count} user-owned "
                "payment_methods record(s) exist (user_id IS NOT NULL). Reassign or "
                "remove user-owned payment methods before downgrading to preserve "
                "ownership and transaction references."
            )

    if bind.dialect.name == "sqlite":
        with op.batch_alter_table("payment_methods", recreate="always") as batch_op:
            batch_op.drop_index(
                "uq_system_payment_method_name",
                sqlite_where=sa.text("user_id IS NULL"),
                postgresql_where=sa.text("user_id IS NULL"),
            )
            batch_op.drop_constraint("uix_user_payment_method_name", type_="unique")
            batch_op.drop_index("ix_payment_methods_user_id")
            batch_op.drop_constraint("fk_payment_methods_user_id_users", type_="foreignkey")
            batch_op.drop_column("user_id")
            batch_op.create_unique_constraint("uq_payment_methods_name", ["name"])
    else:
        op.drop_index(
            "uq_system_payment_method_name",
            table_name="payment_methods",
            sqlite_where=sa.text("user_id IS NULL"),
            postgresql_where=sa.text("user_id IS NULL"),
        )
        op.drop_constraint(
            "uix_user_payment_method_name", "payment_methods", type_="unique"
        )
        op.drop_index("ix_payment_methods_user_id", table_name="payment_methods")
        op.drop_constraint(
            "fk_payment_methods_user_id_users", "payment_methods", type_="foreignkey"
        )
        op.drop_column("payment_methods", "user_id")
        op.create_unique_constraint(
            "payment_methods_name_key", "payment_methods", ["name"]
        )
