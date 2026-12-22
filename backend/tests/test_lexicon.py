import unittest
from types import SimpleNamespace

from google.genai.types import ThinkingLevel

from app.core.config import Settings
from app.models.domain import WordDocument
from app.models.enums import WordState
from app.prompts.word_generation import PROMPT_VERSION
from app.repositories.lexicon_repository import LexiconEntry, LexiconRepository, lexicon_key
from app.schemas.words import CreateWordRequest
from app.services.ai_service import AIService
from app.services.reminder_service import ReminderService
from app.services.word_service import WordService
from app.utils.firestore import utc_now

SECRET = "zeta-quill-sentence"


class _Snap:
    def __init__(self, data):
        self.exists = data is not None
        self._data = data

    def to_dict(self):
        if self._data is None:
            return None
        return dict(self._data)


class _Doc:
    def __init__(self, store: dict, key: str) -> None:
        self.store = store
        self.key = key

    async def get(self):
        return _Snap(self.store.get(self.key))

    async def set(self, payload, merge=False):
        if merge and self.key in self.store:
            merged = dict(self.store[self.key])
            merged.update(payload)
            self.store[self.key] = merged
            return
        self.store[self.key] = dict(payload)


class _Client:
    def __init__(self, store: dict | None = None) -> None:
        self.store = store if store is not None else {}

    def collection(self, name: str):
        if name != "lexicon":
            raise AssertionError(name)
        return self

    def document(self, key: str) -> _Doc:
        return _Doc(self.store, key)


class MemoryWords:
    def __init__(self) -> None:
        self.docs: dict[tuple[str, str], WordDocument] = {}
        self._n = 0

    async def create(self, user_id: str, *, word: str, frequency: str, context: str | None = None):
        self._n += 1
        doc = WordDocument(
            id=f"w{self._n}",
            word=word,
            context=context,
            frequency=frequency,
            state=WordState.NEW,
            created_at=utc_now(),
        )
        self.docs[(user_id, doc.id)] = doc
        return doc

    async def update(self, user_id: str, word_id: str, fields: dict):
        doc = self.docs[(user_id, word_id)]
        data = doc.model_dump()
        mapping = {
            "definition": "definition",
            "pronunciation": "pronunciation",
            "partOfSpeech": "part_of_speech",
            "exampleUsage": "example_usage",
            "exampleUsages": "example_usages",
            "emotionalAssociation": "emotional_association",
            "generationStatus": "generation_status",
            "learningAssetsStatus": "learning_assets_status",
            "state": "state",
        }
        for key, value in fields.items():
            attr = mapping[key]
            if key == "state":
                value = WordState(value)
            data[attr] = value
        updated = WordDocument(**data)
        self.docs[(user_id, word_id)] = updated
        return updated

    async def get(self, user_id: str, word_id: str):
        return self.docs.get((user_id, word_id))

    async def list_words(self, user_id: str, limit: int = 500, *, ordered: bool = False):
        del limit, ordered
        return [doc for (uid, _), doc in self.docs.items() if uid == user_id]

    def add(self, user_id: str, doc: WordDocument) -> None:
        self.docs[(user_id, doc.id)] = doc


class MemoryUsers:
    async def upsert(self, user_id: str, reminder_preference: str | None = None) -> None:
        del user_id, reminder_preference

    async def get(self, user_id: str):
        del user_id
        return None


class MemoryReminders:
    def __init__(self) -> None:
        self.batches: list[list[dict]] = []

    async def create_batch(self, user_id: str, word_id: str, payloads: list[dict]) -> None:
        del user_id, word_id
        self.batches.append(payloads)

    async def list_for_word(self, user_id: str, word_id: str) -> list:
        del user_id, word_id
        return []


class MemoryQuizzes:
    def __init__(self) -> None:
        self.batches: list[list[dict]] = []

    async def create_batch(self, user_id: str, word_id: str, payloads: list[dict]) -> None:
        del user_id, word_id
        self.batches.append(payloads)

    async def list_for_word(self, user_id: str, word_id: str) -> list:
        del user_id, word_id
        return []


