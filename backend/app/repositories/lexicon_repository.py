"""Shared generated word content, keyed by the normalized word.

The reader's own sentence is never stored here. It stays on their word
document and is applied when a cached entry is copied onto a save.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any

from app.prompts.word_generation import PROMPT_VERSION
from app.repositories.base import BaseRepository
from app.utils.firestore import utc_now

_SPACES = re.compile(r"\s+")
_RESERVED_ID = re.compile(r"^__.*__$")


def lexicon_key(word: str) -> str:
    """Firestore document id for a word. Empty when the word cannot be a key."""
    text = word.casefold().strip().replace("/", " ")
    key = _SPACES.sub(" ", text).strip()
    if not key or key in {".", ".."}:
        return ""
    if _RESERVED_ID.fullmatch(key):
        return f"word {key}"
    return key


@dataclass(frozen=True)
class LexiconEntry:
    core: dict[str, Any] | None
    assets: dict[str, Any] | None


def usable_core(core: dict[str, Any] | None) -> bool:
    return bool(core and str(core.get("definition") or "").strip())


def usable_assets(assets: dict[str, Any] | None) -> bool:
    if not assets:
        return False
    reminders = assets.get("reminders") or {}
    quizzes = assets.get("quizzes") or []
    return bool(reminders or quizzes)


class LexiconRepository(BaseRepository):
    def _doc(self, key: str):
        return self.client.collection("lexicon").document(key)

    async def get(self, key: str) -> LexiconEntry | None:
        snap = await self._doc(key).get()
        if not snap.exists:
            return None
        data = snap.to_dict() or {}
        if data.get("promptVersion") != PROMPT_VERSION:
            return None
        core = data.get("core") if isinstance(data.get("core"), dict) else None
        assets = data.get("assets") if isinstance(data.get("assets"), dict) else None
        return LexiconEntry(core=core, assets=assets)

    async def save_core(self, key: str, core: dict[str, Any]) -> None:
        await self._save(key, "core", _public_core(core))

    async def save_assets(self, key: str, assets: dict[str, Any]) -> None:
        await self._save(key, "assets", _public_assets(assets))

    async def _save(self, key: str, field: str, value: dict[str, Any]) -> None:
        ref = self._doc(key)
        snap = await ref.get()
        data = snap.to_dict() if snap.exists else None
        current = bool(data and data.get("promptVersion") == PROMPT_VERSION)
        payload: dict[str, Any] = {
            field: value,
            "promptVersion": PROMPT_VERSION,
            "createdAt": data.get("createdAt") if current and data.get("createdAt") else utc_now(),
        }
        # A stale document is replaced whole, so an old half cannot sit beside a new one.
        await ref.set(payload, merge=current)


def _text(value: Any) -> str:
    if value is None:
        return ""
    return str(value).strip()


def _public_core(core: dict[str, Any]) -> dict[str, Any]:
    usages = core.get("example_usages")
    if not isinstance(usages, list):
        single = core.get("example_usage")
        usages = [single] if single else []
    return {
        "definition": _text(core.get("definition")),
        "pronunciation": _text(core.get("pronunciation")),
        "part_of_speech": _text(core.get("part_of_speech")),
        "example_usages": [_text(item) for item in usages if _text(item)],
    }


def _public_assets(assets: dict[str, Any]) -> dict[str, Any]:
    reminders = assets.get("reminders") or {}
    quizzes: list[dict[str, Any]] = []
    for quiz in assets.get("quizzes") or []:
        if not isinstance(quiz, dict):
            continue
        copied: dict[str, Any] = {}
        for key, value in quiz.items():
            copied[str(key)] = list(value) if isinstance(value, list) else value
        quizzes.append(copied)
    return {
        "emotional_association": _text(assets.get("emotional_association")),
        "reminders": {str(key): _text(value) for key, value in reminders.items()},
        "quizzes": quizzes,
    }
