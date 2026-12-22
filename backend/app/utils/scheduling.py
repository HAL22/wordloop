from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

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


def zone_for(timezone_name: str | None) -> ZoneInfo:
    try:
        return ZoneInfo(timezone_name or "UTC")
    except ZoneInfoNotFoundError:
        return ZoneInfo("UTC")


def as_utc(moment: datetime) -> datetime:
    if moment.tzinfo is None:
        return moment.replace(tzinfo=timezone.utc)
    return moment.astimezone(timezone.utc)


def local_now(timezone_name: str | None, *, now: datetime | None = None) -> datetime:
    current = as_utc(now or datetime.now(timezone.utc))
    return current.astimezone(zone_for(timezone_name))


def local_date(moment: datetime, timezone_name: str | None) -> date:
    return as_utc(moment).astimezone(zone_for(timezone_name)).date()


def local_day_bounds(
    timezone_name: str | None,
    *,
    now: datetime | None = None,
) -> tuple[datetime, datetime, datetime]:
    """UTC start and end of the person's local day, plus local now."""
    local = local_now(timezone_name, now=now)
    start_local = datetime.combine(local.date(), time.min, tzinfo=local.tzinfo)
    end_local = start_local + timedelta(days=1)
    return start_local.astimezone(timezone.utc), end_local.astimezone(timezone.utc), local


def next_local_day_start(timezone_name: str | None, *, now: datetime | None = None) -> datetime:
    _, end, _ = local_day_bounds(timezone_name, now=now)
    return end


def on_day(
    start: datetime,
    offset: int,
    *,
    timezone_name: str | None = "UTC",
) -> datetime:
    """UTC instant of local midnight on the day `offset` days after `start`."""
    zone = zone_for(timezone_name)
    local = as_utc(start).astimezone(zone)
    day = datetime.combine(local.date(), time.min, tzinfo=zone) + timedelta(days=offset)
    return day.astimezone(timezone.utc)


def build_reminder_schedule(
    frequency: ReminderFrequency,
    *,
    start: datetime | None = None,
    timezone_name: str | None = "UTC",
) -> list[tuple[ReminderType, datetime]]:
    """Core reminders: sentence, then meaning, then a contrast. One day each."""
    base = start or datetime.now(timezone.utc)
    day_offsets = FREQUENCY_SCHEDULES[frequency]
    return [
        (reminder_type, on_day(base, offset, timezone_name=timezone_name))
        for reminder_type, offset in zip(PRIMARY_REMINDER_TYPES, day_offsets, strict=True)
    ]


def later_reminder_schedule(
    frequency: ReminderFrequency,
    *,
    start: datetime | None = None,
    timezone_name: str | None = "UTC",
) -> list[tuple[ReminderType, datetime]]:
    base = start or datetime.now(timezone.utc)
    return [
        (reminder_type, on_day(base, offset, timezone_name=timezone_name))
        for reminder_type, offset in LATER_REMINDER_OFFSETS[frequency]
    ]


def quiz_ready_on(
    frequency: ReminderFrequency,
    quiz_type: QuizType,
    start: datetime,
    *,
    timezone_name: str | None = "UTC",
) -> datetime:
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
    return on_day(start, offsets.get(quiz_type, days[0]), timezone_name=timezone_name)


def all_reminder_types_for_word() -> list[ReminderType]:
    return [
        ReminderType.MEANING,
        ReminderType.PRONUNCIATION,
        ReminderType.USAGE,
        ReminderType.EMOTIONAL,
        ReminderType.IMAGERY,
        ReminderType.CONTRAST,
    ]
