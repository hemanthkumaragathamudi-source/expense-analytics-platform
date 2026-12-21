"""add_multi_currency_and_exchange_rates

Revision ID: f90ff8e0d09a
Revises: 58f9e21e0fd1
Create Date: 2026-12-11 18:57:05.725089

"""
from typing import Sequence, Union

from alembic import context, op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'f90ff8e0d09a'
down_revision: Union[str, Sequence[str], None] = '58f9e21e0fd1'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table(
        'exchange_rates',
        sa.Column('id', sa.Integer(), nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=True),
        sa.Column('base_currency', sa.String(length=3), nullable=False),
        sa.Column('quote_currency', sa.String(length=3), nullable=False),
        sa.Column('rate', sa.Numeric(precision=18, scale=8), nullable=False),
        sa.Column('rate_date', sa.Date(), nullable=False),
        sa.Column('source', sa.String(length=50), nullable=False),
        sa.Column('fetched_at', sa.DateTime(), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint('base_currency != quote_currency', name='chk_exchange_rate_distinct_currencies'),
        sa.CheckConstraint('rate > 0', name='chk_exchange_rate_positive'),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], name='fk_exchange_rates_user_id_users', ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint(
            'user_id', 'base_currency', 'quote_currency', 'rate_date', 'source',
            name='uix_exchange_rate_owner_pair_date_source',
        ),
    )
    with op.batch_alter_table('exchange_rates', schema=None) as batch_op:
        batch_op.create_index(batch_op.f('ix_exchange_rates_id'), ['id'], unique=False)
        batch_op.create_index('ix_exchange_rates_pair_date', ['base_currency', 'quote_currency', 'rate_date'], unique=False)
        batch_op.create_index(
            'uq_system_exchange_rate_pair_date_source',
            ['base_currency', 'quote_currency', 'rate_date', 'source'],
            unique=True,
            sqlite_where=sa.text('user_id IS NULL'),
            postgresql_where=sa.text('user_id IS NULL'),
        )

    with op.batch_alter_table('budgets', schema=None) as batch_op:
        batch_op.add_column(sa.Column('currency', sa.String(length=3), server_default='INR', nullable=False))
        batch_op.alter_column(
            'amount',
            existing_type=sa.FLOAT(),
            type_=sa.Numeric(precision=14, scale=2),
            existing_nullable=False,
            postgresql_using='ROUND(amount::numeric, 2)',
        )

    with op.batch_alter_table('transactions', schema=None) as batch_op:
        batch_op.add_column(sa.Column('currency', sa.String(length=3), server_default='INR', nullable=False))
        batch_op.alter_column(
            'amount',
            existing_type=sa.FLOAT(),
            type_=sa.Numeric(precision=14, scale=2),
            existing_nullable=False,
            postgresql_using='ROUND(amount::numeric, 2)',
        )
        batch_op.create_index('ix_transactions_user_id_currency', ['user_id', 'currency'], unique=False)

    with op.batch_alter_table('users', schema=None) as batch_op:
        batch_op.add_column(sa.Column('display_currency', sa.String(length=3), server_default='INR', nullable=False))
        batch_op.add_column(sa.Column('reporting_currency', sa.String(length=3), nullable=True))

    if not context.is_offline_mode():
        op.execute(sa.text("UPDATE budgets SET currency = 'INR' WHERE currency IS NULL"))
        op.execute(sa.text("UPDATE transactions SET currency = 'INR' WHERE currency IS NULL"))
        op.execute(sa.text("UPDATE users SET display_currency = 'INR' WHERE display_currency IS NULL"))


def downgrade() -> None:
    """Downgrade schema."""
    bind = op.get_bind()
    if not context.is_offline_mode():
        non_default_txs = (
            bind.execute(sa.text("SELECT COUNT(1) FROM transactions WHERE currency != 'INR'")).scalar()
            or 0
        )
        non_default_budgets = (
            bind.execute(sa.text("SELECT COUNT(1) FROM budgets WHERE currency != 'INR'")).scalar()
            or 0
        )
        non_default_users = (
            bind.execute(
                sa.text(
                    "SELECT COUNT(1) FROM users "
                    "WHERE display_currency != 'INR' OR reporting_currency IS NOT NULL"
                )
            ).scalar()
            or 0
        )
        exchange_rate_rows = (
            bind.execute(sa.text("SELECT COUNT(1) FROM exchange_rates")).scalar() or 0
        )
        if non_default_txs or non_default_budgets or non_default_users or exchange_rate_rows:
            raise RuntimeError(
                f"Cannot downgrade revision {revision}: multi-currency data exists "
                f"(transactions={non_default_txs}, budgets={non_default_budgets}, "
                f"users={non_default_users}, exchange_rates={exchange_rate_rows}). "
                "Remove or convert non-INR multi-currency data before downgrading."
            )

    with op.batch_alter_table('users', schema=None) as batch_op:
        batch_op.drop_column('reporting_currency')
        batch_op.drop_column('display_currency')

    with op.batch_alter_table('transactions', schema=None) as batch_op:
        batch_op.drop_index('ix_transactions_user_id_currency')
        batch_op.alter_column(
            'amount',
            existing_type=sa.Numeric(precision=14, scale=2),
            type_=sa.FLOAT(),
            existing_nullable=False,
            postgresql_using='amount::double precision',
        )
        batch_op.drop_column('currency')

    with op.batch_alter_table('budgets', schema=None) as batch_op:
        batch_op.alter_column(
            'amount',
            existing_type=sa.Numeric(precision=14, scale=2),
            type_=sa.FLOAT(),
            existing_nullable=False,
            postgresql_using='amount::double precision',
        )
        batch_op.drop_column('currency')

    with op.batch_alter_table('exchange_rates', schema=None) as batch_op:
        batch_op.drop_index(
            'uq_system_exchange_rate_pair_date_source',
            sqlite_where=sa.text('user_id IS NULL'),
            postgresql_where=sa.text('user_id IS NULL'),
        )
        batch_op.drop_index('ix_exchange_rates_pair_date')
        batch_op.drop_index(batch_op.f('ix_exchange_rates_id'))

    op.drop_table('exchange_rates')
