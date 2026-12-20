from datetime import datetime

from pydantic import BaseModel, Field

from app.schemas.quizzes import QuizResponse
from app.schemas.reminders import ReminderResponse
from app.schemas.words import WordResponse


class TodayReviewItem(BaseModel):
    word: WordResponse
    reminders: list[ReminderResponse] = Field(default_factory=list)
    quizzes: list[QuizResponse] = Field(default_factory=list)


class TodayReviewsResponse(BaseModel):
    date: datetime
    items: list[TodayReviewItem]
