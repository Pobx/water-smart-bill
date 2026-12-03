# Flutter Mobile Field Reader — MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** พัฒนาแอป Flutter (Android 10+, `minSdk = 29`) สำหรับเจ้าหน้าที่จดมิเตอร์ภาคสนามแบบ Offline-First พร้อมการพิมพ์ใบแจ้งหนี้ผ่าน Bluetooth Classic SPP / BLE ที่รวดเร็ว และซิงค์ข้อมูลแบบ Idempotent กับ Go Backend

**Architecture:** **Clean Architecture + Vertical Slice Architecture** ภายใต้ `mobile-flutter/` — แต่ละ Vertical Slice (`lib/features/<slice>/`) จบครบในตัวเอง (`domain/`, `application/`, `data/`, `presentation/` + barrel `<slice>.dart`) ใช้ร่วมกันเฉพาะ `core/` (Drift SQLite SSOT + Outbox, Dio, Router) และ `shared/ui/` (shadcn-inspired Design System) รวมถึง pure Dart packages `packages/billing_core` และ `packages/thermal_printing`

**Tech Stack:** Flutter (Android 10+, `minSdk = 29`), Dart 3.10+, Riverpod, Drift (SQLite/SQLCipher), Dio, `go_router`, `flutter_appauth` (Keycloak PKCE), `esc_pos_utils_plus`, `print_bluetooth_thermal` / `flutter_blue_plus`, `google_mlkit_text_recognition`

**Spec:** `docs/superpowers/specs/2026-12-03-flutter-mobile-meter-reader-design.md` | **ADR:** `docs/adr/0012-flutter-mobile-field-reader-and-native-bluetooth-printing.md`

## Global Constraints

