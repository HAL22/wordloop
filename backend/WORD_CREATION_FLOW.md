# Word creation flow

How the backend handles a new word from the iOS app: fast core content for the UI first, then reminders and quizzes generated asynchronously for later.

## Overview

| Phase | When | Vertex AI call | Returned to app | Stored in Firestore |
|-------|------|----------------|-----------------|---------------------|
| **1 — Core** | Synchronous (same HTTP request) | `generate_word_core` | Definition, pronunciation, part of speech, usage examples | Word document updated |
| **2 — Learning assets** | Background (after HTTP response) | `generate_learning_assets` | Not in create response | Reminders, quizzes, emotional association |

**Endpoint:** `POST /api/v1/words`  
**Auth:** `Authorization: Bearer <Firebase ID token>`

---

## Sequence

```
App                    API                         Vertex AI              Firestore
 │                      │                              │                      │
 │── POST /words ──────►│                              │                      │
 │                      │── create word (pending) ────────────────────────────►│
 │                      │── generate_word_core ─────►│                      │
 │                      │◄─ definition, pronunciation, part of speech, examples ─│
 │                      │── update word (core_ready) ────────────────────────►│
 │◄─ 201 + core JSON ───│                              │                      │
 │                      │                              │                      │
 │  (user reads def)    │── [background] generate_learning_assets ─────────►│
 │                      │◄─ reminders, quizzes ────────│                      │
 │                      │── save reminders + quizzes ──────────────────────►│
 │                      │── update word (assets_ready) ────────────────────►│
 │                      │                              │                      │
 │── GET /words/{id} ──►│ (optional poll)              │                      │
 │◄─ learning_assets_status: ready ─────────────────────────────────────────│
```

---

## Phase 1 — Core content (immediate)

### Request

```http
POST /api/v1/words
Content-Type: application/json
Authorization: Bearer <firebase_id_token>
```

```json
{
  "word": "ephemeral",
  "frequency": "balanced",
  "context": "She enjoyed the ephemeral beauty of cherry blossoms."
}
```

| Field | Required | Values |
|-------|----------|--------|
| `word` | Yes | 1–128 characters |
| `frequency` | No (default `balanced`) | `light`, `balanced`, `intensive` — controls reminder schedule in phase 2 |
| `context` | No | Optional text from what the user was reading |

### Backend steps

1. Upsert user profile (`reminderPreference` from `frequency`).
2. Create word document under `users/{userId}/words/{wordId}` with `generationStatus: pending`.
3. Call Vertex AI (Gemini) with `WORD_CORE_USER_TEMPLATE` → `AIService.generate_word_core()`.
4. Update word with definition, pronunciation, part of speech, and examples.
5. Set `generationStatus: core_ready`, `learningAssetsStatus: pending`.
6. Return `201` response to the client.
7. Enqueue `generate_learning_assets` via FastAPI `BackgroundTasks`.

### Response (what the app shows first)

```json
{
  "id": "abc123",
  "word": "ephemeral",
  "definition": "Lasting for a very short time.",
  "pronunciation": "/ɪˈfemərəl/",
  "part_of_speech": "adjective",
  "example_usage": "The ephemeral mist vanished by noon.",
  "example_usages": [
    "The ephemeral mist vanished by noon.",
    "Social media trends are often ephemeral."
  ],
  "emotional_association": null,
  "state": "new",
  "memory_score": 0.0,
  "generation_status": "core_ready",
  "learning_assets_status": "pending",
  "frequency": "balanced",
  "context": "She enjoyed the ephemeral beauty of cherry blossoms.",
  "created_at": "2026-05-21T12:00:00Z"
}
```

The create response intentionally does **not** include reminders or quizzes. Those are for later surfaces (reviews, notifications, word detail once ready).

### Code references

| Layer | File |
|-------|------|
| Route | `app/api/routes/words.py` — `create_word` |
| Orchestration | `app/services/word_service.py` — `create_word` |
| AI | `app/services/ai_service.py` — `generate_word_core` |
| Prompt | `app/prompts/word_generation.py` — `WORD_CORE_USER_TEMPLATE` |

---

## Phase 2 — Learning assets (background)

Runs after the HTTP response via `BackgroundTasks.add_task(service.generate_learning_assets, user_id, word_id)`.

### Backend steps

