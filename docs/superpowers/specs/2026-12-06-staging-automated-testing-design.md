# เอกสารออกแบบ: ระบบทดสอบอัตโนมัติบน Staging, Post-Deploy Smoke Test และแจ้งเตือน Slack

**วันที่:** 2026-12-06
**สถานะ:** อนุมัติแล้ว (พร้อมเข้าสู่ขั้น Implementation)
**สภาพแวดล้อมเป้าหมาย:** `staging` (รันอัตโนมัติทุกครั้งที่มีการ Deploy Staging)
**ต่อยอดจาก:** `docs/superpowers/plans/2026-12-05-post-deploy-test-automation-gaps.md`

---

## 1. วัตถุประสงค์และเหตุผล

ปัจจุบัน `water-smart-bill` มีชุด Unit Test และ In-Memory Test ที่ครอบคลุมดีแล้ว (`backend-go` Go tests, `frontend-react` Vitest suites และสคริปต์ Playwright แบบรันมือ) แต่ยังขาดส่วนสำคัญต่อไปนี้:

1. ระบบ CI อัตโนมัติบน GitHub Actions สำหรับรันตรวจทุก PR และ Push เข้า `main`
2. Integration Test บนฐานข้อมูล **PostgreSQL จริง** เพื่อพิสูจน์ Row-Level Security (RLS) แยกข้อมูลหลาย อบต. (`org_id`) และ concurrent idempotent sync
3. Post-Deployment Smoke Test และ Real-Browser Playwright E2E ที่ยิงทดสอบ `staging` จริง (`https://staging.api.wsbill.tech` และ `https://staging.wsbill.tech`) พร้อมส่งผลแจ้งเตือนเข้า Slack และอัปโหลด screenshot/video เป็น artifact ทุกครั้ง
4. บัญชีทดสอบอัตโนมัติเฉพาะบน Keycloak Staging (`staging.auth.wsbill.tech`) เพื่อไม่ให้การทดสอบ login / single-device revocation กระทบผู้ใช้งานจริง
5. เอกสาร `.md` เตรียมพร้อมสำหรับ Mobile Flutter Real-Device E2E เพื่อให้กลับมาทำต่อได้ทันทีเมื่อได้เครื่องจริง

---

## 2. เป้าหมาย, สิ่งที่ยังไม่ทำ และสิ่งที่ต้องป้องกัน

### เป้าหมาย (Goals)
- **Continuous Integration (`ci.yml`):** รัน Go unit/race tests, Go real-PostgreSQL RLS integration tests, React Vitest + production build และ Flutter unit/analyze บนทุก PR และ push เข้า `main`
- **ตรวจ Staging ทุกครั้งหลัง Deploy:** ทุกครั้งที่ deploy ไปยัง `environment: staging` ให้รันอัตโนมัติ:
  - Backend: `deploy/scripts/smoke-test-server.sh` ยิง `https://staging.api.wsbill.tech`
  - Web: `deploy/scripts/smoke-test-server.sh` + Playwright Chromium E2E (`frontend-react/e2e/full_e2e_suite.py`) ยิง `https://staging.wsbill.tech`
