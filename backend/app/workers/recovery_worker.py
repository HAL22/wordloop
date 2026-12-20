import logging

from app.core.config import Settings
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.services.notification_service import NotificationService
from app.services.recovery_service import RecoveryService

logger = logging.getLogger(__name__)


class RecoveryWorker:
    def __init__(
        self,
        word_repo: WordRepository,
        recovery_service: RecoveryService,
        notifications: NotificationService,
        settings: Settings,
        user_repo: UserRepository | None = None,
    ) -> None:
        self._word_repo = word_repo
        self._recovery = recovery_service
        self._notifications = notifications
        self._settings = settings
        self._user_repo = user_repo or UserRepository()

    async def process(self) -> dict[str, int]:
        processed = skipped = errors = 0
        users = self._user_repo.client.collection("users").stream()
        async for user_doc in users:
            user_id = user_doc.id
            fragile = await self._word_repo.list_fragile(
                user_id, self._settings.memory_score_recovery_threshold
            )
            for word in fragile:
                try:
                    await self._recovery.trigger_for_word(user_id, word.id)
                    processed += 1
                except Exception:
                    logger.exception("Recovery failed user=%s word=%s", user_id, word.id)
                    errors += 1
            if not fragile:
                skipped += 1

        return {"processed": processed, "skipped": skipped, "errors": errors}
