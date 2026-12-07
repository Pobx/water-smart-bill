# Post-Deploy Automated Test Coverage Expansion Plan (Deferred)

> **Status:** `SUPERSEDED (CI, Postgres RLS, Staging Smoke/E2E & Slack Implemented; Mobile Real-Device E2E Deferred)`
> **Active Implementation Plan:** [2026-12-06-staging-automated-testing.md](./2026-12-06-staging-automated-testing.md)
> **Deferred Mobile Runbook:** [mobile-flutter-real-device-e2e.md](../../testing/mobile-flutter-real-device-e2e.md)
> **Trigger to resume Mobile E2E:** เมื่อได้รับเครื่องทดสอบจริง (Physical Android / iOS Device) ให้ดำเนินการต่อตาม `docs/testing/mobile-flutter-real-device-e2e.md`
> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task when resumed. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ปิดช่องว่างของ Automated Test ทั้ง 3 Layers ที่ยังขาดอยู่ (CI Pipeline สำหรับ Go + React, Real PostgreSQL RLS Integration Test, และ Flutter Real-Device/Emulator E2E + Staging Smoke Test) เพื่อให้ระบบมีความมั่นใจระดับ Production ครบทุกชั้น

**Architecture:** แยกออกเป็น 3 แทร็กอิสระที่รันได้ทั้งใน GitHub Actions และยิงทดสอบกับ Staging/VPS จริง (1) GitHub Actions CI (`ci.yml`) รัน Go + React + Playwright บนทุก PR/Push, (2) Go PostgreSQL RLS Integration Test ยิงฐานข้อมูล Postgres จริงตรวจสอบ multi-tenant `org_id` isolation (`hunt-idor`, `hunt-sqli`), และ (3) Flutter `integration_test/` รัน end-to-end flow จริง (Native Login → PIN 6 หลัก → Sync 200 มิเตอร์ → จดมิเตอร์ + ลบรูป OCR ทันที → Single-Device Revocation)

**Tech Stack:** GitHub Actions, Go 1.24+ (`testing` + PostgreSQL service container / Supabase staging), Vitest + Playwright (Chromium), Flutter `integration_test` / Patrol or ADB Android Emulator

---

## Global Constraints

- **Security (`evidence-hygiene`):** ห้าม hardcode รหัสผ่าน, JWT, refresh token, หรือ Supabase connection string ลงใน repo เด็ดขาด — ใช้ GitHub Secrets / `.env.ci` เท่านั้น
- **Zero-Storage Meter Photos:** ทุก E2E test ต้องยืนยันว่าไฟล์รูปมิเตอร์ถูกลบออกทันทีหลัง OCR และ Backend คืน `410 Gone` สำหรับ endpoint อัปโหลดรูปเก่า
- **Multi-Tenant Isolation (`hunt-idor`):** ต้องมี negative test พิสูจน์ว่า `org_id=1` ไม่สามารถอ่าน/แก้ไขข้อมูลของ `org_id=2` ได้ทั้งระดับ API และ PostgreSQL RLS
- **Single-Device Session:** E2E test ต้องตรวจสอบกรณี Device 2 login แล้ว Device 1 ถูกเตะออกด้วย `401 SESSION_REVOKED_OTHER_DEVICE`
- **No Production Data Pollution:** Staging/Server smoke tests ต้องรันบน Staging environment หรือใช้ test tenant/account ที่ cleanup ได้เสมอ

## Review Focus

1. **Cross-tenant data leak (`org_id` bypass):** หากลืม set `app.current_org_id` ใน transaction หรือ RLS policy ไม่ครอบคลุมตารางใหม่ จะทำให้เห็นข้อมูล อบต. อื่น — ต้องมี test ยืนยัน failure mode นี้ใน Track 2
2. **Flaky Playwright / Flutter E2E timeouts:** การรอ network หรือ Keycloak startup ช้าอาจทำให้ CI แดงหลอก — ต้องใช้ explicit `wait_for` / healthcheck gate แทน fixed sleep
3. **Refresh token race / revoked device loop:** เมื่อ Device 1 ถูกเตะออกแล้วพยายาม refresh token ต้องไม่วนลูป retry ไม่รู้จบ — ต้องทดสอบใน Track 3
4. **CI Secret leakage in logs:** ห้าม echo `DATABASE_URL`, `KEYCLOAK_ADMIN_PASSWORD`, หรือ token ใน GitHub Actions logs
5. **Android Emulator / Hardware differences:** `flutter_secure_storage` และ camera OCR บน emulator ต้องมี fallback/test harness ที่เสถียรและไม่ค้าง

---

## Track 1: GitHub Actions CI for Backend + Web + Playwright

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `frontend-react/e2e/full_e2e_suite.py` (รองรับ `E2E_BASE_URL` จาก CI/Staging และ headless exit code ชัดเจน)

- [ ] **Step 1: สร้าง `.github/workflows/ci.yml` ที่มี 3 jobs ขนานกัน**
  - `backend-go`: Setup Go 1.24+, รัน `cd backend-go && go vet ./... && go test -race -v ./...`
  - `frontend-react`: Setup Node 20, รัน `cd frontend-react && npm ci && npm test && npm run build`
  - `mobile-flutter-test`: Setup Flutter, รัน `cd mobile-flutter/app && flutter analyze lib/ test/ && flutter test` และ package tests (`billing_core`, `thermal_printing`)
