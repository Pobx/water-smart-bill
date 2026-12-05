# Implementation Plan: Login-First Flow, 6-Digit PIN, Single-Device Session Enforcement & 200-Meter Bulk Seed

**Design Doc:** `docs/superpowers/specs/2026-12-05-mobile-login-pin-single-device-and-seed-design.md`
**Branch:** `feat/mobile-login-pin-single-device-and-seed`

## Tasks

### Task 1: Backend Single-Device Session Registry & REST Endpoints (TDD)
- Add `backend-go/application/ports/session_registry.go` (`ActiveSession`, `SessionRegistry` port).
- Add `backend-go/adapters/session/session_registry.go` (`MemorySessionRegistry` + `RedisSessionRegistry`).
- Wire `SessionRegistry` into `adapters/web/rest/server.go` (`ServerOptions`, `POST /api/v1/auth/sessions/register`, `GET /api/v1/auth/sessions/verify`, and auth middleware `X-Device-Id` check returning `401 {"code":"SESSION_REVOKED_OTHER_DEVICE",...}`).
- Wire `RedisSessionRegistry` in `backend-go/cmd/api/main.go`.
- Update `backend-go/api/openapi.yaml` and add unit tests in `adapters/session/session_registry_test.go` and `adapters/web/rest/server_test.go`.

### Task 2: Local Keycloak Colima Fix & 200-Meter Bulk Seed Script
- Add `JAVA_OPTS_APPEND: "${KEYCLOAK_JAVA_OPTS:--XX:UseSVE=0}"` to `keycloak` in `deploy/docker-compose.yml`.
- Create idempotent `deploy/scripts/seed-demo-200-meters.sql` (4 meter routes × 50 meters = 200 meters, ~35 recorded in active period, ~165 pending).

### Task 3: Flutter Device Identity & 6-Digit PIN (TDD)
- Add `crypto: ^3.0.6` to `mobile-flutter/app/pubspec.yaml`.
- Create `lib/core/auth/device_identity.dart` (persistent UUID v4 stored in `flutter_secure_storage`).
- Create `lib/features/auth/data/pin_storage_service.dart` (salted SHA-256 hash + 5-attempt lockout).
- Create `lib/features/auth/application/pin_controller.dart` and `lib/features/auth/presentation/pin_screen.dart` (`PinSetupScreen`, `PinLockScreen`).
- Write unit/widget tests in `test/features/auth/pin_service_test.dart`.

### Task 4: Flutter Real Login-First Guard, Single-Device Auto-Logout & Logout UI
- Update `AuthInterceptor`: attach `X-Device-Id` header and invoke `onSessionRevoked` on `401` with `code == "SESSION_REVOKED_OTHER_DEVICE"` without attempting token refresh.
- Update `AuthController`: add `forceLogout(reason)` (clears tokens + PIN, preserves Drift unsynced readings), register device session after login, and expose `verifyActiveSession()`.
- Update `app/app.dart`: add auth + PIN gate (`/login` → `/pin/setup` → `/pin/unlock` → `/route`) with `requireAuthOnStartProvider` (default `true` in production, overridable for isolated screen tests) + `WidgetsBindingObserver` resume check.
- Add Account & Logout section in `PrinterSettingsScreen` (Settings tab).

### Task 5: Full Verification, Live Seed/Keycloak/APK & Git Merge
- Run `cd backend-go && go test ./...` and `cd mobile-flutter/app && flutter analyze && flutter test`.
- Apply `seed-demo-200-meters.sql` to local Postgres, restart `water-keycloak` & `water-backend` with `KEYCLOAK_PUBLIC_URL=http://192.168.1.148:8081`, verify 200 meters + Keycloak + session register/verify live.
- Build real-flow Release APK (no `DEV_DEMO_TOKEN`) and install if device is connected.
- Commit, push branch, merge to `main`, push `origin main`.
