"""Two quiz lanes.

Meaning quizzes (definition, synonym, antonym, situation) unlock with a reminder.
Missing-word cloze waits until a later day and is mixed with other saved words.
"""

from __future__ import annotations

import random
import re
from datetime import datetime

from app.models.enums import QuizType, ReminderFrequency
from app.utils.scheduling import local_date, quiz_ready_on

MEANING_TYPES = frozenset(
    {
        QuizType.DEFINITION,
        QuizType.SYNONYM,
        QuizType.ANTONYM,
        QuizType.SITUATION,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    }
)
CLOZE_TYPES = frozenset({QuizType.CONTEXTUAL, QuizType.ACTIVE_RECALL})

_MEANING_ORDER: dict[str, tuple[QuizType, ...]] = {
    "usage": (
        QuizType.DEFINITION,
        QuizType.SYNONYM,
        QuizType.SITUATION,
        QuizType.ANTONYM,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "contextual": (
        QuizType.DEFINITION,
        QuizType.SYNONYM,
        QuizType.SITUATION,
        QuizType.ANTONYM,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "meaning": (
        QuizType.SYNONYM,
        QuizType.ANTONYM,
        QuizType.SITUATION,
        QuizType.DEFINITION,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "pronunciation": (
        QuizType.SITUATION,
        QuizType.SYNONYM,
        QuizType.ANTONYM,
        QuizType.DEFINITION,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "contrast": (
        QuizType.ANTONYM,
        QuizType.SYNONYM,
        QuizType.SITUATION,
        QuizType.DEFINITION,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "emotional": (
        QuizType.SITUATION,
        QuizType.SYNONYM,
        QuizType.DEFINITION,
        QuizType.ANTONYM,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "imagery": (
        QuizType.SITUATION,
        QuizType.SYNONYM,
        QuizType.DEFINITION,
        QuizType.ANTONYM,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
    "recovery": (
        QuizType.DEFINITION,
        QuizType.SYNONYM,
        QuizType.SITUATION,
        QuizType.ANTONYM,
        QuizType.RECOGNITION,
        QuizType.RECOVERY,
    ),
}
_DEFAULT_MEANING_ORDER = _MEANING_ORDER["usage"]

_GENERATED_MEANING = (
    QuizType.DEFINITION,
    QuizType.SYNONYM,
    QuizType.ANTONYM,
    QuizType.SITUATION,
)
_BLANK = re.compile(r"_{3,}")


def is_meaning_type(quiz_type: QuizType) -> bool:
    return quiz_type in MEANING_TYPES


def is_cloze_type(quiz_type: QuizType) -> bool:
    return quiz_type in CLOZE_TYPES


def quiz_matches_reminder(quiz_type: QuizType, reminder_type: str | None) -> bool:
    """One meaning quiz follows each reminder. The rest stay on their own days."""
    pairs: dict[str | None, frozenset[QuizType]] = {
        None: frozenset({QuizType.DEFINITION, QuizType.RECOGNITION}),
        "usage": frozenset({QuizType.DEFINITION, QuizType.RECOGNITION}),
        "contextual": frozenset({QuizType.DEFINITION, QuizType.RECOGNITION}),
        "meaning": frozenset({QuizType.SYNONYM}),
        "contrast": frozenset({QuizType.ANTONYM, QuizType.SITUATION}),
        "pronunciation": frozenset({QuizType.SITUATION, QuizType.ANTONYM}),
        "emotional": frozenset({QuizType.SITUATION}),
        "imagery": frozenset({QuizType.SITUATION}),
        "recovery": frozenset({QuizType.RECOVERY, QuizType.DEFINITION, QuizType.RECOGNITION}),
    }
    return quiz_type in pairs.get(reminder_type, pairs[None])


def meaning_preference(reminder_type: str | None) -> tuple[QuizType, ...]:
    if not reminder_type:
        return _DEFAULT_MEANING_ORDER
    return _MEANING_ORDER.get(reminder_type, _DEFAULT_MEANING_ORDER)


def parse_quiz_type(raw: str) -> QuizType | None:
    value = raw.strip().lower().replace("-", " ").replace(" ", "_")
    if value in {"recall"}:
        value = QuizType.ACTIVE_RECALL.value
    if value in {"cloze", "missing_word", "fill_in"}:
        value = QuizType.CONTEXTUAL.value
    if value in {"recognition", "meaning"}:
        value = QuizType.DEFINITION.value
    try:
        return QuizType(value)
    except ValueError:
        return None


def pick_meaning_quiz(quizzes: list, reminder_type: str | None, now: datetime):
    due = [
        quiz
        for quiz in quizzes
        if is_meaning_type(quiz.type) and quiz.unlocked and not quiz.completed and _is_available(quiz, now)
    ]
    order = meaning_preference(reminder_type)
    rank = {quiz_type: index for index, quiz_type in enumerate(order)}
    due.sort(key=lambda quiz: (rank.get(quiz.type, len(order)), quiz.id))
    return due[0] if due else None


def latest_opened_reminder(reminders: list):
    opened = [reminder for reminder in reminders if reminder.opened and reminder.opened_at]
    if not opened:
        return None
    return max(opened, key=lambda reminder: reminder.opened_at)


def cloze_is_due(
    quiz,
    reminders: list,
    now: datetime,
    *,
    timezone_name: str | None = "UTC",
) -> bool:
    """Missing-word items wait until the reminder day has passed."""
    if quiz.completed or not is_cloze_type(quiz.type):
        return False
    if not _is_available(quiz, now):
        return False
    opened = [reminder for reminder in reminders if reminder.opened]
    if not opened:
        return False
    opened_at = [reminder.opened_at for reminder in opened if reminder.opened_at is not None]
    today = local_date(now, timezone_name)
    if opened_at:
        return local_date(max(opened_at), timezone_name) < today
    return quiz.available_at is not None and local_date(quiz.available_at, timezone_name) < today


def cloze_options(
    *,
    correct: str,
    stored_answers: list[str],
    library_words: list[str],
    seed: str,
) -> list[str]:
    """Prefer other saved words as the wrong choices for a missing-word quiz."""
    answer = correct.strip()
    if not answer or len(answer.split()) != 1:
        return shuffle_answers(stored_answers, seed=seed)

    seen = {answer.casefold()}
    distractors: list[str] = []

    def add(candidate: str) -> None:
        text = candidate.strip()
        key = text.casefold()
        if not text or key in seen or len(text.split()) != 1:
            return
        seen.add(key)
        distractors.append(text)

    for word in library_words:
        add(word)
        if len(distractors) == 3:
            break
    if len(distractors) < 3:
        for stored in stored_answers:
            add(stored)
            if len(distractors) == 3:
                break
    if not distractors:
        return shuffle_answers(stored_answers, seed=seed)

    return shuffle_answers(distractors + [answer], seed=seed)


def shuffle_answers(answers: list[str], *, seed: str | None = None) -> list[str]:
    """Mix the choices so the keyed answer is not pinned to one slot."""
    options = [str(item) for item in answers]
    if len(options) < 2:
        return options
    if seed is None:
        random.shuffle(options)
    else:
        random.Random(seed).shuffle(options)
    return options


def balance_options(answers: list[str], correct: str, *, limit: int = 4) -> list[str] | None:
    """Four choices that always include the keyed answer.

    Models often put the right text only in correct_answer, or fifth in the list.
    Slicing the raw list then drops it, so the question has no right option.
    """
    target = correct.strip()
    if not target:
        return None
    seen = {target.casefold()}
    distractors: list[str] = []
    for raw in answers:
        text = str(raw).strip()
        key = text.casefold()
        if not text or key in seen:
            continue
        seen.add(key)
        distractors.append(text)
    if not distractors:
        return None
    return shuffle_answers(distractors[: limit - 1] + [target])


def normalize_generated_quizzes(
    raw_quizzes: list,
    *,
    word: str,
    context: str | None,
    examples: list[str],
    now: datetime,
    frequency: ReminderFrequency = ReminderFrequency.BALANCED,
    timezone_name: str | None = "UTC",
) -> list[dict]:
    """Keep meaning quizzes for the reminder, and one cloze for a later day."""
    meaning: dict[QuizType, dict] = {}
    contextual: dict | None = None

    for raw in raw_quizzes:
        if not isinstance(raw, dict):
            continue
        quiz_type = parse_quiz_type(str(raw.get("type", "")))
        if quiz_type is None or quiz_type == QuizType.ACTIVE_RECALL:
            continue
        if quiz_type == QuizType.RECOGNITION:
            quiz_type = QuizType.DEFINITION
        question = str(raw.get("question", "")).strip()
        answers = [str(item).strip() for item in raw.get("answers", []) if str(item).strip()]
        correct = str(raw.get("correct_answer", "")).strip()
        if quiz_type == QuizType.CONTEXTUAL:
            contextual = _contextual_payload(
                question=question,
                answers=answers,
                word=word,
                context=context,
                examples=examples,
                now=now,
                frequency=frequency,
                timezone_name=timezone_name,
            )
            continue
        if quiz_type not in _GENERATED_MEANING:
            continue
        if not question or not correct or _BLANK.search(question):
            continue
        if quiz_type == QuizType.ANTONYM and correct.casefold() == word.casefold():
            continue
        options = balance_options(answers, correct)
        if not options:
            continue
        meaning.setdefault(
            quiz_type,
            {
                "type": quiz_type.value,
                "question": question,
                "answers": options,
                "correct_answer": correct,
                "unlocked": False,
                "available_at": quiz_ready_on(
                    frequency, quiz_type, now, timezone_name=timezone_name
                ),
            },
        )

    payloads = [meaning[quiz_type] for quiz_type in _GENERATED_MEANING if quiz_type in meaning]
    if contextual:
        payloads.append(contextual)
    return payloads


def _contextual_payload(
    *,
    question: str,
    answers: list[str],
    word: str,
    context: str | None,
    examples: list[str],
    now: datetime,
    frequency: ReminderFrequency,
    timezone_name: str | None = "UTC",
) -> dict:
    stem = _fresh_cloze_stem(question, word=word, context=context, examples=examples)
    distractors = [item for item in answers if item.casefold() != word.casefold() and len(item.split()) == 1]
    options = balance_options(distractors, word) or [word]
    return {
        "type": QuizType.CONTEXTUAL.value,
        "question": stem,
        "answers": options,
        "correct_answer": word,
        "unlocked": False,
        "available_at": quiz_ready_on(
            frequency, QuizType.CONTEXTUAL, now, timezone_name=timezone_name
        ),
    }


def _fresh_cloze_stem(question: str, *, word: str, context: str | None, examples: list[str]) -> str:
    original = (context or "").strip()
    reused = bool(original) and (original in question or question in original)
    has_blank = bool(_BLANK.search(question))
    names_word = word.casefold() in question.casefold()
    if question and has_blank and not reused and not names_word:
        return question
    for sentence in examples:
        cleaned = sentence.strip()
        if not cleaned or cleaned == original:
            continue
        if word.casefold() in cleaned.casefold():
            return re.sub(re.escape(word), "_____", cleaned, count=1, flags=re.IGNORECASE)
    if question and not reused:
        blanked = re.sub(re.escape(word), "_____", question, count=1, flags=re.IGNORECASE)
        if _BLANK.search(blanked):
            return blanked
    return f"The line is still missing its word: _____."


def _is_available(quiz, now: datetime) -> bool:
    return quiz.available_at is None or quiz.available_at <= now
