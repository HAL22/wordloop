from fastapi import APIRouter, Depends

from app.core.dependencies import get_user_repository
from app.middleware.auth import get_current_user
from app.repositories.user_repository import UserRepository
from app.schemas.auth import AuthenticatedUser, DeviceTokenRequest, SessionResponse, StartSessionRequest
from app.schemas.common import MessageResponse

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/session", response_model=SessionResponse)
async def start_session(
    payload: StartSessionRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    users: UserRepository = Depends(get_user_repository),
) -> SessionResponse:
    """Bind the Firebase uid to users/{uid} so every later request shares that shelf."""
    requested_name = (payload.display_name or "").strip() or None
    timezone = (payload.timezone or "").strip() or "UTC"
    profile = await users.upsert(
        user.uid,
        display_name=user.name or requested_name,
        email=user.email,
        timezone=timezone,
    )
    return SessionResponse(
        user_id=profile.id,
        email=user.email,
        name=profile.display_name,
    )


@router.post("/device", response_model=MessageResponse)
async def register_device(
    payload: DeviceTokenRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    users: UserRepository = Depends(get_user_repository),
) -> MessageResponse:
    """Store the FCM token Firebase issues after APNs registration."""
    token = payload.token.strip()
    timezone = (payload.timezone or "").strip() or None
    await users.update_fcm_token(user.uid, token)
    if timezone:
        await users.upsert(user.uid, timezone=timezone)
    return MessageResponse(message="Device registered")
