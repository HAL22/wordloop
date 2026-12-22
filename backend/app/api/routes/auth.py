from fastapi import APIRouter, Depends

from app.core.dependencies import get_user_repository
from app.middleware.auth import get_current_user
from app.repositories.user_repository import UserRepository
from app.schemas.auth import (
    AuthenticatedUser,
    DeviceTokenRequest,
    DeviceUnregisterRequest,
    NotificationPreferencesRequest,
    NotificationPreferencesResponse,
    SessionResponse,
    StartSessionRequest,
)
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
    device_id = (payload.device_id or "").strip() or None
    await users.update_fcm_token(user.uid, token, device_id=device_id)
    if timezone:
        await users.upsert(user.uid, timezone=timezone)
    return MessageResponse(message="Device registered")


@router.post("/device/unregister", response_model=MessageResponse)
async def unregister_device(
    payload: DeviceUnregisterRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    users: UserRepository = Depends(get_user_repository),
) -> MessageResponse:
    token = (payload.token or "").strip() or None
    device_id = (payload.device_id or "").strip() or None
    await users.remove_fcm_token(user.uid, token=token, device_id=device_id)
    return MessageResponse(message="Device unregistered")


@router.get("/notifications", response_model=NotificationPreferencesResponse)
async def get_notification_preferences(
    user: AuthenticatedUser = Depends(get_current_user),
    users: UserRepository = Depends(get_user_repository),
) -> NotificationPreferencesResponse:
    profile = await users.get(user.uid)
    return NotificationPreferencesResponse(
        morning_hour=profile.morning_hour if profile else 8,
        morning_notes_enabled=profile.morning_notes_enabled if profile else True,
        timezone=profile.timezone if profile else "UTC",
    )


@router.patch("/notifications", response_model=NotificationPreferencesResponse)
async def update_notification_preferences(
    payload: NotificationPreferencesRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    users: UserRepository = Depends(get_user_repository),
) -> NotificationPreferencesResponse:
    profile = await users.upsert(
        user.uid,
        morning_hour=payload.morning_hour,
        morning_notes_enabled=payload.morning_notes_enabled,
    )
    return NotificationPreferencesResponse(
        morning_hour=profile.morning_hour,
        morning_notes_enabled=profile.morning_notes_enabled,
        timezone=profile.timezone,
    )
