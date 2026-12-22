from datetime import datetime, timezone

from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.schemas.reminders import ReminderResponse
from app.schemas.reviews import TodayReviewItem, TodayReviewsResponse
from app.schemas.words import WordResponse
from app.services.quiz_lanes import cloze_is_due, cloze_options, latest_opened_reminder, pick_meaning_quiz
from app.services.quiz_service import QuizService
from app.utils.firestore import utc_now
from app.utils.scheduling import (
    DAILY_CLOZE_CAP,
    DAILY_MEANING_QUIZ_CAP,
    DAILY_REMINDER_CAP,
    local_date,
    local_day_bounds,
)


class ReviewService:
    def __init__(
        self,
        reminder_repo: ReminderRepository,
        quiz_repo: QuizRepository,
        word_repo: WordRepository,
        user_repo: UserRepository | None = None,
    ) -> None:
        self._reminder_repo = reminder_repo
        self._quiz_repo = quiz_repo
        self._word_repo = word_repo
        self._user_repo = user_repo or UserRepository()

    async def get_today(
        self,
        user_id: str,
        *,
        timezone_name: str | None = None,
    ) -> TodayReviewsResponse:
        if timezone_name is None:
            profile = await self._user_repo.get(user_id)
            timezone_name = profile.timezone if profile else "UTC"
        now = utc_now()
        _, end, local = local_day_bounds(timezone_name, now=now)
        today = local.date()
        words = await self._word_repo.list_words(user_id)
        library = [word.word for word in words if word.word]
        reminders_due: list[tuple[datetime, TodayReviewItem]] = []
        meaning_due: list[tuple[datetime, TodayReviewItem]] = []
        cloze_ready: list[tuple] = []

        for word in words:
            reminders = await self._reminder_repo.list_for_word(user_id, word.id)
            due_reminders = sorted(
                [
                    reminder for reminder in reminders
                    if not reminder.opened and reminder.scheduled_for < end
                ],
                key=lambda reminder: reminder.scheduled_for,
            )
            quizzes = await self._quiz_repo.list_for_word(user_id, word.id)
            opened_today = any(
                reminder.opened
                and reminder.opened_at
                and local_date(reminder.opened_at, timezone_name) == today
                for reminder in reminders
            )
            quizzed_today = (
                word.last_reviewed_at is not None
                and local_date(word.last_reviewed_at, timezone_name) == today
            )
            waiting_follow_up = any(
                quiz.unlocked and not quiz.completed and quiz.available_at and quiz.available_at <= now
                for quiz in quizzes
            )
            # One moment per word per day: the oldest reminder, then its paired quiz.
            if due_reminders and not opened_today:
                reminder = due_reminders[0]
                reminders_due.append((reminder.scheduled_for, self._item(word, reminders=[reminder])))
                continue
            if quizzed_today and not waiting_follow_up:
                continue

            last_reminder = latest_opened_reminder(reminders)
            reminder_type = last_reminder.type.value if last_reminder else None
            meaning_quiz = pick_meaning_quiz(quizzes, reminder_type, now)
            if meaning_quiz:
                when = meaning_quiz.available_at or datetime.min.replace(tzinfo=timezone.utc)
                meaning_due.append((when, self._item(word, quizzes=[meaning_quiz])))
                continue

            due_cloze = [
                quiz for quiz in quizzes
                if cloze_is_due(quiz, reminders, now, timezone_name=timezone_name)
            ]
            if due_cloze:
                due_cloze.sort(key=lambda quiz: quiz.available_at or now)
                cloze_ready.append((word, due_cloze[0]))

        reminders_due.sort(key=lambda pair: pair[0])
        meaning_due.sort(key=lambda pair: pair[0])
        items: list[TodayReviewItem] = [item for _, item in reminders_due[:DAILY_REMINDER_CAP]]
        items.extend(item for _, item in meaning_due[:DAILY_MEANING_QUIZ_CAP])

        cloze_ready.sort(key=lambda pair: pair[1].available_at or now)
        for word, quiz in cloze_ready[:DAILY_CLOZE_CAP]:
            quiz.unlocked = True
            response = QuizService.to_response(quiz)
            response.answers = cloze_options(
                correct=quiz.correct_answer,
                stored_answers=quiz.answers,
                library_words=library,
                seed=quiz.id,
            )
            items.append(self._item(word, quiz_responses=[response]))

        return TodayReviewsResponse(date=now, items=items)

    @staticmethod
    def _item(word, *, reminders=None, quizzes=None, quiz_responses=None) -> TodayReviewItem:
        return TodayReviewItem(
            word=WordResponse(
                id=word.id,
                word=word.word,
                definition=word.definition,
                pronunciation=word.pronunciation,
                example_usage=word.example_usage,
                example_usages=word.example_usages or (
                    [word.example_usage] if word.example_usage else []
                ),
                emotional_association=word.emotional_association,
                state=word.state,
                memory_score=word.memory_score,
                created_at=word.created_at,
                last_reviewed_at=word.last_reviewed_at,
                context=word.context,
                frequency=word.frequency,
                generation_status=word.generation_status,
                learning_assets_status=word.learning_assets_status,
            ),
            reminders=[
                ReminderResponse(
                    id=reminder.id,
                    type=reminder.type,
                    content=reminder.content,
                    scheduled_for=reminder.scheduled_for,
                    delivered=reminder.delivered,
                    opened=reminder.opened,
                    opened_at=reminder.opened_at,
                    word_id=word.id,
                )
                for reminder in (reminders or [])
            ],
            quizzes=quiz_responses or [QuizService.to_response(quiz) for quiz in (quizzes or [])],
        )
