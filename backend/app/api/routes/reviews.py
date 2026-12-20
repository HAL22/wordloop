from fastapi import APIRouter, Depends

from app.core.dependencies import get_review_service
from app.middleware.auth import get_current_user
from app.schemas.auth import AuthenticatedUser
from app.schemas.reviews import TodayReviewsResponse
from app.services.review_service import ReviewService

router = APIRouter(prefix="/reviews", tags=["reviews"])


@router.get("/today", response_model=TodayReviewsResponse)
async def get_today_reviews(
    user: AuthenticatedUser = Depends(get_current_user),
    service: ReviewService = Depends(get_review_service),
) -> TodayReviewsResponse:
    return await service.get_today(user.uid)