1. Load word; skip if missing definition or already `assets_ready`.
2. Call Vertex AI with `WORD_LEARNING_ASSETS_TEMPLATE` → `AIService.generate_learning_assets()` (uses stored definition + optional context).
3. Build scheduled reminders from `frequency` (`ReminderService.build_scheduled_reminders`).
4. Batch-write reminders to `users/{userId}/words/{wordId}/reminders/{reminderId}`.
5. Batch-write quizzes to `users/{userId}/words/{wordId}/quizzes/{quizId}` (initially `unlocked: false`).
6. Update word: `emotionalAssociation`, `generationStatus: assets_ready`, `learningAssetsStatus: ready`, `state: reinforcing`.

On failure: `generationStatus: assets_failed`, `learningAssetsStatus: failed` (logged server-side).

### Generated assets

**Reminders** are one per day, never on the day the word was saved.

| Order | Type | When |
|-------|------|------|
| 1 | `usage` | The saved sentence |
| 2 | `meaning` | The definition, on a later day |
| 3 | `contrast` | A near neighbor. Falls back to pronunciation if contrast text is missing |
| later | `pronunciation`, `emotional`, `imagery` | One each, after the core three, on their own days |

| Frequency | Core days (usage, meaning, contrast) |
|-----------|--------------------------------------|
| `light` | 1, 6, 14 |
| `balanced` | 1, 3, 7 |
| `intensive` | 1, 2, 4 |

**Quizzes** follow the reminder they belong to, and only one meaning quiz is offered per word per day:

- Opening the sentence unlocks `definition` (or legacy `recognition`).
- Opening the meaning reminder unlocks `synonym`.
- Opening the contrast unlocks `antonym`, or `situation` when there is no real opposite.
- `contextual` (missing word) waits until after that ladder, then appears with other saved words.

Today shows the oldest items first, capped at 5 reminders, 3 meaning quizzes, and 3 missing-word lines.

### Code references

| Layer | File |
|-------|------|
| Background trigger | `app/api/routes/words.py` |
| Orchestration | `app/services/word_service.py` — `generate_learning_assets` |
| AI | `app/services/ai_service.py` — `generate_learning_assets` |
| Prompt | `app/prompts/word_generation.py` — `WORD_LEARNING_ASSETS_TEMPLATE` |
| Scheduling | `app/utils/scheduling.py` |

---

## Status fields (client contract)

### `generation_status`

| Value | Meaning |
|-------|---------|
| `pending` | Word record created; core AI not finished yet |
| `core_ready` | Definition / pronunciation / part of speech / examples available |
| `assets_ready` | Reminders and quizzes persisted |
| `assets_failed` | Background asset generation failed; core content still usable |

### `learning_assets_status`

Simpler flag for the app UI:

| Value | Meaning |
|-------|---------|
| `pending` | Phase 2 in progress or not started |
| `ready` | Reminders and quizzes available |
| `failed` | Phase 2 failed; consider retry or support message |

### Recommended client behavior

1. On `POST /words` success with `learning_assets_status: pending` → show definition, pronunciation, part of speech, and `example_usages` immediately.
2. Poll `GET /api/v1/words/{id}` every few seconds until `learning_assets_status` is `ready` or `failed` (or refresh on next app open).
3. Use `GET /api/v1/reviews/today` for due reminders/quizzes once assets are ready.
4. Do not expect reminders/quizzes in the create response.

---

## Firestore layout

```
users/{userId}
  └── words/{wordId}
        ├── word, definition, pronunciation, partOfSpeech, exampleUsage, exampleUsages[]
        ├── generationStatus, learningAssetsStatus, frequency, context, state, memoryScore, ...
        ├── reminders/{reminderId}
        │     └── type, content, scheduledFor, delivered, opened, openedAt
        └── quizzes/{quizId}
              └── type, question, answers, correctAnswer, unlocked, completed, availableAt
```

---

## Related endpoints

| Method | Path | Role in this flow |
|--------|------|-------------------|
| `POST` | `/api/v1/words` | Start flow; return core content |
| `GET` | `/api/v1/words/{id}` | Poll asset readiness; fetch full word |
| `GET` | `/api/v1/reviews/today` | Due reminders/quizzes for the day |
| `POST` | `/api/v1/events` | Track `reminder_opened`, etc.; may unlock quizzes |
| `POST` | `/api/v1/workers/process-daily` | Cron: one morning note for due reminders and quizzes |

---

## Design rationale

- **Perceived speed:** The user sees meaning and examples in one round trip instead of waiting for six reminders and three quizzes.
- **Two Vertex calls:** Smaller, focused prompts improve latency and JSON reliability for phase 1.
- **Single upfront generation:** Reminders and quizzes are still generated once and stored (not regenerated on each review), matching the product spec in `init_prompt.md`.
- **Cloud Run note:** Background tasks run in-process on the same instance. For production at scale, phase 2 can be moved to Cloud Tasks / Pub/Sub if instances scale down before the task completes.
