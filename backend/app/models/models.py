from sqlalchemy import Column, Integer, String, Numeric, ForeignKey, DateTime, Date, Enum, UniqueConstraint, CheckConstraint, Index, text
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
import enum
from app.core.database import Base

class CategoryType(str, enum.Enum):
    EXPENSE = "EXPENSE"
    INCOME = "INCOME"

class TransactionType(str, enum.Enum):
    EXPENSE = "EXPENSE"
    INCOME = "INCOME"

class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    username = Column(String, unique=True, nullable=False)
    email = Column(String, unique=True, nullable=False)
    password_hash = Column(String, nullable=False)
    display_currency = Column(String(3), server_default="INR", nullable=False)
    reporting_currency = Column(String(3), nullable=True)
    created_at = Column(DateTime, server_default=func.now(), nullable=False)

    categories = relationship("Category", back_populates="user", cascade="all, delete-orphan")
    transactions = relationship("Transaction", back_populates="user", cascade="all, delete-orphan")
    budgets = relationship("Budget", back_populates="user", cascade="all, delete-orphan")
    payment_methods = relationship("PaymentMethod", back_populates="user", cascade="all, delete-orphan")


class Category(Base):
    __tablename__ = "categories"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(
        Integer,
        ForeignKey("users.id", name="fk_payment_methods_user_id_users", ondelete="CASCADE"),
        nullable=True,
    )
    name = Column(String, nullable=False)
    type = Column(Enum(CategoryType), nullable=False)
    created_at = Column(DateTime, server_default=func.now(), nullable=False)

    __table_args__ = (
        UniqueConstraint("user_id", "name", "type", name="uix_user_category_name_type"),
    )

    user = relationship("User", back_populates="categories")
    transactions = relationship("Transaction", back_populates="category")
    budgets = relationship("Budget", back_populates="category")


class PaymentMethod(Base):
    __tablename__ = "payment_methods"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(
        Integer,
        ForeignKey("users.id", name="fk_payment_methods_user_id_users", ondelete="CASCADE"),
        nullable=True,
    )
    name = Column(String, nullable=False)

    __table_args__ = (
        UniqueConstraint("user_id", "name", name="uix_user_payment_method_name"),
        Index("ix_payment_methods_user_id", "user_id"),
        Index(
            "uq_system_payment_method_name",
            "name",
            unique=True,
            sqlite_where=text("user_id IS NULL"),
            postgresql_where=text("user_id IS NULL"),
        ),
    )

    user = relationship("User", back_populates="payment_methods")
    transactions = relationship("Transaction", back_populates="payment_method")


class Transaction(Base):
    __tablename__ = "transactions"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    date = Column(Date, nullable=False)
    category_id = Column(Integer, ForeignKey("categories.id", ondelete="RESTRICT"), nullable=False)
    description = Column(String, nullable=True)
    amount = Column(Numeric(14, 2), nullable=False)
    currency = Column(String(3), server_default="INR", nullable=False)
    transaction_type = Column(Enum(TransactionType), nullable=False)
    payment_method_id = Column(Integer, ForeignKey("payment_methods.id", ondelete="RESTRICT"), nullable=True)
    notes = Column(String, nullable=True)
    created_at = Column(DateTime, server_default=func.now(), nullable=False)
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now(), nullable=False)

    __table_args__ = (
        CheckConstraint("amount > 0", name="chk_transaction_amount_positive"),
        Index("ix_transactions_user_id_date", "user_id", "date"),
        Index("ix_transactions_user_id_category_id", "user_id", "category_id"),
        Index("ix_transactions_user_id_currency", "user_id", "currency"),
    )

    user = relationship("User", back_populates="transactions")
    category = relationship("Category", back_populates="transactions")
    payment_method = relationship("PaymentMethod", back_populates="transactions")


class Budget(Base):
    __tablename__ = "budgets"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    category_id = Column(Integer, ForeignKey("categories.id", ondelete="RESTRICT"), nullable=False)
    amount = Column(Numeric(14, 2), nullable=False)
    currency = Column(String(3), server_default="INR", nullable=False)
    month = Column(Integer, nullable=False)
    year = Column(Integer, nullable=False)

    __table_args__ = (
        CheckConstraint("amount >= 0", name="chk_budget_amount_non_negative"),
        CheckConstraint("month >= 1 AND month <= 12", name="chk_budget_month_range"),
        UniqueConstraint("user_id", "category_id", "month", "year", name="uix_user_category_month_year"),
        Index("ix_budgets_user_id_month_year", "user_id", "month", "year"),
    )

    user = relationship("User", back_populates="budgets")
    category = relationship("Category", back_populates="budgets")


class ExchangeRate(Base):
    __tablename__ = "exchange_rates"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(
        Integer,
        ForeignKey("users.id", name="fk_exchange_rates_user_id_users", ondelete="CASCADE"),
        nullable=True,
    )
    base_currency = Column(String(3), nullable=False)
    quote_currency = Column(String(3), nullable=False)
    rate = Column(Numeric(18, 8), nullable=False)
    rate_date = Column(Date, nullable=False)
    source = Column(String(50), nullable=False)
    fetched_at = Column(DateTime, server_default=func.now(), nullable=False)

    __table_args__ = (
        CheckConstraint("rate > 0", name="chk_exchange_rate_positive"),
        CheckConstraint("base_currency != quote_currency", name="chk_exchange_rate_distinct_currencies"),
        UniqueConstraint(
            "user_id",
            "base_currency",
            "quote_currency",
            "rate_date",
            "source",
            name="uix_exchange_rate_owner_pair_date_source",
        ),
        Index(
            "uq_system_exchange_rate_pair_date_source",
            "base_currency",
            "quote_currency",
            "rate_date",
            "source",
            unique=True,
            sqlite_where=text("user_id IS NULL"),
            postgresql_where=text("user_id IS NULL"),
        ),
        Index(
            "ix_exchange_rates_pair_date",
            "base_currency",
            "quote_currency",
            "rate_date",
        ),
    )
