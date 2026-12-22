import unittest
from types import SimpleNamespace

from app.core.config import Settings
from app.models.enums import WordState
from app.services.memory_scoring import MemoryScoringService


class MemoryScoringTests(unittest.TestCase):
    def setUp(self):
        self.scoring = MemoryScoringService(Settings())

    def test_score_uses_accuracy_and_engagement_only(self):
        careful = self.scoring.compute_score(
            accuracy=1.0,
            confidence=0.1,
            response_speed=0.0,
            engagement=1.0,
        )
        guessed = self.scoring.compute_score(
            accuracy=1.0,
            confidence=1.0,
            response_speed=1.0,
            engagement=1.0,
        )
        self.assertEqual(careful, 1.0)
        self.assertEqual(guessed, 1.0)

        miss = self.scoring.compute_score(
            accuracy=0.0,
            confidence=1.0,
            response_speed=1.0,
            engagement=0.0,
        )
        self.assertEqual(miss, 0.0)

    def test_blend_from_recent_attempts(self):
        attempts = [
            SimpleNamespace(correct=False),
            SimpleNamespace(correct=True),
            SimpleNamespace(correct=True),
        ]
        score = self.scoring.blend_from_attempts(attempts, engagement=1.0)
        # 2/3 accuracy * 0.9 + 1.0 engagement * 0.1
        self.assertEqual(score, 0.7)

    def test_wrong_answers_can_drop_below_follow_up_threshold(self):
        attempts = [SimpleNamespace(correct=False)]
        score = self.scoring.blend_from_attempts(attempts, engagement=0.5)
        self.assertLess(score, 0.70)

    def test_new_word_without_attempts_scores_zero(self):
        self.assertEqual(self.scoring.blend_from_attempts([], engagement=0.0), 0.0)
        self.assertEqual(
            self.scoring.classify_state(0.0, WordState.NEW),
            WordState.RECOVERY,
        )


if __name__ == "__main__":
    unittest.main()