class MemoryLexicon:
    def __init__(self, entry: LexiconEntry | None = None) -> None:
        self.entry = entry
        self.cores: dict[str, dict] = {}
        self.assets: dict[str, dict] = {}
        if entry and entry.core:
            self.cores["ephemeral"] = entry.core
        if entry and entry.assets:
            self.assets["ephemeral"] = entry.assets

    async def get(self, key: str) -> LexiconEntry | None:
        core = self.cores.get(key)
        assets = self.assets.get(key)
        if core is None and assets is None:
            return None
        return LexiconEntry(core=core, assets=assets)

    async def save_core(self, key: str, core: dict) -> None:
        self.cores[key] = core

    async def save_assets(self, key: str, assets: dict) -> None:
        self.assets[key] = assets


class BoomLexicon:
    async def get(self, key: str):
        raise AssertionError(f"lexicon read {key}")

    async def save_core(self, key: str, core: dict) -> None:
        raise AssertionError(f"lexicon core write {key}")

    async def save_assets(self, key: str, assets: dict) -> None:
        raise AssertionError(f"lexicon assets write {key}")


class RecordingAI:
    def __init__(self) -> None:
        self.core_calls: list[tuple] = []
        self.asset_calls: list[tuple] = []

    async def generate_word_core(self, word: str, context: str | None = None) -> dict:
        self.core_calls.append((word, context))
        definition = f"Lasting a very short time. {context}" if context else "Lasting a very short time."
        return {
            "definition": definition,
            "pronunciation": "/ɪˈfemərəl/",
            "part_of_speech": "adjective",
            "example_usages": [f"A {word} mist."],
        }

    async def generate_learning_assets(
        self,
        word: str,
        definition: str,
        context: str | None = None,
        library_words: list[str] | None = None,
    ) -> dict:
        self.asset_calls.append((word, definition, context, library_words))
        usage = context or "A generic afternoon."
        distractors = list(library_words or ["alpha", "beta", "gamma"])
        return {
            "emotional_association": "A quiet anchor.",
            "reminders": {
                "meaning": definition,
                "pronunciation": "ih-FEM-er-uhl",
                "usage": usage,
                "emotional": "The moment it was already gone.",
                "imagery": "Petals on wet stone.",
                "contrast": "It passes. Its opposite stays.",
            },
            "quizzes": [
                {
                    "type": "definition",
                    "question": f'Which meaning belongs to "{word}"?',
                    "answers": [definition, "Lasting forever", "Hidden on purpose", "Full of joy"],
                    "correct_answer": definition,
                },
                {
                    "type": "contextual",
                    "question": "The _____ mist lifted by noon.",
                    "answers": [word, *distractors[:3]],
                    "correct_answer": word,
                },
            ],
        }


class RaisingAI(RecordingAI):
    async def generate_word_core(self, word: str, context: str | None = None) -> dict:
        raise AssertionError("core model call")

    async def generate_learning_assets(self, word, definition, context=None, library_words=None) -> dict:
        raise AssertionError("assets model call")


def _settings(provider: str, *, model: str = "gemini-3.5-flash") -> Settings:
    return Settings(
        app_name="test",
        environment="test",
        gcp_project_id="test",
        worker_secret="test-secret",
        ai_provider=provider,
        vertex_ai_model=model,
    )


def _service(
    *,
    provider: str = "vertex",
    ai=None,
    lexicon=None,
    words: MemoryWords | None = None,
    reminders: MemoryReminders | None = None,
    quizzes: MemoryQuizzes | None = None,
) -> tuple[WordService, MemoryWords, MemoryReminders, MemoryQuizzes]:
    words = words or MemoryWords()
    reminders = reminders or MemoryReminders()
    quizzes = quizzes or MemoryQuizzes()
    service = WordService(
        word_repo=words,
        user_repo=MemoryUsers(),
        reminder_repo=reminders,
        quiz_repo=quizzes,
        ai_service=ai or RecordingAI(),
        lexicon_repo=lexicon if lexicon is not None else MemoryLexicon(),
        reminder_service=ReminderService(reminders, words),
        settings=_settings(provider),
    )
    return service, words, reminders, quizzes


