from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.services.notification_service import NotificationService
from app.services.review_service import ReviewService


class ReminderWorker:
    """Present so older wiring still constructs. Pushes go out as one morning note."""

    def __init__(
        self,
        reminder_repo: ReminderRepository,
        word_repo: WordRepository,
        notifications: NotificationService,
        user_repo: UserRepository | None = None,
        review_service: ReviewService | None = None,
    ) -> None:
        self._reminder_repo = reminder_repo
        self._word_repo = word_repo
        self._notifications = notifications
        self._user_repo = user_repo or UserRepository()
        self._reviews = review_service

    async def process(self) -> dict[str, int]:
        return {"processed": 0, "skipped": 0, "errors": 0}
