# Design Doc: Mobile Smart Offline-First Auto-Fetch, Server ETag (`304 Not Modified`), Skeleton Loading & Submit Overlay UX

- **Date:** 2026-12-05
- **Status:** Draft — Pending User Approval
- **Scope:** Go Backend (`backend-go/`) + Flutter Mobile App (`mobile-flutter/app/`)

---

## 1. Intent & Why

Currently, the Flutter Field Reader app has three UX and synchronization gaps:
1. Opening the app on a fresh device shows an empty screen until the user manually discovers and taps the top-right cloud download icon.
2. Pulling data from `/api/v1/tabwater/offline-bundle` always re-downloads and re-ingests the full JSON payload without checking whether local data already matches the server.
3. Loading states use bare `CircularProgressIndicator` spinners without skeleton placeholders, error screens do not consistently provide a centered **"ลองใหม่อีกครั้ง"** (Retry) button, and submit actions do not lock the screen with an indicator overlay to prevent accidental double-submission.

This design solves all three while preserving the app's **Offline-First** field-reader resilience.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Smart Offline-First Auto-Fetch:** Automatically fetch initial data on app launch when local DB is empty (showing Skeleton Loading); when local DB already has data, render immediately and silently revalidate in the background.
- **Server `ETag` / `If-None-Match` (`304 Not Modified`):** Compute a deterministic weak/strong SHA-256 ETag of the offline bundle on the Go backend (scoped per tenant `org_id` + optional `zone_id`), store it in Drift `sync_state`, and skip payload transfer & DB upsert on `304 Not Modified`.
- **Skeleton Loading + Centered Retry:** Render skeleton placeholders (`AppListSkeleton`, `AppFormSkeleton`) before initial UI renders; on failure with no cached data, always render a centered `AppErrorRetryView` with a **"ลองใหม่อีกครั้ง"** button.
- **Submit Indicator Overlay + Duplicate-Submit Prevention:** On all data submission actions (save reading, sync queue, login, manual refresh when data exists), show a full-screen `AppLoadingOverlay` (`ModalBarrier` + `AbsorbPointer`) and disable submit buttons until the request completes (success or error).
- **Token Expiration Safety:** Preserve existing `AuthInterceptor` single-flight `401` refresh + replay and ensure local unsynced readings (`pending`/`syncing`) are never lost or overwritten.

### Non-Goals
- Changing meter reading save from Offline-First local queue to synchronous server-only submission (readings still save to Drift SQLite first and sync via `SyncEngine` so field readers can work without signal).
- Delta/incremental row-level sync protocols (ETag on the full bundle is sufficient and simpler for municipality-scale meter counts).

### Anti-Goals
- Blocking field readers from viewing cached meters when offline (no forced online-only loading gate on subsequent launches).
- Leaking cross-tenant data via shared ETag caches (ETag must be computed from the tenant-scoped response payload only).

---

## 3. Approaches Considered

| Approach | Summary | Tradeoffs | Decision |
|---|---|---|---|
| **1. Smart Offline-First Auto-Fetch + Server ETag (`304`)** | Auto-fetch with Skeleton on empty DB; render cache immediately + silent ETag revalidation when DB has data; full-screen overlay + button lock on submit. | Best UX (zero manual step on first open), true offline resilience, minimal bandwidth via `304 Not Modified`. Requires small Go + Drift schema update. | **Selected** |
| **2. Smart Auto-Fetch + Client TTL Only** | Same UX, but checks `last_bundle_at` timestamp locally without backend ETag. | No backend change, but cannot detect whether server data changed within/outside TTL and always re-downloads full JSON. | Rejected |
| **3. Online-First on Every Launch** | Always show Skeleton and wait for API on every app open. | Breaks Offline-First requirement when signal is absent in rural areas. | Rejected |

---

## 4. Detailed Design