class LexiconKeyTests(unittest.TestCase):
    def test_normalizes_case_space_and_slash(self) -> None:
        self.assertEqual(lexicon_key("  Ephemeral  "), "ephemeral")
        self.assertEqual(lexicon_key("A   /  B"), "a b")
        self.assertEqual(lexicon_key("."), "")
        self.assertEqual(lexicon_key("__name__"), "word __name__")


class LexiconRepositoryTests(unittest.IsolatedAsyncioTestCase):
    async def test_stale_version_is_a_miss_and_the_next_write_drops_old_assets(self) -> None:
        store = {
            "ephemeral": {
                "promptVersion": PROMPT_VERSION - 1,
                "core": {"definition": "old", "pronunciation": "", "example_usages": []},
                "assets": {
                    "emotional_association": "old feeling",
                    "reminders": {"usage": "old"},
                    "quizzes": [],
                },
                "createdAt": "then",
            }
        }
        repo = LexiconRepository(client=_Client(store))

        self.assertIsNone(await repo.get("ephemeral"))
        await repo.save_core(
            "ephemeral",
            {
                "definition": "new",
                "pronunciation": "/x/",
                "part_of_speech": "adjective",
                "example_usages": ["A new line."],
            },
        )

        saved = store["ephemeral"]
        self.assertEqual(saved["promptVersion"], PROMPT_VERSION)
        self.assertEqual(saved["core"]["definition"], "new")
        self.assertEqual(saved["core"]["part_of_speech"], "adjective")
        self.assertNotIn("assets", saved)

        await repo.save_assets(
            "ephemeral",
            {
                "emotional_association": "anchor",
                "reminders": {"meaning": "new"},
                "quizzes": [{"type": "definition", "answers": ["new", "old"]}],
            },
        )
        saved = store["ephemeral"]
        self.assertEqual(saved["core"]["definition"], "new")
        self.assertEqual(saved["assets"]["reminders"]["meaning"], "new")
        entry = await repo.get("ephemeral")
        assert entry is not None
        self.assertEqual(entry.core["definition"], "new")
        self.assertEqual(entry.assets["emotional_association"], "anchor")


