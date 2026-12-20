from datetime import datetime

from pydantic import BaseModel, Field

from app.models.enums import QuizType


class QuizResponse(BaseModel):
    id: str
    type: QuizType
    question: str
    answers: list[str]
    correct_answer: str | None = None
    available_at: datetime | None = None
    completed: bool = False
    unlocked: bool = False
    word_id: str | None = None


class SubmitQuizRequest(BaseModel):
    answer: str = Field(..., min_length=1)
    response_time: float = Field(..., ge=0)
    confidence: float = Field(default=0.6, ge=0, le=1)
    word_id: str | None = None


class SubmitQuizResponse(BaseModel):
    correct: bool
    memory_score: float
    word_state: str
    correct_answer: str
    follow_up: QuizResponse | None = None
    quiz_count: int = 0
    quiz_limit: int = 0
