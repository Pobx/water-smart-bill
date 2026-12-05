# Design Doc: Ephemeral OCR-Only Meter Photos (Immediate Deletion, Zero Storage/Upload)

- **Date:** 2026-12-05
- **Status:** Draft — Pending User Approval
- **Scope:** Flutter Mobile App (`mobile-flutter/app/`), Web Frontend (`frontend-react/`), Go Backend (`backend-go/`)

---

## 1. Intent & Why

Meter photos are needed **strictly as temporary input for OCR digit recognition**. Keeping photos on devices or uploading them to the Hostinger VPS consumes NVMe disk space, mobile bandwidth, and introduces unnecessary citizen property photo retention.

After OCR completes — **whether recognition succeeds or fails** — the image must be deleted immediately and never stored or uploaded anywhere in the system.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Flutter App:** Delete both the raw camera capture file and any cropped/processed temporary image inside a `try / finally` block immediately after ML Kit OCR finishes (success or failure). Return only `OcrParseResult` (digits + confidence) to `ReadingScreen`. Never save `photoLocalPath` in Drift or upload meter photos in `SyncEngine`.
- **Web App (React):** Immediately clear `capturedPhotoUrl` (in-memory data URL / object URL) after OCR completes (success or failure) and always send `reading_photo_url: ""` when saving meter readings.
- **Go Backend:** Reject meter photo storage (`POST /api/v1/tabwater/readings/photo` returns `410 Gone` with ProblemDetail explaining photos are ephemeral OCR-only) and force `reading_photo_url = ""` on meter reading creation/sync so no meter photo files are ever written to `UPLOAD_DIR/meters`.
- **OpenAPI:** Sync `backend-go/api/openapi.yaml` to reflect removal/deprecation of meter photo storage.

### Non-Goals
- Dropping the existing `reading_photo_url` SQL column in PostgreSQL migrations (kept empty `""` to preserve historical schema compatibility).
- Removing homeowner avatar uploads (`/api/v1/users/:id/avatar`) or incident photo uploads (this change applies strictly to meter reading OCR photos).

### Anti-Goals
- Leaving orphaned temporary camera files in Android/iOS cache directories on OCR errors or user cancellation.
- Allowing arbitrary clients to bypass the client change and still upload meter photos to the VPS disk (`hunt-file-upload` / storage DoS prevention).

---

## 3. Approaches Considered

| Approach | Summary | Tradeoffs | Decision |
|---|---|---|---|
| **1. Ephemeral Delete Everywhere + Disable Backend Upload (`410 Gone`)** | Delete temp image in `finally` on Flutter & Web; remove photo sync step; backend rejects `/tabwater/readings/photo` with `410 Gone` and strips `reading_photo_url`. | Zero disk growth on VPS, prevents rogue uploads, simpler & faster mobile sync. | **Selected** |
| **2. Client-Side Delete Only** | Delete image in Flutter & Web, keep backend upload endpoint active. | Still exposes VPS disk to unauthorized/legacy uploads. | Rejected |

---

## 4. Detailed Changes by Subsystem

### 4.1 Flutter Mobile (`mobile-flutter/app/`)
1. **`MeterCameraScreen` (`lib/features/reading/presentation/meter_camera_screen.dart`):**
   - Wrap capture → crop/process → ML Kit OCR in `try / finally`.
   - In `finally`, unconditionally delete both raw `XFile` and processed temporary `File` (`if (await f.exists()) await f.delete()`).
   - Change `MeterCameraCaptureResult` so it no longer requires/carries a persisted `photoLocalPath` — only `OcrParseResult? ocrResult`.
2. **`ReadingFormController` & `ReadingScreen`:**
   - Update `applyOcrCapture({OcrParseResult? ocr})` to pre-fill digits & confidence badge without storing `photoLocalPath`.
   - Update UI copy from `"แนบรูปถ่ายมิเตอร์แล้ว"` to `"อ่านเลขจาก OCR แล้ว (ลบรูปอัตโนมัติ)"` and always show `"สแกน OCR"` / `"สแกนใหม่"`.
3. **`SyncEngine` (`lib/core/sync/sync_engine.dart`):**
   - Remove step 1 (uploading pending meter photos to `/api/v1/tabwater/readings/photo`) and always send `photo_url: null` / omitted in `/api/v1/tabwater/readings/sync`.
   - Keep `photoLocalPath` column in Drift nullable/unused (always `null`) to avoid unnecessary destructive DB migration.

### 4.2 Web Frontend (`frontend-react/`)
1. **`useFieldReader.ts` & `FieldReaderScreen.tsx`:**
   - After OCR completes (in `finally` on both live camera capture and uploaded image file), immediately clear `capturedPhotoUrl` (`setCapturedPhotoUrl(null)`) and revoke any Object URL.
   - Always send `reading_photo_url: ''` in save/update payloads and remove the `"✓ แนบเป็นหลักฐานการจดมิเตอร์อัตโนมัติ (reading_photo_url)"` banner; show `"อ่านเลข OCR เสร็จแล้ว (ลบรูปออกทันที)"` instead.

### 4.3 Go Backend (`backend-go/`)
1. **`UploadMeterReadingPhoto` (`adapters/web/rest/handler/water_bill_rest.go`):**
   - Return `410 Gone` (`ProblemDetail`: `"meter reading photos are ephemeral for OCR only and are no longer stored"`) — never write to `UPLOAD_DIR/meters`.
2. **Reading & Sync Handlers (`RecordMeterReading`, `SyncOfflineReadings`):**
   - Sanitize `ReadingPhotoURL = ""` so no photo URL is persisted.
3. **`backend-go/api/openapi.yaml`:**
   - Update `/api/v1/tabwater/readings/photo` documentation to `410 Gone` (deprecated/disabled).

---

## 5. Verification Plan
- **Go:** Update & run `cd backend-go && go test -v ./...` verifying `POST /api/v1/tabwater/readings/photo` returns `410 Gone` and writes zero files.
- **React:** Update & run `cd frontend-react && npm test && npm run build` verifying photo is cleared immediately after OCR and `reading_photo_url` is `""`.
- **Flutter:** Update & run `cd mobile-flutter/app && flutter analyze && flutter test` verifying temp camera & processed files are deleted in `finally` on both OCR success and failure, and `SyncEngine` never calls `/readings/photo`.
- **Live Build:** Update `water-backend` container & rebuild Android `app-local-release.apk`.
