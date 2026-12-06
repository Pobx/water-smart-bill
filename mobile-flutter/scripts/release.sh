#!/usr/bin/env bash
# Water Smart Bill — Release Flutter App (Android/iOS) to Firebase App Distribution via fastlane
#
# Usage:
#   ./scripts/release.sh -e <local|staging|prod> -p <android|ios|both> [-n "extra note"] [-g "qa,pm"] [--no-slack] [-y]
#
# Examples:
#   ./scripts/release.sh -e staging -p android --no-slack
#   ./scripts/release.sh -e local   -p android --no-slack
#   ./scripts/release.sh -e prod    -p android -n "Regression Sprint 12"
#   ./scripts/release.sh -e prod    -p both -g "qa,pm"
#   LOCAL_API_URL=https://api.ngrok.app LOCAL_KEYCLOAK_ISSUER=https://auth.ngrok.app/realms/water-smart-bill \
#     ./scripts/release.sh -e local -p both

set -euo pipefail

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/app"
cd "$ROOT"

usage() {
  sed -n '2,12p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
}

ENVIRONMENT="staging"
APP_ENV_LABEL=""
PLATFORM="android"
EXTRA_NOTE=""
TESTER_GROUPS_OVERRIDE=""
SLACK=1
AUTO_YES=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -e|--env) ENVIRONMENT="${2:-}"; shift 2 ;;
    -p|--platform) PLATFORM="${2:-}"; shift 2 ;;
    -n|--note) EXTRA_NOTE="${2:-}"; shift 2 ;;
    -g|--groups) TESTER_GROUPS_OVERRIDE="${2:-}"; shift 2 ;;
    --no-slack) SLACK=0; shift ;;
    -y|--yes) AUTO_YES=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[ERR] Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -f "$ROOT/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$ROOT/.env"
  set +a
fi

if [[ -n "$TESTER_GROUPS_OVERRIDE" ]]; then
  FIREBASE_TESTER_GROUPS="$TESTER_GROUPS_OVERRIDE"
fi

if [[ "$ENVIRONMENT" != "local" && "$ENVIRONMENT" != "staging" && "$ENVIRONMENT" != "prod" ]]; then
  echo "[ERR] -e/--env must be 'local', 'staging', or 'prod' (got: '$ENVIRONMENT')" >&2
  exit 1
fi
APP_ENV_LABEL="$ENVIRONMENT"
if [[ "$ENVIRONMENT" == "staging" ]]; then
  # Reuse 'prod' Gradle flavor & Firebase App ID while injecting APP_ENV=staging
  ENVIRONMENT="prod"
fi

if [[ "$PLATFORM" != "android" && "$PLATFORM" != "ios" && "$PLATFORM" != "both" ]]; then
  echo "[ERR] -p/--platform must be 'android', 'ios', or 'both' (got: '$PLATFORM')" >&2
  exit 1
fi

for cmd in flutter jq bundle; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "[ERR] Required command '$cmd' not found in PATH." >&2
    exit 1
  fi
done

