from datetime import datetime

from pydantic import BaseModel

from app.models.enums import ReminderType


class ReminderResponse(BaseModel):
    id: str
    type: ReminderType
    content: str
    scheduled_for: datetime
    delivered: bool = False
    opened: bool = False
    opened_at: datetime | None = None
    word_id: str | None = None
