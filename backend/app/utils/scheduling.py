from datetime import datetime, time, timedelta, timezone

from app.models.enums import QuizType, ReminderFrequency, ReminderType

# Days after the save date. The capture day itself is never a review day.
FREQUENCY_SCHEDULES: dict[ReminderFrequency, list[int]] = {
    ReminderFrequency.LIGHT: [1, 6, 14],
    ReminderFrequency.BALANCED: [1, 3, 7],
    ReminderFrequency.INTENSIVE: [1, 2, 4],
}

PRIMARY_REMINDER_TYPES: list[ReminderType] = [
    ReminderType.USAGE,
    ReminderType.MEANING,
    ReminderType.CONTRAST,
]

# One later cue per day, after the core three. Never stacked on the same day.
LATER_REMINDER_OFFSETS: dict[ReminderFrequency, list[tuple[ReminderType, int]]] = {
    ReminderFrequency.LIGHT: [
        (ReminderType.PRONUNCIATION, 21),
        (ReminderType.EMOTIONAL, 28),
        (ReminderType.IMAGERY, 35),
    ],
    ReminderFrequency.BALANCED: [
        (ReminderType.PRONUNCIATION, 12),
        (ReminderType.EMOTIONAL, 16),
        (ReminderType.IMAGERY, 21),
    ],
    ReminderFrequency.INTENSIVE: [
        (ReminderType.PRONUNCIATION, 6),
        (ReminderType.EMOTIONAL, 9),
        (ReminderType.IMAGERY, 12),
    ],
}

# How many cards Today will offer. Oldest due items win.
DAILY_REMINDER_CAP = 5
DAILY_MEANING_QUIZ_CAP = 3
DAILY_CLOZE_CAP = 3


def on_day(start: datetime, offset: int) -> datetime:
    """UTC midnight on the day `offset` days after `start`'s date."""
    base = start if start.tzinfo else start.replace(tzinfo=timezone.utc)
    base = base.astimezone(timezone.utc)
    day = datetime.combine(base.date(), time.min, tzinfo=timezone.utc)
    return day + timedelta(days=offset)


def build_reminder_schedule(
    frequency: ReminderFrequency,
    *,
    start: datetime | None = None,
) -> list[tuple[ReminderType, datetime]]:
    """Core reminders: sentence, then meaning, then a contrast. One day each."""
    base = start or datetime.now(timezone.utc)
    day_offsets = FREQUENCY_SCHEDULES[frequency]
    return [
        (reminder_type, on_day(base, offset))
        for reminder_type, offset in zip(PRIMARY_REMINDER_TYPES, day_offsets, strict=True)
    ]


def later_reminder_schedule(
    frequency: ReminderFrequency,
    *,
    start: datetime | None = None,
) -> list[tuple[ReminderType, datetime]]:
    base = start or datetime.now(timezone.utc)
    return [
        (reminder_type, on_day(base, offset))
        for reminder_type, offset in LATER_REMINDER_OFFSETS[frequency]
    ]


def quiz_ready_on(frequency: ReminderFrequency, quiz_type: QuizType, start: datetime) -> datetime:
    """Earliest day a quiz may appear. It still waits for its paired reminder."""
    days = FREQUENCY_SCHEDULES[frequency]
    cloze_gap = {ReminderFrequency.LIGHT: 4, ReminderFrequency.BALANCED: 3, ReminderFrequency.INTENSIVE: 2}
    offsets = {
        QuizType.DEFINITION: days[0],
        QuizType.RECOGNITION: days[0],
        QuizType.SYNONYM: days[1],
        QuizType.ANTONYM: days[2],
        QuizType.SITUATION: days[2],
        QuizType.RECOVERY: days[0],
        QuizType.CONTEXTUAL: days[2] + cloze_gap[frequency],
        QuizType.ACTIVE_RECALL: days[2] + cloze_gap[frequency],
    }
    return on_day(start, offsets.get(quiz_type, days[0]))


def all_reminder_types_for_word() -> list[ReminderType]:
    return [
        ReminderType.MEANING,
        ReminderType.PRONUNCIATION,
        ReminderType.USAGE,
        ReminderType.EMOTIONAL,
        ReminderType.IMAGERY,
        ReminderType.CONTRAST,
    ]
