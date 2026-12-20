import asyncio
import logging
from datetime import datetime, timedelta, timezone

from app.models.enums import WordState
from app.repositories.quiz_attempt_repository import QuizAttemptRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.word_repository import WordRepository
from app.schemas.insights import InsightWord, InsightsResponse
from app.utils.firestore import utc_now

logger = logging.getLogger(__name__)


class InsightsService:
    def __init__(
        self,
        word_repo: WordRepository,
        attempt_repo: QuizAttemptRepository,
        reminder_repo: ReminderRepository,
    ) -> None:
        self._word_repo = word_repo
        self._attempt_repo = attempt_repo
        self._reminder_repo = reminder_repo

    async def get_insights(self, user_id: str) -> InsightsResponse:
        words = await self._word_repo.list_words(user_id)
        since = utc_now() - timedelta(days=7)

        by_state: dict[str, int] = {}
        scores: list[float] = []
        fragile: list[tuple[float, str, str]] = []
        stable = 0

        for word in words:
            by_state[word.state.value] = by_state.get(word.state.value, 0) + 1
            scores.append(word.memory_score)
            name = word.word.strip()
            if name and word.state in {WordState.FRAGILE, WordState.RECOVERY}:
                fragile.append((word.memory_score, word.id, name))
            if word.state == WordState.STABLE:
                stable += 1

        fragile.sort(key=lambda row: (row[0], row[2].casefold()))
        avg_score = sum(scores) / len(scores) if scores else 0.0
        reminders_opened = await self._reminders_opened_since(user_id, words, since)
        quizzes_completed = await self._quizzes_since(user_id, since)

        return InsightsResponse(
            total_words=len(words),
            words_by_state=by_state,
            average_memory_score=round(avg_score, 3),
            reminders_opened_week=reminders_opened,
            quizzes_completed_week=quizzes_completed,
            fragile_words=[InsightWord(id=word_id, word=name) for _, word_id, name in fragile[:8]],
            stable_words=stable,
        )

    async def _reminders_opened_since(self, user_id: str, words, since) -> int:
        async def opened_for(word) -> int:
            try:
                reminders = await self._reminder_repo.list_for_word(user_id, word.id)
            except Exception:
                logger.exception("Insights could not read reminders for word %s", word.id)
                return 0
            return sum(
                1
                for reminder in reminders
                if reminder.opened_at is not None and _as_utc(reminder.opened_at) >= since
            )

        counts = await asyncio.gather(*(opened_for(word) for word in words))
        return sum(counts)

    async def _quizzes_since(self, user_id: str, since) -> int:
        try:
            attempts = await self._attempt_repo.list_recent(user_id, limit=200)
        except Exception:
            logger.exception("Insights could not read quiz attempts")
            return 0
        return sum(
            1
            for attempt in attempts
            if attempt.created_at is not None and _as_utc(attempt.created_at) >= since
        )


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)