class WordCacheTests(unittest.IsolatedAsyncioTestCase):
    async def test_miss_stores_a_shared_entry_without_the_readers_sentence(self) -> None:
        ai = RecordingAI()
        lexicon = MemoryLexicon()
        service, words, reminders, quizzes = _service(ai=ai, lexicon=lexicon)
        words.add(
            "user",
            WordDocument(id="saved", word="sonder", definition="The ache of other lives.", state=WordState.NEW),
        )

        created = await service.create_word(
            "user",
            CreateWordRequest(word="Ephemeral", context=f"She copied the {SECRET}."),
        )
        await service.generate_learning_assets("user", created.id)

        self.assertEqual(ai.core_calls, [("ephemeral", None)])
        self.assertEqual(ai.asset_calls[0][2], None)
        self.assertIsNone(ai.asset_calls[0][3])
        self.assertEqual(created.context, f"She copied the {SECRET}.")
        self.assertNotIn(SECRET, created.definition or "")
        self.assertEqual(created.part_of_speech, "adjective")
        self.assertEqual(lexicon.cores["ephemeral"]["part_of_speech"], "adjective")
        stored = repr(lexicon.cores) + repr(lexicon.assets)
        self.assertNotIn(SECRET, stored)
        usage = next(item for batch in reminders.batches for item in batch if item["type"] == "usage")
        self.assertIn(SECRET, usage["content"])
        cloze = next(item for batch in quizzes.batches for item in batch if item["type"] == "contextual")
        self.assertIn("sonder", [answer.casefold() for answer in cloze["answers"]])
        self.assertEqual(cloze["correct_answer"], "ephemeral")

    async def test_hit_skips_the_model(self) -> None:
        lexicon = MemoryLexicon(
            LexiconEntry(
                core={
                    "definition": "Lasting a very short time.",
                    "pronunciation": "/ɪˈfemərəl/",
                    "part_of_speech": "adjective",
                    "example_usages": ["A cached mist."],
                },
                assets={
                    "emotional_association": "A cached anchor.",
                    "reminders": {
                        "meaning": "Lasting a very short time.",
                        "pronunciation": "ih-FEM-er-uhl",
                        "usage": "A generic afternoon.",
                        "emotional": "Already gone.",
                        "imagery": "Petals.",
                        "contrast": "Its opposite stays.",
                    },
                    "quizzes": [
                        {
                            "type": "definition",
                            "question": 'Which meaning belongs to "ephemeral"?',
                            "answers": ["Lasting a very short time.", "Forever", "Hidden", "Joyful"],
                            "correct_answer": "Lasting a very short time.",
                        }
                    ],
                },
            )
        )
        service, _, reminders, _ = _service(ai=RaisingAI(), lexicon=lexicon)
        created = await service.create_word(
            "user",
            CreateWordRequest(word="ephemeral", context=SECRET),
        )
        await service.generate_learning_assets("user", created.id)

        self.assertEqual(created.definition, "Lasting a very short time.")
        self.assertEqual(created.part_of_speech, "adjective")
        usage = next(item for batch in reminders.batches for item in batch if item["type"] == "usage")
        self.assertEqual(usage["content"], SECRET)
        self.assertEqual(lexicon.assets["ephemeral"]["reminders"]["usage"], "A generic afternoon.")

    async def test_core_hit_still_generates_missing_assets(self) -> None:
        ai = RecordingAI()
        lexicon = MemoryLexicon(
            LexiconEntry(
                core={
                    "definition": "Lasting a very short time.",
                    "pronunciation": "/x/",
                    "example_usages": ["A cached mist."],
                },
                assets=None,
            )
        )
        service, _, _, _ = _service(ai=ai, lexicon=lexicon)
        created = await service.create_word("user", CreateWordRequest(word="ephemeral"))
        await service.generate_learning_assets("user", created.id)

        self.assertEqual(ai.core_calls, [])
        self.assertEqual(len(ai.asset_calls), 1)
        self.assertIn("ephemeral", lexicon.assets)

    async def test_mock_mode_does_not_touch_the_lexicon(self) -> None:
        ai = RecordingAI()
        service, _, _, _ = _service(provider="mock", ai=ai, lexicon=BoomLexicon())
        created = await service.create_word("user", CreateWordRequest(word="ephemeral", context=SECRET))
        await service.generate_learning_assets("user", created.id)
        self.assertEqual(len(ai.core_calls), 1)
        self.assertEqual(len(ai.asset_calls), 1)


class ThinkingLevelTests(unittest.IsolatedAsyncioTestCase):
    async def test_json_generation_uses_minimal_thinking(self) -> None:
        models = SimpleNamespace()

        def generate_content(*, model, contents, config):
            del model, contents
            models.config = config
            return SimpleNamespace(text='{"definition": "Lasting a very short time."}')

        models.generate_content = generate_content
        ai = AIService(_settings("vertex"))
        ai._client = SimpleNamespace(models=models)

        await ai.generate_word_core("ephemeral", SECRET)

        self.assertEqual(models.config.thinking_config.thinking_level, ThinkingLevel.MINIMAL)

    async def test_earlier_models_omit_thinking_level(self) -> None:
        models = SimpleNamespace()

        def generate_content(*, model, contents, config):
            del model, contents
            models.config = config
            return SimpleNamespace(text='{"definition": "Lasting a very short time."}')

        models.generate_content = generate_content
        ai = AIService(_settings("vertex", model="gemini-2.0-flash-001"))
        ai._client = SimpleNamespace(models=models)

        await ai.generate_word_core("ephemeral", None)

        self.assertIsNone(models.config.thinking_config)


if __name__ == "__main__":
    unittest.main()