- **อัปโหลดหลักฐาน (Artifacts) ทุกครั้ง:** อัปโหลด Playwright screenshots, videos และ `e2e_report.json` เป็น GitHub Actions artifact **ทั้งกรณี success และ fail** (`if: always()`, เก็บไว้ 14 วัน)
- **แจ้งเตือน Slack หลัง Post-Deploy Smoke Test:** ขยาย `deploy/scripts/notify-slack.sh` ให้รองรับ `--type smoke` เพื่อแจ้งผล Pass/Fail, สรุปรายการตรวจ, ระยะเวลา และลิงก์ไปยัง GitHub Actions run / artifacts โดยใช้ `SLACK_WEBHOOK_URL` / `SLACK_ALERT_WEBHOOK_URL` ที่มีอยู่แล้วใน GitHub Environment `staging`
- **บัญชี Automated Test ครบทุก Role บน Staging:** สร้างสคริปต์ `deploy/scripts/seed-staging-qa-accounts.sh` เพื่อสร้าง/อัปเดตบัญชีทดสอบอัตโนมัติครบทั้ง 5 roles (`qa_automate_super_admin`, `qa_automate_admin`, `qa_automate_tabwater_staff`, `qa_automate_finance_staff`, `qa_automate_user`) ลงทั้ง **Keycloak Staging** และ **ตาราง `users` ใน Staging PostgreSQL Database** พร้อมเขียนไฟล์ JSON ไว้บน Staging Server ที่ `/opt/water-smart-bill/qa-staging-accounts.json` (`chmod 600`) สำหรับใช้รันทดสอบอัตโนมัติ (รับรหัสผ่านผ่าน env var `QA_AUTOMATE_PASSWORD` และเก็บใน GitHub Environment `staging` Secret `STAGING_TEST_PASSWORD` โดยไม่ hardcode ลง git ตามกฎ `evidence-hygiene`)
- **เอกสาร Mobile Flutter Real-Device E2E (Deferred):** สร้าง `docs/testing/mobile-flutter-real-device-e2e.md` ระบุขั้นตอน, scenarios และคำสั่งรันไว้ล่วงหน้า

### สิ่งที่ยังไม่ทำในรอบนี้ (Non-Goals)
- การเขียนหรือรัน Flutter `integration_test/` บนเครื่องจริงหรือ Emulator (เลื่อนไปทำเมื่อได้เครื่องจริง)
- การรันเทสที่แก้ไขข้อมูลหรือเตะ session ข้ามเครื่องกับ `prod` (`api.wsbill.tech` / `app.wsbill.tech`)
- การรื้อหรือแทนที่ Vitest in-memory E2E หรือ Go in-memory integration tests เดิม

### สิ่งที่ต้องป้องกัน (Anti-Goals)
- **ความลับ/Token หลุด (`evidence-hygiene`):** ห้ามพิมพ์ `STAGING_TEST_PASSWORD`, JWT access/refresh token, `SLACK_WEBHOOK_URL` หรือ DB URL ลง stdout, logs, Slack หรือ artifacts
- **Workflow Injection (`hunt-cicd`):** ห้ามแทรกค่า `${{ github.event.* }}` ลงใน shell `run:` โดยตรง ต้องส่งผ่าน `env:` เสมอ
- **RLS Test เขียวหลอก:** ห้ามรัน query ทดสอบ RLS ด้วย PostgreSQL superuser ต้องใช้ non-superuser role (`NOSUPERUSER NOBYPASSRLS`) เสมอ
- **Slack แจ้งเตือนซ้ำซ้อน:** 1 การ deploy บน Staging ควรส่งรายงานผลที่ชัดเจนครบถ้วนในรอบเดียว

---

## 3. ข้อจำกัดและเงื่อนไขระบบ (Constraints)

- **ต่อยอดจากระบบ Deploy เดิม:** ทำงานร่วมกับ `.github/workflows/deploy-backend.yml`, `.github/workflows/deploy-web.yml` และ `deploy/scripts/notify-slack.sh` โดยไม่กระทบการ deploy `prod` แบบ manual (`workflow_dispatch` + `target_env: prod`)
- **GitHub Environment Secrets (`staging`):**
  - ที่มีอยู่แล้ว: `VPS_SSH_KEY`, `VPS_HOST`, `VPS_USER`, `FIREBASE_SERVICE_ACCOUNT` / `FIREBASE_SA_JSON_B64`, `SLACK_WEBHOOK_URL`, `SLACK_ALERT_WEBHOOK_URL`
  - ที่ต้องเพิ่มใหม่ (Track 0): `STAGING_TEST_USERNAME`, `STAGING_TEST_PASSWORD`