- Target platform Phase 1 MVP: **Android only**, `minSdk = 29` (Android 10+).
- Bluetooth permissions ต้องรองรับทั้ง Android 10–11 (`ACCESS_FINE_LOCATION`) และ Android 12+ (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`).
- UI อ่านข้อมูลจาก Drift stream เท่านั้น — ห้ามเรียก remote API จาก Widget โดยตรง.
- ทุก reading ที่บันทึกต้องสร้าง `client_reading_id` (UUIDv4) และใช้ `billing_core` ที่ผ่าน Golden Test ร่วมกับ Go/TS.
- OCR เป็น Assisted Input เท่านั้น — ห้ามบันทึกอัตโนมัติโดยไม่ผ่านการยืนยันจากเจ้าหน้าที่.
- ห้าม log token, PII ของลูกบ้าน หรือพิกัด GPS (`evidence-hygiene`).

## Completed Prerequisites (Done)

- [x] **ADR 0012** (`docs/adr/0012-flutter-mobile-field-reader-and-native-bluetooth-printing.md`)
- [x] **BCR-1:** `POST /api/v1/tabwater/readings/photo` (magic-bytes MIME validation, ≤ 5 MB)
- [x] **BCR-2:** Keycloak public PKCE client `water-mobile` ใน `deploy/keycloak/realm-water.json`
- [x] **`mobile-flutter/packages/billing_core`:** Pure Dart progressive calculator + Golden Test 100% parity กับ `backend-go/application/testdata/progressive_water_bill.golden.json`

---

## Task 1 (E0): Scaffold `mobile-flutter/app` + Design System (`shared/ui`)

**Files:**
- Create: `mobile-flutter/app/` (via `flutter create --org th.go.watersmartbill --platforms=android app`)
- Modify: `mobile-flutter/app/android/app/build.gradle.kts` (`minSdk = 29`)
- Create: `mobile-flutter/app/lib/shared/ui/tokens.dart` (zinc + `#0369A1`, Sarabun/Kanit)
- Create: `mobile-flutter/app/lib/shared/ui/app_button.dart`, `app_card.dart`, `app_badge.dart`, `numeric_keypad.dart`
- Test: `mobile-flutter/app/test/shared/ui/app_button_test.dart`

- [ ] **Step 1:** สร้าง Flutter app (`minSdk = 29`) และเพิ่ม dependencies (`flutter_riverpod`, `go_router`, `drift`, `dio`, `flutter_appauth`, `flutter_secure_storage`, `billing_core` path dep)
- [ ] **Step 2:** เขียน widget tests สำหรับ `AppButton` (56dp CTA), `AppBadge`, `NumericKeypad` (RED → GREEN)
- [ ] **Step 3:** Run `flutter analyze && flutter test` → PASS
- [ ] **Step 4:** Commit `feat(mobile): scaffold Flutter Android app and shadcn-inspired design system`

---

## Task 2 (E1): Auth (Keycloak PKCE `water-mobile`) + Secure Token Store

**Files:**
- Create: `mobile-flutter/app/lib/features/auth/data/keycloak_auth_repository.dart`
- Create: `mobile-flutter/app/lib/features/auth/application/auth_controller.dart`
- Create: `mobile-flutter/app/lib/features/auth/presentation/login_screen.dart`
- Create: `mobile-flutter/app/lib/core/network/auth_interceptor.dart`
- Test: `mobile-flutter/app/test/features/auth/auth_controller_test.dart`

- [ ] **Step 1:** เขียน unit tests: login PKCE สำเร็จ, 401 single-flight refresh, และ **offline refresh failure ต้องไม่ logout ผู้ใช้** (RED → GREEN)
- [ ] **Step 2:** Implement `flutter_appauth` (`clientId: water-mobile`, `redirectUrl: th.go.watersmartbill://oauth/callback`, scopes `openid profile offline_access`) + `flutter_secure_storage`
- [ ] **Step 3:** Run `flutter test test/features/auth/` → PASS
- [ ] **Step 4:** Commit `feat(mobile-auth): Keycloak PKCE login and offline-safe token refresh`

---

## Task 3 (E2): Drift Local DB Schema + Offline Bundle Bootstrap

**Files:**
- Create: `mobile-flutter/app/lib/core/db/app_database.dart` (`org_profile`, `periods`, `rate_configs`, `rate_tiers`, `routes`, `meters`, `readings`, `print_jobs`, `printer_profiles`, `sync_state`)
- Create: `mobile-flutter/app/lib/features/bootstrap/data/bootstrap_repository.dart`
- Test: `mobile-flutter/app/test/core/db/app_database_test.dart`

- [ ] **Step 1:** เขียน Drift in-memory DB tests: insert bundle, protect `pending` readings from being overwritten on re-pull, effective `last_meter` calculation (RED → GREEN)
- [ ] **Step 2:** Implement Drift tables + `GET /api/v1/tabwater/offline-bundle` + `GET /api/v1/tabwater/meter-routes` ingestion
- [ ] **Step 3:** Run `flutter test test/core/db/` → PASS
- [ ] **Step 4:** Commit `feat(mobile-db): Drift offline-first schema and bundle bootstrap`

---

## Task 4 (E3): Route Meters List Screen (Search + Tabs + Progress)

**Files:**
- Create: `mobile-flutter/app/lib/features/route_meters/presentation/route_meters_screen.dart`
- Create: `mobile-flutter/app/lib/features/route_meters/application/route_meters_controller.dart`
- Test: `mobile-flutter/app/test/features/route_meters/route_meters_screen_test.dart`

- [ ] **Step 1:** เขียน widget tests: search by house_no/name/meternumber, segmented tabs `ยังไม่จด (N)` / `จดแล้ว (M)`, route filter, FAB `ถัดไป` (RED → GREEN)
- [ ] **Step 2:** Implement screen watching Drift streams via Riverpod
- [ ] **Step 3:** Run `flutter test test/features/route_meters/` → PASS
- [ ] **Step 4:** Commit `feat(mobile-route): searchable meter list with pending/recorded tabs`

---

## Task 5 (E4): Meter Reading Entry Screen + Live Calculation + Save to Outbox

**Files:**
- Create: `mobile-flutter/app/lib/features/reading/application/reading_form_controller.dart` (`ReadingFormState` sealed state machine)
- Create: `mobile-flutter/app/lib/features/reading/presentation/reading_screen.dart`
- Create: `mobile-flutter/app/lib/features/reading/presentation/reading_saved_sheet.dart`
- Test: `mobile-flutter/app/test/features/reading/reading_form_controller_test.dart`

- [ ] **Step 1:** เขียน tests: live `billing_core` preview, warning เมื่อเลขน้อยกว่าครั้งก่อนหรือสูงผิดปกติ (> 3x), save transaction ลง Drift (`sync_status = pending`, UUIDv4 `client_reading_id`) และ enqueue `PrintJob` โดยไม่ block UI (RED → GREEN)
- [ ] **Step 2:** Implement controller, odometer-style input + `NumericKeypad`, sticky bottom bar (`บันทึก` / `บันทึก & พิมพ์`), และ bottom sheet ไปบ้านถัดไป
- [ ] **Step 3:** Run `flutter test test/features/reading/` → PASS
- [ ] **Step 4:** Commit `feat(mobile-reading): meter entry form, live bill preview, and transactional outbox`

---

## Task 6 (E5): `thermal_printing` Package (Strategy Transport + Renderer + Async Queue)

**Files:**
- Create: `mobile-flutter/packages/thermal_printing/` (`PrinterTransport`, `ReceiptRenderer`, `FakePrinterTransport`, `SppPrinterTransport`, `BlePrinterTransport`, `Cp874TextRenderer`, `RasterReceiptRenderer`, `PrintQueueService`)
- Create: `mobile-flutter/app/lib/features/printing/presentation/printer_settings_screen.dart`
- Test: `mobile-flutter/packages/thermal_printing/test/print_queue_test.dart`

- [ ] **Step 1:** เขียน unit tests ด้วย `FakePrinterTransport`: enqueue → render → send → done, auto-retry ≤ 2 ครั้งเมื่อ disconnect, reprint จาก `ReceiptSnapshot` มีคำว่า "สำเนา", และ dual permission check (Android 10–11 Location vs Android 12+ `BLUETOOTH_SCAN/CONNECT`) (RED → GREEN)
- [ ] **Step 2:** Implement `Cp874TextRenderer`, `RasterReceiptRenderer` (`GS v 0`), `SppPrinterTransport`, `BlePrinterTransport`, และ Pairing + Capability Test UI
- [ ] **Step 3:** Run `dart test` ใน `packages/thermal_printing` และ `flutter test` → PASS
- [ ] **Step 4:** Commit `feat(mobile-print): persistent Bluetooth SPP/BLE transport, Thai text/raster renderer, and async print queue`

---

## Task 7 (E6): Sync Engine (Photo Upload + Idempotent Batch Sync + Backoff)

**Files:**
- Create: `mobile-flutter/app/lib/core/sync/sync_engine.dart`
- Create: `mobile-flutter/app/lib/features/sync/presentation/sync_queue_screen.dart`
- Test: `mobile-flutter/app/test/core/sync/sync_engine_test.dart`

- [ ] **Step 1:** เขียน tests ด้วย `http_mock_adapter` + in-memory Drift DB: อัปโหลดรูปผ่าน `POST /api/v1/tabwater/readings/photo` ก่อน → ส่ง `POST /api/v1/tabwater/readings/sync` (batch ≤ 50) → จับคู่ `client_reading_id` → mark `synced` / `synced_with_diff`, backoff เมื่อ 5xx, และบล็อก logout เมื่อมีรายการค้าง (RED → GREEN)
- [ ] **Step 2:** Implement `SyncEngine` + `WorkManager` registration + `SyncQueueScreen`
- [ ] **Step 3:** Run `flutter test test/core/sync/` → PASS
- [ ] **Step 4:** Commit `feat(mobile-sync): idempotent outbox sync engine, photo upload, and sync queue UI`

---

## Task 8 (E7): Camera ROI Overlay + On-Device ML Kit OCR

**Files:**
- Create: `mobile-flutter/app/lib/features/reading/data/mlkit_ocr_service.dart`
- Create: `mobile-flutter/app/lib/features/reading/presentation/meter_camera_screen.dart`
- Test: `mobile-flutter/app/test/features/reading/ocr_parser_test.dart`

- [ ] **Step 1:** เขียน unit tests สำหรับ digit extraction regex + sanity check + EXIF strip & JPEG compression (≤ 500 KB) (RED → GREEN)
- [ ] **Step 2:** Implement camera ROI overlay + flash toggle + `google_mlkit_text_recognition` (Assisted Input เท่านั้น — แก้ไขได้เสมอ)
- [ ] **Step 3:** Run `flutter test` → PASS
- [ ] **Step 4:** Commit `feat(mobile-ocr): camera ROI capture and on-device ML Kit assisted OCR`

---

## Final Verification

- [ ] `cd mobile-flutter/packages/billing_core && dart test` — 100% Golden parity PASS
- [ ] `cd mobile-flutter/packages/thermal_printing && dart test` — all PASS
- [ ] `cd mobile-flutter/app && flutter analyze && flutter test` — 0 warnings, all PASS
- [ ] Phase 0 Hardware Benchmark (เมื่อได้รุ่นเครื่องพิมพ์ Q1): วัด `t_first_paper` ≥ 30 ครั้งต่อ combination บนเครื่องจริง
