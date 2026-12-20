from app.core.exceptions import AppError
from app.repositories.onboarding_repository import OnboardingRepository
from app.schemas.onboarding import (
    ONBOARDING_STAGES,
    OnboardingProgressRequest,
    OnboardingProgressResponse,
    OnboardingStatusResponse,
)


class OnboardingService:
    def __init__(self, repo: OnboardingRepository) -> None:
        self._repo = repo

    async def status(self, user_id: str) -> OnboardingStatusResponse:
        state = await self._repo.get_state(user_id)
        if not state:
            return OnboardingStatusResponse(status="not_started")
        raw = state.get("status") or "in_progress"
        status = raw if raw in {"in_progress", "completed"} else "in_progress"
        return OnboardingStatusResponse(
            status=status,
            current_stage=state.get("currentStage"),
            skipped_stages=list(state.get("skippedStages") or []),
        )

    async def record(self, user_id: str, payload: OnboardingProgressRequest) -> OnboardingProgressResponse:
        self._check(payload.current_stage)
        skipped = []
        for stage in payload.skipped_stages:
            self._check(stage)
            if stage not in skipped:
                skipped.append(stage)
        events = [
            {"type": item.type, "stage": item.stage, "quizIndex": item.quiz_index}
            for item in payload.events
        ]
        for event in events:
            self._check(event["stage"])
        await self._repo.record(
            user_id,
            current_stage=payload.current_stage,
            status=payload.status,
            skipped_stages=skipped,
            current_quiz_index=payload.current_quiz_index,
            events=events,
        )
        return OnboardingProgressResponse(
            status=payload.status,
            current_stage=payload.current_stage,
            skipped_stages=skipped,
        )

    @staticmethod
    def _check(stage: str) -> None:
        if stage not in ONBOARDING_STAGES:
            raise AppError(f"Unknown onboarding stage: {stage}")
