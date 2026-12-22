from datetime import datetime
from typing import Any

from google.cloud.firestore_v1 import FieldFilter

from app.models.domain import WordDocument
from app.models.enums import WordState
from app.repositories.base import BaseRepository
from app.utils.firestore import doc_to_dict, parse_firestore_datetime, utc_now


class WordRepository(BaseRepository):
    def _words_col(self, user_id: str):
        return self.client.collection("users").document(user_id).collection("words")

    async def create(
        self,
        user_id: str,
        *,
        word: str,
        frequency: str,
        context: str | None = None,
    ) -> WordDocument:
        ref = self._words_col(user_id).document()
        now = utc_now()
        payload = {
            "word": word,
            "definition": None,
            "pronunciation": None,
            "partOfSpeech": None,
            "exampleUsage": None,
            "emotionalAssociation": None,
            "state": WordState.NEW.value,
            "memoryScore": 0.0,
            "createdAt": now,
            "lastReviewedAt": None,
            "context": context,
            "frequency": frequency,
            "generationStatus": "pending",
            "learningAssetsStatus": "pending",
        }
        await ref.set(payload)
        return self._to_model(ref.id, payload)

    async def get(self, user_id: str, word_id: str) -> WordDocument | None:
        snap = await self._words_col(user_id).document(word_id).get()
        if not snap.exists:
            return None
        return self._to_model(word_id, snap.to_dict() or {})

    async def list_words(
        self,
        user_id: str,
        limit: int = 2000,
        *,
        ordered: bool = False,
    ) -> list[WordDocument]:
        col = self._words_col(user_id)
        # Ordering by createdAt drops any word that has no date, so a full count must skip it.
        query = col.order_by("createdAt", direction="DESCENDING").limit(limit) if ordered else col.limit(limit)
        docs = [doc async for doc in query.stream()]
        return [self._to_model(doc.id, doc.to_dict() or {}) for doc in docs]

    async def delete(self, user_id: str, word_id: str) -> None:
        await self._words_col(user_id).document(word_id).delete()

    async def update(self, user_id: str, word_id: str, fields: dict[str, Any]) -> WordDocument:
        ref = self._words_col(user_id).document(word_id)
        await ref.set(fields, merge=True)
        result = await self.get(user_id, word_id)
        if not result:
            raise ValueError(f"Word {word_id} not found after update")
        return result

    async def list_fragile(self, user_id: str, threshold: float) -> list[WordDocument]:
        query = (
            self._words_col(user_id)
            .where(filter=FieldFilter("memoryScore", "<", threshold))
            .limit(50)
        )
        docs = [doc async for doc in query.stream()]
        return [self._to_model(doc.id, doc.to_dict() or {}) for doc in docs]

    def _to_model(self, word_id: str, data: dict[str, Any]) -> WordDocument:
        state_raw = data.get("state", WordState.NEW.value)
        try:
            state = WordState(state_raw)
        except ValueError:
            state = WordState.NEW
        return WordDocument(
            id=word_id,
            word=data.get("word", ""),
            definition=data.get("definition"),
            pronunciation=data.get("pronunciation"),
            part_of_speech=data.get("partOfSpeech"),
            example_usage=data.get("exampleUsage"),
            emotional_association=data.get("emotionalAssociation"),
            state=state,
            memory_score=float(data.get("memoryScore", 0.0)),
            created_at=parse_firestore_datetime(data.get("createdAt")),
            last_reviewed_at=parse_firestore_datetime(data.get("lastReviewedAt")),
            context=data.get("context"),
            frequency=data.get("frequency"),
            generation_status=data.get("generationStatus", "pending"),
            learning_assets_status=data.get("learningAssetsStatus", "pending"),
            example_usages=list(data.get("exampleUsages") or []),
        )
