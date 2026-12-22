import asyncio
import logging
from datetime import date, datetime, time, timedelta, timezone

from app.models.domain import WordDocument
from app.models.enums import WordState
from app.repositories.quiz_attempt_repository import QuizAttemptRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.schemas.insights import InsightWord, InsightsResponse, WordsKeptDay
from app.utils.firestore import utc_now
from app.utils.scheduling import local_date, local_now, zone_for

logger = logging.getLogger(__name__)

WORD_LIST_LIMIT = 2000
QUIZ_ATTEMPT_LIMIT = 500
WEEK_DAYS = 7


class InsightsService:
    def __init__(
        self,
        word_repo: WordRepository,
        attempt_repo: QuizAttemptRepository,
        reminder_repo: ReminderRepository,
        user_repo: UserRepository,
    ) -> None:
        self._word_repo = word_repo
        self._attempt_repo = attempt_repo
        self._reminder_repo = reminder_repo
        self._user_repo = user_repo

    async def get_insights(self, user_id: str) -> InsightsResponse:
        words = await self._word_repo.list_words(user_id, limit=WORD_LIST_LIMIT)
        timezone_name = await self._timezone_name(user_id)
        now = utc_now()
        today = local_date(now, timezone_name)
        since = week_start_utc(timezone_name, now=now)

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
            fragile_words=[InsightWord(id=word_id, word=name) for _, word_id, name in fragile],
            stable_words=stable,
            words_kept_by_day=words_kept_by_day(words, timezone_name, today),
        )

    async def _timezone_name(self, user_id: str) -> str:
        try:
            profile = await self._user_repo.get(user_id)
        except Exception:
            logger.exception("Insights could not read timezone for user %s", user_id)
            return "UTC"
        if profile and profile.timezone:
            return profile.timezone
        return "UTC"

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
            attempts = await self._attempt_repo.list_recent(user_id, limit=QUIZ_ATTEMPT_LIMIT)
        except Exception:
            logger.exception("Insights could not read quiz attempts")
            return 0
        return len(
            {
                attempt.quiz_id
                for attempt in attempts
                if attempt.created_at is not None and _as_utc(attempt.created_at) >= since
            }
        )


def week_start_utc(timezone_name: str | None, *, now: datetime | None = None) -> datetime:
    local = local_now(timezone_name, now=now)
    start_day = local.date() - timedelta(days=WEEK_DAYS - 1)
    start_local = datetime.combine(start_day, time.min, tzinfo=zone_for(timezone_name))
    return start_local.astimezone(timezone.utc)


def words_kept_by_day(
    words: list[WordDocument],
    timezone_name: str | None,
    today: date,
) -> list[WordsKeptDay]:
    days = [today - timedelta(days=offset) for offset in range(WEEK_DAYS - 1, -1, -1)]
    counts = {day: 0 for day in days}
    for word in words:
        if word.created_at is None:
            continue
        day = local_date(word.created_at, timezone_name)
        if day in counts:
            counts[day] += 1
    return [WordsKeptDay(date=day.isoformat(), count=counts[day]) for day in days]


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)
