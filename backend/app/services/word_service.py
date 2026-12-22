import logging
from typing import Any

from app.core.config import Settings
from app.core.exceptions import NotFoundError, ServiceUnavailableError
from app.models.enums import GenerationStatus, QuizType, ReminderFrequency, WordState
from app.repositories.lexicon_repository import (
    LexiconRepository,
    lexicon_key,
    usable_assets,
    usable_core,
)
from app.repositories.quiz_repository import QuizRepository
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.user_repository import UserRepository
from app.repositories.word_repository import WordRepository
from app.schemas.quizzes import QuizResponse
from app.schemas.reminders import ReminderResponse
from app.schemas.words import (
    CreateWordRequest,
    CreateWordResponse,
    PreviewQuiz,
    PreviewReminder,
    UpdateWordRequest,
    WordListResponse,
    WordPreviewResponse,
    WordResponse,
)
from app.services.ai_service import AIService
from app.services.quiz_lanes import cloze_options, normalize_generated_quizzes, shuffle_answers
from app.services.quiz_service import QuizService
from app.services.reminder_service import ReminderService
from app.utils.firestore import utc_now
from app.utils.scheduling import (
    build_reminder_schedule,
    later_reminder_schedule,
    quiz_ready_on,
)

logger = logging.getLogger(__name__)


