import unittest
from datetime import datetime, timezone

from app.models.enums import ReminderFrequency, ReminderType
from app.utils.scheduling import (
    build_reminder_schedule,
    local_date,
    local_day_bounds,
    next_local_day_start,
    on_day,
)


class SchedulingTimezoneTests(unittest.TestCase):
    def test_tokyo_morning_is_still_previous_utc_day(self):
        # 08:00 in Tokyo on 21 Dec is 23:00 UTC on 20 Dec.
        moment = datetime(2026, 12, 20, 23, 0, tzinfo=timezone.utc)
        self.assertEqual(local_date(moment, "Asia/Tokyo").isoformat(), "2026-12-21")
        start, end, local = local_day_bounds("Asia/Tokyo", now=moment)
        self.assertEqual(local.hour, 8)
        self.assertEqual(start, datetime(2026, 12, 20, 15, 0, tzinfo=timezone.utc))
        self.assertEqual(end, datetime(2026, 12, 21, 15, 0, tzinfo=timezone.utc))

    def test_reminder_lands_on_local_midnight(self):
        saved = datetime(2026, 12, 20, 10, 0, tzinfo=timezone.utc)  # 19:00 Tokyo
        due = on_day(saved, 1, timezone_name="Asia/Tokyo")
        self.assertEqual(due, datetime(2026, 12, 20, 15, 0, tzinfo=timezone.utc))

    def test_balanced_schedule_uses_local_days(self):
        saved = datetime(2026, 12, 20, 10, 0, tzinfo=timezone.utc)
        schedule = build_reminder_schedule(
            ReminderFrequency.BALANCED,
            start=saved,
            timezone_name="Asia/Tokyo",
        )
        types = [item[0] for item in schedule]
        self.assertEqual(
            types,
            [ReminderType.USAGE, ReminderType.MEANING, ReminderType.CONTRAST],
        )
        self.assertEqual(
            [local_date(when, "Asia/Tokyo").isoformat() for _, when in schedule],
            ["2026-12-21", "2026-12-23", "2026-12-27"],
        )

    def test_next_local_day_start_is_tomorrow_midnight(self):
        moment = datetime(2026, 12, 20, 23, 30, tzinfo=timezone.utc)
        nxt = next_local_day_start("America/Los_Angeles", now=moment)
        # 23:30 UTC is 15:30 in Los Angeles on 20 Dec. Next local midnight is 21 Dec 08:00 UTC.
        self.assertEqual(nxt, datetime(2026, 12, 21, 8, 0, tzinfo=timezone.utc))

    def test_unknown_timezone_falls_back_to_utc(self):
        moment = datetime(2026, 12, 20, 23, 0, tzinfo=timezone.utc)
        self.assertEqual(local_date(moment, "Not/AZone").isoformat(), "2026-12-20")


if __name__ == "__main__":
    unittest.main()
