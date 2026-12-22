"""Create the Firestore documents Lex needs for local (and first) use.

Layout:

  users/{userId}
    words/{wordId}
      reminders/{reminderId}
      quizzes/{quizId}
    events/{eventId}
    quizAttempts/{attemptId}

Collections appear when their first document is written. This seeds the
local-dev user and a schema marker so the tree is visible in the console.
"""

from __future__ import annotations

from datetime import datetime, timezone

from google.cloud import firestore

PROJECT_ID = "wordloop-497012"
LOCAL_USER_ID = "local-user"


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def seed() -> None:
    client = firestore.Client(project=PROJECT_ID)
    now = utcnow()

    schema_ref = client.collection("users").document("_schema")
    schema_ref.set(
        {
            "purpose": "Lex collection map",
            "layout": {
                "users": "user profile",
                "users/{id}/words": "saved words",
                "users/{id}/words/{id}/reminders": "scheduled reminders",
                "users/{id}/words/{id}/quizzes": "recall tests",
                "users/{id}/events": "engagement events",
                "users/{id}/quizAttempts": "quiz answers",
                "users/{id}/onboarding/state": "latest first-run stage and whether it finished",
                "users/{id}/onboardingStages": "one document per stage, including skips",
                "users/{id}/onboardingEvents": "entered, skipped, and completed, in order",
                "lexicon/{word}": "shared generated definition, pronunciation, part of speech, reminders, and quizzes",
            },
            "updatedAt": now,
        },
        merge=True,
    )

    user_ref = client.collection("users").document(LOCAL_USER_ID)
    user_ref.set(
        {
            "displayName": "Local",
            "reminderPreference": "balanced",
            "timezone": "UTC",
            "createdAt": now,
            "updatedAt": now,
        },
        merge=True,
    )

    print(f"Seeded users/_schema and users/{LOCAL_USER_ID} in {PROJECT_ID}")
    print("Subcollections (words, reminders, quizzes, events, quizAttempts)")
    print("are created automatically when you save a word from the app.")


if __name__ == "__main__":
    seed()
