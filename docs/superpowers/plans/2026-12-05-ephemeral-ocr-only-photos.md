# Implementation Plan: Ephemeral OCR-Only Meter Photos (Go + React + Flutter)

**Design Doc:** `docs/superpowers/specs/2026-12-05-ephemeral-ocr-only-photos-design.md`
**Branch:** `feat/ephemeral-ocr-only-meter-photos`

## Tasks
1. **Go Backend:** Make `UploadMeterReadingPhoto` return `410 Gone` (never write files), clear `ReadingPhotoURL = ""` in `RecordMeterReading` and `SyncOfflineReadings`, update `server_test.go` and `openapi.yaml`. Verify `go test ./...`.
2. **Web React:** Clear `capturedPhotoUrl` immediately after OCR completes (success or failure) in `useFieldReader.ts`, send `reading_photo_url: ''` always, update UI banner in `FieldReaderScreen.tsx` and tests in `fieldReaderCamera.test.tsx`. Verify `npm test && npm run build`.
3. **Flutter Mobile:** In `MeterCameraScreen`, unconditionally delete raw & processed temp image files in `finally` right after OCR (success or failure) and return only `OcrParseResult?`; remove `photoLocalPath` persistence from `ReadingFormController`/`ReadingScreen` and remove `/readings/photo` upload from `SyncEngine`; update & add tests verifying immediate file deletion. Verify `flutter analyze && flutter test`.
4. **Live Update & Git:** Update `water-backend` container, rebuild Android `app-local-release.apk`, commit, push, merge into `main`, and push `origin main`.
