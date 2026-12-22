import asyncio
import json
import logging
import re
from typing import Any

from google import genai
from google.genai import types

from app.core.config import Settings
from app.prompts.word_generation import (
    FOLLOW_UP_QUIZ_TEMPLATE,
    RECOVERY_GENERATION_USER_TEMPLATE,
    WORD_CORE_USER_TEMPLATE,
    WORD_GENERATION_SYSTEM,
    WORD_LEARNING_ASSETS_TEMPLATE,
)
from app.utils.retry import with_retry

logger = logging.getLogger(__name__)


class AIService:
    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._client: genai.Client | None = None

    def _ensure_client(self) -> genai.Client:
        if self._client is None:
            self._client = genai.Client(
                vertexai=True,
                project=self._settings.gcp_project_id,
                location=self._settings.vertex_ai_location,
            )
        return self._client

    async def generate_word_core(self, word: str, context: str | None = None) -> dict[str, Any]:
        if self._settings.use_mock_ai:
            return _mock_word_core(word, context)
        prompt = WORD_CORE_USER_TEMPLATE.format(
            word=word,
            context=context or "none provided",
        )
        return await with_retry(
            lambda: self._generate_json(prompt),
            max_attempts=self._settings.ai_max_retries,
            label="word_core_generation",
        )

    async def generate_learning_assets(
        self,
        word: str,
        definition: str,
        context: str | None = None,
        library_words: list[str] | None = None,
    ) -> dict[str, Any]:
        others = [item.strip() for item in (library_words or []) if item and item.strip()]
        if self._settings.use_mock_ai:
            return _mock_learning_assets(word, definition, context, others)
        prompt = WORD_LEARNING_ASSETS_TEMPLATE.format(
            word=word,
            definition=definition,
            context=context or "none provided",
            library_words=", ".join(others) if others else "none yet",
        )
        return await with_retry(
            lambda: self._generate_json(prompt),
            max_attempts=self._settings.ai_max_retries,
            label="learning_assets_generation",
        )

    async def generate_recovery_assets(self, word: str, definition: str) -> dict[str, Any]:
        if self._settings.use_mock_ai:
            return _mock_recovery_assets(word, definition)
        prompt = RECOVERY_GENERATION_USER_TEMPLATE.format(word=word, definition=definition)
        return await with_retry(
            lambda: self._generate_json(prompt),
            max_attempts=self._settings.ai_max_retries,
            label="recovery_generation",
        )

    async def generate_follow_up_quiz(
        self,
        word: str,
        definition: str,
        *,
        context: str | None,
        quiz_type: str,
        existing_questions: list[str],
        score: float,
        accuracy: float,
        variant: int = 0,
    ) -> dict[str, Any]:
        if self._settings.use_mock_ai:
            return _mock_follow_up_quiz(word, definition, context, quiz_type, variant)
        prompt = FOLLOW_UP_QUIZ_TEMPLATE.format(
            word=word,
            definition=definition,
            context=context or "none provided",
            quiz_type=quiz_type,
            existing_questions="\n".join(f"- {q}" for q in existing_questions) or "- none",
            score=score,
            accuracy=accuracy,
        )
        return await with_retry(
            lambda: self._generate_json(prompt),
            max_attempts=self._settings.ai_max_retries,
            label="follow_up_quiz_generation",
        )

    async def _generate_json(self, prompt: str) -> dict[str, Any]:
        return await asyncio.to_thread(self._generate_json_sync, prompt)

    def _generate_json_sync(self, prompt: str) -> dict[str, Any]:
        client = self._ensure_client()
        response = client.models.generate_content(
            model=self._settings.vertex_ai_model,
            contents=prompt,
            config=self._generation_config(),
        )
        text = response.text or "{}"
        return self._parse_json(text)

    def _generation_config(self) -> types.GenerateContentConfig:
        # Gemini 3 thinks by default and bills those tokens as output.
        # Earlier models reject thinking_level, so it is left unset for them.
        config: dict[str, Any] = {
            "temperature": 0.4,
            "response_mime_type": "application/json",
            "system_instruction": WORD_GENERATION_SYSTEM,
        }
        if "gemini-3" in self._settings.vertex_ai_model:
            config["thinking_config"] = types.ThinkingConfig(
                thinking_level=types.ThinkingLevel.MINIMAL,
            )
        return types.GenerateContentConfig(**config)

    @staticmethod
    def _parse_json(text: str) -> dict[str, Any]:
        text = text.strip()
        try:
            return json.loads(text)
        except json.JSONDecodeError:
            match = re.search(r"\{.*\}", text, re.DOTALL)
            if match:
                return json.loads(match.group())
            raise


