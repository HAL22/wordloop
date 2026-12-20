from pydantic import BaseModel, Field

from app.models.enums import WordState


class InsightWord(BaseModel):
    id: str
    word: str


class InsightsResponse(BaseModel):
    total_words: int = 0
    words_by_state: dict[str, int] = Field(default_factory=dict)
    average_memory_score: float = 0.0
    reminders_opened_week: int = 0
    quizzes_completed_week: int = 0
    fragile_words: list[InsightWord] = Field(default_factory=list)
    stable_words: int = 0


class StateCount(BaseModel):
    state: WordState
    count: int
