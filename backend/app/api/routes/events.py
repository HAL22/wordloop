from fastapi import APIRouter, Depends

from app.core.dependencies import get_event_service
from app.middleware.auth import get_current_user
from app.schemas.auth import AuthenticatedUser
from app.schemas.events import CreateEventRequest, EventResponse
from app.services.event_service import EventService

router = APIRouter(prefix="/events", tags=["events"])


@router.post("", response_model=EventResponse, status_code=201)
async def create_event(
    payload: CreateEventRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    service: EventService = Depends(get_event_service),
) -> EventResponse:
    return await service.ingest(user.uid, payload)
