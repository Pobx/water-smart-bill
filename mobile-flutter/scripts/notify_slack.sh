#!/usr/bin/env bash
# Post Firebase App Distribution release status & notes to Slack Incoming Webhook.
set -euo pipefail

if [[ -z "${SLACK_WEBHOOK_URL:-}" ]]; then
  echo "[INFO] SLACK_WEBHOOK_URL is not set — skipping Slack notification."
  exit 0
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

STATUS_VAL="${STATUS:-unknown}"
if [[ "$STATUS_VAL" == "success" ]]; then
  ICON=":white_check_mark:"
else
  ICON=":x:"
fi

NOTES_FILE="${RELEASE_NOTES_FILE:-$ROOT/app/build/release-notes.txt}"
NOTES=""
if [[ -f "$NOTES_FILE" ]]; then
  NOTES="$(head -n 40 "$NOTES_FILE")"
fi

RUN_URL=""
if [[ -n "${GITHUB_SERVER_URL:-}" && -n "${GITHUB_REPOSITORY:-}" && -n "${GITHUB_RUN_ID:-}" ]]; then
  RUN_URL="CI Run: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
fi

HEADER="${ICON} *${APP_NAME:-Water Smart Bill}* #${BUILD_NUMBER:-?} (${ENVIRONMENT:-?} / ${PLATFORM:-?}) -> Firebase App Distribution: *${STATUS_VAL}*"
BODY="${HEADER}
\`\`\`
${NOTES}
\`\`\`"
if [[ -n "$RUN_URL" ]]; then
  BODY="${BODY}
${RUN_URL}"
fi

jq -n --arg text "$BODY" '{text: $text}' \
  | curl -fsS --max-time 15 -X POST -H 'Content-type: application/json' --data @- "$SLACK_WEBHOOK_URL" >/dev/null

echo "[OK] Slack notification sent."
