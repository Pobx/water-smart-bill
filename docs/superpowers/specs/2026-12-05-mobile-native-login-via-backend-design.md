# Design Doc: Native Mobile Username/Password Login via Go Backend BFF

- **Date:** 2026-12-05
- **Status:** Draft — Pending User Approval
- **Scope:** Go Backend (`backend-go/`), Deploy (`deploy/docker-compose.yml`), Flutter Mobile App (`mobile-flutter/app/`)

---

## 1. Intent & Why

Opening Keycloak's web login page in Chrome Custom Tabs from the Flutter mobile app feels jarring, requires exposing Keycloak port `:8081` directly to mobile devices, and requires a separate second API call to register the single-device session.

By routing mobile login through a dedicated **Go Backend BFF** (`POST /api/v1/auth/login` and `POST /api/v1/auth/refresh`):
- Mobile displays a clean, native **v0/shadcn-inspired Username + Password login screen** in Flutter (Kanit font, subtle grid/glow background, submit loading overlay).
- Backend authenticates credentials against Keycloak internally (over Docker/VPS loopback network — Keycloak never needs to be exposed to mobile devices).
- Single-Device Session registration + prior device `jti` revocation happen **atomically inside the login response**.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Go Backend (`POST /api/v1/auth/login` & `POST /api/v1/auth/refresh`):**
  - Public endpoints under `/api/v1/auth/` that proxy `grant_type=password` and `grant_type=refresh_token` to Keycloak's internal token endpoint (`KEYCLOAK_TOKEN_URL`, defaulting to `http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/token`, client `water-web` which already has `directAccessGrantsEnabled: true`).
  - On successful login: verify/decode the returned `access_token` (`sub`, `jti`, `exp`) and immediately call `SessionRegistry.RegisterSession(ctx, sub, deviceID, jti, ttl)` + revoke any previous device's `jti` in `Blacklist`!
  - Return `{access_token, refresh_token, id_token, expires_in, revoked_previous}`.
  - Never log passwords or raw tokens (`evidence-hygiene`).
- **Flutter Mobile (`BackendAuthRepository` + Native `LoginScreen`):**
  - Replace the Chrome Custom Tabs PKCE button with a native **Username + Password** form (with show/hide password toggle, validation, v0 clean light-grid + soft water-blue glow background, Kanit font, and `AppLoadingOverlay` blocking duplicate taps).
  - Send `X-Device-Id` header with login & refresh requests.
  - Keep the **6-digit PIN setup & unlock** and **Single-Device Auto-Logout** flows completely intact!
- **OpenAPI:** Document `POST /api/v1/auth/login` and `POST /api/v1/auth/refresh` in `backend-go/api/openapi.yaml`.

### Non-Goals
- Removing Keycloak as the identity provider (Keycloak remains the single source of truth for users, passwords, roles, and JWT RS256 signing).
- Changing web frontend login.

### Anti-Goals
- Logging plaintext passwords, refresh tokens, or access tokens in Go or Flutter.
- Allowing login without `username` or `password`, or bypassing Keycloak role/JWT verification.

---

## 3. Approaches Considered

| Approach | Summary | Tradeoffs | Decision |
|---|---|---|---|
| **1. Go Backend BFF (`POST /api/v1/auth/login`)** | Flutter sends credentials + `X-Device-Id` to Go Backend → Go authenticates with Keycloak internally + atomically registers Single-Device session. | Native Flutter UI, Keycloak stays internal on VPS, atomic single-device kick-out, works seamlessly over Wi-Fi & 4G. | **Selected** |
| **2. Direct Mobile → Keycloak Token Endpoint** | Flutter calls Keycloak `:8081` directly, then calls `/auth/sessions/register`. | Must expose Keycloak port to mobile; 2-step non-atomic session registration. | Rejected |

---

## 4. Detailed Design

### 4.1 Go Backend (`backend-go/`)
- Add `KeycloakTokenURL` and `KeycloakClientID` (default `"water-web"`) to `rest.ServerConfig` (wired from env `KEYCLOAK_TOKEN_URL` / `KEYCLOAK_CLIENT_ID` in `cmd/api/main.go`).
- `POST /api/v1/auth/login`:
  - Body: `{"username": "...", "password": "..."}` + header `X-Device-Id` (or body `device_id`).
  - Validates non-empty username/password → `400 Bad Request` if missing.
  - Calls Keycloak token endpoint with `application/x-www-form-urlencoded` (`grant_type=password`, `client_id`, `username`, `password`, `scope=openid profile email`).
  - Maps Keycloak `401`/`400 invalid_grant` → `401 Unauthorized` (`"ชื่อผู้ใช้งานหรือรหัสผ่านไม่ถูกต้อง"`).
  - Extracts `sub`/`jti`/`exp` via `cfg.Verifier.VerifyAccessToken` (or JWT claims parse) and registers `(sub, deviceID, jti)` in `SessionRegistry`, revoking any previous device's `jti` in `Blacklist`.
  - Returns `200 OK` JSON with tokens + `revoked_previous`.
- `POST /api/v1/auth/refresh`:
  - Body: `{"refresh_token": "..."}` + header `X-Device-Id`.
  - Proxies `grant_type=refresh_token` to Keycloak, verifies `SessionRegistry` still matches `deviceID` (prevents a revoked device from refreshing!), updates active `jti` in `SessionRegistry`, and returns refreshed tokens.

### 4.2 Flutter Mobile (`mobile-flutter/app/`)
- Add `loginWithCredentials({required String username, required String password})` to `AuthRepository` and implement `BackendAuthRepository` calling `POST /api/v1/auth/login` and `POST /api/v1/auth/refresh` (with `X-Device-Id`).
- Update `AuthController.loginWithPassword(username, password)` to authenticate, persist tokens in `SecureTokenStore`, and transition to `AuthAuthenticated`.
- Redesign `LoginScreen`:
  - Clean **v0-style background** (light `#FAFAFA` + subtle grid painter + soft sky-blue radial aura behind card).
  - Native **Username** (`TextFormField`) + **Password** (`TextFormField` with eye visibility toggle) + **"เข้าสู่ระบบ"** `AppButton(size: lg, isLoading: isLoading)` wrapped in `AppLoadingOverlay`.
  - On success → automatically goes to **6-digit PIN setup** (`/pin/setup`) → **200 meters** (`/route`)!

---

## 5. Verification Plan
- **Go:** Unit tests for `POST /api/v1/auth/login` (valid login, invalid password `401`, Device 2 revoking Device 1 atomically) and `POST /api/v1/auth/refresh` (`cd backend-go && go test ./...`).
- **Flutter:** Unit & widget tests for `BackendAuthRepository`, `LoginScreen` form validation + submit overlay + error display (`cd mobile-flutter/app && flutter analyze && flutter test`).
- **Live Test:** Update `water-backend` container, verify `POST http://192.168.1.148/api/v1/auth/login` with `somchai_staff` / `water1234` returns `200 OK` + JWT, rebuild Release APK and install on connected Android device!
