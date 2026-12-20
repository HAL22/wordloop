# Wordloop API (local MVP)

FastAPI backend for Lex. Run this on your Mac, then point the iOS simulator at `http://127.0.0.1:8000`.

## 1. Python env

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
```

## 2. Credentials

Firestore (and Vertex, unless you mock AI) need Google Application Default Credentials:

```bash
export GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json
```

The service account needs **Firestore** (`roles/datastore.user`). For real definitions it also needs **Vertex AI** (`roles/aiplatform.user`).

If you only want to test the iOS loop without Vertex:

```bash
# in backend/.env
AI_PROVIDER=mock
ENVIRONMENT=development
```

Mock mode still writes to Firestore.

## Firebase / Firestore

Project **`wordloop-497012`**, Native Firestore in **`us-central1`**.

```
users/{userId}                         # profile (seeded: local-user)
  words/{wordId}                       # saved words
    reminders/{reminderId}
    quizzes/{quizId}
  events/{eventId}
  quizAttempts/{attemptId}
```

Rules deny direct client access (the API uses the Admin SDK). Indexes and rules live in the repo root (`firestore.rules`, `firestore.indexes.json`).

```bash
# re-seed the local-dev user
cd backend && .venv/bin/python scripts/seed_firestore.py

# redeploy rules/indexes
firebase deploy --only firestore --project wordloop-497012
```

Firebase Auth (email / anonymous) is not required for local `Bearer dev:local-user` testing. To enable it in the console: [Authentication](https://console.firebase.google.com/project/wordloop-497012/authentication) → Get started.

## 3. Start the server

```bash
cd backend
source .venv/bin/activate
uvicorn app.main:app --reload --port 8000
```

Check: [http://127.0.0.1:8000/health](http://127.0.0.1:8000/health)

## 4. Auth (local)

In `ENVIRONMENT=development`, any `Authorization: Bearer dev:<uid>` is accepted. The iOS debug build sends `Bearer dev:local-user`.

```bash
curl -s http://127.0.0.1:8000/api/v1/words \
  -H "Authorization: Bearer dev:local-user"
```

Save a word from a phrase:

```bash
curl -s -X POST http://127.0.0.1:8000/api/v1/words \
  -H "Authorization: Bearer dev:local-user" \
  -H "Content-Type: application/json" \
  -d '{
    "word": "ephemeral",
    "frequency": "balanced",
    "phrase": "She enjoyed the ephemeral beauty of cherry blossoms."
  }'
```

Then open the app: Home should show a usage reminder for that sentence. Continue the reminder to unlock quizzes.

## 5. iOS simulator

1. `cd frontend && xcodegen generate`
2. Open `Lex.xcodeproj`, run on a simulator.
3. Debug builds already use `http://127.0.0.1:8000/api/v1`.

On a physical iPhone, set `LEX_API_BASE_URL` to your Mac’s LAN address, e.g. `http://192.168.1.10:8000/api/v1`.
