import logging

from firebase_admin import messaging

from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.services.notification_service import NotificationService, token_was_rejected
from app.services.push_policy import (
    already_sent_this_morning,
    include_in_morning,
    is_morning_window,
    local_now,
    morning_body,
    morning_send_key,
    next_push_count,
)
from app.services.quiz_lanes import is_cloze_type
from app.services.review_service import ReviewService

logger = logging.getLogger(__name__)


def _open_target(reminders: list, meaning: list, cloze: list) -> dict[str, str]:
    """The tap opens the first thing the morning note is about."""
    if reminders:
        word_id, stored = reminders[0]
        return {"type": "reminder", "wordId": word_id, "reminderId": stored.id}
    pool = meaning or cloze
    if not pool:
        return {}
    word_id, stored = pool[0]
    return {"type": "quiz", "wordId": word_id, "quizId": stored.id}


class DigestWorker:
    """One morning note for whatever is still unseen. No word, no answer."""

    def __init__(
        self,
        user_repo: UserRepository,
        review_service: ReviewService,
        notifications: NotificationService,
        reminder_repo: ReminderRepository | None = None,
        quiz_repo: QuizRepository | None = None,
    ) -> None:
        self._user_repo = user_repo
        self._reviews = review_service
        self._notifications = notifications
        self._reminders = reminder_repo
        self._quizzes = quiz_repo

    async def process(self, *, force: bool = False) -> dict[str, int]:
        if self._reminders is None or self._quizzes is None:
            logger.error("Morning note is missing reminder or quiz storage")
            return {"processed": 0, "skipped": 0, "errors": 1}

        processed = skipped = errors = 0
        users = self._user_repo.client.collection("users").stream()
        async for user_doc in users:
            user_id = user_doc.id
            if user_id.startswith("_"):
                continue
            user = await self._user_repo.get(user_id)
            tokens = self._user_repo.push_tokens(user) if user else []
            if not user or not tokens or not user.morning_notes_enabled:
                skipped += 1
                continue
            local = local_now(user.timezone)
            send_key = morning_send_key(local)
            if not force:
                if not is_morning_window(local, user.morning_hour):
                    skipped += 1
                    continue
                if already_sent_this_morning(user.last_push_at, local) or user.morning_send_date == send_key:
                    skipped += 1
                    continue
            try:
                today = await self._reviews.get_today(user_id, timezone_name=user.timezone)
            except Exception:
                logger.exception("Morning review failed user=%s", user_id)
                errors += 1
                continue

            reminders: list[tuple[str, object]] = []
            meaning: list[tuple[str, object]] = []
            cloze: list[tuple[str, object]] = []
            for item in today.items:
                for reminder in item.reminders:
                    if reminder.opened:
                        continue
                    word_id = reminder.word_id or item.word.id
                    stored = await self._reminders.get(user_id, word_id, reminder.id)
                    if stored is None or stored.opened:
                        continue
                    if not include_in_morning(
                        finished=False,
                        already_sent=stored.delivered,
                        push_count=stored.push_count,
                        last_pushed_at=stored.last_pushed_at,
                        local=local,
                    ):
                        continue
                    reminders.append((word_id, stored))
                for quiz in item.quizzes:
                    word_id = quiz.word_id or item.word.id
                    stored_quiz = await self._quizzes.get(user_id, word_id, quiz.id)
                    if stored_quiz is None or stored_quiz.completed:
                        continue
                    if not include_in_morning(
                        finished=stored_quiz.completed,
                        already_sent=stored_quiz.notified,
                        push_count=stored_quiz.push_count,
                        last_pushed_at=stored_quiz.last_pushed_at,
                        local=local,
                    ):
                        continue
                    if is_cloze_type(stored_quiz.type):
                        cloze.append((word_id, stored_quiz))
                    else:
                        meaning.append((word_id, stored_quiz))

            waiting = len(reminders) + len(meaning) + len(cloze)
            if waiting == 0:
                skipped += 1
                continue

            if not force:
                claimed = await self._user_repo.claim_morning_send(user_id, send_key)
                if not claimed:
                    skipped += 1
                    continue

            body = morning_body(
                reminders=len(reminders),
                meaning=len(meaning),
                cloze=len(cloze),
            )
            sent_any = False
            last_error: Exception | None = None
            for token in tokens:
                try:
                    await self._notifications.send_daily(
                        token,
                        body=body,
                        count=waiting,
                        data=_open_target(reminders, meaning, cloze),
                    )
                    sent_any = True
                except messaging.UnregisteredError:
                    await self._user_repo.clear_fcm_token(user_id, token)
                    logger.info("Cleared unregistered push token user=%s", user_id)
                except Exception as exc:
                    if token_was_rejected(exc):
                        await self._user_repo.clear_fcm_token(user_id, token)
                        logger.info("Cleared rejected push token user=%s", user_id)
                        continue
                    last_error = exc
                    logger.exception("Morning push failed user=%s", user_id)

            if not sent_any:
                if not force:
                    await self._user_repo.release_morning_send(user_id, send_key)
                if last_error is not None:
                    errors += 1
                else:
                    skipped += 1
                continue

            await self._user_repo.mark_push_sent(user_id, send_key)
            for word_id, stored in reminders:
                await self._reminders.mark_delivered(
                    user_id,
                    word_id,
                    stored.id,
                    push_count=next_push_count(
                        push_count=stored.push_count,
                        already_sent=stored.delivered,
                    ),
                )
            for word_id, stored_quiz in meaning + cloze:
                await self._quizzes.mark_notified(
                    user_id,
                    word_id,
                    stored_quiz.id,
                    push_count=next_push_count(
                        push_count=stored_quiz.push_count,
                        already_sent=stored_quiz.notified,
                    ),
                )
            processed += 1
        return {"processed": processed, "skipped": skipped, "errors": errors}
