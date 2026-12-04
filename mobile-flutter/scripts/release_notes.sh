#!/usr/bin/env bash
# Generate QA release notes from Jira cards (if configured) and git commits since last qa-* tag.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LAST_TAG="$(git describe --tags --abbrev=0 --match "qa-*" 2>/dev/null || true)"
if [[ -n "$LAST_TAG" ]]; then
  RANGE="${LAST_TAG}..HEAD"
else
  RANGE="HEAD~10..HEAD"
fi

COMMITS="$(git log "$RANGE" --no-merges --pretty='• %s (%an)' -- . ../backend-go 2>/dev/null | head -n 30 || true)"
if [[ -z "$COMMITS" ]]; then
  COMMITS="$(git log -n 10 --no-merges --pretty='• %s (%an)' 2>/dev/null || true)"
fi

echo "📱 ${APP_NAME:-Water Smart Bill} #${BUILD_NUMBER:-?} [${ENVIRONMENT:-local}] (${PLATFORM:-android})"
echo "Branch: ${GIT_BRANCH:-$(git rev-parse --abbrev-ref HEAD)}  Commit: ${GIT_SHA:-$(git rev-parse --short HEAD)}"
echo "API: ${API_BASE_URL_DISPLAY:-unknown}"
if [[ -n "${EXTRA_NOTE:-}" ]]; then
  echo "Note: ${EXTRA_NOTE}"
fi
echo ""

# Optional Jira card enrichment
if [[ -n "${JIRA_PROJECT_KEY:-}" && -n "${JIRA_BASE_URL:-}" && -n "${JIRA_EMAIL:-}" && -n "${JIRA_API_TOKEN:-}" ]]; then
  RAW_TEXT="$(git rev-parse --abbrev-ref HEAD; echo ""; git log "$RANGE" --pretty='%s%n%b' 2>/dev/null || true)"
  KEYS="$(printf '%s\n' "$RAW_TEXT" | grep -oE "${JIRA_PROJECT_KEY}-[0-9]+" | sort -u | head -n 15 || true)"
  if [[ -n "$KEYS" ]]; then
    echo "🎫 Jira Cards:"
    while IFS= read -r K; do
      [[ -z "$K" ]] && continue
      RES="$(curl -fsS --max-time 10 -u "${JIRA_EMAIL}:${JIRA_API_TOKEN}" \
        "${JIRA_BASE_URL%/}/rest/api/3/issue/${K}?fields=summary,status" 2>/dev/null || true)"
      if [[ -n "$RES" ]] && printf '%s' "$RES" | jq -e '.fields.summary' >/dev/null 2>&1; then
        SUMMARY="$(printf '%s' "$RES" | jq -r '.fields.summary + " [" + (.fields.status.name // "Unknown") + "]"')"
        echo "• ${K}: ${SUMMARY} (${JIRA_BASE_URL%/}/browse/${K})"
      else
        echo "• ${K} (${JIRA_BASE_URL%/}/browse/${K})"
      fi
    done <<< "$KEYS"
    echo ""
  fi
fi

echo "📝 Changes:"
if [[ -n "$COMMITS" ]]; then
  printf '%s\n' "$COMMITS"
else
  echo "• (no commits in range)"
fi
