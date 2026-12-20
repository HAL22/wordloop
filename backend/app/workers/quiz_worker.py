from app.core.config import Settings
from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.services.memory_scoring import MemoryScoringService
from app.services.notification_service import NotificationService
from app.services.review_service import ReviewService


class QuizWorker:
    """Present so older wiring still constructs. Pushes go out as one morning note."""

    def __init__(
        self,
        quiz_repo: QuizRepository,
        word_repo: WordRepository,
        reminder_repo: ReminderRepository,
        notifications: NotificationService,
        settings: Settings,
        user_repo: UserRepository | None = None,
        scoring: MemoryScoringService | None = None,
        review_service: ReviewService | None = None,
    ) -> None:
        self._quiz_repo = quiz_repo
        self._word_repo = word_repo
        self._reminder_repo = reminder_repo
        self._notifications = notifications
        self._settings = settings
        self._user_repo = user_repo or UserRepository()
        self._scoring = scoring or MemoryScoringService(settings)
        self._reviews = review_service

    async def process(self) -> dict[str, int]:
        return {"processed": 0, "skipped": 0, "errors": 0}
