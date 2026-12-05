# Implementation Plan: Smart Offline-First Auto-Fetch, Server ETag (`304`), Skeleton Loading & Submit Overlay

**Design Doc:** `docs/superpowers/specs/2026-12-05-mobile-smart-fetch-etag-and-loading-ux-design.md`
**Branch:** `feat/mobile-skeleton-retry-and-submit-overlay`

## Tasks

### Task 1: Go Backend `ETag` / `If-None-Match` (`304 Not Modified`) (TDD)
- **Files:**
  - `backend-go/adapters/web/rest/server_test.go`
  - `backend-go/adapters/web/rest/handler/water_bill_rest.go`
  - `backend-go/api/openapi.yaml`
- **Steps:**
  1. Write failing test in `server_test.go`: `GET /api/v1/tabwater/offline-bundle` returns `ETag` + `Cache-Control: private, no-cache`, and a second request with `If-None-Match: <etag>` returns `304 Not Modified` with empty body.
  2. Implement SHA-256 ETag computation + `If-None-Match` matching (`etagMatches`) in `GetOfflineBundle`.
  3. Document `If-None-Match`, `ETag`, and `304` in `backend-go/api/openapi.yaml`.
  4. Verify: `cd backend-go && go test -v ./...`.

### Task 2: Flutter Drift `sync_state.bundle_etag` (`schemaVersion: 2`)
- **Files:**
  - `mobile-flutter/app/lib/core/db/app_database.dart`
  - `mobile-flutter/app/lib/core/db/app_database.g.dart` (generated)
  - `mobile-flutter/app/test/core/db/app_database_test.dart`
- **Steps:**
  1. Add nullable `TextColumn get bundleEtag => text().nullable()();` to `SyncState`.
  2. Bump `schemaVersion => 2` and add `onUpgrade` `if (from < 2) await m.addColumn(syncState, syncState.bundleEtag);`.
  3. Add `getBundleEtag()`, `touchLastBundleAt(DateTime)`, and optional `String? etag` param on `upsertBundle`.
  4. Run `dart run build_runner build --delete-conflicting-outputs`.
  5. Add unit test verifying `bundleEtag` persistence and `touchLastBundleAt`.

### Task 3: Flutter `BootstrapRepository` & `BootstrapController` (`If-None-Match` + `304` + `silentRefresh`)
- **Files:**
  - `mobile-flutter/app/lib/features/bootstrap/data/bootstrap_repository.dart`
  - `mobile-flutter/app/lib/features/bootstrap/application/bootstrap_controller.dart`
  - `mobile-flutter/app/test/core/db/app_database_test.dart`
- **Steps:**
  1. Add `final bool notModified` (default `false`) to `BootstrapResult`.
  2. In `BootstrapRepository.fetchAndIngestBundle`: read stored `etag = await _database.getBundleEtag()`, send `If-None-Match` header if non-empty, accept HTTP `304` via `validateStatus`.
  3. On `304`: call `_database.touchLastBundleAt(syncedAt)` and return `BootstrapResult(notModified: true, ...)`.
  4. On `200`: capture `ETag` response header, fetch `meter-routes`, call `upsertBundle(..., etag: responseEtag)`.
  5. Add `silentRefresh()` on `BootstrapController` (does not emit `BootstrapLoading` or `BootstrapError`, silently ignores offline errors, prevents concurrent overlap).
  6. Add unit tests for `If-None-Match` header, `304 Not Modified` skip-upsert, and `200` ETag storage.

### Task 4: Flutter `RouteMetersScreen` Smart Auto-Fetch + Skeleton/Retry/Overlay Verification
- **Files:**
  - `mobile-flutter/app/lib/features/route_meters/presentation/route_meters_screen.dart`
  - `mobile-flutter/app/test/features/route_meters/route_meters_screen_test.dart`
- **Steps:**
  1. Add an opt-in/default `autoFetchOnStart = true` (or smart trigger once `vm.isLoading == false`):
     - When `vm.totalCount == 0` on initial load → automatically trigger `refreshBundle()` once (showing `AppListSkeleton`, or `AppErrorRetryView` on failure).
     - When `vm.totalCount > 0` on initial load → render cached meters immediately and trigger `silentRefresh()` once in background (no skeleton, no blocking overlay).
  2. Ensure existing widget tests remain deterministic (override or mock bootstrap cleanly when needed) and add widget tests for auto-fetch Skeleton → Data and Error → Centered Retry!

### Task 5: Full Verification, Live Update & Git Merge
- Run `cd backend-go && go test -v ./...`
- Run `cd mobile-flutter/app && flutter analyze && flutter test`
- Cross-compile & update `water-backend` container with new ETag endpoint, verify `ETag` + `304` via `curl`
- Rebuild Android `app-local-release.apk` (pointing to `http://192.168.1.148`) and install on connected device
- Commit, push `feat/mobile-skeleton-retry-and-submit-overlay`, merge into `main`, and push `origin main`.
