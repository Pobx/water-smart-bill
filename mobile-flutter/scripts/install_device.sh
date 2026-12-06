#!/usr/bin/env bash
# Water Smart Bill — Build & Install Flutter App Directly to Physical Android / iOS Device via USB
#
# Usage:
#   ./scripts/install_device.sh -p <android|ios> [-e <staging|local|prod>] [-d <device_id>] [-m <release|debug>] [--run]
#
# Examples:
#   ./scripts/install_device.sh -p android                         # Staging release APK -> USB device (default)
#   ./scripts/install_device.sh -p android -e staging -m debug --run
#   ./scripts/install_device.sh -p android -e local                # Local release APK + adb reverse -> localhost:8080
#   ./scripts/install_device.sh -p android -e prod                 # Production release APK -> USB device
#   ./scripts/install_device.sh -p ios -e staging                  # Staging release iOS -> physical iPhone

set -euo pipefail

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/app"

usage() {
  sed -n '2,12p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
}

PLATFORM=""
ENVIRONMENT="staging"
DEVICE=""
MODE="release"
RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--platform) PLATFORM="${2:-}"; shift 2 ;;
    -e|--env) ENVIRONMENT="${2:-}"; shift 2 ;;
    -d|--device) DEVICE="${2:-}"; shift 2 ;;
    -m|--mode) MODE="${2:-}"; shift 2 ;;
    --run) RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[ERR] Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ "$PLATFORM" != "android" && "$PLATFORM" != "ios" ]]; then
  echo "[ERR] -p/--platform is required and must be 'android' or 'ios'." >&2
  usage
  exit 1
fi

if [[ "$ENVIRONMENT" != "local" && "$ENVIRONMENT" != "staging" && "$ENVIRONMENT" != "prod" ]]; then
  echo "[ERR] -e/--env must be 'local', 'staging', or 'prod' (got: '$ENVIRONMENT')." >&2
  exit 1
fi

FLAVOR="$ENVIRONMENT"
if [[ "$ENVIRONMENT" == "staging" ]]; then
  # Reuse 'prod' Gradle flavor until dedicated staging flavor is added
  FLAVOR="prod"
fi

if [[ "$MODE" != "release" && "$MODE" != "debug" ]]; then
  echo "[ERR] -m/--mode must be 'release' or 'debug' (got: '$MODE')." >&2
  exit 1
fi

for cmd in flutter jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "[ERR] Required command '$cmd' not found in PATH." >&2
    exit 1
  fi
done

if [[ "$PLATFORM" == "android" ]] && ! command -v adb >/dev/null 2>&1; then
  echo "[ERR] 'adb' not found in PATH (required for Android USB install)." >&2
  exit 1
fi

