from app.core.config import Settings
from app.models.enums import EventType
from app.repositories.event_repository import EventRepository
from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.word_repository import WordRepository
from app.schemas.events import CreateEventRequest, EventResponse
from app.services.memory_scoring import MemoryScoringService


class EventService:
    def __init__(
        self,
        event_repo: EventRepository,
        reminder_repo: ReminderRepository,
        quiz_repo: QuizRepository,
        word_repo: WordRepository,
        scoring: MemoryScoringService,
        settings: Settings,
    ) -> None:
        self._event_repo = event_repo
        self._reminder_repo = reminder_repo
        self._quiz_repo = quiz_repo
        self._word_repo = word_repo
        self._scoring = scoring
        self._settings = settings

    async def ingest(self, user_id: str, payload: CreateEventRequest) -> EventResponse:
        metadata = dict(payload.metadata)
        if payload.word_id:
            metadata["wordId"] = payload.word_id
        if payload.reminder_id:
            metadata["reminderId"] = payload.reminder_id
        if payload.quiz_id:
            metadata["quizId"] = payload.quiz_id

        event = await self._event_repo.create(
            user_id,
            event_type=payload.type.value,
            metadata=metadata,
        )

        if payload.type == EventType.REMINDER_OPENED and payload.word_id and payload.reminder_id:
            reminder = await self._reminder_repo.get(
                user_id, payload.word_id, payload.reminder_id
            )
            await self._reminder_repo.mark_opened(user_id, payload.word_id, payload.reminder_id)
            await self._quiz_repo.unlock_for_word(
                user_id,
                payload.word_id,
                reminder.type.value if reminder else None,
            )

        return EventResponse(
            id=event.id,
            type=payload.type,
            timestamp=event.timestamp,
            metadata=event.metadata,
        )
