from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field

from app.models.enums import QuizType, ReminderType, WordState


class UserProfile(BaseModel):
    id: str
    email: str | None = None
    display_name: str | None = None
    created_at: datetime | None = None
    reminder_preference: str | None = None
    timezone: str = "UTC"
    fcm_token: str | None = None
    fcm_tokens: dict[str, str] = Field(default_factory=dict)
    last_push_at: datetime | None = None
    morning_hour: int = 8
    morning_notes_enabled: bool = True
    morning_send_date: str | None = None


class WordDocument(BaseModel):
    id: str
    word: str
    definition: str | None = None
    pronunciation: str | None = None
    part_of_speech: str | None = None
    example_usage: str | None = None
    emotional_association: str | None = None
    state: WordState = WordState.NEW
    memory_score: float = 0.0
    created_at: datetime | None = None
    last_reviewed_at: datetime | None = None
    context: str | None = None
    frequency: str | None = None
    generation_status: str = "pending"
    learning_assets_status: str = "pending"
    example_usages: list[str] = Field(default_factory=list)


class ReminderDocument(BaseModel):
    id: str
    type: ReminderType
    content: str
    scheduled_for: datetime
    delivered: bool = False
    opened: bool = False
    opened_at: datetime | None = None
    last_pushed_at: datetime | None = None
    push_count: int = 0
    word_id: str | None = None


class QuizDocument(BaseModel):
    id: str
    type: QuizType
    question: str
    answers: list[str]
    correct_answer: str
    available_at: datetime | None = None
    completed: bool = False
    unlocked: bool = False
    notified: bool = False
    last_pushed_at: datetime | None = None
    push_count: int = 0
    word_id: str | None = None


class QuizAttemptDocument(BaseModel):
    id: str
    word_id: str
    quiz_id: str
    correct: bool
    response_time: float
    confidence: float
    created_at: datetime | None = None


class EventDocument(BaseModel):
    id: str
    type: str
    timestamp: datetime
    metadata: dict[str, Any] = Field(default_factory=dict)
