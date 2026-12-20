from collections.abc import Sequence

from app.core.config import Settings
from app.models.enums import WordState


class MemoryScoringService:
    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    def compute_score(
        self,
        *,
        accuracy: float,
        confidence: float,
        response_speed: float,
        engagement: float,
    ) -> float:
        """Weighted memory score in [0, 1]."""
        speed_factor = max(0.0, min(1.0, 1.0 - (response_speed / 30.0)))
        score = (
            accuracy * 0.5
            + confidence * 0.2
            + speed_factor * 0.2
            + engagement * 0.1
        )
        return round(max(0.0, min(1.0, score)), 3)

    def blend_from_attempts(
        self,
        attempts: Sequence,
        engagement: float,
        *,
        window: int = 5,
    ) -> float:
        """Rolling memory score from the most recent attempts for a word."""
        recent = list(attempts)[:window]
        if not recent:
            return 0.0
        accuracy = sum(1.0 if attempt.correct else 0.0 for attempt in recent) / len(recent)
        confidence = sum(attempt.confidence for attempt in recent) / len(recent)
        speed = sum(attempt.response_time for attempt in recent) / len(recent)
        return self.compute_score(
            accuracy=accuracy,
            confidence=confidence,
            response_speed=speed,
            engagement=engagement,
        )

    def consecutive_below_threshold(
        self,
        attempts: Sequence,
        engagement: float,
        threshold: float,
        *,
        window: int = 5,
    ) -> int:
        """Trailing streak of submits whose rolling score stayed below threshold.

        `attempts` is newest-first.
        """
        chronological = list(reversed(attempts))
        streak = 0
        for index in range(len(chronological)):
            snapshot = list(reversed(chronological[: index + 1]))
            score = self.blend_from_attempts(snapshot, engagement, window=window)
            if score < threshold:
                streak += 1
            else:
                streak = 0
        return streak

    def classify_state(self, score: float, previous: WordState) -> WordState:
        if score < self._settings.memory_score_recovery_threshold:
            return WordState.RECOVERY
        if score < 0.55:
            return WordState.FRAGILE
        if score < 0.7:
            return WordState.REINFORCING if previous == WordState.NEW else WordState.VALIDATING
        if score < 0.85:
            return WordState.VALIDATING
        return WordState.STABLE

    def engagement_from_reminders(self, opened: int, total: int) -> float:
        if total == 0:
            return 0.0
        return min(1.0, opened / total)