### 4.1 Backend (`backend-go/`) — ETag & `304 Not Modified`
- **File:** `backend-go/adapters/web/rest/handler/water_bill_rest.go` (`GetOfflineBundle`)
- After `h.Service.GetOfflineBundle(ctx, claims, zoneID)` returns the tenant-scoped `bundle`:
  1. Marshal `bundle` to canonical JSON bytes (`json.Marshal(bundle)`).
  2. Compute strong ETag: `etag := fmt.Sprintf("\"%x\"", sha256.Sum256(payload))`.
  3. Always set response headers:
     - `ETag: <etag>`
     - `Cache-Control: private, no-cache` (ensures proxies never cache cross-tenant responses and clients always revalidate).
  4. Compare `c.Request().Header.Get("If-None-Match")` against `etag` (handling optional `W/` prefix or comma-separated list cleanly).
  5. If matched → return `c.NoContent(http.StatusNotModified)` (`304`).
  6. Otherwise → return `200 OK` with `application/json` and the marshaled `payload`.
- **OpenAPI:** Document `If-None-Match` request header, `ETag` response header, and `304` response on `/api/v1/tabwater/offline-bundle` in `backend-go/api/openapi.yaml`.

### 4.2 Mobile Local DB (`mobile-flutter/app/lib/core/db/app_database.dart`)
- Store `bundleEtag` (`TextColumn` nullable) in `sync_state` table (or `key`/`value` metadata; adding nullable `bundle_etag` column in `SyncState` with Drift schema migration `schemaVersion` bump `1 -> 2` + `onUpgrade` `addColumn`).
- Expose `getBundleEtag()` and save `bundleEtag` atomically inside `upsertBundle(..., etag: etag)` (and update `lastBundleAt` on `304 Not Modified` via `touchLastBundleAt()`).
- Keep existing **Dirty Meter Protection** unchanged: meters with `pending`/`syncing` readings never have their `lastMeterRecording` overwritten by server pulls.

### 4.3 Mobile Fetch & Revalidation Flow (`BootstrapRepository` & `BootstrapController`)

```mermaid
sequenceDiagram
    actor User as เจ้าหน้าที่
    participant Screen as RouteMetersScreen
    participant Ctrl as BootstrapController
    participant DB as Drift SQLite
    participant API as Go Backend (/offline-bundle)

    User->>Screen: เปิดหน้า "สายจดมิเตอร์"
    Screen->>DB: ตรวจข้อมูลในเครื่อง (totalCount)
    alt DB ว่าง (เปิดครั้งแรก)
        Screen->>Ctrl: auto-fetch (แสดง AppListSkeleton)
        Ctrl->>API: GET /tabwater/offline-bundle (ไม่มี If-None-Match)
        alt 200 OK
            API-->>Ctrl: 200 + ETag + JSON
            Ctrl->>API: GET /tabwater/meter-routes
            Ctrl->>DB: upsertBundle() + เก็บ bundleEtag
            DB-->>Screen: Render การ์ดมิเตอร์
        else Error / No Network
            API--xCtrl: Error
            Ctrl-->>Screen: แสดง AppErrorRetryView กลางหน้าจอ + ปุ่ม "ลองใหม่อีกครั้ง"
        end
    else DB มีข้อมูลอยู่แล้ว
        DB-->>Screen: Render การ์ดมิเตอร์ทันที (0ms)
        Screen->>Ctrl: silentRefresh() เบื้องหลัง (ไม่บังหน้าจอ)
        Ctrl->>DB: อ่าน bundleEtag เดิม
        Ctrl->>API: GET /tabwater/offline-bundle (If-None-Match: <etag>)
        alt 304 Not Modified
            API-->>Ctrl: 304 (ข้อมูลเท่ากับ Server แล้ว)
            Ctrl->>DB: touchLastBundleAt() (ไม่ต้อง upsert ซ้ำ)
        else 200 OK (มีข้อมูลใหม่)
            API-->>Ctrl: 200 + ETag ใหม่ + JSON
            Ctrl->>API: GET /tabwater/meter-routes
            Ctrl->>DB: upsertBundle() (ปกป้อง dirty meters)
            DB-->>Screen: อัปเดต UI อัตโนมัติผ่าน Stream
        else Error (ไม่มีเน็ต)
            API--xCtrl: Silent ignore (คงข้อมูลในเครื่องไว้ทำงานต่อ)
        end
    end
```