class WordService:
    def __init__(
        self,
        word_repo: WordRepository,
        user_repo: UserRepository,
        reminder_repo: ReminderRepository,
        quiz_repo: QuizRepository,
        ai_service: AIService,
        lexicon_repo: LexiconRepository,
        reminder_service: ReminderService,
        settings: Settings,
    ) -> None:
        self._word_repo = word_repo
        self._user_repo = user_repo
        self._reminder_repo = reminder_repo
        self._quiz_repo = quiz_repo
        self._ai = ai_service
        self._lexicon = lexicon_repo
        self._reminder_service = reminder_service
        self._settings = settings

    async def create_word(self, user_id: str, payload: CreateWordRequest) -> CreateWordResponse:
        """Phase 1: save word, generate definition/pronunciation/part of speech/examples, return immediately."""
        await self._user_repo.upsert(
            user_id,
            reminder_preference=payload.frequency.value,
        )
        word_doc = await self._word_repo.create(
            user_id,
            word=payload.word.strip(),
            frequency=payload.frequency.value,
            context=payload.context,
        )

        try:
            core = await self._word_core(payload.word)
        except Exception:
            logger.exception("Word core generation failed for %s", payload.word)
            raise ServiceUnavailableError() from None
        example_usages = _normalize_example_usages(core)
        example_usage = example_usages[0] if example_usages else None

        updated = await self._word_repo.update(
            user_id,
            word_doc.id,
            {
                "definition": core.get("definition"),
                "pronunciation": core.get("pronunciation"),
                "partOfSpeech": _part_of_speech(core),
                "exampleUsage": example_usage,
                "exampleUsages": example_usages,
                "generationStatus": GenerationStatus.CORE_READY.value,
                "learningAssetsStatus": "pending",
                "state": WordState.NEW.value,
            },
        )

        return self._to_create_response(updated, example_usages=example_usages)

    async def generate_learning_assets(self, user_id: str, word_id: str) -> None:
        """Phase 2: generate reminders and quizzes for later (background)."""
        word = await self._word_repo.get(user_id, word_id)
        if not word or not word.definition:
            logger.warning("Skipping assets: word %s not found or missing definition", word_id)
            return
        if word.generation_status == GenerationStatus.ASSETS_READY.value:
            return

        frequency = ReminderFrequency(word.frequency or ReminderFrequency.BALANCED.value)
        profile = await self._user_repo.get(user_id)
        timezone_name = profile.timezone if profile else "UTC"
        start = word.created_at or utc_now()

        try:
            existing_reminders = await self._reminder_repo.list_for_word(user_id, word_id)
            existing_quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
            library_words = [
                item.word
                for item in await self._word_repo.list_words(user_id)
                if item.id != word_id and item.word
            ]
            generated = await self._learning_assets(word)
            reminders_raw = {
                key: str(value) for key, value in (generated.get("reminders") or {}).items()
            }
            if word.context:
                reminders_raw["usage"] = word.context
            reminder_payloads = self._reminder_service.build_scheduled_reminders(
                frequency,
                {k: str(v) for k, v in reminders_raw.items()},
                start=start,
                timezone_name=timezone_name,
            )
            if not existing_reminders:
                await self._reminder_repo.create_batch(user_id, word_id, reminder_payloads)

            examples = list(word.example_usages or [])
            if word.example_usage and word.example_usage not in examples:
                examples.insert(0, word.example_usage)
            quiz_payloads = normalize_generated_quizzes(
                generated.get("quizzes", []),
                word=word.word,
                context=word.context,
                examples=examples,
                now=start,
                frequency=frequency,
                timezone_name=timezone_name,
            )
            _personalize_cloze(quiz_payloads, library_words, seed=word_id)
            if quiz_payloads and not existing_quizzes:
                await self._quiz_repo.create_batch(user_id, word_id, quiz_payloads)
            elif not quiz_payloads and not existing_quizzes:
                logger.warning("No usable quizzes for word %s", word_id)

            await self._word_repo.update(
                user_id,
                word_id,
                {
                    "emotionalAssociation": generated.get("emotional_association"),
                    "generationStatus": GenerationStatus.ASSETS_READY.value,
                    "learningAssetsStatus": "ready",
                    "state": WordState.REINFORCING.value,
                },
            )
        except Exception:
            logger.exception("Failed to generate learning assets for word %s", word_id)
            await self._word_repo.update(
                user_id,
                word_id,
                {
                    "generationStatus": GenerationStatus.ASSETS_FAILED.value,
                    "learningAssetsStatus": "failed",
                },
            )

    @property
    def _uses_lexicon(self) -> bool:
        return not self._settings.use_mock_ai

    async def _word_core(self, word: str) -> dict[str, Any]:
        key = lexicon_key(word)
        if self._uses_lexicon and key:
            entry = await self._read_lexicon(key)
            if entry and usable_core(entry.core):
                logger.info("Lexicon hit core key=%s", key)
                return entry.core or {}
        # The shared entry is generated without the reader's sentence.
        core = await self._ai.generate_word_core(word, None)
        if self._uses_lexicon and key and str(core.get("definition") or "").strip():
            await self._write_core(key, core)
        return core

    async def _learning_assets(self, word) -> dict[str, Any]:
        key = lexicon_key(word.word)
        if self._uses_lexicon and key:
            entry = await self._read_lexicon(key)
            if entry and usable_assets(entry.assets):
                logger.info("Lexicon hit assets key=%s", key)
                return entry.assets or {}
        # No reading sentence and no other saved words, so the copy can be shared.
        generated = await self._ai.generate_learning_assets(
            word.word,
            word.definition,
            None,
            library_words=None,
        )
        if self._uses_lexicon and key and usable_assets(generated):
            await self._write_assets(key, generated)
        return generated

    async def _read_lexicon(self, key: str):
        try:
            return await self._lexicon.get(key)
        except Exception:
            logger.exception("Lexicon read failed for %s", key)
            return None

    async def _write_core(self, key: str, core: dict[str, Any]) -> None:
        try:
            await self._lexicon.save_core(key, core)
        except Exception:
            logger.exception("Lexicon core write failed for %s", key)

    async def _write_assets(self, key: str, assets: dict[str, Any]) -> None:
        try:
            await self._lexicon.save_assets(key, assets)
        except Exception:
            logger.exception("Lexicon assets write failed for %s", key)

    async def preview_word(self, user_id: str, payload: CreateWordRequest) -> WordPreviewResponse:
        """Save the word, generate its reminder and quizzes, and return them for the first run."""
        target = payload.word.casefold()
        match = next(
            (item for item in await self._word_repo.list_words(user_id) if item.word.casefold() == target),
            None,
        )
        if match and match.definition and _learning_assets_status(match) == "ready":
            return await self._preview_response(user_id, match.id)
        word_id = match.id if match and match.definition else (await self.create_word(user_id, payload)).id
        await self.generate_learning_assets(user_id, word_id)
        return await self._preview_response(user_id, word_id)

    async def _preview_response(self, user_id: str, word_id: str) -> WordPreviewResponse:
        word = await self._word_repo.get(user_id, word_id)
        if not word or _learning_assets_status(word) != "ready":
            raise ServiceUnavailableError()
        reminders = await self._reminder_repo.list_for_word(user_id, word_id)
        quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
        reminder = _preview_reminder(reminders, word.definition)
        ordered = _preview_quizzes(quizzes)
        if reminder is None and not ordered:
            raise ServiceUnavailableError()
        return WordPreviewResponse(
            id=word.id,
            word=word.word,
            definition=word.definition,
            pronunciation=word.pronunciation,
            part_of_speech=word.part_of_speech,
            context=word.context,
            reminder=reminder or PreviewReminder(type="meaning", content=word.definition or word.word),
            quizzes=ordered,
        )

    async def list_words(self, user_id: str) -> WordListResponse:
        words = await self._word_repo.list_words(user_id)
        return WordListResponse(
            words=[self._to_word_response(w) for w in words],
            total=len(words),
        )

    async def update_word(self, user_id: str, word_id: str, payload: UpdateWordRequest) -> WordResponse:
        word = await self._word_repo.get(user_id, word_id)
        if not word:
            raise NotFoundError("Word not found")
        updated = await self._word_repo.update(
            user_id,
            word_id,
            {"frequency": payload.frequency.value},
        )
        await self._reschedule_for_frequency(user_id, updated, payload.frequency)
        return await self.get_word(user_id, updated.id)

    async def _reschedule_for_frequency(
        self,
        user_id: str,
        word,
        frequency: ReminderFrequency,
    ) -> None:
        start = word.created_at or utc_now()
        profile = await self._user_repo.get(user_id)
        timezone_name = profile.timezone if profile else "UTC"
        schedule = {
            reminder_type: scheduled_for
            for reminder_type, scheduled_for in (
                build_reminder_schedule(frequency, start=start, timezone_name=timezone_name)
                + later_reminder_schedule(frequency, start=start, timezone_name=timezone_name)
            )
        }
        for reminder in await self._reminder_repo.list_for_word(user_id, word.id):
            if reminder.opened:
                continue
            scheduled_for = schedule.get(reminder.type)
            if scheduled_for is None:
                continue
            await self._reminder_repo.update_scheduled_for(
                user_id, word.id, reminder.id, scheduled_for
            )
        for quiz in await self._quiz_repo.list_for_word(user_id, word.id):
            if quiz.completed or quiz.unlocked:
                continue
            await self._quiz_repo.update_available_at(
                user_id,
                word.id,
                quiz.id,
                quiz_ready_on(frequency, quiz.type, start, timezone_name=timezone_name),
            )

    async def delete_word(self, user_id: str, word_id: str) -> None:
        word = await self._word_repo.get(user_id, word_id)
        if not word:
            raise NotFoundError("Word not found")
        await self._reminder_repo.delete_for_word(user_id, word_id)
        await self._quiz_repo.delete_for_word(user_id, word_id)
        await self._word_repo.delete(user_id, word_id)

    async def get_word(self, user_id: str, word_id: str) -> WordResponse:
        word = await self._word_repo.get(user_id, word_id)
        if not word:
            raise NotFoundError("Word not found")
        reminders = await self._reminder_repo.list_for_word(user_id, word_id)
        quizzes = await self._quiz_repo.list_for_word(user_id, word_id)
        return self._to_word_response(
            word,
            reminders=[_reminder_response(r) for r in reminders],
            quizzes=[
                QuizService.to_response(q)
                for q in quizzes
                if q.unlocked or q.completed
            ],
        )

    def _to_create_response(self, word, *, example_usages: list[str]) -> CreateWordResponse:
        base = self._to_word_response(word, example_usages=example_usages)
        return CreateWordResponse(**base.model_dump())

    def _to_word_response(
        self,
        word,
        *,
        example_usages: list[str] | None = None,
        reminders: list[ReminderResponse] | None = None,
        quizzes: list[QuizResponse] | None = None,
    ) -> WordResponse:
        usages = example_usages if example_usages is not None else _example_usages_from_word(word)
        return WordResponse(
            id=word.id,
            word=word.word,
            definition=word.definition,
            pronunciation=word.pronunciation,
            part_of_speech=word.part_of_speech,
            example_usage=word.example_usage,
            example_usages=usages,
            emotional_association=word.emotional_association,
            state=word.state,
            memory_score=word.memory_score,
            created_at=word.created_at,
            last_reviewed_at=word.last_reviewed_at,
            context=word.context,
            frequency=word.frequency,
            generation_status=word.generation_status,
            learning_assets_status=_learning_assets_status(word),
            reminders=reminders or [],
            quizzes=quizzes or [],
        )


