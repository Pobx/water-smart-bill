#!/usr/bin/env bash
# Water Smart Bill — Run or Build Flutter Android Field Reader against Local Backend
# Usage:
#   ./run-mobile-local.sh emulator           # Run on Android Emulator (connects to 10.0.2.2:8080)
#   ./run-mobile-local.sh usb                # adb reverse + run on physical Android phone over USB
#   ./run-mobile-local.sh build-apk          # Build debug APK configured for USB adb reverse (localhost:8080)
#   ./run-mobile-local.sh build-apk-emulator # Build debug APK configured for Android Emulator (10.0.2.2:8080)
#   ./run-mobile-local.sh build-apk-lan <IP> # Build release/debug APK pointing to http://<IP>:8080
set -euo pipefail
cd "$(dirname "$0")/mobile-flutter/app"

CMD="${1:-emulator}"

case "$CMD" in
  emulator)
    echo "[*] Running Flutter app on Android Emulator (API -> http://10.0.2.2:8080)..."
    flutter run --flavor local --dart-define-from-file=env/local-emulator.json
    ;;
  usb)
    echo "[*] Forwarding phone ports 8080 & 8081 to local machine via adb reverse..."
    adb reverse tcp:8080 tcp:8080
    adb reverse tcp:8081 tcp:8081
    echo "[*] Running Flutter app on USB Android device (API -> http://localhost:8080)..."
    flutter run --flavor local --dart-define-from-file=env/local-usb.json
    ;;
  build-apk)
    echo "[*] Building Android Debug APK for local USB (adb reverse -> http://localhost:8080)..."
    flutter build apk --debug --flavor local --dart-define-from-file=env/local-usb.json
    echo "[OK] APK ready: mobile-flutter/app/build/app/outputs/flutter-apk/app-local-debug.apk"
    echo "     Install: adb install -r mobile-flutter/app/build/app/outputs/flutter-apk/app-local-debug.apk"
    echo "     Before opening app via USB: adb reverse tcp:8080 tcp:8080 && adb reverse tcp:8081 tcp:8081"
    ;;
  build-apk-emulator)
    echo "[*] Building Android Debug APK for Android Emulator (http://10.0.2.2:8080)..."
    flutter build apk --debug --flavor local --dart-define-from-file=env/local-emulator.json
    echo "[OK] APK ready: mobile-flutter/app/build/app/outputs/flutter-apk/app-local-debug.apk"
    ;;
  build-apk-lan)
    LAN_IP="${2:-}"
    if [ -z "$LAN_IP" ]; then
      echo "Usage: ./run-mobile-local.sh build-apk-lan <YOUR_PC_LAN_IP>"
      exit 1
    fi
    echo "[*] Building Android Debug APK for LAN IP http://$LAN_IP:8080..."
    flutter build apk --debug --flavor local \
      --dart-define="API_BASE_URL=http://${LAN_IP}:8080" \
      --dart-define="KEYCLOAK_ISSUER=http://${LAN_IP}:8081/realms/water-smart-bill" \
      --dart-define="DEV_DEMO_TOKEN=demo-jwt-role-tabwater_staff-local"
    echo "[OK] APK ready: mobile-flutter/app/build/app/outputs/flutter-apk/app-local-debug.apk"
    ;;
  *)
    echo "Usage: $0 [emulator|usb|build-apk|build-apk-emulator|build-apk-lan <IP>]"
    exit 1
    ;;
esac
