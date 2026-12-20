from fastapi import APIRouter, Depends

from app.core.dependencies import get_insights_service
from app.middleware.auth import get_current_user
from app.schemas.auth import AuthenticatedUser
from app.schemas.insights import InsightsResponse
from app.services.insights_service import InsightsService

router = APIRouter(prefix="/insights", tags=["insights"])


@router.get("", response_model=InsightsResponse)
async def get_insights(
    user: AuthenticatedUser = Depends(get_current_user),
    service: InsightsService = Depends(get_insights_service),
) -> InsightsResponse:
    return await service.get_insights(user.uid)
