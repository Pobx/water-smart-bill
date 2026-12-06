#!/usr/bin/env bash
# Water Smart Bill — Build Flutter Android Release App (APK / AAB) for Local or Server
#
# Usage:
#   ./build-mobile-release.sh staging [options]
#   ./build-mobile-release.sh local-usb [options]
#   ./build-mobile-release.sh local-emulator [options]
#   ./build-mobile-release.sh server <API_BASE_URL> <KEYCLOAK_ISSUER> [options]
#   ./build-mobile-release.sh env-file <PATH_TO_JSON> [options]
#
# Options:
#   --format apk|aab        Output format (default: apk)
#   --split-per-abi         Build per-ABI APKs (only when --format apk)
#   --build-name <ver>      Override pubspec version name (e.g. 1.0.0)
#   --build-number <num>    Override pubspec build number (e.g. 10)
#   --no-demo-token         Strip DEV_DEMO_TOKEN even on local-* targets
#   --allow-http            Allow non-HTTPS server URLs (only if server uses HTTP)
#
# Examples:
#   ./build-mobile-release.sh local-usb
#   ./build-mobile-release.sh local-emulator
#   ./build-mobile-release.sh server https://api.example.go.th https://auth.example.go.th/realms/water-smart-bill
#   ./build-mobile-release.sh server https://api.example.go.th https://auth.example.go.th/realms/water-smart-bill --format aab --build-name 1.0.0 --build-number 1
#   ./build-mobile-release.sh env-file mobile-flutter/app/env/server.json --split-per-abi

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="${ROOT_DIR}/mobile-flutter/app"

usage() {
  sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'
}

if [ $# -lt 1 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
  usage
  exit 0
fi

TARGET="$1"
shift

API_URL=""
KEYCLOAK_ISSUER=""
ENV_FILE=""

case "$TARGET" in
  staging|local-usb|local-emulator)
    ;;
  server)
    if [ $# -lt 2 ]; then
      echo "[ERR] 'server' requires <API_BASE_URL> and <KEYCLOAK_ISSUER>." >&2
      echo "      Example: ./build-mobile-release.sh server https://api.example.go.th https://auth.example.go.th/realms/water-smart-bill" >&2
      exit 1
    fi
    API_URL="$1"
    KEYCLOAK_ISSUER="$2"
    shift 2
    ;;
  env-file)
    if [ $# -lt 1 ]; then
      echo "[ERR] 'env-file' requires <PATH_TO_JSON>." >&2
      exit 1
    fi
    ENV_FILE="$1"
    shift
    ;;
  *)
    echo "[ERR] Unknown target: $TARGET" >&2
    usage
    exit 1
    ;;
esac

FORMAT="apk"
SPLIT_PER_ABI="false"
BUILD_NAME=""
BUILD_NUMBER=""
NO_DEMO_TOKEN="false"
ALLOW_HTTP="false"

while [ $# -gt 0 ]; do
  case "$1" in
    --format)
      FORMAT="${2:-}"
      shift 2
      ;;
    --split-per-abi)
      SPLIT_PER_ABI="true"
      shift
      ;;
    --build-name)
      BUILD_NAME="${2:-}"
      shift 2
      ;;
    --build-number)
      BUILD_NUMBER="${2:-}"
      shift 2
      ;;
    --no-demo-token)
      NO_DEMO_TOKEN="true"
      shift
      ;;
    --allow-http)
      ALLOW_HTTP="true"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[ERR] Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

if [ "$FORMAT" != "apk" ] && [ "$FORMAT" != "aab" ]; then
  echo "[ERR] --format must be 'apk' or 'aab' (got: '$FORMAT')." >&2
  exit 1
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "[ERR] 'flutter' not found in PATH." >&2
  exit 1
fi

DART_DEFINES=()
FLAVOR="prod"