- `Dio` options for `offline-bundle`: set `validateStatus: (s) => s != null && ((s >= 200 && s < 300) || s == 304)` so `304 Not Modified` is handled cleanly as `BootstrapResult(notModified: true, ...)` rather than throwing `DioException`.
- On **401 Unauthorized** during auto-fetch or sync: `AuthInterceptor` performs single-flight token refresh and replays the request once; if refresh token is also expired, local pending data remains intact and user is prompted to re-authenticate.

### 4.4 Shared Loading, Retry & Submit Overlay UI (`lib/shared/ui/`)
1. **`AppSkeletonBox` / `AppListSkeleton` / `AppFormSkeleton`** (`app_skeleton.dart`):
   - Smooth pulsing skeleton placeholders matching card/form geometry (theme-aware Light/Dark).
   - Shown on:
     - `RouteMetersScreen`: while `vm.isLoading` or initial `BootstrapLoading` with empty DB.
     - `ReadingScreen`: while `ReadingLoading`.
     - `SyncQueueScreen`: while `syncQueueReadingsProvider` is initially loading.
2. **`AppErrorRetryView`** (`app_error_retry_view.dart`):
   - Always centered (`Center`) with error icon, Thai title/message, and prominent **"ลองใหม่อีกครั้ง"** button.
   - Shown on:
     - `RouteMetersScreen`: `BootstrapError` when DB is empty.
     - `ReadingScreen`: `ReadingFailed` when no meter data loaded.
     - `SyncQueueScreen`: `readingsAsync.hasError`.
3. **`AppLoadingOverlay`** (`app_loading_overlay.dart`):
   - Full-screen `ModalBarrier(dismissible: false)` + `AbsorbPointer` + centered indicator card with Thai status message.
   - Blocks all taps & disables submit buttons (`AppButton(isLoading: true)`) until the async operation finishes (both success and error paths via `try/finally` / Riverpod state transitions).
   - Applied to:
     - `ReadingScreen`: during `ReadingSaving` (Save / Save & Print).
     - `SyncQueueScreen`: during `syncState.isSyncing` (Sync Now / Retry failed item).
     - `LoginScreen`: during `AuthLoading`.
     - `RouteMetersScreen`: during manual cloud refresh when data already exists.

---

## 5. Security & Verification Plan

- **Multi-Tenant Safety (`hunt-idor`):** ETag is calculated strictly from the already tenant-scoped `bundle` returned for `GetClaims(c).OrgID` and includes `Cache-Control: private, no-cache`.
- **No Secret Leakage (`evidence-hygiene`):** Never log `Authorization`, `If-None-Match` tokens, or PII.
- **Verification (TDD + Evidence):**
  - Go unit tests: `GetOfflineBundle` returns `ETag` + `Cache-Control: private, no-cache`, returns `304 Not Modified` on matching `If-None-Match`, returns `200` with new `ETag` when data changes.
  - Flutter unit/widget tests: Drift migration `v1 -> v2` (`bundleEtag`), `BootstrapRepository` `304` handling & `If-None-Match` header, `RouteMetersScreen` auto-fetch Skeleton → Data / Error Retry, `AppLoadingOverlay` blocking duplicate taps and re-enabling after response.
  - Full test suites: `cd backend-go && go test -v ./...` and `cd mobile-flutter/app && flutter test && flutter analyze`.
  - Rebuild updated `water-backend` + Android `app-local-release.apk` and test live on connected device.
