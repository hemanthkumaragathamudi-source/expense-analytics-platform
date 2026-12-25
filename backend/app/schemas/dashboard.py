from datetime import date
from typing import Dict, List, Optional

from pydantic import BaseModel, ConfigDict

from app.models.models import TransactionType


class DashboardSummary(BaseModel):
    income: float
    expenses: float
    balance: float
    transaction_count: int
    converted_transaction_count: int = 0


class CategorySpending(BaseModel):
    category_id: Optional[int]
    category_name: str
    amount: float
    percentage: float


class DashboardBudget(BaseModel):
    total_budget: float
    total_expenses: float
    remaining: float
    percentage_used: float
    is_over_budget: bool


class DashboardBudgetItem(BaseModel):
    budget_id: int
    category_id: int
    category_name: str
    currency: str
    original_amount: float
    converted_amount: Optional[float] = None
    spent_in_budget_currency: Optional[float] = None
    converted_spent_amount: Optional[float] = None
    percentage_used: Optional[float] = None
    is_over_budget: Optional[bool] = None
    conversion_missing: bool = False
    missing_rate_currencies: List[str] = []


class DashboardRecentTransaction(BaseModel):
    id: int
    category_id: int
    category_name: str
    description: Optional[str] = None
    date: date
    amount: float
    currency: str
    converted_amount: Optional[float] = None
    reporting_currency: str
    conversion_missing: bool = False
    transaction_type: TransactionType

    model_config = ConfigDict(from_attributes=True)


class DashboardInsight(BaseModel):
    type: str
    title: Optional[str]
    description: Optional[str]


class DashboardResponse(BaseModel):
    month: int
    year: int
    reporting_currency: str
    display_currency: str
    has_missing_rates: bool = False
    missing_rate_currencies: List[str] = []
    unconverted_transaction_count: int = 0
    unconverted_budget_count: int = 0
    unconverted_totals_by_currency: Dict[str, Dict[str, float]] = {}
    summary: DashboardSummary
    spending_by_category: List[CategorySpending]
    budget: DashboardBudget
    budget_breakdown: List[DashboardBudgetItem] = []
    recent_transactions: List[DashboardRecentTransaction]
    insight: DashboardInsight
