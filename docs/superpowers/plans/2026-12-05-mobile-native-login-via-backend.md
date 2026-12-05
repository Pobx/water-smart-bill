# Implementation Plan: Native Mobile Username/Password Login via Go Backend BFF

**Design Doc:** `docs/superpowers/specs/2026-12-05-mobile-native-login-via-backend-design.md`
**Branch:** `feat/mobile-native-login-via-backend`

## Tasks
1. **Go Backend BFF:** Add `KeycloakTokenURL` & `KeycloakClientID` to `ServerConfig` & `cmd/api/main.go`; create `adapters/web/rest/auth_bff.go` (`POST /api/v1/auth/login`, `POST /api/v1/auth/refresh` with atomic Single-Device Session registration + blacklist revocation); update `openapi.yaml`; add `auth_bff_test.go`; verify `go test ./...`.
2. **Flutter Native Login:** Create `BackendAuthRepository` calling `/api/v1/auth/login` & `/api/v1/auth/refresh` with `X-Device-Id`; add `AuthController.loginWithPassword`; redesign `LoginScreen` with v0 Clean Light Grid + soft sky glow + Username/Password form + `AppLoadingOverlay`; update auth widget tests; verify `flutter analyze && flutter test`.
3. **Live Verification & Release:** Update `water-backend` container, verify live `POST /api/v1/auth/login` with `somchai_staff`/`water1234`, rebuild & install `app-local-release.apk` on Android, commit, push, merge into `main`, push `origin main`.
