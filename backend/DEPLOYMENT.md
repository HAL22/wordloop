# Wordloop Backend Deployment

Deploy the FastAPI service to **Google Cloud Run** in project `wordloop-497012`.

## Prerequisites

- Google Cloud SDK (`gcloud`) authenticated
- APIs enabled: Cloud Run, Cloud Build, Firestore, Vertex AI, Firebase
- Firebase service account with Firestore, Auth verify, and FCM permissions
- Firestore in Native mode

## Environment variables

Copy `backend/.env.example` and set production values:

| Variable | Description |
|----------|-------------|
| `GCP_PROJECT_ID` | `wordloop-497012` |
| `WORKER_SECRET` | Shared secret for Cloud Scheduler → worker endpoints |
| `VERTEX_AI_LOCATION` | `global` (Gemini Flash is not on the us-central1 publisher endpoint) |
| `VERTEX_AI_MODEL` | e.g. `gemini-3.5-flash` |

Cloud Run uses Application Default Credentials; no JSON key file is required when the service account has the right roles.

## Build and deploy

From `backend/`:

```bash
./deploy.sh
```

The script enables required APIs, deploys to Cloud Run in `us-central1`, and uses testing-sized resources: **0 min instances** (scale to zero), **1 max instance**, **1 vCPU / 512Mi**. Re-run the same command for future deploys.

Overrides:

```bash
ENVIRONMENT=testing AI_PROVIDER=mock ./deploy.sh
```

Assign the Cloud Run service account roles:

- `roles/datastore.user`
- `roles/aiplatform.user`
- Firebase Admin (via custom role or `firebase.admin`)

## Cloud Scheduler (workers)

Use `./schedule.sh`. It creates two hourly HTTP jobs:

- `POST https://<service-url>/api/v1/workers/process-daily` at minute 0
- `POST https://<service-url>/api/v1/workers/process-recovery` at minute 15

The daily job sends one morning note during the person's chosen morning hour, with a short catch-up window. Recovery prepares fragile words and does not send a push.

Header: `X-Worker-Secret: <WORKER_SECRET>`

## Local development

See **`backend/README.md`**. Short version:

```bash
cd backend
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
export GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json
uvicorn app.main:app --reload --port 8000
```

API base: `http://127.0.0.1:8000/api/v1`

In `ENVIRONMENT=development`, `Authorization: Bearer dev:local-user` is accepted. Production still requires a Firebase ID token.
