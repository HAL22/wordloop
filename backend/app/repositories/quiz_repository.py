from datetime import datetime
from typing import Any

from google.cloud.firestore_v1 import FieldFilter

from app.models.domain import QuizDocument
from app.models.enums import QuizType
from app.repositories.base import BaseRepository
from app.services.quiz_lanes import is_meaning_type, meaning_preference, quiz_matches_reminder
from app.utils.firestore import parse_firestore_datetime, to_firestore_datetime, utc_now


class QuizRepository(BaseRepository):
    def _quizzes_col(self, user_id: str, word_id: str):
        return (
            self.client.collection("users")
            .document(user_id)
            .collection("words")
            .document(word_id)
            .collection("quizzes")
        )

    async def create_batch(
        self,
        user_id: str,
        word_id: str,
        quizzes: list[dict[str, Any]],
    ) -> list[QuizDocument]:
        col = self._quizzes_col(user_id, word_id)
        batch = self.client.batch()
        created: list[QuizDocument] = []
        for item in quizzes:
            ref = col.document()
            payload = {
                "type": item["type"],
                "question": item["question"],
                "answers": item["answers"],
                "correctAnswer": item["correct_answer"],
                "availableAt": item.get("available_at"),
                "completed": False,
                "unlocked": item.get("unlocked", False),
                "notified": False,
            }
            batch.set(ref, payload)
            created.append(self._to_model(ref.id, payload, word_id))
        await batch.commit()
        return created

    async def delete_for_word(self, user_id: str, word_id: str) -> None:
        docs = [doc async for doc in self._quizzes_col(user_id, word_id).stream()]
        for doc in docs:
            await doc.reference.delete()

    async def update_available_at(
        self,
        user_id: str,
        word_id: str,
        quiz_id: str,
        available_at,
    ) -> None:
        await self._quizzes_col(user_id, word_id).document(quiz_id).set(
            {"availableAt": to_firestore_datetime(available_at)},
            merge=True,
        )

    async def list_for_word(self, user_id: str, word_id: str) -> list[QuizDocument]:
        docs = [doc async for doc in self._quizzes_col(user_id, word_id).stream()]
        return [self._to_model(doc.id, doc.to_dict() or {}, word_id) for doc in docs]

    async def get(self, user_id: str, word_id: str, quiz_id: str) -> QuizDocument | None:
        snap = await self._quizzes_col(user_id, word_id).document(quiz_id).get()
        if not snap.exists:
            return None
        return self._to_model(quiz_id, snap.to_dict() or {}, word_id)

    async def find_by_id_global(self, user_id: str, quiz_id: str) -> tuple[str, QuizDocument] | None:
        words = self.client.collection("users").document(user_id).collection("words").stream()
        async for word_doc in words:
            snap = await self._quizzes_col(user_id, word_doc.id).document(quiz_id).get()
            if snap.exists:
                return word_doc.id, self._to_model(quiz_id, snap.to_dict() or {}, word_doc.id)
        return None

    async def mark_completed(self, user_id: str, word_id: str, quiz_id: str) -> None:
        await self._quizzes_col(user_id, word_id).document(quiz_id).set(
            {"completed": True},
            merge=True,
        )

    async def unlock_for_word(
        self,
        user_id: str,
        word_id: str,
        reminder_type: str | None = None,
    ) -> list[QuizDocument]:
        """Unlock the one meaning quiz that pairs with this reminder."""
        now = utc_now()
        quizzes = await self.list_for_word(user_id, word_id)
        order = meaning_preference(reminder_type)
        rank = {quiz_type: index for index, quiz_type in enumerate(order)}
        candidates = [
            quiz
            for quiz in quizzes
            if (
                not quiz.unlocked
                and is_meaning_type(quiz.type)
                and quiz_matches_reminder(quiz.type, reminder_type)
                and (quiz.available_at is None or quiz.available_at <= now)
            )
        ]
        candidates.sort(key=lambda quiz: (rank.get(quiz.type, len(order)), quiz.id))
        if not candidates:
            leftovers = [
                quiz
                for quiz in quizzes
                if (
                    not quiz.unlocked
                    and is_meaning_type(quiz.type)
                    and (quiz.available_at is None or quiz.available_at <= now)
                )
            ]
            leftovers.sort(key=lambda quiz: (rank.get(quiz.type, len(order)), quiz.id))
            candidates = leftovers
        if not candidates:
            return quizzes
        chosen = candidates[0]
        payload: dict = {"unlocked": True}
        if chosen.available_at is None:
            payload["availableAt"] = now
        await self._quizzes_col(user_id, word_id).document(chosen.id).set(payload, merge=True)
        return await self.list_for_word(user_id, word_id)

    async def mark_unlocked(self, user_id: str, word_id: str, quiz_id: str) -> None:
        await self._quizzes_col(user_id, word_id).document(quiz_id).set(
            {"unlocked": True, "availableAt": utc_now()},
            merge=True,
        )

    async def mark_notified(
        self,
        user_id: str,
        word_id: str,
        quiz_id: str,
        *,
        push_count: int = 1,
    ) -> None:
        await self._quizzes_col(user_id, word_id).document(quiz_id).set(
            {
                "notified": True,
                "lastPushedAt": utc_now(),
                "pushCount": push_count,
            },
            merge=True,
        )

    async def find_unlocked_not_completed(self, user_id: str) -> list[tuple[str, QuizDocument]]:
        results: list[tuple[str, QuizDocument]] = []
        words = self.client.collection("users").document(user_id).collection("words").stream()
        async for word_doc in words:
            word_id = word_doc.id
            query = (
                self._quizzes_col(user_id, word_id)
                .where(filter=FieldFilter("unlocked", "==", True))
                .where(filter=FieldFilter("completed", "==", False))
            )
            async for quiz_doc in query.stream():
                results.append(
                    (word_id, self._to_model(quiz_doc.id, quiz_doc.to_dict() or {}, word_id))
                )
        return results

    def _to_model(self, quiz_id: str, data: dict[str, Any], word_id: str) -> QuizDocument:
        raw_type = str(data.get("type", QuizType.RECOGNITION.value)).strip().lower().replace("-", "_")
        if raw_type in {"recall"}:
            raw_type = QuizType.ACTIVE_RECALL.value
        if raw_type in {"cloze", "missing_word"}:
            raw_type = QuizType.CONTEXTUAL.value
        try:
            quiz_type = QuizType(raw_type)
        except ValueError:
            quiz_type = QuizType.RECOGNITION
        return QuizDocument(
            id=quiz_id,
            type=quiz_type,
            question=data.get("question", ""),
            answers=list(data.get("answers", [])),
            correct_answer=data.get("correctAnswer", ""),
            available_at=parse_firestore_datetime(data.get("availableAt")),
            completed=bool(data.get("completed", False)),
            unlocked=bool(data.get("unlocked", False)),
            notified=bool(data.get("notified", False)),
            last_pushed_at=parse_firestore_datetime(data.get("lastPushedAt")),
            push_count=int(data.get("pushCount") or 0),
            word_id=word_id,
        )
