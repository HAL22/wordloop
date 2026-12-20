#!/usr/bin/env bash
# Deploy Lex API to Cloud Run (one warm instance, one instance max).
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-wordloop-497012}"
REGION="${REGION:-us-central1}"
SERVICE="${SERVICE:-wordloop-api}"
ENVIRONMENT="${ENVIRONMENT:-production}"
AI_PROVIDER="${AI_PROVIDER:-vertex}"
VERTEX_AI_LOCATION="${VERTEX_AI_LOCATION:-global}"
VERTEX_AI_MODEL="${VERTEX_AI_MODEL:-gemini-3.5-flash}"
MEMORY="${MEMORY:-512Mi}"
CPU="${CPU:-1}"
MAX_INSTANCES="${MAX_INSTANCES:-1}"
MIN_INSTANCES="${MIN_INSTANCES:-1}"
TIMEOUT="${TIMEOUT:-300}"
CONCURRENCY="${CONCURRENCY:-20}"

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

if ! command -v gcloud >/dev/null 2>&1; then
  echo "gcloud is not installed. Install the Google Cloud SDK and retry." >&2
  exit 1
fi

ACCOUNT="$(gcloud auth list --filter=status:ACTIVE --format='value(account)' | head -n 1 || true)"
if [[ -z "${ACCOUNT}" ]]; then
  echo "No active gcloud account. Run: gcloud auth login" >&2
  exit 1
fi

echo "Project     ${PROJECT_ID}"
echo "Region      ${REGION}"
echo "Service     ${SERVICE}"
echo "Account     ${ACCOUNT}"
echo "Resources   ${CPU} vCPU / ${MEMORY} / min=${MIN_INSTANCES} / max=${MAX_INSTANCES}"
echo

echo "Enabling APIs (idempotent)…"
gcloud services enable \
  run.googleapis.com \
  cloudbuild.googleapis.com \
  artifactregistry.googleapis.com \
  firestore.googleapis.com \
  aiplatform.googleapis.com \
  identitytoolkit.googleapis.com \
  firebase.googleapis.com \
  --project="${PROJECT_ID}" \
  --quiet

existing_secret() {
  gcloud run services describe "${SERVICE}" \
    --region="${REGION}" \
    --project="${PROJECT_ID}" \
    --format=json 2>/dev/null \
    | python3 -c "
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    raise SystemExit(0)
envs = data.get('spec', {}).get('template', {}).get('spec', {}).get('containers', [{}])[0].get('env') or []
print(next((e.get('value', '') for e in envs if e.get('name') == 'WORKER_SECRET'), ''))
"
}

if [[ -z "${WORKER_SECRET:-}" ]]; then
  WORKER_SECRET="$(existing_secret || true)"
fi
if [[ -z "${WORKER_SECRET:-}" ]]; then
  WORKER_SECRET="$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
  echo "Generated a new WORKER_SECRET (save this for Cloud Scheduler):"
  echo "  ${WORKER_SECRET}"
fi

PROJECT_NUMBER="$(gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)')"
RUNTIME_SA="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"

echo "Granting runtime service account access to Firestore, Vertex, and Firebase…"
for ROLE in roles/datastore.user roles/aiplatform.user roles/firebase.admin; do
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${RUNTIME_SA}" \
    --role="${ROLE}" \
    --quiet \
    >/dev/null || echo "Warning: could not grant ${ROLE} to ${RUNTIME_SA}"
done

deploy() {
  gcloud run deploy "${SERVICE}" \
    --source="${ROOT}" \
    --region="${REGION}" \
    --project="${PROJECT_ID}" \
    --platform=managed \
    --allow-unauthenticated \
    --service-account="${RUNTIME_SA}" \
    --min-instances="${MIN_INSTANCES}" \
    --max-instances="${MAX_INSTANCES}" \
    --cpu="${CPU}" \
    --memory="${MEMORY}" \
    --concurrency="${CONCURRENCY}" \
    --timeout="${TIMEOUT}" \
    --cpu-throttling \
    --execution-environment=gen2 \
    --set-env-vars="GCP_PROJECT_ID=${PROJECT_ID},ENVIRONMENT=${ENVIRONMENT},AI_PROVIDER=${AI_PROVIDER},VERTEX_AI_LOCATION=${VERTEX_AI_LOCATION},VERTEX_AI_MODEL=${VERTEX_AI_MODEL},WORKER_SECRET=${WORKER_SECRET},API_PREFIX=/api/v1" \
    "$@"
}

echo "Building and deploying ${SERVICE}…"
if ! deploy --no-cpu-boost --quiet; then
  echo "Retrying without --no-cpu-boost…"
  deploy --quiet
fi

URL="$(
  gcloud run services describe "${SERVICE}" \
    --region="${REGION}" \
    --project="${PROJECT_ID}" \
    --format='value(status.url)'
)"

echo
echo "Deployed ${SERVICE}"
echo "  URL     ${URL}"
echo "  Health  ${URL}/health"
echo "  API     ${URL}/api/v1"
echo
echo "Min instances is ${MIN_INSTANCES}, so one instance stays warm."
echo "Point the iOS debug app at ${URL}/api/v1 when you want to leave localhost."
echo "Hourly workers: ./schedule.sh"
echo
curl -fsS "${URL}/health" && echo
