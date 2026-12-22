from datetime import datetime
from typing import Any

from google.cloud.firestore_v1 import FieldFilter

from app.models.domain import ReminderDocument
from app.models.enums import ReminderType
from app.repositories.base import BaseRepository
from app.utils.firestore import parse_firestore_datetime, to_firestore_datetime, utc_now


class ReminderRepository(BaseRepository):
    def _reminders_col(self, user_id: str, word_id: str):
        return (
            self.client.collection("users")
            .document(user_id)
            .collection("words")
            .document(word_id)
            .collection("reminders")
        )

    async def create_batch(
        self,
        user_id: str,
        word_id: str,
        reminders: list[dict[str, Any]],
    ) -> list[ReminderDocument]:
        col = self._reminders_col(user_id, word_id)
        batch = self.client.batch()
        created: list[ReminderDocument] = []
        for item in reminders:
            ref = col.document()
            payload = {
                "type": item["type"],
                "content": item["content"],
                "scheduledFor": to_firestore_datetime(item["scheduled_for"]),
                "delivered": False,
                "opened": False,
                "openedAt": None,
            }
            batch.set(ref, payload)
            created.append(self._to_model(ref.id, payload, word_id))
        await batch.commit()
        return created

    async def delete_for_word(self, user_id: str, word_id: str) -> None:
        docs = [doc async for doc in self._reminders_col(user_id, word_id).stream()]
        for doc in docs:
            await doc.reference.delete()

    async def update_scheduled_for(
        self,
        user_id: str,
        word_id: str,
        reminder_id: str,
        scheduled_for,
    ) -> None:
        await self._reminders_col(user_id, word_id).document(reminder_id).set(
            {"scheduledFor": to_firestore_datetime(scheduled_for)},
            merge=True,
        )

    async def list_for_word(self, user_id: str, word_id: str) -> list[ReminderDocument]:
        docs = [doc async for doc in self._reminders_col(user_id, word_id).stream()]
        return [self._to_model(doc.id, doc.to_dict() or {}, word_id) for doc in docs]

    async def get(self, user_id: str, word_id: str, reminder_id: str) -> ReminderDocument | None:
        snap = await self._reminders_col(user_id, word_id).document(reminder_id).get()
        if not snap.exists:
            return None
        return self._to_model(reminder_id, snap.to_dict() or {}, word_id)

    async def mark_opened(self, user_id: str, word_id: str, reminder_id: str) -> None:
        await self._reminders_col(user_id, word_id).document(reminder_id).set(
            {"opened": True, "openedAt": utc_now()},
            merge=True,
        )

    async def mark_delivered(
        self,
        user_id: str,
        word_id: str,
        reminder_id: str,
        *,
        push_count: int = 1,
    ) -> None:
        await self._reminders_col(user_id, word_id).document(reminder_id).set(
            {
                "delivered": True,
                "lastPushedAt": utc_now(),
                "pushCount": push_count,
            },
            merge=True,
        )

    async def count_opened_for_word(self, user_id: str, word_id: str) -> int:
        reminders = await self.list_for_word(user_id, word_id)
        return sum(1 for r in reminders if r.opened)

    async def required_reminders_opened(self, user_id: str, word_id: str) -> bool:
        reminders = await self.list_for_word(user_id, word_id)
        scheduled = [r for r in reminders if r.type.value in {"meaning", "pronunciation", "usage"}]
        return bool(scheduled) and all(r.opened for r in scheduled)

    async def any_primary_reminder_opened(self, user_id: str, word_id: str) -> bool:
        reminders = await self.list_for_word(user_id, word_id)
        return any(
            r.opened and r.type.value in {"meaning", "pronunciation", "usage"}
            for r in reminders
        )

    async def find_due(self, before: datetime) -> list[tuple[str, str, ReminderDocument]]:
        """Scan users collection for due reminders (worker use)."""
        results: list[tuple[str, str, ReminderDocument]] = []
        users = self.client.collection("users").stream()
        async for user_doc in users:
            user_id = user_doc.id
            words = self.client.collection("users").document(user_id).collection("words").stream()
            async for word_doc in words:
                word_id = word_doc.id
                query = (
                    self._reminders_col(user_id, word_id)
                    .where(filter=FieldFilter("delivered", "==", False))
                    .where(filter=FieldFilter("scheduledFor", "<=", to_firestore_datetime(before)))
                )
                async for rem_doc in query.stream():
                    results.append(
                        (user_id, word_id, self._to_model(rem_doc.id, rem_doc.to_dict() or {}, word_id))
                    )
        return results

    def _to_model(self, reminder_id: str, data: dict[str, Any], word_id: str) -> ReminderDocument:
        return ReminderDocument(
            id=reminder_id,
            type=ReminderType(data.get("type", ReminderType.MEANING.value)),
            content=data.get("content", ""),
            scheduled_for=parse_firestore_datetime(data.get("scheduledFor")) or utc_now(),
            delivered=bool(data.get("delivered", False)),
            opened=bool(data.get("opened", False)),
            opened_at=parse_firestore_datetime(data.get("openedAt")),
            last_pushed_at=parse_firestore_datetime(data.get("lastPushedAt")),
            push_count=int(data.get("pushCount") or 0),
            word_id=word_id,
        )
