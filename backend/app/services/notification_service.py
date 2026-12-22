import asyncio
import logging

from firebase_admin import messaging

from app.core.config import Settings
from app.utils.retry import with_retry

logger = logging.getLogger(__name__)


class NotificationService:
    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    async def send_reminder(
        self,
        token: str,
        *,
        word_id: str,
        reminder_id: str,
        preview: str,
        badge: int | None = None,
    ) -> str:
        return await self._send(
            token,
            title="Lex",
            body=preview[:120],
            data={
                "type": "reminder",
                "wordId": word_id,
                "reminderId": reminder_id,
                "deepLink": "wordloop://today",
            },
            label="reminder_notification",
            badge=badge,
        )

    async def send_quiz(
        self,
        token: str,
        *,
        word_id: str,
        quiz_id: str,
        preview: str,
        badge: int | None = None,
    ) -> str:
        return await self._send(
            token,
            title="Lex",
            body=preview[:120],
            data={
                "type": "quiz",
                "wordId": word_id,
                "quizId": quiz_id,
                "deepLink": "wordloop://today",
            },
            label="quiz_notification",
            badge=badge,
        )

    async def send_daily(
        self,
        token: str,
        *,
        body: str,
        count: int,
        data: dict[str, str] | None = None,
    ) -> str:
        payload = {"type": "daily", "deepLink": "wordloop://today"}
        if data:
            payload.update({key: str(value) for key, value in data.items() if value})
        message = messaging.Message(
            notification=messaging.Notification(title="Lex", body=body),
            data=payload,
            apns=messaging.APNSConfig(
                payload=messaging.APNSPayload(
                    aps=messaging.Aps(sound="default", badge=count, category="lex.morning"),
                )
            ),
            token=token,
        )
        return await self._dispatch(message, label="daily_notification")

    async def send_recovery(
        self,
        token: str,
        *,
        word_id: str,
        preview: str,
    ) -> str:
        return await self._send(
            token,
            title="Gentle review",
            body=preview[:120],
            data={
                "type": "recovery",
                "wordId": word_id,
                "deepLink": f"wordloop://word/{word_id}/recovery",
            },
            label="recovery_notification",
        )

    async def _send(
        self,
        token: str,
        *,
        title: str,
        body: str,
        data: dict[str, str],
        label: str,
        badge: int | None = None,
    ) -> str:
        message = messaging.Message(
            notification=messaging.Notification(title=title, body=body),
            data={k: str(v) for k, v in data.items()},
            apns=messaging.APNSConfig(
                payload=messaging.APNSPayload(
                    aps=messaging.Aps(sound="default", badge=badge, category="lex.morning"),
                )
            ),
            token=token,
        )
        return await self._dispatch(message, label=label)

    async def _dispatch(self, message: messaging.Message, *, label: str) -> str:
        async def _send() -> str:
            return await asyncio.to_thread(messaging.send, message)

        return await with_retry(
            _send,
            max_attempts=self._settings.notification_max_retries,
            label=label,
        )


def token_was_rejected(exc: Exception) -> bool:
    if isinstance(exc, messaging.UnregisteredError):
        return True
    code = str(getattr(exc, "code", "") or "")
    return code in {
        "registration-token-not-registered",
        "invalid-registration-token",
    }
