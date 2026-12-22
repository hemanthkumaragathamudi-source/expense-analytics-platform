from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.core.currency import validate_currency_code
from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.models import User
from app.schemas.dashboard import DashboardResponse
from app.services.dashboard_service import get_dashboard_data

router = APIRouter()

@router.get("/", response_model=DashboardResponse, status_code=status.HTTP_200_OK)
def get_dashboard(
    month: int = Query(..., ge=1, le=12, description="Month of the year (1-12)"),
    year: int = Query(..., ge=1900, le=2100, description="Year"),
    reporting_currency: Optional[str] = Query(
        default=None,
        description="Optional reporting currency override (ISO 4217). Defaults to user's reporting/display currency.",
    ),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    """
    Get the dashboard aggregated data for the authenticated user for a specific month and year.
    """
    normalized_reporting: Optional[str] = None
    if reporting_currency is not None:
        try:
            normalized_reporting = validate_currency_code(reporting_currency)
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from None

    return get_dashboard_data(
        db,
        user_id=current_user.id,
        month=month,
        year=year,
        reporting_currency=normalized_reporting,
    )
