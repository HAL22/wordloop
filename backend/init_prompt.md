Build a production-ready backend for an iOS vocabulary memory app called “Lex”.

TECH STACK:
- Python
- FastAPI
- Firebase Authentication
- Firestore (NoSQL collections)
- Google Cloud Run
- Vertex AI (Gemini Flash)
- Firebase Cloud Messaging (FCM)
- Cloud Scheduler / cron jobs

ARCHITECTURE STYLE:
- clean architecture
- async-first
- modular services
- mobile-first backend
- event-driven scheduling
- scalable API structure
- production-ready codebase
- typed Python
- Pydantic models
- environment variable configuration
- service layer abstraction
- repository pattern where appropriate

APP CONCEPT:
The iOS app helps users remember words they encounter while reading books, articles, social media, etc.

USER FLOW:
1. User inputs a word.
2. Backend generates:
   - definition
   - pronunciation
   - usage examples
   - reminder assets
   - quiz assets
3. User selects reminder frequency:
   - light
   - balanced
   - intensive
4. Backend schedules reminders and quizzes.
5. User interactions are tracked.
6. Memory score is calculated.
7. If retention is weak, recovery reminders/quizzes are triggered.

IMPORTANT:
The app is NOT a flashcard app.
The UX should feel intelligent and calm.
Backend logic should support adaptive reinforcement.

========================================
PROJECT STRUCTURE
========================================

Create a clean folder structure like:

/app
  /api
  /core
  /services
  /models
  /repositories
  /workers
  /utils
  /schemas
  /middleware
  main.py

Use:
- FastAPI routers
- dependency injection
- async endpoints
- structured logging
- centralized config

========================================
AUTHENTICATION
========================================

Use Firebase Authentication.

Requirements:
- verify Firebase JWT tokens
- authenticated routes
- user extraction middleware/dependency
- secure token validation

Create reusable auth dependency:
get_current_user()

========================================
DATABASE
========================================

Use Firestore collections.

COLLECTIONS:

users
words
reminders
quizzes
quiz_attempts
events

========================================
FIRESTORE DATA MODELS
========================================

users/{userId}
{
  displayName,
  createdAt,
  reminderPreference,
  timezone
}

users/{userId}/words/{wordId}
{
  word,
  definition,
  pronunciation,
  exampleUsage,
  state,
  memoryScore,
  createdAt,
  lastReviewedAt
}

users/{userId}/words/{wordId}/reminders/{reminderId}
{
  type,
  content,
  scheduledFor,
  delivered,
  opened,
  openedAt
}

users/{userId}/words/{wordId}/quizzes/{quizId}
{
  type,
  question,
  answers,
  correctAnswer,
  availableAt,
  completed
}

users/{userId}/quizAttempts/{attemptId}
{
  wordId,
  quizId,
  correct,
  responseTime,
  confidence,
  createdAt
}

users/{userId}/events/{eventId}
{
  type,
  timestamp,
  metadata
}

========================================
WORD CREATION FLOW
========================================

Create endpoint:

POST /words

Input:
{
  "word": "ephemeral",
  "frequency": "balanced",
  "context": "optional"
}

Backend flow:
1. Save initial word document.
2. Call AI generation service.
3. Generate:
   - concise definition
   - pronunciation
   - usage example
   - emotional association
   - reminder assets
   - quiz assets
4. Save all generated assets.
5. Create reminder schedule.
6. Create quiz schedule.
7. Return generated content to app.

========================================
AI GENERATION SERVICE
========================================

Create dedicated AI service abstraction.

Support:
1. Vertex AI Gemini Flash
2. Future on-device fallback compatibility

Create structured prompts for:
- definitions
- reminders
- quizzes

Generate:
- meaning reminder
- pronunciation reminder
- usage reminder
- emotional association reminder
- imagery reminder
- contrast reminder

Generate quizzes:
1. Recognition quiz
2. Contextual quiz
3. Active recall quiz

IMPORTANT:
Generate ALL reminder and quiz assets upfront.
Do not regenerate repeatedly.

Use structured JSON outputs.

========================================
REMINDER SCHEDULING
========================================

Reminder frequencies:

LIGHT:
- 3 reminders over 10 days

BALANCED:
- 3 reminders over 6 days

INTENSIVE:
- 3 reminders over 3 days

Create scheduling utility.

Store scheduled reminder timestamps in Firestore.

========================================
QUIZ UNLOCK LOGIC
========================================

Quizzes unlock ONLY IF:
- user has opened all required reminders
OR
- engagement threshold reached

Do NOT unlock purely based on time.

========================================
PUSH NOTIFICATIONS
========================================

Use Firebase Cloud Messaging.

Create notification service:
- send reminder notification
- send quiz notification
- send recovery notification

Notifications should contain:
- lightweight preview text
- deep link data

Do NOT send full learning content in notifications.

========================================
SCHEDULER / CRON JOBS
========================================

Use Cloud Scheduler.

Create worker endpoints:

POST /workers/process-reminders
POST /workers/process-quizzes
POST /workers/process-recovery

Workers should:
- query Firestore
- find due reminders/quizzes
- send notifications
- mark delivered

========================================
EVENT TRACKING
========================================

Track:
- reminder_opened
- reminder_completed
- quiz_started
- quiz_completed
- quiz_failed
- quiz_passed

Create event ingestion endpoint:
POST /events

========================================
MEMORY SCORING SYSTEM
========================================

Create adaptive memory scoring engine.

Inputs:
- quiz accuracy
- response speed
- confidence
- reminder engagement

Example:
score =
  accuracy * 0.5 +
  confidence * 0.2 +
  response_speed * 0.2 +
  engagement * 0.1

Classify:
- new
- reinforcing
- validating
- stable
- fragile
- recovery

========================================
RECOVERY SYSTEM
========================================

If score below threshold:
- trigger recovery reminders
- trigger recovery quiz

Recovery should:
- generate one contextual reminder
- generate one emotional reminder
- generate one active recall quiz

========================================
API ENDPOINTS
========================================

Implement:

POST /words
GET /words
GET /words/{id}

POST /events

GET /reviews/today

POST /quizzes/{id}/submit

GET /insights

POST /workers/process-reminders
POST /workers/process-quizzes
POST /workers/process-recovery

========================================
CODE QUALITY
========================================

Requirements:
- fully typed Python
- async/await everywhere appropriate
- reusable services
- clean separation of concerns
- production-ready structure
- logging
- error handling
- retry logic for AI calls
- retry logic for notifications
- Firestore abstraction layer
- environment configs
- Docker support

========================================
DEPLOYMENT
========================================

Deployable to Google Cloud Run.

Include:
- Dockerfile
- requirements.txt
- env configuration
- startup commands

========================================
OUTPUT
========================================

Generate:
1. Full backend architecture
2. Folder structure
3. FastAPI app setup
4. Firestore integration
5. Firebase auth integration
6. Vertex AI integration
7. Scheduling system
8. Notification system
9. Worker endpoints
10. Memory scoring engine
11. Example prompts
12. Production-ready code
13. Docker configuration
14. Deployment instructions