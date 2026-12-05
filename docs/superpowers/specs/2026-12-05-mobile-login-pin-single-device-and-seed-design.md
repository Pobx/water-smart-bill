# Design Doc: Mobile Real Login-First Flow, 6-Digit PIN Unlock, Single-Device Session Enforcement & 200-Meter Bulk Seed

- **Date:** 2026-12-05
- **Status:** Draft — Pending User Approval
- **Scope:** Go Backend (`backend-go/`), Deploy/Seed (`deploy/`), Flutter Mobile App (`mobile-flutter/app/`)

---

## 1. Intent & Production Topology

The user wants to test the Flutter Field Reader app with realistic data volume and production-grade authentication security:
1. **200 realistic meters** across multiple routes to evaluate list scrolling, search, route filtering, and progress UI at village scale.
2. **Real Login-First flow** (app opens at `/login` via Keycloak PKCE — no `DEV_DEMO_TOKEN` shortcut).
3. **6-digit App PIN unlock** after initial username/password login for fast offline-capable re-entry in the field.
4. **Single-Device Session Enforcement:** logging into the same account on Device 2 automatically revokes Device 1 and forces Device 1 to log out.

### Target Production Infrastructure Constraints
- **Backend + Keycloak + Redis:** Hostinger VPS (**2 vCPU, 8 GB RAM, 100 GB NVMe, 8 TB bandwidth**)
- **Database:** PostgreSQL on **Supabase**
- **Web Frontend:** **Firebase Hosting**
- **Mobile App:** Flutter Android/iOS (Offline-First)

Because the VPS has **2 vCPU / 8 GB RAM**, avoiding long-lived per-device SSE/WebSocket connections keeps memory and connection overhead minimal while still enforcing strict single-device security.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Bulk Seed (200 Meters):** Idempotent standalone SQL seed script creating 4 meter routes (50 meters each = 200 meters) for `org_id = 1` with realistic Thai names, house numbers, zones, and a mix of pending & already-recorded meters.
- **Real Login-First Flow:** App boots to `/login` when unauthenticated (restoring stored session on launch if valid); Settings tab exposes a working Logout button (preserving pending-sync guard). Local Docker Keycloak fixed to run on Apple Silicon Colima + Wi-Fi LAN (`http://192.168.1.148:8081`).
- **6-Digit App PIN:** After Keycloak login, user creates & confirms a 6-digit PIN (stored as salted SHA-256 hash in `flutter_secure_storage`, never plaintext). On cold start or resume from background, user unlocks with PIN (offline-capable). After 5 consecutive wrong attempts, PIN & session are cleared and user must re-authenticate with Keycloak.
- **Single-Device Enforcement (Approach 2):**
  - Register active device session on login (`POST /api/v1/auth/sessions/register`), revoking any prior device's session and blacklisting its JWT `jti` immediately.
  - Validate active session on every protected API call (middleware) and on app resume (`GET /api/v1/auth/sessions/verify`).
  - When Device 1 receives `401` with `error_code: "SESSION_REVOKED_OTHER_DEVICE"`, immediately clear Device 1's tokens & PIN, navigate to `/login`, and display a clear Thai notice.

### Non-Goals
- Real-time push/SSE kick-out while Device 1 is completely idle (deliberately excluded under Approach 2 to conserve VPS resources).
- Biometric (Fingerprint/FaceID) unlock (can be added later on top of the same PIN gate).
- Modifying production SQL migrations with dummy test data (200-meter seed stays in a separate dev/demo seed script so Supabase production DB stays clean).

### Anti-Goals
- Storing PIN in plaintext or unencrypted `SharedPreferences`.
- Deleting unsynced offline meter readings (`pending`) on Device 1 when auto-logged out (field work must never be silently lost).
- Allowing Device 1's old JWT to continue calling APIs after Device 2 logs in.

---

## 3. Approaches Considered (Single-Device Enforcement)

| Approach | Mechanism | Tradeoffs | Decision |
|---|---|---|---|
| **1. Redis Active Session + JWT Blacklist + SSE** | Instant push kick-out via SSE + middleware enforcement. | Sub-second kick-out even when idle, but holds open HTTP streams per device on 2 vCPU VPS. | Rejected |
| **2. Redis Active Session + JWT Blacklist + Resume/API Check** | Register active `(user_id -> device_id, session_id, jti)` in Redis (Memory fallback for tests), blacklist old `jti`, reject old device on every API call & on app resume (`GET /api/v1/auth/sessions/verify`). | Zero persistent connections, tiny RAM/CPU footprint on 2 vCPU VPS, immediate block on any API call or app resume. | **Selected** |
| **3. Keycloak User Session Limits only** | Keycloak terminates oldest session. | Old stateless JWT remains valid until expiry (5–15 min) — does not block immediately. | Rejected |

---

## 4. Detailed Architecture & Flows

### 4.1 Login → PIN Setup → Single-Device Registration Flow

