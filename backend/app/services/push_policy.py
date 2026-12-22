from datetime import datetime, timezone

from app.utils.scheduling import local_date, local_now

# One note in the person's chosen morning hour. The job runs every hour.
# A short catch-up window covers a missed hour. Three mornings, then the phone stays quiet.
DEFAULT_MORNING_HOUR = 8
CATCH_UP_HOURS = 3
MAX_MORNINGS = 3
MIN_MORNING_HOUR = 6
MAX_MORNING_HOUR = 11


def clamp_morning_hour(hour: int | None) -> int:
    if hour is None:
        return DEFAULT_MORNING_HOUR
    return max(MIN_MORNING_HOUR, min(MAX_MORNING_HOUR, int(hour)))


def is_morning_window(local: datetime, morning_hour: int | None = None) -> bool:
    start = clamp_morning_hour(morning_hour)
    return start <= local.hour < start + CATCH_UP_HOURS


def already_sent_this_morning(last_push_at: datetime | None, local: datetime) -> bool:
    if last_push_at is None:
        return False
    return _on_local_day(last_push_at, local)


def include_in_morning(
    *,
    finished: bool,
    already_sent: bool,
    push_count: int,
    last_pushed_at: datetime | None,
    local: datetime,
) -> bool:
    """Include an unseen reminder or an undone quiz that still has a morning left."""
    if finished:
        return False
    if mornings_used(push_count=push_count, already_sent=already_sent) >= MAX_MORNINGS:
        return False
    if last_pushed_at is None:
        return True
    return not _on_local_day(last_pushed_at, local)


def next_push_count(*, push_count: int, already_sent: bool) -> int:
    return mornings_used(push_count=push_count, already_sent=already_sent) + 1


def mornings_used(*, push_count: int, already_sent: bool) -> int:
    if push_count > 0:
        return push_count
    return 1 if already_sent else 0


def morning_body(*, reminders: int, meaning: int, cloze: int) -> str:
    total = reminders + meaning + cloze
    if total == 1 and reminders:
        return "A reminder is waiting."
    if total == 1 and cloze:
        return "A line is missing its word."
    if total == 1:
        return "A quiz is waiting."
    return f"{total} words are waiting."


def morning_send_key(local: datetime) -> str:
    return local.date().isoformat()


def _on_local_day(moment: datetime, local: datetime) -> bool:
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=timezone.utc)
    return moment.astimezone(local.tzinfo).date() == local.date()


# Re-export local helpers so digest code can keep importing from push_policy.
__all__ = [
    "CATCH_UP_HOURS",
    "DEFAULT_MORNING_HOUR",
    "MAX_MORNINGS",
    "already_sent_this_morning",
    "clamp_morning_hour",
    "include_in_morning",
    "is_morning_window",
    "local_date",
    "local_now",
    "morning_body",
    "morning_send_key",
    "mornings_used",
    "next_push_count",
]
