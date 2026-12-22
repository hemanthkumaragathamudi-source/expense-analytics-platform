from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.models import User
from app.schemas.historical_import import (
    HistoricalImportRequest,
    HistoricalImportResponse,
)
from app.services.historical_import_service import import_historical_data

router = APIRouter()


@router.post(
    "/import",
    response_model=HistoricalImportResponse,
    status_code=status.HTTP_200_OK,
    summary="Import historical financial data",
    description="Atomically import categories, budgets, and transactions scoped strictly to the authenticated user.",
)
def import_user_historical_data(
    payload: HistoricalImportRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> HistoricalImportResponse:
    """
    Import historical financial data for the authenticated user.
    """
    return import_historical_data(db=db, current_user=current_user, payload=payload)

