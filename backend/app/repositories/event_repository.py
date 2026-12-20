from datetime import datetime
from typing import Any

from app.models.domain import EventDocument
from app.repositories.base import BaseRepository
from app.utils.firestore import parse_firestore_datetime, to_firestore_datetime, utc_now


class EventRepository(BaseRepository):
    def _events_col(self, user_id: str):
        return self.client.collection("users").document(user_id).collection("events")

    async def create(
        self,
        user_id: str,
        *,
        event_type: str,
        metadata: dict[str, Any],
        timestamp: datetime | None = None,
    ) -> EventDocument:
        ref = self._events_col(user_id).document()
        ts = timestamp or utc_now()
        payload = {
            "type": event_type,
            "timestamp": to_firestore_datetime(ts),
            "metadata": metadata,
        }
        await ref.set(payload)
        return EventDocument(id=ref.id, type=event_type, timestamp=ts, metadata=metadata)

    async def list_recent(self, user_id: str, limit: int = 100) -> list[EventDocument]:
        query = self._events_col(user_id).order_by("timestamp", direction="DESCENDING").limit(limit)
        docs = [doc async for doc in query.stream()]
        return [self._to_model(doc.id, doc.to_dict() or {}) for doc in docs]

    async def count_by_type_since(self, user_id: str, event_type: str, since: datetime) -> int:
        events = await self.list_recent(user_id, limit=500)
        return sum(1 for e in events if e.type == event_type and e.timestamp >= since)

    def _to_model(self, event_id: str, data: dict[str, Any]) -> EventDocument:
        return EventDocument(
            id=event_id,
            type=data.get("type", ""),
            timestamp=parse_firestore_datetime(data.get("timestamp")) or utc_now(),
            metadata=dict(data.get("metadata", {})),
        )