- **Zero-Storage Meter Photos:** Smoke test ต้องยืนยันว่า `POST /api/v1/tabwater/readings/photo` คืน `410 Gone`
- **Single-Device Session Policy:** Smoke test ต้องยืนยันว่าเมื่อล็อกอินด้วย `X-Device-Id: smoke-device-2` แล้ว เครื่อง `smoke-device-1` ยิง `/api/v1/auth/refresh` ต้องได้ `401` พร้อม `SESSION_REVOKED_OTHER_DEVICE`
- **อายุเก็บ Artifact:** ตั้ง `retention-days: 14` สำหรับไฟล์ screenshot/video ของ Playwright

---

## 4. แนวทางที่พิจารณา (Approaches Considered)

### แนวทางที่ 1 (เลือกใช้): แยก `ci.yml` + ผูก Post-Deploy Smoke & Playwright ต่อท้ายใน `deploy-backend.yml` และ `deploy-web.yml`
- `ci.yml` รันทุก PR/Push เพื่อตรวจโค้ดและ PostgreSQL RLS (`services: postgres:16`)
- `deploy-backend.yml` เพิ่ม job `post-deploy-smoke` ต่อจาก `deploy-vps` (เฉพาะ `staging`) แล้วส่งผลเข้า Slack ผ่าน `notify-slack`
- `deploy-web.yml` เพิ่ม job `post-deploy-e2e` ต่อจาก `build-and-deploy` (เฉพาะ `staging`) รัน smoke + Playwright E2E, อัปโหลด artifact ทั้ง success และ fail (`if: always()`) แล้วแจ้งผลเข้า Slack
- **ข้อแลกเปลี่ยน:** Web deploy บน staging จะใช้เวลาเพิ่ม ~1–3 นาที แต่เห็นผล Deploy + Test + Artifacts + Slack ครบใน run เดียวและอ้างอิง `environment: staging` ได้แม่นยำ

### แนวทางที่ 2 (ไม่เลือก): แยก `staging-post-deploy.yml` ด้วย `workflow_run`
- **เหตุผลที่ไม่เลือก:** 1 การ deploy จะแจ้ง Slack ซ้ำ 2 รอบ และ `workflow_run` ไม่ส่งค่า `target_env` จาก `workflow_dispatch` มาด้วย ทำให้กรอง `staging` vs `prod` ซับซ้อนและเสี่ยงผิดพลาด

---

## 5. สถาปัตยกรรมและรายละเอียดแต่ละ Track

```mermaid
flowchart LR
    subgraph PR["PR / Push เข้า main (ci.yml)"]
        CI1["backend-go (go vet + go test -race)"]
        CI2["backend-go-rls (Postgres 16 + non-superuser RLS)"]
        CI3["frontend-react (Vitest + Vite build)"]
        CI4["mobile-flutter-test (analyze + unit tests)"]
    end

    subgraph BE["deploy-backend.yml (staging)"]
        B1["test-and-build"] --> B2["deploy-vps (staging)"]
        B2 --> B3["post-deploy-smoke (smoke-test-server.sh)"]
        B3 --> B4["notify-slack (แจ้งผล Deploy + Smoke)"]
    end

    subgraph WEB["deploy-web.yml (staging)"]
        W1["build-and-deploy (Firebase staging)"] --> W2["post-deploy-e2e (Playwright + อัปโหลด artifact ทุกครั้ง)"]
        W2 --> W3["notify-slack (แจ้งผล Deploy + Smoke/E2E + ลิงก์ Artifact)"]
    end
```

