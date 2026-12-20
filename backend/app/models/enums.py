from enum import StrEnum


class ReminderFrequency(StrEnum):
    LIGHT = "light"
    BALANCED = "balanced"
    INTENSIVE = "intensive"


class GenerationStatus(StrEnum):
    PENDING = "pending"
    CORE_READY = "core_ready"
    ASSETS_READY = "assets_ready"
    ASSETS_FAILED = "assets_failed"


class WordState(StrEnum):
    NEW = "new"
    REINFORCING = "reinforcing"
    VALIDATING = "validating"
    STABLE = "stable"
    FRAGILE = "fragile"
    RECOVERY = "recovery"


class ReminderType(StrEnum):
    MEANING = "meaning"
    PRONUNCIATION = "pronunciation"
    USAGE = "usage"
    EMOTIONAL = "emotional"
    IMAGERY = "imagery"
    CONTRAST = "contrast"
    CONTEXTUAL = "contextual"
    RECOVERY = "recovery"


class QuizType(StrEnum):
    DEFINITION = "definition"
    SYNONYM = "synonym"
    ANTONYM = "antonym"
    SITUATION = "situation"
    RECOGNITION = "recognition"  # legacy meaning quiz
    CONTEXTUAL = "contextual"  # delayed missing-word cloze
    ACTIVE_RECALL = "active_recall"  # legacy; scheduled with cloze, not after a reminder
    RECOVERY = "recovery"


class EventType(StrEnum):
    REMINDER_OPENED = "reminder_opened"
    REMINDER_COMPLETED = "reminder_completed"
    QUIZ_STARTED = "quiz_started"
    QUIZ_COMPLETED = "quiz_completed"
    QUIZ_FAILED = "quiz_failed"
    QUIZ_PASSED = "quiz_passed"
