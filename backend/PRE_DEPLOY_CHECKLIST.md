# Pre-deploy checklist — APIs & services

Project: **`wordloop-497012`** (number `617514678877`)  
Bundle: **`com.falteinstudio.wordloop`**

Use this before first Cloud Run deploy. Firebase projects often enable some APIs automatically; verify each item below.

---

## 1. GCP APIs to enable

These map directly to what the backend uses (`requirements.txt` + workers).

| API | Service name | Why you need it |
|-----|----------------|-----------------|
| **Cloud Run Admin** | `run.googleapis.com` | Host the FastAPI app |
| **Cloud Build** | `cloudbuild.googleapis.com` | `gcloud builds submit` for Docker images |
| **Artifact Registry** | `artifactregistry.googleapis.com` | Recommended image registry (or use legacy GCR below) |
| **Container Registry** | `containerregistry.googleapis.com` | Only if you keep `gcr.io/wordloop-497012/...` in `DEPLOYMENT.md` |
| **Cloud Firestore** | `firestore.googleapis.com` | All app data (users, words, reminders, quizzes, events) |
| **Vertex AI** | `aiplatform.googleapis.com` | Gemini (`generate_word_core`, `generate_learning_assets`) |
| **Cloud Scheduler** | `cloudscheduler.googleapis.com` | Cron HTTP jobs → `/workers/process-*` |
| **Identity Toolkit** | `identitytoolkit.googleapis.com` | Firebase Auth ID token verification |
| **Firebase Management** | `firebase.googleapis.com` | Firebase ↔ GCP project linkage |
| **FCM / Firebase Installations** | Often enabled with Firebase | Push notifications via `firebase_admin.messaging` |

**Enable in one shot** (run with billing enabled on the project):

```bash
gcloud config set project wordloop-497012

gcloud services enable \
  run.googleapis.com \
  cloudbuild.googleapis.com \
  artifactregistry.googleapis.com \
  firestore.googleapis.com \
  aiplatform.googleapis.com \
  cloudscheduler.googleapis.com \
  identitytoolkit.googleapis.com \
  firebase.googleapis.com \
  --project=wordloop-497012
```

If you deploy with `gcr.io/...` as in `DEPLOYMENT.md`, also enable:

```bash
gcloud services enable containerregistry.googleapis.com --project=wordloop-497012
```

**Check what’s already enabled:**

```bash
gcloud services list --enabled --project=wordloop-497012 \
  --filter="name:(run.googleapis.com OR firestore.googleapis.com OR aiplatform.googleapis.com OR cloudscheduler.googleapis.com)"
```

---

## 2. Firebase console (products, not just APIs)

| Product | Action |
|---------|--------|
| **Authentication** | Enable at least one sign-in method the iOS app uses (Apple, Email, etc.) |
| **Firestore Database** | Create database if missing — **Native mode**, pick region (prefer same as Cloud Run, e.g. `us-central1`) |
| **Cloud Messaging** | Enabled by default with iOS app; ensure APNs key/cert configured in Firebase for production pushes |

The iOS config in `conf/GoogleService-Info.plist` already points at this project (`PROJECT_ID`, `GCM_SENDER_ID`).

**No separate “Firestore API” in Firebase UI** — it’s the GCP Firestore API above once the database exists.

---

## 3. Vertex AI (model + region)

The backend defaults:

- Region: `us-central1` (`VERTEX_AI_LOCATION`)
- Model: `gemini-2.0-flash-001` (`VERTEX_AI_MODEL`)