- **Track 0 — บัญชี Automated Test ครบทุก Role บน Staging (Keycloak + Database + `/opt` JSON):**
  - สร้างสคริปต์ idempotent `deploy/scripts/seed-staging-qa-accounts.sh` (ต่อยอดรูปแบบจาก `deploy/scripts/seed-prod-users-and-demo.sh`) สำหรับรันบน Staging VPS เพื่อ:
    1. ตรวจสอบ/สร้างบัญชีทั้ง 5 roles ใน Keycloak Staging (`https://staging.auth.wsbill.tech`, realm `water-smart-bill`, `org_id=1`): `qa_automate_super_admin`, `qa_automate_admin`, `qa_automate_tabwater_staff`, `qa_automate_finance_staff`, `qa_automate_user` โดยทดลองล็อกอินด้วย `QA_AUTOMATE_PASSWORD` ก่อน หากล็อกอินไม่ได้ให้ **patch/reset password** ใน Keycloak แล้วล็อกอินซ้ำเพื่อยืนยัน
    2. ตรวจสอบตาราง `users` ใน Staging PostgreSQL Database: **ถ้ายังไม่มี account ให้เพิ่ม (`INSERT ... ON CONFLICT (username) DO NOTHING`) แต่ถ้ามีอยู่แล้วไม่ต้องเพิ่มใหม่หรือเขียนทับ**
    3. สร้างไฟล์ JSON บน Staging Server ที่ `/opt/water-smart-bill/qa-staging-accounts.json` (`chmod 600`) เก็บโครงสร้างบัญชีแต่ละ role เพื่อใช้เป็นอินพุตให้ `smoke-test-server.sh` และ `full_e2e_suite.py` (รองรับทั้งการอ่านจาก `QA_ACCOUNTS_FILE=/opt/water-smart-bill/qa-staging-accounts.json` บน server และการใช้ `STAGING_TEST_PASSWORD` จาก GitHub Environment `staging` Secrets บน CI runner)
  - ใน `smoke-test-server.sh`: หาก `POST /api/v1/auth/login` ด้วยรหัสผ่านจาก secret ไม่ผ่าน ให้ทำ **self-heal patch password** ผ่าน Keycloak Admin API (และสร้าง account ใน DB หากยังไม่มี) แล้ว retry login 1 ครั้งเพื่อทดสอบต่อทันที
  - เขียนคู่มือการรันและการตั้งค่า Secrets ไว้ใน `docs/testing/staging-test-account-setup.md` (ห้าม commit รหัสผ่านจริงลง git)
- **Track 1 — GitHub Actions CI (`.github/workflows/ci.yml`):** 4 jobs ขนานกัน (`backend-go`, `backend-go-rls`, `frontend-react`, `mobile-flutter-test`)
- **Track 2 — Real PostgreSQL RLS & Concurrency Tests (`backend-go/test/integration/postgres_rls_integration_test.go`):** ทดสอบผ่าน `rls_tester` (`NOSUPERUSER NOBYPASSRLS`) ครอบคลุม cross-tenant `SELECT`/`UPDATE`/`DELETE` และ concurrent `client_sync_id` idempotency
- **Track 3 — Staging Post-Deploy Smoke Test & Slack (`deploy/scripts/smoke-test-server.sh`, `deploy/scripts/notify-slack.sh`, `deploy-backend.yml`):** ตรวจ `/healthz`, Login, Bootstrap ETag `304`, Photo `410 Gone`, Single-Device `401` แล้วแจ้งผลเข้า Slack (`--type smoke`)
- **Track 4 — Staging Web Playwright E2E + Always-Upload Artifacts (`frontend-react/e2e/full_e2e_suite.py`, `deploy-web.yml`):** รัน Playwright บน `https://staging.wsbill.tech`, อัปโหลด screenshots/videos/`e2e_report.json` ด้วย `if: always()` (ทั้ง success และ fail, เก็บ 14 วัน) และแจ้งผลเข้า Slack
- **Track 5 — เอกสาร Mobile Flutter Real-Device E2E (`docs/testing/mobile-flutter-real-device-e2e.md`):** คู่มือและ test scenarios 5 flows พร้อมคำสั่งรันจริงสำหรับกลับมาทำเมื่อได้เครื่องทดสอบจริง
