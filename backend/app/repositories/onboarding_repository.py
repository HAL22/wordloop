from app.repositories.base import BaseRepository
from app.utils.firestore import utc_now


class OnboardingRepository(BaseRepository):
    """Where a reader is in the first-run flow, and the stages they skipped."""

    def _state_ref(self, user_id: str):
        return (
            self.client.collection("users")
            .document(user_id)
            .collection("onboarding")
            .document("state")
        )

    def _stages(self, user_id: str):
        return self.client.collection("users").document(user_id).collection("onboardingStages")

    def _events(self, user_id: str):
        return self.client.collection("users").document(user_id).collection("onboardingEvents")

    async def get_state(self, user_id: str) -> dict | None:
        snap = await self._state_ref(user_id).get()
        if not snap.exists:
            return None
        return snap.to_dict() or {}

    async def record(
        self,
        user_id: str,
        *,
        current_stage: str,
        status: str,
        skipped_stages: list[str],
        current_quiz_index: int | None,
        events: list[dict],
    ) -> None:
        now = utc_now()
        state_ref = self._state_ref(user_id)
        existing = await state_ref.get()
        payload = {
            "status": status,
            "currentStage": current_stage,
            "skippedStages": skipped_stages,
            "currentQuizIndex": current_quiz_index,
            "updatedAt": now,
        }
        if not existing.exists or not (existing.to_dict() or {}).get("startedAt"):
            payload["startedAt"] = now
        if status == "completed":
            payload["completedAt"] = now
        else:
            payload["completedAt"] = None
        await state_ref.set(payload, merge=True)

        for event in events:
            stage = event["stage"]
            action = event["type"]
            await self._stages(user_id).document(stage).set(
                {
                    "stage": stage,
                    "skipped": action == "skipped",
                    "lastAction": action,
                    "quizIndex": event.get("quizIndex"),
                    "updatedAt": now,
                },
                merge=True,
            )
            await self._events(user_id).document().set(
                {
                    "type": action,
                    "stage": stage,
                    "quizIndex": event.get("quizIndex"),
                    "at": now,
                }
            )