```mermaid
sequenceDiagram
    actor User as เจ้าหน้าที่
    participant App as Flutter App (Device 2)
    participant KC as Keycloak PKCE (:8081)
    participant API as Go Backend (VPS)
    participant Redis as Redis (Active Session + Blacklist)

    User->>App: เปิดแอป -> หน้า /login
    User->>App: กด "เข้าสู่ระบบด้วย Keycloak"
    App->>KC: OIDC PKCE Login (somchai_staff / water1234)
    KC-->>App: access_token (jti_2, sub) + refresh_token
    App->>API: POST /api/v1/auth/sessions/register {device_id: D2}
    API->>Redis: อ่าน active_session:<sub_id> -> พบ {device_id: D1, jti: jti_1}
    API->>Redis: Blacklist jti_1 (TTL = remaining exp)
    API->>Redis: บันทึก active_session:<sub_id> = {device_id: D2, jti: jti_2}
    API-->>App: 200 OK {session_registered: true, revoked_previous: true}
    App-->>User: หน้าตั้งรหัส PIN 6 หลัก (ครั้งแรก) -> เข้าหน้า /route
```

### 4.2 Device 1 Auto-Logout Flow (Approach 2)

```mermaid
sequenceDiagram
    actor User1 as เครื่องที่ 1 (Device 1)
    participant App1 as Flutter App (Device 1)
    participant API as Go Backend (VPS)
    participant Redis as Redis

    User1->>App1: สลับกลับมาเปิดแอป หรือ กดซิงก์/โหลดข้อมูล
    App1->>API: GET /api/v1/auth/sessions/verify (Bearer jti_1, X-Device-Id: D1)
    API->>Redis: ตรวจ jti_1 ใน Blacklist & active_session:<sub_id>
    Note over API,Redis: พบว่า active_session เป็น D2 (ไม่ใช่ D1)
    API-->>App1: 401 Unauthorized {code: "SESSION_REVOKED_OTHER_DEVICE"}
    App1->>App1: ลบ access/refresh token + ลบ PIN (คง Drift readings ไว้)
    App1-->>User1: เด้งไปหน้า /login พร้อมข้อความ "บัญชีนี้ถูกเข้าสู่ระบบจากอุปกรณ์อื่น"
```

### 4.3 Backend Design (`backend-go/`)
1. **Hexagonal Port (`application/ports/session_registry.go`):**
   - `ActiveSession { UserSub string, DeviceID string, JTI string, UpdatedAt time.Time }`
   - `Register(ctx, userSub, deviceID, jti, ttl) (previous *ActiveSession, err error)`
   - `Verify(ctx, userSub, deviceID, jti) (active bool, err error)`
   - `Clear(ctx, userSub, deviceID) error`
2. **Adapters (`adapters/session/`):**
   - `RedisSessionRegistry` (production/Docker VPS using existing Redis) with automatic `MemorySessionRegistry` fallback when `REDIS_ADDR` is empty (tests/dev).
   - On `Register`, if `previous != nil && previous.DeviceID != deviceID && previous.JTI != ""`, automatically revoke `previous.JTI` via existing `ports.TokenBlacklist`.
3. **REST Endpoints & Middleware (`adapters/web/rest/`):**
   - `POST /api/v1/auth/sessions/register`: Authenticated; reads `X-Device-Id` (or JSON `device_id`) + JWT `sub`/`jti`/`exp`; registers active device and blacklists previous device's `jti`.
   - `GET /api/v1/auth/sessions/verify`: Authenticated; verifies `X-Device-Id` matches `active_session:<sub_id>`. Returns `200 OK` if active, or `401 Unauthorized` with `{"code":"SESSION_REVOKED_OTHER_DEVICE","message":"บัญชีนี้ถูกเข้าสู่ระบบจากอุปกรณ์อื่น"}`.
   - **Auth Middleware:** When `X-Device-Id` header is present on any `/api/v1/*` request, verify it against `SessionRegistry` (in addition to `TokenBlacklist` check on `jti`). If mismatched or revoked → `401` with `code: "SESSION_REVOKED_OTHER_DEVICE"`.
   - **OpenAPI:** Document both endpoints in `backend-go/api/openapi.yaml`.

### 4.4 Mobile App Design (`mobile-flutter/app/`)
1. **Device ID (`core/auth/device_identity.dart`):**
   - Generate a persistent UUID v4 once and store in `flutter_secure_storage` (`wsb_device_id`); attach `X-Device-Id` automatically on every Dio request via `AuthInterceptor`.
