from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, model_validator

from app.models.enums import ReminderFrequency, WordState
from app.schemas.quizzes import QuizResponse
from app.schemas.reminders import ReminderResponse


class UpdateWordRequest(BaseModel):
    frequency: ReminderFrequency


class CreateWordRequest(BaseModel):
    word: str = Field(..., min_length=1, max_length=128)
    frequency: ReminderFrequency = ReminderFrequency.BALANCED
    context: str | None = Field(default=None, max_length=2000)
    phrase: str | None = Field(default=None, max_length=2000)

    @model_validator(mode="after")
    def merge_phrase_into_context(self) -> "CreateWordRequest":
        if not self.context and self.phrase:
            self.context = self.phrase
        if self.context:
            self.context = self.context.strip() or None
        self.word = self.word.strip().lower()
        return self


class WordResponse(BaseModel):
    id: str
    word: str
    definition: str | None = None
    pronunciation: str | None = None
    part_of_speech: str | None = None
    example_usage: str | None = None
    example_usages: list[str] = Field(default_factory=list)
    emotional_association: str | None = None
    state: WordState
    memory_score: float
    created_at: datetime | None = None
    last_reviewed_at: datetime | None = None
    context: str | None = None
    frequency: str | None = None
    generation_status: str = "pending"
    learning_assets_status: Literal["pending", "ready", "failed"] = "pending"
    reminders: list[ReminderResponse] = Field(default_factory=list)
    quizzes: list[QuizResponse] = Field(default_factory=list)


class CreateWordResponse(WordResponse):
    """Immediate response: definition, pronunciation, part of speech, and usage examples only."""

    pass


class WordListResponse(BaseModel):
    words: list[WordResponse]
    total: int


class PreviewReminder(BaseModel):
    type: str
    content: str


class PreviewQuiz(BaseModel):
    type: str
    question: str
    answers: list[str]
    correct_answer: str


class WordPreviewResponse(BaseModel):
    """Onboarding walkthrough. Includes quiz answers so each question can be shown once."""

    id: str
    word: str
    definition: str | None = None
    pronunciation: str | None = None
    part_of_speech: str | None = None
    context: str | None = None
    reminder: PreviewReminder
    quizzes: list[PreviewQuiz] = Field(default_factory=list)
