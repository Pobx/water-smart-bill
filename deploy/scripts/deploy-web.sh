#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Build & Deploy React Web App to Firebase Hosting
#
# Usage:
#   ./deploy/scripts/deploy-web.sh [--skip-tests]
#
# Optional env overrides:
#   FIREBASE_PROJECT_ID   (default: water-smart-bill)
#   API_BASE_URL          (default: https://api.wsbill.tech)
#   KEYCLOAK_AUTHORITY    (default: https://auth.wsbill.tech/realms/water-smart-bill)
#   KEYCLOAK_CLIENT_ID    (default: water-web)
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WEB_DIR="$ROOT/frontend-react"
SKIP_TESTS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-tests) SKIP_TESTS=1; shift ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "[ERR] Unknown option: $1" >&2; exit 1 ;;
  esac
done

FIREBASE_PROJECT_ID="${FIREBASE_PROJECT_ID:-water-smart-bill}"
API_BASE_URL="${API_BASE_URL:-https://api.wsbill.tech}"
KEYCLOAK_AUTHORITY="${KEYCLOAK_AUTHORITY:-https://auth.wsbill.tech/realms/water-smart-bill}"
KEYCLOAK_CLIENT_ID="${KEYCLOAK_CLIENT_ID:-water-web}"

cd "$WEB_DIR"

echo "==> [1/4] Installing dependencies..."
npm ci

if [[ "$SKIP_TESTS" -eq 0 ]]; then
  echo "==> [2/4] Running unit tests..."
  npm test
else
  echo "==> [2/4] Skipping tests (--skip-tests)"
fi

echo "==> [3/4] Building production bundle + runtime config.js..."
npm run build

cat > dist/config.js <<EOF
window.__APP_CONFIG__ = {
  API_BASE_URL: "${API_BASE_URL}",
  KEYCLOAK_AUTHORITY: "${KEYCLOAK_AUTHORITY}",
  KEYCLOAK_CLIENT_ID: "${KEYCLOAK_CLIENT_ID}"
};
EOF

echo "==> [4/4] Deploying to Firebase Hosting (project: $FIREBASE_PROJECT_ID)..."
if command -v firebase >/dev/null 2>&1; then
  firebase deploy --only hosting --project "$FIREBASE_PROJECT_ID"
else
  npx --yes firebase-tools deploy --only hosting --project "$FIREBASE_PROJECT_ID"
fi

echo "==> Web deployed successfully to https://app.wsbill.tech"
