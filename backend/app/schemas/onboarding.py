from typing import Literal

from pydantic import BaseModel, Field

ONBOARDING_STAGES = frozenset(
    {
        "intro",
        "how",
        "pace",
        "media",
        "lift",
        "tryDemo",
        "capture",
        "reminder",
        "quiz",
        "result",
        "benefits",
    }
)


class OnboardingEventIn(BaseModel):
    type: Literal["entered", "skipped", "completed"]
    stage: str = Field(min_length=1, max_length=40)
    quiz_index: int | None = None


class OnboardingProgressRequest(BaseModel):
    current_stage: str = Field(min_length=1, max_length=40)
    status: Literal["in_progress", "completed"]
    skipped_stages: list[str] = Field(default_factory=list)
    current_quiz_index: int | None = None
    events: list[OnboardingEventIn] = Field(default_factory=list, max_length=40)


class OnboardingProgressResponse(BaseModel):
    status: Literal["in_progress", "completed"]
    current_stage: str
    skipped_stages: list[str]


class OnboardingStatusResponse(BaseModel):
    status: Literal["in_progress", "completed", "not_started"]
    current_stage: str | None = None
    skipped_stages: list[str] = Field(default_factory=list)
