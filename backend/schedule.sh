#!/usr/bin/env bash
# Turn on Cloud Scheduler and point it at the deployed Lex API.
# Hourly job sends one note at 08:00 in each user's timezone, for up to three mornings.
# Hourly recovery job prepares fragile words. It does not send a push.
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-wordloop-497012}"
REGION="${REGION:-us-central1}"
SERVICE="${SERVICE:-wordloop-api}"
TIME_ZONE="${TIME_ZONE:-UTC}"

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

if ! command -v gcloud >/dev/null 2>&1; then
  echo "gcloud is not installed. Install the Google Cloud SDK and retry." >&2
  exit 1
fi

echo "Enabling Cloud Scheduler…"
gcloud services enable cloudscheduler.googleapis.com appengine.googleapis.com \
  --project="${PROJECT_ID}" \
  --quiet

URL="$(
  gcloud run services describe "${SERVICE}" \
    --region="${REGION}" \
    --project="${PROJECT_ID}" \
    --format='value(status.url)'
)"
if [[ -z "${URL}" ]]; then
  echo "Cloud Run service ${SERVICE} was not found. Run ./deploy.sh first." >&2
  exit 1
fi

WORKER_SECRET="$(
  gcloud run services describe "${SERVICE}" \
    --region="${REGION}" \
    --project="${PROJECT_ID}" \
    --format=json \
    | python3 -c "
import json, sys
data = json.load(sys.stdin)
envs = data.get('spec', {}).get('template', {}).get('spec', {}).get('containers', [{}])[0].get('env') or []
print(next((e.get('value', '') for e in envs if e.get('name') == 'WORKER_SECRET'), ''))
"
)"
if [[ -z "${WORKER_SECRET}" ]]; then
  echo "WORKER_SECRET is missing on ${SERVICE}. Run ./deploy.sh first." >&2
  exit 1
fi

upsert_job() {
  local name="$1"
  local path="$2"
  local schedule="$3"
  local uri="${URL}${path}"
  local common=(
    --location="${REGION}"
    --project="${PROJECT_ID}"
    --schedule="${schedule}"
    --time-zone="${TIME_ZONE}"
    --uri="${uri}"
    --http-method=POST
    --attempt-deadline=300s
    --quiet
  )
  if gcloud scheduler jobs describe "${name}" --location="${REGION}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
    echo "Updating ${name}…"
    gcloud scheduler jobs update http "${name}" "${common[@]}" \
      --update-headers="X-Worker-Secret=${WORKER_SECRET}"
  else
    echo "Creating ${name}…"
    gcloud scheduler jobs create http "${name}" "${common[@]}" \
      --headers="X-Worker-Secret=${WORKER_SECRET}"
  fi
}

# Minute 0 of every hour. The API sends during the 08:00 hour in each timezone.
upsert_job "lex-daily-push" "/api/v1/workers/process-daily" "0 * * * *"
upsert_job "lex-recovery" "/api/v1/workers/process-recovery" "15 * * * *"

echo
echo "Scheduler is on in ${REGION}."
gcloud scheduler jobs list \
  --location="${REGION}" \
  --project="${PROJECT_ID}" \
  --format="table(id,schedule,state,httpTarget.uri)"