- [ ] **Step 2: เพิ่ม Job `web-e2e-playwright` (รันบน push to `main` หรือ PR ที่มี label `e2e`)**
  - Start backend + frontend หรือชี้ `E2E_BASE_URL` ไปยัง Staging URL
  - รัน `python3 frontend-react/e2e/full_e2e_suite.py`
  - Upload screenshots/videos เป็น GitHub Actions artifact เมื่อ fail
- [ ] **Step 3: ทดสอบเปิด PR เล็กๆ เพื่อยืนยันว่าทุก CI job เขียวครบ**

---

## Track 2: Real PostgreSQL RLS Integration Tests (Go Backend)

**Files:**
- Create: `backend-go/test/integration/postgres_rls_integration_test.go`
- Modify: `.github/workflows/ci.yml` (เพิ่ม `services: postgres:16` ให้ job `backend-go-rls`)

- [ ] **Step 1: เขียน integration test ที่รันเฉพาะเมื่อมี `TEST_DATABASE_URL` (build tag หรือ env guard)**
  - รัน migrations ทั้งหมดใน `backend-go/db/migrations/` ลง database ทดสอบ
  - Seed ข้อมูล 2 organizations (`org_id = 1` และ `org_id = 2`) พร้อม meters และ readings
- [ ] **Step 2: ทดสอบ RLS Isolation (Negative & Positive Cases)**
  - Query ด้วย context `org_id = 1` → ต้องเห็นเฉพาะมิเตอร์/บิลของ `org_id = 1` เท่านั้น (0 rows ของ `org_id = 2`)
  - Attempt `UPDATE`/`DELETE` ข้าม `org_id` → ต้องถูกบล็อก (0 rows affected)
  - Query โดยไม่ set `app.current_org_id` → ต้องคืน 0 rows (fail-closed)
- [ ] **Step 3: ทดสอบ Idempotent Offline Sync (`client_sync_id`) บน Postgres จริง**
  - ส่ง reading เดิมซ้ำพร้อมกัน (concurrent goroutines) → ต้องมีเพียง 1 record และไม่เกิด double billing (`hunt-race-condition`)
- [ ] **Step 4: รัน `TEST_DATABASE_URL=... go test -v ./test/integration -run TestPostgresRLS` และยืนยันผ่าน 100%**

---

## Track 3: Flutter Real-Device / Emulator E2E & Live Server Smoke Tests

**Files:**
- Create: `mobile-flutter/app/integration_test/app_e2e_test.dart`
- Create: `deploy/scripts/smoke-test-server.sh` (ยิงตรวจสอบ Health, Auth BFF, ETag 304, Photo 410 Gone, Single-Device Revocation บน VPS/Staging จริง)

- [ ] **Step 1: สร้าง `deploy/scripts/smoke-test-server.sh` สำหรับตรวจหลัง Deploy ขึ้น VPS**
  - เช็ค `GET /healthz` → `200 OK`
  - เช็ค `POST /api/v1/auth/login` ด้วย test account (`X-Device-Id: smoke-1`) → `200 OK`
  - เช็ค `GET /api/v1/mobile/bootstrap` รอบแรก `200` + มี `ETag`, รอบสองส่ง `If-None-Match` → `304 Not Modified`
  - เช็ค `POST /api/v1/tabwater/readings/photo` → `410 Gone`
  - เช็ค Login ซ้ำด้วย `X-Device-Id: smoke-2` แล้วใช้ token ของ `smoke-1` ยิง `/api/v1/auth/refresh` → `401 SESSION_REVOKED_OTHER_DEVICE`
  - *(ห้าม print raw token ลง stdout ตามกฎ `evidence-hygiene`)*
- [ ] **Step 2: เพิ่ม `integration_test` dependency ใน `mobile-flutter/app/pubspec.yaml` และเขียน `app_e2e_test.dart`**
  - Flow 1: เปิดแอป → หน้า Native Login → กรอก username/password → ผ่านเข้าหน้าตั้ง PIN 6 หลัก (2 รอบ) → โหลดรายการมิเตอร์สำเร็จ
  - Flow 2: ปิด-เปิดแอป → ติดหน้า `PinLockScreen` → ปลดล็อกด้วย PIN 6 หลัก → เข้าหน้า Route Meters
  - Flow 3: จดมิเตอร์ 1 หลัง → บันทึก offline → ซิงค์ขึ้น server สำเร็จ
- [ ] **Step 3: รันทดสอบบนเครื่อง Android จริงหรือ Emulator**
  - `cd mobile-flutter/app && flutter test integration_test/app_e2e_test.dart --flavor local --dart-define="API_BASE_URL=https://<staging-domain>"`

---

## Resume Checklist (เมื่อขึ้น Server เสร็จแล้ว)

1. ยืนยันว่า Staging/Production VPS มี URL จริง, HTTPS พร้อม, และมี test user แยกสำหรับ automated test
2. สั่งเริ่มทีละ Track โดยแนะนำลำดับ: **Track 3 (Step 1: Server Smoke Test)** → **Track 1 (GitHub Actions CI)** → **Track 2 (Postgres RLS Integration)** → **Track 3 (Step 2-3: Flutter E2E)**
3. หลังจบแต่ละ Track ให้รัน `verification-before-completion` และอัปเดต checkbox ในไฟล์นี้
