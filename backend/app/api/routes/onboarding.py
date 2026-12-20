from fastapi import APIRouter, Depends

from app.core.dependencies import get_onboarding_service
from app.middleware.auth import get_current_user
from app.schemas.auth import AuthenticatedUser
from app.schemas.onboarding import (
    OnboardingProgressRequest,
    OnboardingProgressResponse,
    OnboardingStatusResponse,
)
from app.services.onboarding_service import OnboardingService

router = APIRouter(prefix="/onboarding", tags=["onboarding"])


@router.get("/progress", response_model=OnboardingStatusResponse)
async def read_progress(
    user: AuthenticatedUser = Depends(get_current_user),
    service: OnboardingService = Depends(get_onboarding_service),
) -> OnboardingStatusResponse:
    """Whether this account has already finished the first run."""
    return await service.status(user.uid)


@router.post("/progress", response_model=OnboardingProgressResponse)
async def record_progress(
    payload: OnboardingProgressRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    service: OnboardingService = Depends(get_onboarding_service),
) -> OnboardingProgressResponse:
    """Latest stage, whether the first run finished, and any stages skipped."""
    return await service.record(user.uid, payload)
