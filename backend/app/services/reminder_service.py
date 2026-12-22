from datetime import datetime

from app.models.enums import ReminderFrequency, ReminderType
from app.repositories.reminder_repository import ReminderRepository
from app.repositories.word_repository import WordRepository
from app.utils.scheduling import build_reminder_schedule, later_reminder_schedule


class ReminderService:
    def __init__(
        self,
        reminder_repo: ReminderRepository,
        word_repo: WordRepository,
    ) -> None:
        self._reminder_repo = reminder_repo
        self._word_repo = word_repo

    def build_scheduled_reminders(
        self,
        frequency: ReminderFrequency,
        reminder_contents: dict[str, str],
        *,
        start: datetime | None = None,
        timezone_name: str | None = "UTC",
    ) -> list[dict]:
        schedule = build_reminder_schedule(frequency, start=start, timezone_name=timezone_name)
        payloads: list[dict] = []
        for reminder_type, scheduled_for in schedule:
            content = _content_for(reminder_type, reminder_contents)
            if not content:
                continue
            payloads.append(
                {
                    "type": reminder_type.value,
                    "content": content,
                    "scheduled_for": scheduled_for,
                }
            )
        for reminder_type, scheduled_for in later_reminder_schedule(
            frequency, start=start, timezone_name=timezone_name
        ):
            content = reminder_contents.get(reminder_type.value, "").strip()
            if not content:
                continue
            payloads.append(
                {
                    "type": reminder_type.value,
                    "content": content,
                    "scheduled_for": scheduled_for,
                }
            )
        return payloads


def _content_for(reminder_type: ReminderType, reminder_contents: dict[str, str]) -> str:
    content = reminder_contents.get(reminder_type.value, "").strip()
    if content:
        return content
    if reminder_type == ReminderType.CONTRAST:
        return reminder_contents.get(ReminderType.MEANING.value, "").strip()
    return ""
