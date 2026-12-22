import unittest
from datetime import datetime, timezone
from types import SimpleNamespace

from app.models.enums import QuizType
from app.services.quiz_lanes import cloze_is_due


class ClozeDueTests(unittest.TestCase):
    def test_cloze_waits_until_the_next_local_day(self):
        quiz = SimpleNamespace(
            completed=False,
            type=QuizType.CONTEXTUAL,
            available_at=datetime(2026, 12, 20, 15, 0, tzinfo=timezone.utc),
        )
        opened = SimpleNamespace(
            opened=True,
            opened_at=datetime(2026, 12, 20, 23, 30, tzinfo=timezone.utc),  # 08:30 Tokyo, 21 Dec
        )
        same_local_morning = datetime(2026, 12, 21, 1, 0, tzinfo=timezone.utc)  # 10:00 Tokyo
        next_local_morning = datetime(2026, 12, 21, 23, 0, tzinfo=timezone.utc)  # 08:00 Tokyo, 22 Dec
        self.assertFalse(
            cloze_is_due(quiz, [opened], same_local_morning, timezone_name="Asia/Tokyo")
        )
        self.assertTrue(
            cloze_is_due(quiz, [opened], next_local_morning, timezone_name="Asia/Tokyo")
        )


if __name__ == "__main__":
    unittest.main()
