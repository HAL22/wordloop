from typing import Any

from google.cloud.firestore_v1 import FieldFilter

from app.models.domain import QuizAttemptDocument
from app.repositories.base import BaseRepository
from app.utils.firestore import parse_firestore_datetime, utc_now


class QuizAttemptRepository(BaseRepository):
    def _attempts_col(self, user_id: str):
        return self.client.collection("users").document(user_id).collection("quizAttempts")

    async def create(
        self,
        user_id: str,
        *,
        word_id: str,
        quiz_id: str,
        correct: bool,
        response_time: float,
        confidence: float,
    ) -> QuizAttemptDocument:
        ref = self._attempts_col(user_id).document()
        now = utc_now()
        payload = {
            "wordId": word_id,
            "quizId": quiz_id,
            "correct": correct,
            "responseTime": response_time,
            "confidence": confidence,
            "createdAt": now,
        }
        await ref.set(payload)
        return QuizAttemptDocument(
            id=ref.id,
            word_id=word_id,
            quiz_id=quiz_id,
            correct=correct,
            response_time=response_time,
            confidence=confidence,
            created_at=now,
        )

    async def list_recent(self, user_id: str, limit: int = 50) -> list[QuizAttemptDocument]:
        query = self._attempts_col(user_id).order_by("createdAt", direction="DESCENDING").limit(limit)
        docs = [doc async for doc in query.stream()]
        return [self._to_model(doc.id, doc.to_dict() or {}) for doc in docs]

    async def list_for_word(
        self,
        user_id: str,
        word_id: str,
        limit: int = 20,
    ) -> list[QuizAttemptDocument]:
        query = (
            self._attempts_col(user_id)
            .where(filter=FieldFilter("wordId", "==", word_id))
            .order_by("createdAt", direction="DESCENDING")
            .limit(limit)
        )
        try:
            docs = [doc async for doc in query.stream()]
            return [self._to_model(doc.id, doc.to_dict() or {}) for doc in docs]
        except Exception:
            attempts = await self.list_recent(user_id, limit=200)
            return [attempt for attempt in attempts if attempt.word_id == word_id][:limit]

    async def count_completed_since(self, user_id: str, since) -> int:
        attempts = await self.list_recent(user_id, limit=200)
        return sum(1 for a in attempts if a.created_at and a.created_at >= since and a.correct)

    def _to_model(self, attempt_id: str, data: dict[str, Any]) -> QuizAttemptDocument:
        return QuizAttemptDocument(
            id=attempt_id,
            word_id=data.get("wordId", ""),
            quiz_id=data.get("quizId", ""),
            correct=bool(data.get("correct", False)),
            response_time=float(data.get("responseTime", 0.0)),
            confidence=float(data.get("confidence", 0.0)),
            created_at=parse_firestore_datetime(data.get("createdAt")),
        )
