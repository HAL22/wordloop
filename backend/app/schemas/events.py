from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field

from app.models.enums import EventType


class CreateEventRequest(BaseModel):
    type: EventType
    word_id: str | None = None
    reminder_id: str | None = None
    quiz_id: str | None = None
    metadata: dict[str, Any] = Field(default_factory=dict)


class EventResponse(BaseModel):
    id: str
    type: EventType
    timestamp: datetime
    metadata: dict[str, Any] = Field(default_factory=dict)