def _personalize_cloze(quizzes: list[dict], library_words: list[str], *, seed: str) -> None:
    """Swap missing-word distractors for words this reader has already saved."""
    if not library_words:
        return
    for quiz in quizzes:
        if quiz.get("type") != QuizType.CONTEXTUAL.value:
            continue
        quiz["answers"] = cloze_options(
            correct=str(quiz.get("correct_answer") or ""),
            stored_answers=list(quiz.get("answers") or []),
            library_words=library_words,
            seed=seed,
        )


def _part_of_speech(core: dict) -> str | None:
    value = str(core.get("part_of_speech") or "").strip()
    return value or None


def _normalize_example_usages(core: dict) -> list[str]:
    usages = core.get("example_usages")
    if isinstance(usages, list):
        return [str(u).strip() for u in usages if str(u).strip()]
    single = core.get("example_usage")
    if single:
        return [str(single).strip()]
    return []


def _example_usages_from_word(word) -> list[str]:
    raw = getattr(word, "example_usages", None)
    if isinstance(raw, list) and raw:
        return raw
    if word.example_usage:
        return [word.example_usage]
    return []


def _reminder_response(reminder) -> ReminderResponse:
    return ReminderResponse(
        id=reminder.id,
        type=reminder.type,
        content=reminder.content,
        scheduled_for=reminder.scheduled_for,
        delivered=reminder.delivered,
        opened=reminder.opened,
        opened_at=reminder.opened_at,
        word_id=reminder.word_id,
    )


