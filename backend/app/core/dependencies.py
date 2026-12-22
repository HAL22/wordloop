from functools import lru_cache

from app.core.config import Settings, get_settings
from app.repositories.event_repository import EventRepository
from app.repositories.lexicon_repository import LexiconRepository
from app.repositories.onboarding_repository import OnboardingRepository
from app.repositories.quiz_attempt_repository import QuizAttemptRepository
from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.services.ai_service import AIService
from app.services.event_service import EventService
from app.services.insights_service import InsightsService
from app.services.memory_scoring import MemoryScoringService
from app.services.notification_service import NotificationService
from app.services.onboarding_service import OnboardingService
from app.services.quiz_service import QuizService
from app.services.recovery_service import RecoveryService
from app.services.reminder_service import ReminderService
from app.services.review_service import ReviewService
from app.services.word_service import WordService
from app.workers.digest_worker import DigestWorker
from app.workers.quiz_worker import QuizWorker
from app.workers.recovery_worker import RecoveryWorker
from app.workers.reminder_worker import ReminderWorker


@lru_cache
def get_user_repository() -> UserRepository:
    return UserRepository()


@lru_cache
def get_word_repository() -> WordRepository:
    return WordRepository()


@lru_cache
def get_lexicon_repository() -> LexiconRepository:
    return LexiconRepository()


@lru_cache
def get_reminder_repository() -> ReminderRepository:
    return ReminderRepository()


@lru_cache
def get_quiz_repository() -> QuizRepository:
    return QuizRepository()


@lru_cache
def get_quiz_attempt_repository() -> QuizAttemptRepository:
    return QuizAttemptRepository()


@lru_cache
def get_event_repository() -> EventRepository:
    return EventRepository()


@lru_cache
def get_onboarding_repository() -> OnboardingRepository:
    return OnboardingRepository()


@lru_cache
def get_ai_service() -> AIService:
    return AIService(get_settings())


@lru_cache
def get_notification_service() -> NotificationService:
    return NotificationService(get_settings())


@lru_cache
def get_memory_scoring_service() -> MemoryScoringService:
    return MemoryScoringService(get_settings())


@lru_cache
def get_reminder_service() -> ReminderService:
    return ReminderService(
        reminder_repo=get_reminder_repository(),
        word_repo=get_word_repository(),
    )


@lru_cache
def get_quiz_service() -> QuizService:
    return QuizService(
        quiz_repo=get_quiz_repository(),
        reminder_repo=get_reminder_repository(),
        attempt_repo=get_quiz_attempt_repository(),
        word_repo=get_word_repository(),
        scoring=get_memory_scoring_service(),
        event_repo=get_event_repository(),
        ai_service=get_ai_service(),
        user_repo=get_user_repository(),
    )


@lru_cache
def get_recovery_service() -> RecoveryService:
    return RecoveryService(
        ai_service=get_ai_service(),
        reminder_repo=get_reminder_repository(),
        quiz_repo=get_quiz_repository(),
        word_repo=get_word_repository(),
        scoring=get_memory_scoring_service(),
        settings=get_settings(),
        attempt_repo=get_quiz_attempt_repository(),
    )


@lru_cache
def get_word_service() -> WordService:
    return WordService(
        word_repo=get_word_repository(),
        user_repo=get_user_repository(),
        reminder_repo=get_reminder_repository(),
        quiz_repo=get_quiz_repository(),
        ai_service=get_ai_service(),
        lexicon_repo=get_lexicon_repository(),
        reminder_service=get_reminder_service(),
        settings=get_settings(),
    )


@lru_cache
def get_onboarding_service() -> OnboardingService:
    return OnboardingService(get_onboarding_repository())


@lru_cache
def get_event_service() -> EventService:
    return EventService(
        event_repo=get_event_repository(),
        reminder_repo=get_reminder_repository(),
        quiz_repo=get_quiz_repository(),
        word_repo=get_word_repository(),
        scoring=get_memory_scoring_service(),
        settings=get_settings(),
    )


@lru_cache
def get_review_service() -> ReviewService:
    return ReviewService(
        reminder_repo=get_reminder_repository(),
        quiz_repo=get_quiz_repository(),
        word_repo=get_word_repository(),
        user_repo=get_user_repository(),
    )


@lru_cache
def get_insights_service() -> InsightsService:
    return InsightsService(
        word_repo=get_word_repository(),
        attempt_repo=get_quiz_attempt_repository(),
        reminder_repo=get_reminder_repository(),
        user_repo=get_user_repository(),
    )


@lru_cache
def get_digest_worker() -> DigestWorker:
    return DigestWorker(
        user_repo=get_user_repository(),
        review_service=get_review_service(),
        notifications=get_notification_service(),
        reminder_repo=get_reminder_repository(),
        quiz_repo=get_quiz_repository(),
    )


@lru_cache
def get_reminder_worker() -> ReminderWorker:
    return ReminderWorker(
        reminder_repo=get_reminder_repository(),
        word_repo=get_word_repository(),
        notifications=get_notification_service(),
        user_repo=get_user_repository(),
        review_service=get_review_service(),
    )


@lru_cache
def get_quiz_worker() -> QuizWorker:
    return QuizWorker(
        quiz_repo=get_quiz_repository(),
        word_repo=get_word_repository(),
        reminder_repo=get_reminder_repository(),
        notifications=get_notification_service(),
        settings=get_settings(),
        user_repo=get_user_repository(),
        scoring=get_memory_scoring_service(),
        review_service=get_review_service(),
    )


@lru_cache
def get_recovery_worker() -> RecoveryWorker:
    return RecoveryWorker(
        word_repo=get_word_repository(),
        recovery_service=get_recovery_service(),
        notifications=get_notification_service(),
        settings=get_settings(),
        user_repo=get_user_repository(),
    )


def get_app_settings() -> Settings:
    return get_settings()