In [Vertex AI Model Garden](https://console.cloud.google.com/vertex-ai/model-garden?project=wordloop-497012):

1. Confirm **Gemini 2.0 Flash** (or your chosen model) is available in `us-central1`.
2. If the deploy region differs, set `VERTEX_AI_LOCATION` to match where the model is offered.

Billing must be active; Vertex calls are metered.

---

## 4. IAM — Cloud Run runtime service account

Cloud Run runs as a service account (default: `PROJECT_NUMBER-compute@developer.gserviceaccount.com` or a custom SA).

Grant these **roles** on project `wordloop-497012`:

| Role | Purpose |
|------|---------|
| `roles/datastore.user` | Firestore read/write |
| `roles/aiplatform.user` | Vertex AI generateContent |
| `roles/firebase.admin` | Firebase Auth verify + FCM send (simplest for `firebase-admin`) |

**Example** (replace `SA_EMAIL` with your Cloud Run service account):

```bash
SA_EMAIL="wordloop-497012@appspot.gserviceaccount.com"  # or your custom Run SA

for ROLE in roles/datastore.user roles/aiplatform.user roles/firebase.admin; do
  gcloud projects add-iam-policy-binding wordloop-497012 \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="${ROLE}"
done
```

**Tighter alternative** (more work): custom role with only `firebaseauth.users.get`, FCM send, and Firestore — `firebase.admin` is fine for an early deploy.

**Local dev:** download a service account JSON with the same roles and set `GOOGLE_APPLICATION_CREDENTIALS`.

---

## 5. Cloud Scheduler (cron → workers)

After Cloud Run is deployed and you have the service URL:

| Job | Target | Schedule (example) |
|-----|--------|---------------------|
| `process-reminders` | `POST /api/v1/workers/process-reminders` | `*/15 * * * *` |
| `process-quizzes` | `POST /api/v1/workers/process-quizzes` | `*/15 * * * *` |
| `process-recovery` | `POST /api/v1/workers/process-recovery` | `0 * * * *` |

Each request needs header:

```http
X-Worker-Secret: <same as WORKER_SECRET env on Cloud Run>
```

Scheduler’s service account needs **`roles/run.invoker`** on the Cloud Run service (if the service is not public). Your `DEPLOYMENT.md` uses `--allow-unauthenticated`, so invoker may not be required for workers — still protect with `WORKER_SECRET`.

---

## 6. Cloud Build permissions (one-time)

Cloud Build’s service account needs permission to push images and deploy Run:

- `roles/run.admin` and `roles/iam.serviceAccountUser` on the deployer account, **or**
- use [Cloud Build default SA permissions](https://cloud.google.com/build/docs/deploying-builds/deploy-cloud-run) for the project.

If `gcloud builds submit` fails with permission errors, grant the Cloud Build SA access to Artifact Registry / GCR and Cloud Run.

---

## 7. Environment variables on Cloud Run

| Variable | Example |
|----------|---------|
| `GCP_PROJECT_ID` | `wordloop-497012` |
| `ENVIRONMENT` | `production` |
| `WORKER_SECRET` | Strong random string |
| `VERTEX_AI_LOCATION` | `us-central1` |
| `VERTEX_AI_MODEL` | `gemini-2.0-flash-001` |
| `API_PREFIX` | `/api/v1` |

No API keys in env for Firebase/Vertex when using ADC on Cloud Run.

---

## 8. What the backend calls (quick map)

```
iOS app
  └─ Firebase Auth ─────────► identitytoolkit (ID tokens)
  └─ POST /api/v1/* ────────► Cloud Run
        ├─ firebase_admin.auth.verify_id_token
        ├─ Firestore AsyncClient ──► firestore.googleapis.com
        ├─ vertexai GenerativeModel ► aiplatform.googleapis.com
        └─ firebase_admin.messaging ► FCM

Cloud Scheduler (cron)
  └─ POST /api/v1/workers/* ─► Cloud Run (same APIs + FCM)
```

---

## 9. Pre-flight verification (optional commands)

```bash
# Firestore exists
gcloud firestore databases list --project=wordloop-497012

# Vertex in region
gcloud ai models list --region=us-central1 --project=wordloop-497012 2>/dev/null | head

# Auth API
gcloud services list --enabled --project=wordloop-497012 \
  --filter="name:identitytoolkit.googleapis.com"
```

---

## 10. Not required for v1 (future scale)

| Service | When |
|---------|------|
| **Cloud Tasks / Pub/Sub** | Move phase-2 word assets off in-process `BackgroundTasks` |
| **Secret Manager** | Store `WORKER_SECRET` instead of plain env |
| **Cloud Logging / Monitoring** | Operational dashboards (auto with Run) |

---

## Minimum “ready to deploy” summary

- [ ] Billing enabled on `wordloop-497012`
- [ ] APIs enabled (section 1)
- [ ] Firestore Native DB created (section 2)
- [ ] Firebase Authentication enabled (section 2)
- [ ] Vertex AI + model available in `us-central1` (section 3)
- [ ] Cloud Run SA has Firestore + Vertex + Firebase Admin (section 4)
- [ ] `WORKER_SECRET` set for Run + Scheduler (sections 5–7)
- [ ] APNs configured in Firebase for iOS pushes (section 2)

Then follow `DEPLOYMENT.md` for build and deploy.
