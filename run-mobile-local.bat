@echo off
chcp 65001 > nul
setlocal
REM Water Smart Bill - Run or Build Flutter Android Field Reader against Local Backend (Windows)
REM Usage:
REM   run-mobile-local.bat emulator            (Run on Android Emulator -> http://10.0.2.2:8080)
REM   run-mobile-local.bat usb                 (adb reverse + run on physical Android phone via USB)
REM   run-mobile-local.bat build-apk           (Build debug APK for USB adb reverse -> http://localhost:8080)
REM   run-mobile-local.bat build-apk-emulator  (Build debug APK for Emulator -> http://10.0.2.2:8080)
REM   run-mobile-local.bat build-apk-lan <IP>  (Build debug APK for LAN IP -> http://<IP>:8080)
cd /d "%~dp0mobile-flutter\app"

set CMD=%1
if "%CMD%"=="" set CMD=emulator

if /i "%CMD%"=="emulator" (
    echo [*] Running Flutter app on Android Emulator ^(API -^> http://10.0.2.2:8080^)...
    flutter run --dart-define-from-file=env/local-emulator.json
    goto :end
)

if /i "%CMD%"=="usb" (
    echo [*] Forwarding phone ports 8080 ^& 8081 to local PC via adb reverse...
    adb reverse tcp:8080 tcp:8080
    adb reverse tcp:8081 tcp:8081
    echo [*] Running Flutter app on USB Android device ^(API -^> http://localhost:8080^)...
    flutter run --dart-define-from-file=env/local-usb.json
    goto :end
)

if /i "%CMD%"=="build-apk" (
    echo [*] Building Android Debug APK for USB adb reverse ^(http://localhost:8080^)...
    flutter build apk --debug --dart-define-from-file=env/local-usb.json
    if errorlevel 1 exit /b 1
    echo [OK] APK ready: mobile-flutter\app\build\app\outputs\flutter-apk\app-debug.apk
    echo      Install: adb install -r mobile-flutter\app\build\app\outputs\flutter-apk\app-debug.apk
    echo      USB port forward: adb reverse tcp:8080 tcp:8080 ^&^& adb reverse tcp:8081 tcp:8081
    goto :end
)

if /i "%CMD%"=="build-apk-emulator" (
    echo [*] Building Android Debug APK for Emulator ^(http://10.0.2.2:8080^)...
    flutter build apk --debug --dart-define-from-file=env/local-emulator.json
    if errorlevel 1 exit /b 1
    echo [OK] APK ready: mobile-flutter\app\build\app\outputs\flutter-apk\app-debug.apk
    goto :end
)

if /i "%CMD%"=="build-apk-lan" (
    set LAN_IP=%2
    if "%LAN_IP%"=="" (
        echo Usage: run-mobile-local.bat build-apk-lan ^<YOUR_PC_LAN_IP^>
        exit /b 1
    )
    echo [*] Building Android Debug APK for LAN IP http://%LAN_IP%:8080...
    flutter build apk --debug --dart-define="API_BASE_URL=http://%LAN_IP%:8080" --dart-define="KEYCLOAK_ISSUER=http://%LAN_IP%:8081/realms/water-smart-bill" --dart-define="DEV_DEMO_TOKEN=demo-jwt-role-tabwater_staff-local"
    if errorlevel 1 exit /b 1
    echo [OK] APK ready: mobile-flutter\app\build\app\outputs\flutter-apk\app-debug.apk
    goto :end
)

echo Usage: run-mobile-local.bat [emulator^|usb^|build-apk^|build-apk-emulator^|build-apk-lan ^<IP^>]
exit /b 1

:end
endlocal
