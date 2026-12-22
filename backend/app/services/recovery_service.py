from app.core.config import Settings
from app.models.enums import QuizType, ReminderType, WordState
from app.repositories.quiz_attempt_repository import QuizAttemptRepository
from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.word_repository import WordRepository
from app.services.ai_service import AIService
from app.services.memory_scoring import MemoryScoringService
from app.services.quiz_lanes import balance_options, is_meaning_type, parse_quiz_type
from app.utils.firestore import utc_now


class RecoveryService:
    def __init__(
        self,
        ai_service: AIService,
        reminder_repo: ReminderRepository,
        quiz_repo: QuizRepository,
        word_repo: WordRepository,
        scoring: MemoryScoringService,
        settings: Settings,
        attempt_repo: QuizAttemptRepository | None = None,
    ) -> None:
        self._ai = ai_service
        self._reminder_repo = reminder_repo
        self._quiz_repo = quiz_repo
        self._word_repo = word_repo
        self._scoring = scoring
        self._settings = settings
        self._attempt_repo = attempt_repo

    async def trigger_for_word(self, user_id: str, word_id: str) -> None:
        word = await self._word_repo.get(user_id, word_id)
        if not word or word.memory_score >= self._settings.memory_score_recovery_threshold:
            return
        if word.state == WordState.RECOVERY:
            return
        if word.learning_assets_status != "ready" and word.generation_status != "assets_ready":
            return

        quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
        if not quizzes:
            return
        if any(not quiz.completed for quiz in quizzes):
            return
        attempts = []
        if self._attempt_repo is not None:
            attempts = await self._attempt_repo.list_for_word(user_id, word_id)
            if not attempts:
                return
        if len(quizzes) >= self._settings.max_quizzes_per_word:
            return
        if attempts:
            reminders = await self._reminder_repo.list_for_word(user_id, word_id)
            engagement = self._scoring.engagement_from_reminders(
                sum(1 for reminder in reminders if reminder.opened),
                len(reminders),
            )
            low_streak = self._scoring.consecutive_below_threshold(
                attempts,
                engagement,
                self._settings.quiz_follow_up_threshold,
            )
            if low_streak >= self._settings.max_consecutive_low_scores:
                return

        generated = await self._ai.generate_recovery_assets(
            word.word,
            word.definition or "",
        )
        reminders_raw = generated.get("reminders", {})
        now = utc_now()
        reminder_payloads = [
            {
                "type": ReminderType.CONTEXTUAL.value,
                "content": reminders_raw.get("contextual", ""),
                "scheduled_for": now,
            },
            {
                "type": ReminderType.EMOTIONAL.value,
                "content": reminders_raw.get("emotional", ""),
                "scheduled_for": now,
            },
        ]
        await self._reminder_repo.create_batch(user_id, word_id, reminder_payloads)

        quiz = generated.get("quiz", {})
        parsed = parse_quiz_type(str(quiz.get("type", QuizType.RECOVERY.value)))
        if parsed is None or not is_meaning_type(parsed):
            parsed = QuizType.RECOVERY
        question = str(quiz.get("question", "")).strip()
        correct_answer = str(quiz.get("correct_answer", "")).strip()
        options = balance_options(list(quiz.get("answers", [])), correct_answer)
        if question and options:
            await self._quiz_repo.create_batch(
                user_id,
                word_id,
                [
                    {
                        "type": parsed.value,
                        "question": question,
                        "answers": options,
                        "correct_answer": correct_answer,
                        "unlocked": True,
                        "available_at": now,
                    }
                ],
            )
        await self._word_repo.update(
            user_id,
            word_id,
            {"state": WordState.RECOVERY.value},
        )