2. **6-Digit PIN Service & Screens (`features/auth/`):**
   - `PinStorageService`: stores per-user salted SHA-256 hash (`salt:sha256(salt + pin)`) + failed attempt counter in `flutter_secure_storage`.
   - `PinSetupScreen` (`/pin/setup`): 2-step "ตั้งรหัส PIN 6 หลัก" → "ยืนยันรหัส PIN อีกครั้ง" using custom numeric keypad.
   - `PinLockScreen` (`/pin/unlock`): Shown on cold start (when session exists + PIN configured) and on `AppLifecycleState.resumed` (after configurable grace period, e.g., 30s backgrounded).
   - 5 failed PIN attempts → clears PIN & tokens → redirects to `/login` ("กรอก PIN ผิดเกิน 5 ครั้ง กรุณาเข้าสู่ระบบใหม่").
   - "ลืม PIN / เข้าสู่ระบบใหม่" link on PIN screen → logs out and navigates to `/login`.
3. **Router Auth + PIN Guard (`app/app.dart`):**
   - Startup checks `AuthController.restoreSession()` + `PinController.hasPin()`:
     - Unauthenticated → `/login`
     - Authenticated + no PIN set → `/pin/setup`
     - Authenticated + PIN locked → `/pin/unlock`
     - Authenticated + PIN unlocked → `/route`
   - Add Logout button in Settings (`PrinterSettingsScreen` or Account card at top of Settings tab).
4. **Instant Auto-Logout on `SESSION_REVOKED_OTHER_DEVICE`:**
   - In `AuthInterceptor.onError`: if `401` response body has `code == "SESSION_REVOKED_OTHER_DEVICE"`, do **NOT** attempt token refresh — immediately invoke `authController.forceLogout(reason: 'บัญชีนี้ถูกเข้าสู่ระบบจากอุปกรณ์อื่น ระบบออกจากระบบอัตโนมัติ')` (clears tokens + PIN, preserves unsynced Drift readings, redirects to `/login` with destructive banner).
   - In `WaterSmartBillApp` (`WidgetsBindingObserver`): on `AppLifecycleState.resumed`, if authenticated and online, call `GET /api/v1/auth/sessions/verify` — if `401 SESSION_REVOKED_OTHER_DEVICE`, triggers immediate auto-logout!

### 4.5 Local Keycloak Fix & 200-Meter Bulk Seed
1. **Local Keycloak Fix (`deploy/docker-compose.yml`):**
   - Add `JAVA_OPTS_APPEND: "${KEYCLOAK_JAVA_OPTS:--XX:UseSVE=0}"` to `keycloak` service so OpenJDK 21 runs cleanly on Apple Silicon Colima VZ without `SIGABRT`.
   - Support `KEYCLOAK_PUBLIC_URL=http://192.168.1.148:8081` when launching for physical phone testing over Wi-Fi.
2. **200-Meter Bulk Seed Script (`deploy/scripts/seed-demo-200-meters.sql`):**
   - Idempotent SQL script (safe to run multiple times) for `org_id = 1`:
     - Creates 4 `meter_routes`: `สายจด หมู่ 1 (บ้านหัวนา)`, `สายจด หมู่ 2 (บ้านกลาง)`, `สายจด หมู่ 3 (บ้านหนองบัว)`, `สายจด หมู่ 4 (บ้านโคกสูง)`
     - Creates 200 realistic Thai `meters` (`HSG-0001` .. `HSG-0200`) distributed evenly across the 4 routes & zones, with realistic `last_meter_recording` values (50–1,200 units)
     - Seeds ~35 meters as already recorded in the active billing period so both "ยังไม่จด" (~165) and "จดแล้ว" (~35) tabs + progress bar show realistic state immediately!

---

## 5. Calls Made by Assistant (For Your Review)
- **Unsynced offline readings on Device 1 when auto-logged out:** Preserved in Drift SQLite (only tokens + PIN are cleared) so field work is never lost.
- **PIN length & lockout:** 6-digit PIN with 5-attempt lockout before requiring full Keycloak re-login.
- **Seed volume:** 200 meters split into 4 routes (50 meters each), kept in `deploy/scripts/seed-demo-200-meters.sql` (not in production migrations so Supabase stays clean).

---

## 6. Security & Verification Plan
- **Security (`hunt-jwt`, `hunt-auth-bypass`, `hunt-idor`, `evidence-hygiene`):**
  - Validate `RS256` / claims + `jti` blacklist + `X-Device-Id` active session match on backend.
  - Never log tokens, PINs, or `X-Device-Id` secrets; store PIN only as salted SHA-256 hash in `flutter_secure_storage`.
- **Verification:**
  - Go unit tests: `SessionRegistry` register/verify/revoke-previous, `401 SESSION_REVOKED_OTHER_DEVICE` on Device 1 after Device 2 logs in, `go test -v ./...`.
  - Flutter unit & widget tests: `PinStorageService` hash/verify/lockout, `PinSetupScreen` & `PinLockScreen`, `AuthInterceptor` instant force-logout on `SESSION_REVOKED_OTHER_DEVICE`, GoRouter auth/PIN redirect guard, `flutter analyze` & `flutter test`.
  - Live end-to-end test: start fixed Keycloak on `:8081`, run 200-meter seed, build real-flow Release APK (no `DEV_DEMO_TOKEN`), verify Login → PIN → 200 meters UI → Device 2 login revoking Device 1!
