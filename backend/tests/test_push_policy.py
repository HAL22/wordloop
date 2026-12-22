import unittest
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

from app.services.push_policy import (
    already_sent_this_morning,
    clamp_morning_hour,
    include_in_morning,
    is_morning_window,
    morning_body,
    morning_send_key,
    next_push_count,
)


TOKYO = ZoneInfo("Asia/Tokyo")


class PushPolicyTests(unittest.TestCase):
    def test_morning_window_includes_chosen_hour_and_catch_up(self):
        eight = datetime(2026, 12, 21, 8, 0, tzinfo=TOKYO)
        ten = datetime(2026, 12, 21, 10, 59, tzinfo=TOKYO)
        eleven = datetime(2026, 12, 21, 11, 0, tzinfo=TOKYO)
        self.assertTrue(is_morning_window(eight, 8))
        self.assertTrue(is_morning_window(ten, 8))
        self.assertFalse(is_morning_window(eleven, 8))

    def test_custom_hour_shifts_the_window(self):
        local = datetime(2026, 12, 21, 7, 0, tzinfo=TOKYO)
        self.assertTrue(is_morning_window(local, 7))
        self.assertFalse(is_morning_window(local, 8))

    def test_hour_is_clamped_to_morning(self):
        self.assertEqual(clamp_morning_hour(None), 8)
        self.assertEqual(clamp_morning_hour(3), 6)
        self.assertEqual(clamp_morning_hour(18), 11)

    def test_three_morning_cap(self):
        local = datetime(2026, 12, 21, 8, 0, tzinfo=TOKYO)
        self.assertTrue(
            include_in_morning(
                finished=False,
                already_sent=True,
                push_count=2,
                last_pushed_at=datetime(2026, 12, 20, 0, 0, tzinfo=timezone.utc),
                local=local,
            )
        )
        self.assertFalse(
            include_in_morning(
                finished=False,
                already_sent=True,
                push_count=3,
                last_pushed_at=datetime(2026, 12, 20, 0, 0, tzinfo=timezone.utc),
                local=local,
            )
        )

    def test_same_local_day_is_not_included_twice(self):
        local = datetime(2026, 12, 21, 9, 0, tzinfo=TOKYO)
        pushed = datetime(2026, 12, 20, 23, 5, tzinfo=timezone.utc)  # 08:05 Tokyo
        self.assertFalse(
            include_in_morning(
                finished=False,
                already_sent=True,
                push_count=1,
                last_pushed_at=pushed,
                local=local,
            )
        )
        self.assertTrue(already_sent_this_morning(pushed, local))

    def test_legacy_delivered_counts_as_one_morning(self):
        self.assertEqual(next_push_count(push_count=0, already_sent=True), 2)
        self.assertEqual(next_push_count(push_count=0, already_sent=False), 1)

    def test_send_key_is_the_local_date(self):
        local = datetime(2026, 12, 21, 8, 0, tzinfo=TOKYO)
        self.assertEqual(morning_send_key(local), "2026-12-21")

    def test_copy_stays_generic(self):
        self.assertEqual(morning_body(reminders=1, meaning=0, cloze=0), "A reminder is waiting.")
        self.assertEqual(morning_body(reminders=0, meaning=1, cloze=0), "A quiz is waiting.")
        self.assertEqual(morning_body(reminders=0, meaning=0, cloze=1), "A line is missing its word.")
        self.assertEqual(morning_body(reminders=2, meaning=1, cloze=0), "3 words are waiting.")


if __name__ == "__main__":
    unittest.main()