def _mock_word_core(word: str, context: str | None) -> dict[str, Any]:
    quote = context or f"You paused on “{word}” while reading."
    return {
        "definition": f"A word you chose to keep from reading: {word}.",
        "pronunciation": f"/{word.lower()}/",
        "part_of_speech": "noun",
        "example_usages": [
            quote,
            f"She used “{word}” exactly as it appeared on the page.",
        ],
    }


def _mock_learning_assets(
    word: str,
    definition: str,
    context: str | None,
    library_words: list[str] | None = None,
) -> dict[str, Any]:
    quote = context or f"Remember “{word}” from the page you were on."
    distractors = [item for item in (library_words or []) if item.casefold() != word.casefold()]
    for filler in ("fleeting", "lasting", "hidden"):
        if len(distractors) == 3:
            break
        if filler.casefold() != word.casefold() and filler not in distractors:
            distractors.append(filler)
    return {
        "emotional_association": f"The moment you underlined {word} in a book.",
        "reminders": {
            "meaning": definition,
            "pronunciation": f"Say it slowly: {word}.",
            "usage": quote,
            "emotional": f"You met {word} while reading, and it stayed with you.",
            "imagery": f"Picture the page where {word} first appeared.",
            "contrast": f"{word} is not its nearest cousin — hold the distinction.",
        },
        "quizzes": [
            {
                "type": "definition",
                "question": f"Which meaning belongs to “{word}”?",
                "answers": [
                    definition,
                    "Extremely durable",
                    "Deliberately hidden",
                    "Overflowing with joy",
                ],
                "correct_answer": definition,
            },
            {
                "type": "synonym",
                "question": f"Which word is closest in meaning to “{word}”?",
                "answers": ["fleeting", "permanent", "hidden", "joyful"],
                "correct_answer": "fleeting",
            },
            {
                "type": "situation",
                "question": f"Which moment fits “{word}”?",
                "answers": [
                    "A blossom that is gone by evening.",
                    "A stone that has not moved in years.",
                    "A key left on the table.",
                    "A song learned by heart.",
                ],
                "correct_answer": "A blossom that is gone by evening.",
            },
            {
                "type": "contextual",
                "question": f"By noon the _____ mist had lifted.",
                "answers": [word, *distractors[:3]],
                "correct_answer": word,
            },
        ],
    }


def _mock_recovery_assets(word: str, definition: str) -> dict[str, Any]:
    return {
        "reminders": {
            "contextual": f"Return to the sentence that held “{word}”.",
            "emotional": f"{word} is still yours — one more quiet look.",
        },
        "quiz": {
            "type": "recovery",
            "question": f"Which meaning still belongs to “{word}”?",
            "answers": [definition, "A kind of weather", "A musical tempo", "A place name"],
            "correct_answer": definition,
        },
    }


def _mock_follow_up_quiz(
    word: str,
    definition: str,
    context: str | None,
    quiz_type: str,
    variant: int,
) -> dict[str, Any]:
    _ = context
    glosses = [
        ["A kind of weather", "A musical tempo", "A place name"],
        ["Extremely durable", "Deliberately hidden", "Overflowing with joy"],
        ["A cooking method", "A type of fabric", "A distant sound"],
    ][variant % 3]
    if quiz_type == "synonym":
        options = ["fleeting", "permanent", "hidden", "joyful"]
        return {
            "type": "synonym",
            "question": f"Which word is closest in meaning to “{word}”?",
            "answers": options,
            "correct_answer": "fleeting",
        }
    if quiz_type == "antonym":
        return {
            "type": "antonym",
            "question": f"Which word is the opposite of “{word}”?",
            "answers": ["permanent", "fleeting", "quiet", "bright"],
            "correct_answer": "permanent",
        }
    if quiz_type == "situation":
        return {
            "type": "situation",
            "question": f"Which moment fits “{word}”?",
            "answers": [
                "A blossom that is gone by evening.",
                "A stone that has not moved in years.",
                "A key left on the table.",
                "A song learned by heart.",
            ],
            "correct_answer": "A blossom that is gone by evening.",
        }
    answers = list(glosses)
    answers.insert(variant % 4, definition)
    return {
        "type": quiz_type if quiz_type in {"definition", "recovery"} else "definition",
        "question": f"Which meaning still belongs to “{word}”?",
        "answers": answers,
        "correct_answer": definition,
    }