case "$TARGET" in
  staging)
    FLAVOR="prod"
    echo "[*] Target: staging (https://staging.api.wsbill.tech)"
    DART_DEFINES+=(--dart-define-from-file=env/staging.json)
    ;;
  local-usb)
    FLAVOR="local"
    echo "[*] Target: local-usb (adb reverse -> http://localhost:8080)"
    DART_DEFINES+=(--dart-define-from-file=env/local-usb.json)
    if [ "$NO_DEMO_TOKEN" = "true" ]; then
      DART_DEFINES+=(--dart-define="DEV_DEMO_TOKEN=")
    fi
    ;;
  local-emulator)
    FLAVOR="local"
    echo "[*] Target: local-emulator (http://10.0.2.2:8080)"
    DART_DEFINES+=(--dart-define-from-file=env/local-emulator.json)
    if [ "$NO_DEMO_TOKEN" = "true" ]; then
      DART_DEFINES+=(--dart-define="DEV_DEMO_TOKEN=")
    fi
    ;;
  server)
    if [ "$ALLOW_HTTP" != "true" ]; then
      if [[ "$API_URL" != https://* ]] || [[ "$KEYCLOAK_ISSUER" != https://* ]]; then
        echo "[ERR] Server release builds require https:// URLs (Android release blocks cleartext HTTP)." >&2
        echo "      Pass --allow-http only if your domain is explicitly permitted in network_security_config.xml." >&2
        exit 1
      fi
    fi
    echo "[*] Target: server"
    echo "    API_BASE_URL    = ${API_URL}"
    echo "    KEYCLOAK_ISSUER = ${KEYCLOAK_ISSUER}"
    echo "    DEV_DEMO_TOKEN  = (disabled)"
    DART_DEFINES+=(
      --dart-define="API_BASE_URL=${API_URL}"
      --dart-define="KEYCLOAK_ISSUER=${KEYCLOAK_ISSUER}"
      --dart-define="DEV_DEMO_TOKEN="
    )
    ;;
  env-file)
    if [ ! -f "$ENV_FILE" ]; then
      if [ -f "${ROOT_DIR}/${ENV_FILE}" ]; then
        ENV_FILE="${ROOT_DIR}/${ENV_FILE}"
      elif [ -f "${APP_DIR}/${ENV_FILE}" ]; then
        ENV_FILE="${APP_DIR}/${ENV_FILE}"
      else
        echo "[ERR] Env file not found: $ENV_FILE" >&2
        exit 1
      fi
    else
      ENV_FILE="$(cd "$(dirname "$ENV_FILE")" && pwd)/$(basename "$ENV_FILE")"
    fi
    echo "[*] Target: env-file (${ENV_FILE})"
    DART_DEFINES+=(--dart-define-from-file="${ENV_FILE}")
    if [ "$NO_DEMO_TOKEN" = "true" ]; then
      DART_DEFINES+=(--dart-define="DEV_DEMO_TOKEN=")
    fi
    ;;
esac

BUILD_ARGS=(--release --flavor "$FLAVOR")
if [ "$FORMAT" = "apk" ]; then
  SUBCMD="apk"
  if [ "$SPLIT_PER_ABI" = "true" ]; then
    BUILD_ARGS+=(--split-per-abi)
  fi
else
  SUBCMD="appbundle"
fi

if [ -n "$BUILD_NAME" ]; then
  BUILD_ARGS+=(--build-name="$BUILD_NAME")
fi
if [ -n "$BUILD_NUMBER" ]; then
  BUILD_ARGS+=(--build-number="$BUILD_NUMBER")
fi

cd "$APP_DIR"

echo "[*] Running: flutter build ${SUBCMD} ${BUILD_ARGS[*]}"
flutter build "$SUBCMD" "${BUILD_ARGS[@]}" "${DART_DEFINES[@]}"

echo ""
if [ "$FORMAT" = "apk" ]; then
  OUT_DIR="${APP_DIR}/build/app/outputs/flutter-apk"
  if [ "$SPLIT_PER_ABI" = "true" ]; then
    echo "[OK] Release APKs ready in: mobile-flutter/app/build/app/outputs/flutter-apk/"
    ls -lh "${OUT_DIR}"/app-*-"${FLAVOR}"-release.apk 2>/dev/null || ls -lh "${OUT_DIR}"/app-*-release.apk
  else
    APK_PATH="${OUT_DIR}/app-${FLAVOR}-release.apk"
    echo "[OK] Release APK ready: mobile-flutter/app/build/app/outputs/flutter-apk/app-${FLAVOR}-release.apk"
    ls -lh "$APK_PATH"
    if command -v shasum >/dev/null 2>&1; then
      shasum -a 256 "$APK_PATH"
    elif command -v sha256sum >/dev/null 2>&1; then
      sha256sum "$APK_PATH"
    fi
    echo "     Install: adb install -r mobile-flutter/app/build/app/outputs/flutter-apk/app-${FLAVOR}-release.apk"
  fi
else
  AAB_PATH="${APP_DIR}/build/app/outputs/bundle/${FLAVOR}Release/app-${FLAVOR}-release.aab"
  echo "[OK] Release AAB ready: mobile-flutter/app/build/app/outputs/bundle/${FLAVOR}Release/app-${FLAVOR}-release.aab"
  ls -lh "$AAB_PATH"
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$AAB_PATH"
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$AAB_PATH"
  fi
fi

if [ "$TARGET" = "local-usb" ]; then
  echo "     Before opening app via USB: adb reverse tcp:8080 tcp:8080 && adb reverse tcp:8081 tcp:8081"
fi