resolve_path() {
  local p="$1"
  if [[ -z "$p" ]]; then
    echo ""
  elif [[ "$p" = /* ]]; then
    echo "$p"
  else
    echo "$ROOT/${p#./}"
  fi
}

# Resolve relative credential paths so fastlane finds them from app/android or app/ios
if [[ -n "${GOOGLE_APPLICATION_CREDENTIALS:-}" ]]; then
  export GOOGLE_APPLICATION_CREDENTIALS="$(resolve_path "$GOOGLE_APPLICATION_CREDENTIALS")"
fi
if [[ -n "${ASC_KEY_PATH:-}" ]]; then
  export ASC_KEY_PATH="$(resolve_path "$ASC_KEY_PATH")"
fi

export BUNDLE_GEMFILE="$ROOT/Gemfile"

# ---- Select or generate dart-define JSON ----
if [[ "$ENVIRONMENT" == "prod" ]]; then
  if [[ "$APP_ENV_LABEL" == "prod" && -f "$APP/env/server.json" ]]; then
    DEFINE_FILE="$APP/env/server.json"
  else
    if [[ "$APP_ENV_LABEL" == "staging" ]]; then
      TARGET_API="${STAGING_API_URL:-${PROD_API_URL:-https://staging.api.wsbill.tech}}"
      TARGET_KC="${STAGING_KEYCLOAK_ISSUER:-${PROD_KEYCLOAK_ISSUER:-https://staging.auth.wsbill.tech/realms/water-smart-bill}}"
    else
      TARGET_API="${PROD_API_URL:-https://api.wsbill.tech}"
      TARGET_KC="${PROD_KEYCLOAK_ISSUER:-https://auth.wsbill.tech/realms/water-smart-bill}"
    fi
    DEFINE_FILE="$(mktemp -t "water-${APP_ENV_LABEL}-define.XXXXXX").json"
    trap 'rm -f "$DEFINE_FILE"' EXIT
    APP_SEMVER="$(awk '/^version:/{print $2; exit}' "$APP/pubspec.yaml" | cut -d'+' -f1)"
    APP_SEMVER="${APP_SEMVER:-1.1.1}"
    APP_BUILD="${BUILD_NUMBER:-1}"
    jq -n --arg api "$TARGET_API" --arg kc "$TARGET_KC" --arg env "$APP_ENV_LABEL" --arg ver "$APP_SEMVER" --arg bld "$APP_BUILD" \
      '{API_BASE_URL: $api, KEYCLOAK_ISSUER: $kc, DEV_DEMO_TOKEN: "", APP_ENV: $env, APP_VERSION: $ver, APP_BUILD_NUMBER: $bld}' > "$DEFINE_FILE"
    echo "[INFO] Generated $APP_ENV_LABEL dart-define (API=$TARGET_API, KC=$TARGET_KC, v$APP_SEMVER+$APP_BUILD)"
  fi
  if ! jq -e '(.API_BASE_URL // "") | startswith("https://")' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] ${APP_ENV_LABEL} build requires API_BASE_URL starting with https://" >&2
    exit 1
  fi
  if ! jq -e '(.KEYCLOAK_ISSUER // "") | startswith("https://")' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] ${APP_ENV_LABEL} build requires KEYCLOAK_ISSUER starting with https://" >&2
    exit 1
  fi
  if ! jq -e '(.DEV_DEMO_TOKEN // "") == ""' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] ${APP_ENV_LABEL} build MUST have empty DEV_DEMO_TOKEN." >&2
    exit 1
  fi
  if [[ -z "${CI:-}" && "$AUTO_YES" -eq 0 ]]; then
    read -r -p "Release ${APP_ENV_LABEL} build ($PLATFORM) to Firebase App Distribution? (y/N) " ans
    if [[ "$ans" != "y" && "$ans" != "Y" ]]; then
      echo "Aborted."
      exit 1
    fi
  fi
else
  if [[ -n "${LOCAL_API_URL:-}" ]]; then
    if [[ -z "${LOCAL_KEYCLOAK_ISSUER:-}" ]]; then
      echo "[ERR] Set LOCAL_KEYCLOAK_ISSUER alongside LOCAL_API_URL." >&2
      exit 1
    fi
    API="$LOCAL_API_URL"
    KC="$LOCAL_KEYCLOAK_ISSUER"
  else
    LAN_IP="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}' || true)"
    if [[ -z "$LAN_IP" ]]; then
      echo "[ERR] Could not detect LAN IP. Set LOCAL_API_URL and LOCAL_KEYCLOAK_ISSUER in .env." >&2
      exit 1
    fi
    API="http://${LAN_IP}:${LOCAL_API_PORT:-8080}"
    KC="http://${LAN_IP}:${LOCAL_KEYCLOAK_PORT:-8081}/realms/water-smart-bill"
  fi
  DEFINE_FILE="$APP/env/lan.local.json"
  jq -n \
    --arg a "$API" \
    --arg k "$KC" \
    --arg t "${LOCAL_DEMO_TOKEN:-}" \
    '{API_BASE_URL: $a, KEYCLOAK_ISSUER: $k, DEV_DEMO_TOKEN: $t}' > "$DEFINE_FILE"
fi

export DEFINE_FILE
export ENVIRONMENT
export PLATFORM
export API_BASE_URL_DISPLAY="$(jq -r '.API_BASE_URL' "$DEFINE_FILE")"
export FIREBASE_TESTER_GROUPS="${FIREBASE_TESTER_GROUPS:-qa}"
export BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
export GIT_SHA="$(git rev-parse --short HEAD)"
export GIT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"

echo "▶ ENV=$ENVIRONMENT  PLATFORM=$PLATFORM  BUILD=#$BUILD_NUMBER  API=$API_BASE_URL_DISPLAY"

# ---- Generate Release Notes ----
mkdir -p "$APP/build"
export RELEASE_NOTES_FILE="$APP/build/release-notes.txt"
EXTRA_NOTE="$EXTRA_NOTE" "$ROOT/scripts/release_notes.sh" > "$RELEASE_NOTES_FILE"
echo "------------------------------------------------------------"
cat "$RELEASE_NOTES_FILE"
echo "------------------------------------------------------------"

( cd "$APP" && flutter pub get )

FAILED=0
if [[ "$PLATFORM" == "android" || "$PLATFORM" == "both" ]]; then
  echo "▶ Distributing Android ($ENVIRONMENT)..."
  ( cd "$APP/android" && bundle exec fastlane distribute "env:$ENVIRONMENT" ) || FAILED=1
fi

if [[ "$PLATFORM" == "ios" || "$PLATFORM" == "both" ]]; then
  echo "▶ Distributing iOS ($ENVIRONMENT)..."
  if [[ ! -d "$APP/ios/Runner.xcworkspace" ]]; then
    echo "[ERR] iOS project not initialized at $APP/ios/Runner.xcworkspace." >&2
    echo "      Run: cd mobile-flutter/app && flutter create --platforms=ios --org th.go.watersmartbill ." >&2
    FAILED=1
  else
    ( cd "$APP/ios" && bundle exec fastlane distribute "env:$ENVIRONMENT" ) || FAILED=1
  fi
fi

if [[ "$SLACK" -eq 1 ]]; then
  STATUS="$([[ $FAILED -eq 0 ]] && echo "success" || echo "failure")"
  STATUS="$STATUS" "$ROOT/scripts/notify_slack.sh" || true
fi

exit "$FAILED"