_QUIZ_ORDER = ("definition", "synonym", "antonym", "situation", "contextual")
_REMINDER_ORDER = ("usage", "meaning", "contrast", "pronunciation", "emotional", "imagery")


def _preview_reminder(reminders, definition: str | None) -> PreviewReminder | None:
    by_type = {reminder.type.value: reminder for reminder in reminders}
    for kind in _REMINDER_ORDER:
        reminder = by_type.get(kind)
        if reminder and reminder.content.strip():
            return PreviewReminder(type=kind, content=reminder.content.strip())
    if definition and definition.strip():
        return PreviewReminder(type="meaning", content=definition.strip())
    return None


def _preview_quizzes(quizzes) -> list[PreviewQuiz]:
    usable = [
        quiz
        for quiz in quizzes
        if quiz.question.strip() and quiz.correct_answer.strip() and len(quiz.answers) >= 2
    ]
    usable.sort(key=lambda quiz: _QUIZ_ORDER.index(quiz.type.value) if quiz.type.value in _QUIZ_ORDER else len(_QUIZ_ORDER))
    return [
        PreviewQuiz(
            type=quiz.type.value,
            question=quiz.question.strip(),
            answers=shuffle_answers(quiz.answers, seed=quiz.id),
            correct_answer=quiz.correct_answer.strip(),
        )
        for quiz in usable
    ]


def _learning_assets_status(word) -> str:
    status = getattr(word, "learning_assets_status", None)
    if status:
        return status
    if word.generation_status == GenerationStatus.ASSETS_READY.value:
        return "ready"
    if word.generation_status == GenerationStatus.ASSETS_FAILED.value:
        return "failed"
    return "pending"
