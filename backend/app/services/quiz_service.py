import logging

from app.core.config import Settings
from app.core.exceptions import ForbiddenError, NotFoundError
from app.models.domain import QuizDocument
from app.models.enums import EventType, QuizType
from app.repositories.event_repository import EventRepository
from app.repositories.quiz_attempt_repository import QuizAttemptRepository
from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.schemas.quizzes import QuizResponse, SubmitQuizResponse
from app.services.ai_service import AIService
from app.services.memory_scoring import MemoryScoringService
from app.services.quiz_lanes import (
    balance_options,
    cloze_is_due,
    is_cloze_type,
    is_meaning_type,
    latest_opened_reminder,
    meaning_preference,
    parse_quiz_type,
    shuffle_answers,
)
from app.utils.firestore import utc_now
from app.utils.scheduling import next_local_day_start

logger = logging.getLogger(__name__)

_FOLLOW_UP_TYPES = (
    QuizType.DEFINITION,
    QuizType.SYNONYM,
    QuizType.ANTONYM,
    QuizType.SITUATION,
)


class QuizService:
    def __init__(
        self,
        quiz_repo: QuizRepository,
        reminder_repo: ReminderRepository,
        attempt_repo: QuizAttemptRepository,
        word_repo: WordRepository,
        scoring: MemoryScoringService,
        event_repo: EventRepository | None = None,
        ai_service: AIService | None = None,
        user_repo: UserRepository | None = None,
    ) -> None:
        self._quiz_repo = quiz_repo
        self._reminder_repo = reminder_repo
        self._attempt_repo = attempt_repo
        self._word_repo = word_repo
        self._scoring = scoring
        self._event_repo = event_repo
        self._ai = ai_service
        self._user_repo = user_repo or UserRepository()

    async def can_unlock(self, user_id: str, word_id: str, settings: Settings) -> bool:
        _ = settings
        return await self._reminder_repo.count_opened_for_word(user_id, word_id) > 0

    async def submit(
        self,
        user_id: str,
        quiz_id: str,
        *,
        answer: str,
        response_time: float,
        confidence: float,
        settings: Settings,
        word_id: str | None = None,
    ) -> SubmitQuizResponse:
        located = None
        if word_id:
            quiz = await self._quiz_repo.get(user_id, word_id, quiz_id)
            if quiz:
                located = (word_id, quiz)
        if located is None:
            located = await self._quiz_repo.find_by_id_global(user_id, quiz_id)
        if not located:
            raise NotFoundError("Quiz not found")
        word_id, quiz = located
        word = await self._word_repo.get(user_id, word_id)
        if not word:
            raise NotFoundError("Word not found")
        if quiz.completed:
            quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
            return SubmitQuizResponse(
                correct=answer.strip().lower() == quiz.correct_answer.strip().lower(),
                memory_score=word.memory_score,
                word_state=word.state.value,
                correct_answer=quiz.correct_answer,
                follow_up=None,
                quiz_count=len(quizzes),
                quiz_limit=settings.max_quizzes_per_word,
            )

        profile = await self._user_repo.get(user_id)
        timezone_name = profile.timezone if profile else "UTC"
        reminders = await self._reminder_repo.list_for_word(user_id, word_id)
        now = utc_now()
        cloze_ready = is_cloze_type(quiz.type) and cloze_is_due(
            quiz, reminders, now, timezone_name=timezone_name
        )
        available = quiz.available_at is None or quiz.available_at <= now
        if not available or (not quiz.unlocked and not cloze_ready):
            raise ForbiddenError("Quiz locked until reminders are engaged")
        if cloze_ready and not quiz.unlocked:
            await self._quiz_repo.mark_unlocked(user_id, word_id, quiz_id)
            quiz.unlocked = True

        allowed = {item.strip().lower() for item in quiz.answers if item.strip()}
        allowed.add(quiz.correct_answer.strip().lower())
        if answer.strip().lower() not in allowed:
            raise ForbiddenError("Choose one of the answers")

        correct = answer.strip().lower() == quiz.correct_answer.strip().lower()
        engagement = self._scoring.engagement_from_reminders(
            sum(1 for r in reminders if r.opened),
            len(reminders),
        )
        await self._attempt_repo.create(
            user_id,
            word_id=word_id,
            quiz_id=quiz_id,
            correct=correct,
            response_time=response_time,
            confidence=confidence,
        )
        attempts = await self._attempt_repo.list_for_word(user_id, word_id)
        score = self._scoring.blend_from_attempts(attempts, engagement)
        new_state = self._scoring.classify_state(score, word.state)

        await self._quiz_repo.mark_completed(user_id, word_id, quiz_id)
        await self._word_repo.update(
            user_id,
            word_id,
            {
                "memoryScore": score,
                "state": new_state.value,
                "lastReviewedAt": utc_now(),
            },
        )
        if self._event_repo:
            await self._event_repo.create(
                user_id,
                event_type=EventType.QUIZ_COMPLETED.value,
                metadata={"wordId": word_id, "quizId": quiz_id, "correct": correct},
            )
            await self._event_repo.create(
                user_id,
                event_type=(EventType.QUIZ_PASSED if correct else EventType.QUIZ_FAILED).value,
                metadata={"wordId": word_id, "quizId": quiz_id},
            )

        follow_up = await self._maybe_generate_follow_up(
            user_id,
            word_id,
            word=word,
            score=score,
            attempts=attempts,
            engagement=engagement,
            settings=settings,
            timezone_name=timezone_name,
        )
        quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
        return SubmitQuizResponse(
            correct=correct,
            memory_score=score,
            word_state=new_state.value,
            correct_answer=quiz.correct_answer,
            follow_up=None,
            quiz_count=len(quizzes),
            quiz_limit=settings.max_quizzes_per_word,
        )

    async def _maybe_generate_follow_up(
        self,
        user_id: str,
        word_id: str,
        *,
        word,
        score: float,
        attempts,
        engagement: float,
        settings: Settings,
        timezone_name: str = "UTC",
    ) -> QuizDocument | None:
        if self._ai is None:
            return None
        quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
        # A waiting missing-word quiz belongs to a later day, so it does not block
        # another meaning check when this one went poorly.
        if any(not item.completed and is_meaning_type(item.type) for item in quizzes):
            return None
        if len(quizzes) >= settings.max_quizzes_per_word:
            return None
        if score >= settings.quiz_follow_up_threshold:
            return None
        low_streak = self._scoring.consecutive_below_threshold(
            attempts,
            engagement,
            settings.quiz_follow_up_threshold,
        )
        if low_streak >= settings.max_consecutive_low_scores:
            logger.info(
                "Stopping follow-ups word=%s after %s low scores",
                word_id,
                low_streak,
            )
            return None

        reminders = await self._reminder_repo.list_for_word(user_id, word_id)
        last_reminder = latest_opened_reminder(reminders)
        preference = [
            quiz_type
            for quiz_type in meaning_preference(
                last_reminder.type.value if last_reminder else None
            )
            if quiz_type in _FOLLOW_UP_TYPES
        ] or list(_FOLLOW_UP_TYPES)
        next_type = (
            QuizType.RECOVERY
            if score < settings.memory_score_recovery_threshold
            else preference[len(quizzes) % len(preference)]
        )
        accuracy = (
            sum(1.0 if attempt.correct else 0.0 for attempt in attempts[:5]) / min(5, len(attempts))
            if attempts
            else 0.0
        )
        try:
            generated = await self._ai.generate_follow_up_quiz(
                word.word,
                word.definition or "",
                context=word.context,
                quiz_type=next_type.value,
                existing_questions=[item.question for item in quizzes],
                score=score,
                accuracy=accuracy,
                variant=len(quizzes),
            )
        except Exception:
            logger.exception("Follow-up quiz generation failed word=%s", word_id)
            return None

        question = str(generated.get("question", "")).strip()
        answers = [str(item) for item in generated.get("answers", []) if str(item).strip()]
        correct_answer = str(generated.get("correct_answer", "")).strip()
        options = balance_options(answers, correct_answer)
        if not question or not options:
            logger.warning("Follow-up quiz missing fields word=%s", word_id)
            return None

        parsed = parse_quiz_type(str(generated.get("type", next_type.value)))
        if parsed is None or not is_meaning_type(parsed):
            parsed = next_type
        quiz_type = parsed.value

        created = await self._quiz_repo.create_batch(
            user_id,
            word_id,
            [
                {
                    "type": quiz_type,
                    "question": question,
                    "answers": options,
                    "correct_answer": correct_answer,
                    "unlocked": True,
                    "available_at": next_local_day_start(timezone_name),
                }
            ],
        )
        return created[0] if created else None

    @staticmethod
    def to_response(quiz) -> QuizResponse:
        return QuizResponse(
            id=quiz.id,
            type=quiz.type,
            question=quiz.question,
            answers=shuffle_answers(quiz.answers, seed=quiz.id),
            correct_answer=None if not quiz.completed else quiz.correct_answer,
            available_at=quiz.available_at,
            completed=quiz.completed,
            unlocked=quiz.unlocked,
            word_id=quiz.word_id,
        )
