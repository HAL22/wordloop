import unittest
from datetime import date, datetime, timezone

from app.models.domain import WordDocument
from app.models.enums import WordState
from app.services.insights_service import week_start_utc, words_kept_by_day


def _word(created_at: datetime | None) -> WordDocument:
    return WordDocument(
        id="w1",
        word="liminal",
        state=WordState.NEW,
        created_at=created_at,
    )


class InsightsWeekTests(unittest.TestCase):
    def test_week_start_is_six_local_days_before_today(self):
        now = datetime(2026, 12, 20, 15, 0, tzinfo=timezone.utc)
        start = week_start_utc("UTC", now=now)
        self.assertEqual(start, datetime(2026, 12, 14, 0, 0, tzinfo=timezone.utc))

    def test_week_start_uses_the_profile_timezone(self):
        now = datetime(2026, 12, 20, 1, 0, tzinfo=timezone.utc)
        start = week_start_utc("America/Los_Angeles", now=now)
        self.assertEqual(start, datetime(2026, 12, 13, 8, 0, tzinfo=timezone.utc))

    def test_words_kept_by_day_fills_seven_local_days(self):
        words = [
            _word(datetime(2026, 12, 20, 8, 0, tzinfo=timezone.utc)),
            _word(datetime(2026, 12, 18, 22, 0, tzinfo=timezone.utc)),
            _word(datetime(2026, 12, 10, 8, 0, tzinfo=timezone.utc)),
            _word(None),
        ]
        series = words_kept_by_day(words, "UTC", date(2026, 12, 20))
        self.assertEqual(
            [(row.date, row.count) for row in series],
            [
                ("2026-12-14", 0),
                ("2026-12-15", 0),
                ("2026-12-16", 0),
                ("2026-12-17", 0),
                ("2026-12-18", 1),
                ("2026-12-19", 0),
                ("2026-12-20", 1),
            ],
        )

    def test_words_kept_by_day_buckets_in_local_time(self):
        words = [_word(datetime(2026, 12, 20, 1, 0, tzinfo=timezone.utc))]
        series = words_kept_by_day(words, "America/Los_Angeles", date(2026, 12, 19))
        counts = {row.date: row.count for row in series}
        self.assertEqual(series[0].date, "2026-12-13")
        self.assertEqual(series[-1].date, "2026-12-19")
        self.assertEqual(counts["2026-12-19"], 1)
        self.assertNotIn("2026-12-20", counts)
