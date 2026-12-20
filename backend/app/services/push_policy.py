from datetime import datetime, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

# One note at 8:00 in the person's timezone. The job runs every hour and only
# sends during that hour. Three mornings, then the phone stays quiet.
MORNING_HOUR = 8
MAX_MORNINGS = 3


def local_now(timezone_name: str) -> datetime:
    try:
        zone = ZoneInfo(timezone_name or "UTC")
    except ZoneInfoNotFoundError:
        zone = ZoneInfo("UTC")
    return datetime.now(zone)


def is_morning_hour(local: datetime) -> bool:
    return local.hour == MORNING_HOUR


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


def _on_local_day(moment: datetime, local: datetime) -> bool:
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=timezone.utc)
    return moment.astimezone(local.tzinfo).date() == local.date()