if [[ -f "$ROOT/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$ROOT/.env"
  set +a
fi

cd "$APP"

# ---- Detect connected physical devices (compatible with macOS bash 3.2) ----
DEVS=()
while IFS= read -r line; do
  [[ -n "$line" ]] && DEVS+=("$line")
done < <(
  flutter devices --machine \
    | jq -r --arg p "$PLATFORM" \
      '.[] | select(.emulator == false and ((.targetPlatform // "") | startswith($p))) | "\(.id)|\(.name)"'
)

if [[ -z "$DEVICE" ]]; then
  if [[ ${#DEVS[@]} -eq 0 ]]; then
    echo "[ERR] No physical ${PLATFORM} device detected via USB." >&2
    echo "      Check USB cable, enable USB Debugging (Android) or Developer Mode + Trust (iOS), then retry." >&2
    exit 1
  elif [[ ${#DEVS[@]} -eq 1 ]]; then
    DEVICE="${DEVS[0]%%|*}"
  else
    echo "Multiple physical ${PLATFORM} devices found:"
    idx=1
    for d in "${DEVS[@]}"; do
      echo "  ${idx}) ${d#*|} (${d%%|*})"
      idx=$((idx + 1))
    done
    read -r -p "Select device number: " choice
    if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#DEVS[@]} )); then
      echo "[ERR] Invalid selection." >&2
      exit 1
    fi
    DEVICE="${DEVS[$((choice - 1))]%%|*}"
  fi
fi

echo "▶ DEVICE=$DEVICE  PLATFORM=$PLATFORM  ENV=$ENVIRONMENT  MODE=$MODE"

lan_ip() {
  ipconfig getifaddr en0 2>/dev/null \
    || ipconfig getifaddr en1 2>/dev/null \
    || hostname -I 2>/dev/null | awk '{print $1}' \
    || true
}

# ---- Select or generate dart-define JSON ----
if [[ "$ENVIRONMENT" == "staging" ]]; then
  DEFINE_FILE="$APP/env/staging.json"
  if [[ ! -f "$DEFINE_FILE" ]]; then
    echo "[ERR] Missing $DEFINE_FILE." >&2
    exit 1
  fi
  if ! jq -e '(.API_BASE_URL // "") | startswith("https://")' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] Staging build requires API_BASE_URL starting with https://" >&2
    exit 1
  fi
  if ! jq -e '(.DEV_DEMO_TOKEN // "") == ""' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] Staging build MUST have empty DEV_DEMO_TOKEN." >&2
    exit 1
  fi
elif [[ "$ENVIRONMENT" == "prod" ]]; then
  DEFINE_FILE="$APP/env/server.json"
  if [[ ! -f "$DEFINE_FILE" ]]; then
    echo "[ERR] Missing $DEFINE_FILE (copy from app/env/server.example.json)." >&2
    exit 1
  fi
  if ! jq -e '(.API_BASE_URL // "") | startswith("https://")' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] Production build requires API_BASE_URL starting with https://" >&2
    exit 1
  fi
  if ! jq -e '(.DEV_DEMO_TOKEN // "") == ""' "$DEFINE_FILE" >/dev/null; then
    echo "[ERR] Production build MUST have empty DEV_DEMO_TOKEN." >&2
    exit 1
  fi
elif [[ "$PLATFORM" == "android" ]]; then
  DEFINE_FILE="$APP/env/local-usb.json"
  P1="${LOCAL_API_PORT:-8080}"
  P2="${LOCAL_KEYCLOAK_PORT:-8081}"
  adb -s "$DEVICE" reverse "tcp:${P1}" "tcp:${P1}"
  adb -s "$DEVICE" reverse "tcp:${P2}" "tcp:${P2}"
  echo "✔ adb reverse active: tcp:${P1} (API), tcp:${P2} (Keycloak)"
else
  # iOS has no adb reverse equivalent -> use LAN IP or tunnel URL
  if [[ -n "${LOCAL_API_URL:-}" ]]; then
    API="$LOCAL_API_URL"
    KC="${LOCAL_KEYCLOAK_ISSUER:?Set LOCAL_KEYCLOAK_ISSUER alongside LOCAL_API_URL}"
  else
    IP="$(lan_ip)"
    if [[ -z "$IP" ]]; then
      echo "[ERR] Could not detect LAN IP. Set LOCAL_API_URL and LOCAL_KEYCLOAK_ISSUER in .env." >&2
      exit 1
    fi
    API="http://${IP}:${LOCAL_API_PORT:-8080}"
    KC="http://${IP}:${LOCAL_KEYCLOAK_PORT:-8081}/realms/water-smart-bill"
  fi
  DEFINE_FILE="$APP/env/lan.local.json"
  jq -n \
    --arg a "$API" \
    --arg k "$KC" \
    --arg t "${LOCAL_DEMO_TOKEN:-}" \
    '{API_BASE_URL: $a, KEYCLOAK_ISSUER: $k, DEV_DEMO_TOKEN: $t}' > "$DEFINE_FILE"
  echo "ℹ iOS local target: $(jq -r '.API_BASE_URL' "$DEFINE_FILE") (iPhone must be on same Wi-Fi & backend bound to 0.0.0.0)"
fi

flutter pub get

COMMON_ARGS=(--flavor "$FLAVOR" "--${MODE}" --dart-define-from-file="$DEFINE_FILE")

if [[ "$RUN" -eq 1 ]]; then
  exec flutter run -d "$DEVICE" "${COMMON_ARGS[@]}"
fi

if [[ "$PLATFORM" == "android" ]]; then
  flutter build apk "${COMMON_ARGS[@]}"
  APK="build/app/outputs/flutter-apk/app-${FLAVOR}-${MODE}.apk"
  adb -s "$DEVICE" install -r "$APK"
  PKG="th.go.watersmartbill.app"
  if [[ "$FLAVOR" == "local" ]]; then
    PKG="${PKG}.local"
  fi
  adb -s "$DEVICE" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  echo "✅ Installed & launched ${PKG} (${ENVIRONMENT}) on ${DEVICE}"
else
  if [[ ! -d "$APP/ios/Runner.xcworkspace" ]]; then
    echo "[ERR] iOS project not initialized yet. Run: cd mobile-flutter/app && flutter create --platforms=ios --org th.go.watersmartbill ." >&2
    exit 1
  fi
  flutter build ios "${COMMON_ARGS[@]}"
  flutter install -d "$DEVICE" "--${MODE}" --flavor "$FLAVOR"
  echo "✅ Installed iOS (${ENVIRONMENT}/${MODE}) on ${DEVICE}"
fi
