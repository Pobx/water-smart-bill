# แผนการดำเนินงาน: ระบบทดสอบอัตโนมัติบน Staging, Post-Deploy Smoke Test และแจ้งเตือน Slack

> **สำหรับผู้ปฏิบัติงาน (Agentic Workers):** ต้องใช้ทักษะ `superpowers:subagent-driven-development` (แนะนำ) หรือ `superpowers:executing-plans` เพื่อดำเนินการตามแผนนี้ทีละ Task และใช้สัญลักษณ์เช็กบ็อกซ์ (`- [ ]`) ในการติดตามความคืบหน้า

**เป้าหมาย (Goal):** สร้างระบบทดสอบอัตโนมัติให้ครบทุกชั้น ได้แก่ CI สำหรับ Go, PostgreSQL RLS จริง, React และ Flutter; ระบบ Post-Deployment Smoke Test + Playwright E2E บน `staging` พร้อมอัปโหลด screenshot/video เป็น artifact ทุกครั้งทั้งตอนผ่านและไม่ผ่าน; แจ้งผลเข้า Slack หลัง Post-Deploy Smoke Test; คู่มือตั้งค่าบัญชี Automated Test บน Keycloak Staging; และเอกสารเตรียมพร้อมสำหรับ Mobile Flutter Real-Device E2E (ข้ามการลงมือทำไว้ก่อนจนกว่าจะได้เครื่องจริง)

**สถาปัตยกรรม (Architecture):** เพิ่มไฟล์ `.github/workflows/ci.yml` สำหรับรันตรวจโค้ดทุก PR/Push (รวมถึง `postgres:16` service container เพื่อทดสอบ RLS จริงด้วย non-superuser role), ขยาย `deploy/scripts/notify-slack.sh` ให้รองรับ `--type smoke`, สร้างสคริปต์ `deploy/scripts/smoke-test-server.sh` และผูก job ตรวจสอบหลัง Deploy เฉพาะ `environment: staging` เข้าไปใน `.github/workflows/deploy-backend.yml` และ `.github/workflows/deploy-web.yml` พร้อมอัปโหลด artifact ด้วย `if: always()` (เก็บไว้ 14 วัน)

**เทคโนโลยีที่ใช้ (Tech Stack):** GitHub Actions, Go 1.24 (`testing`, `pgx/v5`, PostgreSQL 16), Bash (`curl`, `jq`), Python 3 + Playwright (Chromium), Vitest, Flutter CLI

**เอกสารออกแบบอ้างอิง (Spec):** [2026-12-06-staging-automated-testing-design.md](../specs/2026-12-06-staging-automated-testing-design.md)

---

## ข้อกำหนดหลักทั้งโปรเจกต์ (Global Constraints)

- **สภาพแวดล้อมเป้าหมาย (`staging`):** Post-Deploy Smoke Test และ Playwright E2E ต้องรัน **ทุกครั้ง** ที่มีการ Deploy ไปยัง `environment: staging` (`https://staging.api.wsbill.tech`, `https://staging.wsbill.tech`) และ **ห้าม** รันเทสที่ลบ/เตะ session ข้ามเครื่องกับ `prod`
- **อัปโหลด E2E Artifacts ทุกครั้ง:** Screenshot, วิดีโอ และไฟล์ `e2e_report.json` จาก Playwright ต้องถูกอัปโหลดผ่าน `actions/upload-artifact@v4` ด้วย `if: always()` (**ทั้งกรณี success และ fail**) และตั้ง `retention-days: 14`
- **แจ้งเตือน Slack หลัง Post-Deploy Smoke Test:** ต้องส่งผลเข้า Slack ทุกครั้งหลัง Post-Deploy Smoke/E2E จบ โดยใช้ `SLACK_WEBHOOK_URL` / `SLACK_ALERT_WEBHOOK_URL` ที่มีอยู่แล้วใน GitHub Environment `staging`
- **ความปลอดภัยของข้อมูลลับ (`evidence-hygiene`):** ห้ามพิมพ์, log หรือ commit ค่า `STAGING_TEST_PASSWORD`, JWT access/refresh token, `SLACK_WEBHOOK_URL` หรือ database connection string ลงใน stdout, GitHub Actions logs, Slack หรือ artifacts เด็ดขาด
- **ความปลอดภัย CI/CD (`hunt-cicd`):** ห้ามแทรกค่า `${{ github.event.* }}` ที่มาจากผู้ใช้โดยตรงลงในคำสั่ง shell `run:` ให้ส่งผ่าน `env:` เสมอ
- **นโยบายไม่เก็บรูปมิเตอร์ (Zero-Storage Meter Photos):** Smoke test ต้องยืนยันว่า `POST /api/v1/tabwater/readings/photo` คืนค่า `410 Gone`
- **นโยบายล็อกอินได้ทีละเครื่อง (Single-Device Session):** Smoke test ต้องยืนยันว่าการยิง `POST /api/v1/auth/refresh` ด้วย refresh token ของเครื่องเก่าที่ถูกเตะออกแล้วต้องคืนค่า `401` พร้อมข้อความ `SESSION_REVOKED_OTHER_DEVICE`
- **Mobile Flutter Real-Device E2E:** ข้ามการเขียนโค้ด `integration_test/` ไปก่อน ให้จัดทำเฉพาะเอกสาร `.md` ที่ `docs/testing/mobile-flutter-real-device-e2e.md` เพื่อรอทำเมื่อได้เครื่องจริง

## จุดเสี่ยงสำคัญที่ต้องตรวจเข้ม (Review Focus)

1. **PostgreSQL superuser ข้าม RLS โดยไม่รู้ตัว:** หาก `postgres_rls_integration_test.go` รัน query ด้วย role เจ้าของตารางหรือ superuser (`water`) ตัว Postgres จะไม่บังคับใช้ RLS ทำให้เทสเขียวหลอก — แก้โดยบังคับทดสอบผ่าน role `rls_tester` (`NOSUPERUSER NOBYPASSRLS`) ใน Task 2
2. **ยังไม่ได้ตั้งค่า Secret บัญชีทดสอบบน Staging:** หากยังไม่มี `STAGING_TEST_USERNAME` / `STAGING_TEST_PASSWORD` ใน GitHub `staging` Secrets สคริปต์ `smoke-test-server.sh` ต้อง fail อย่างชัดเจนพร้อมข้อความแนะนำ ไม่ปล่อยผ่านแบบเขียวหลอก — คุมไว้ใน Task 4
3. **วิธีล็อกอินของ Playwright บน Staging ต่างจาก Localhost:** `full_e2e_suite.py` เดิม hardcode บัญชี demo ของ local (`admin_hsg`, `somchai_staff`, `water1234`) จึงต้องปรับให้รับ `E2E_USERNAME` / `E2E_PASSWORD` จาก env สำหรับ Staging โดยไม่หลุดรหัสผ่านลง log/report — คุมไว้ใน Task 7
4. **วิดีโอ Playwright ไม่ถูกบันทึกเมื่อเทสพังกลางทาง:** หาก assertion พังกลางทางใน `full_e2e_suite.py` ต้องปิด `browser_context` ในบล็อก `finally` เพื่อให้ไฟล์ `.webm` และ screenshot ตอนพังถูกเขียนลงดิสก์เรียบร้อยก่อน `actions/upload-artifact@v4` (`if: always()`) เก็บไป — คุมไว้ใน Task 7
5. **Slack JSON พังเมื่อข้อความ error มีเครื่องหมายคำพูดหรือขึ้นบรรทัดใหม่:** `notify-slack.sh` ต้องประกอบ JSON ด้วย `jq --arg` เสมอ ห้ามต่อ string ดิบ — คุมไว้ใน Task 5

---

### Task 1: สคริปต์สร้างบัญชี Automated Test ครบทุก Role (Keycloak Staging + DB Staging + `/opt` JSON) และคู่มือตั้งค่า

**ไฟล์ที่เกี่ยวข้อง:**
- สร้างใหม่: `deploy/scripts/seed-staging-qa-accounts.sh`
- สร้างใหม่: `docs/testing/staging-test-account-setup.md`
- อ้างอิง: `deploy/scripts/seed-prod-users-and-demo.sh`, `backend-go/application/domain.go`

**Interfaces:**
- รับค่า (env vars): `QA_AUTOMATE_PASSWORD` (รหัสผ่านเดียวกันสำหรับทุกบัญชีทดสอบบน staging — ส่งผ่าน env var ตอนรันบน VPS ห้าม hardcode ลง git), `ENV_FILE` (ค่าเริ่มต้น `deploy/.env.staging`), `QA_ACCOUNTS_OUT` (ค่าเริ่มต้น `/opt/water-smart-bill/qa-staging-accounts.json`)
- ผลลัพธ์ที่ได้:
  1. บัญชี 5 roles ใน **Keycloak Staging** (`staging.auth.wsbill.tech`, realm `water-smart-bill`, `org_id=1`):
     - `qa_automate_super_admin` (role: `super_admin`)
     - `qa_automate_admin` (role: `admin`)
     - `qa_automate_tabwater_staff` (role: `tabwater_staff`)
     - `qa_automate_finance_staff` (role: `finance_staff`)
     - `qa_automate_user` (role: `user`)
  2. บันทึกบัญชีทั้ง 5 รายการลงตาราง `users` ใน **Staging PostgreSQL Database** เฉพาะรายการที่ยังไม่มี (`INSERT ... ON CONFLICT (username) DO NOTHING` — **ถ้ามีอยู่แล้วไม่ต้องเพิ่มใหม่หรือเขียนทับ**)
  3. ไฟล์ JSON บน Staging Server ที่ `/opt/water-smart-bill/qa-staging-accounts.json` (สิทธิ์ `chmod 600`) เก็บ `environment`, `api_base_url`, `web_base_url`, `keycloak_url`, `realm`, `org_id` และ map ของ `accounts.<role>` (`username`, `password`, `role`, `org_id`, `email`)
  4. คู่มือการรันและการตั้งค่า GitHub Environment `staging` Secret (`STAGING_TEST_PASSWORD`) ใน `docs/testing/staging-test-account-setup.md`

- [ ] **Step 1: สร้างสคริปต์ `deploy/scripts/seed-staging-qa-accounts.sh`**
  - ตั้ง `set -euo pipefail` และ `umask 077`
  - ตรวจสอบ `QA_AUTOMATE_PASSWORD` (ต้องไม่ว่างและยาว >= 8 ตัวอักษร) และโหลด `deploy/.env.staging`
  - ป้องกันการเผลอรันบน `prod`: หาก `TARGET_ENV != "staging"` ให้ abort ทันที
  - สร้าง/ตรวจสอบทั้ง 5 บัญชี (`qa_automate_super_admin`, `qa_automate_admin`, `qa_automate_tabwater_staff`, `qa_automate_finance_staff`, `qa_automate_user`) ใน Keycloak Staging:
    - หากยังไม่มี user ใน Keycloak → สร้างใหม่พร้อมตั้งรหัสผ่านถาวร (`temporary: false`), `emailVerified: true`, `attributes.org_id = ["1"]` และผูก realm role
    - หากมี user อยู่แล้ว → ทดลอง login ด้วย `QA_AUTOMATE_PASSWORD` ก่อน; **ถ้า login ไม่ได้ให้ทำการ patch/reset password** ผ่าน Keycloak Admin API (`PUT /admin/realms/{realm}/users/{id}/reset-password`, `temporary: false`) แล้ว retry login เพื่อยืนยันว่าผ่าน
  - ตรวจสอบตาราง `users` ใน Staging PostgreSQL Database (`SUPABASE_DATABASE_URL` หรือ `DATABASE_URL`): **ถ้ายังไม่มี account จึงทำการ `INSERT` (`ON CONFLICT (username) DO NOTHING`) แต่ถ้ามีอยู่แล้วให้ข้าม ไม่เพิ่มซ้ำและไม่เขียนทับ**
  - เขียนไฟล์ JSON ลง `${QA_ACCOUNTS_OUT:-/opt/water-smart-bill/qa-staging-accounts.json}` ด้วย `jq -n` และตั้งสิทธิ์ `chmod 600` (ห้ามพิมพ์รหัสผ่านหรือ admin token ออก stdout)

- [ ] **Step 2: เขียนเอกสาร `docs/testing/staging-test-account-setup.md`**
  ระบุตารางบัญชีทั้ง 5 roles (`qa_automate_<role>`), วิธีรัน `QA_AUTOMATE_PASSWORD='<staging-qa-password>' bash deploy/scripts/seed-staging-qa-accounts.sh` บน Staging VPS, โครงสร้างไฟล์ `/opt/water-smart-bill/qa-staging-accounts.json`, วิธีตั้งค่า `STAGING_TEST_PASSWORD` ใน GitHub Environment `staging` Secrets และกฎ `evidence-hygiene`

- [ ] **Step 3: ตรวจสอบ Bash syntax และยืนยันว่าไม่มีรหัสผ่านหลุดใน git**
  คำสั่ง:
  ```bash
  chmod +x deploy/scripts/seed-staging-qa-accounts.sh
  bash -n deploy/scripts/seed-staging-qa-accounts.sh
  grep -nE "QA_AUTOMATE_PASSWORD=|Bearer |hooks\.slack\.com/services/" deploy/scripts/seed-staging-qa-accounts.sh docs/testing/staging-test-account-setup.md || echo "CLEAN"
  ```
  ผลลัพธ์ที่คาดหวัง: syntax ผ่านและแสดง `CLEAN`

- [ ] **Step 4: Commit**
  ```bash
  git add deploy/scripts/seed-staging-qa-accounts.sh docs/testing/staging-test-account-setup.md
  git commit -m "feat(deploy): add staging QA multi-role account seeder (Keycloak, DB, /opt JSON) and setup guide"
  ```

---

### Task 2: Real PostgreSQL RLS & Concurrency Integration Tests

**ไฟล์ที่เกี่ยวข้อง:**
- สร้างใหม่: `backend-go/test/integration/postgres_rls_integration_test.go`
- อ้างอิง: `backend-go/db/migrations/000001_water_smart_bill_schema.up.sql` ถึง `000008_add_org_qr_and_soft_delete.up.sql`
- อ้างอิง: `backend-go/adapters/sqldb/migrate.go`

**Interfaces:**
- รับค่า: env var `TEST_DATABASE_URL` และไฟล์ SQL migrations ใน `backend-go/db/migrations/`
- ผลลัพธ์ที่ได้: ชุดเทส `TestPostgresRLSIsolationAndConcurrency` ที่รันได้ด้วยคำสั่ง `TEST_DATABASE_URL=... go test -v ./test/integration -run TestPostgresRLS`

- [ ] **Step 1: เขียนไฟล์ `backend-go/test/integration/postgres_rls_integration_test.go`**
  ใส่เงื่อนไข `if os.Getenv("TEST_DATABASE_URL") == "" { t.Skip("TEST_DATABASE_URL not set") }` เพื่อไม่ให้กระทบการรัน `go test ./...` ปกติบนเครื่อง local พร้อม subtests ดังนี้:
  - Helper `applyAllMigrationsAndSeed(t, ctx, adminPool)`:
    - รันไฟล์ `.up.sql` ทั้งหมด (`000001` ถึง `000008`) ตามลำดับจาก `backend-go/db/migrations/`
    - สร้าง non-superuser role ชื่อ `rls_tester` (`NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS LOGIN PASSWORD 'rls_tester_pw'`) และ grant `USAGE` บน schema `public`, `SELECT, INSERT, UPDATE, DELETE` บนทุกตาราง และ `USAGE, SELECT` บนทุก sequence ใน `public`
    - Seed ข้อมูลอ้างอิง (`provinces`, `districts`, `tambons`, `tw_pricing_types`) และ 2 หน่วยงาน (`org_id = 1` และ `org_id = 2`) พร้อม `zones`, `subzones`, `users`, `tw_meter_types`, `invoice_period`, `tw_meter_infos` และ `tw_invoice` ของทั้งสองหน่วยงาน
  - Subtest `CrossTenantSelectIsolation`:
    - เชื่อมต่อด้วย role `rls_tester`, เปิด transaction และสั่ง `SELECT set_config('app.current_org_id', '1', true)`
    - Query `SELECT org_id FROM tw_meter_infos` และ `SELECT org_id FROM tw_invoice`
    - ยืนยันว่าได้ข้อมูลมากกว่า 0 แถว และทุกแถวมี `org_id == 1` (ต้องไม่เห็นข้อมูลของ `org_id == 2` เลย)
  - Subtest `CrossTenantUpdateAndDeleteBlocked`:
    - เชื่อมต่อด้วย role `rls_tester`, ตั้งค่า `app.current_org_id = '1'`
    - ลอง `UPDATE tw_meter_infos SET meternumber = 'HACKED' WHERE org_id = 2` → ยืนยัน `RowsAffected() == 0`
    - ลอง `DELETE FROM tw_invoice WHERE org_id = 2` → ยืนยัน `RowsAffected() == 0`
    - ตรวจสอบด้วย `adminPool` ยืนยันว่าข้อมูลของ `org_id = 2` ยังอยู่ครบไม่ถูกแก้ไข
  - Subtest `ConcurrentIdempotentClientSyncID`:
    - ยิง 10 concurrent goroutines เพื่อ insert ลง `tw_acc_transactions` ด้วย `client_sync_id` เดียวกันโดยใช้ `ON CONFLICT (client_sync_id) DO NOTHING`
    - ยืนยันว่าไม่มี error และ `SELECT COUNT(*) FROM tw_acc_transactions WHERE client_sync_id = $1` เท่ากับ `1` เท่านั้น (ป้องกัน double billing)

- [ ] **Step 2: ตรวจสอบว่าคอมไพล์ผ่านและ skip ได้อย่างเรียบร้อยเมื่อไม่มี `TEST_DATABASE_URL`**
  คำสั่ง: `cd backend-go && go test -race -v ./test/integration -run TestPostgresRLS`
  ผลลัพธ์ที่คาดหวัง: `SKIP` (คอมไพล์ผ่าน 100%)

- [ ] **Step 3: รัน Backend Go test suite ทั้งหมด**
  คำสั่ง: `cd backend-go && go vet ./... && go test -race ./...`
  ผลลัพธ์ที่คาดหวัง: `PASS` ทุก package

- [ ] **Step 4: Commit**
  ```bash
  git add backend-go/test/integration/postgres_rls_integration_test.go
  git commit -m "test(backend): add real PostgreSQL RLS isolation and concurrency integration tests"
  ```

---

### Task 3: สร้าง GitHub Actions CI Workflow (`.github/workflows/ci.yml`)

**ไฟล์ที่เกี่ยวข้อง:**
- สร้างใหม่: `.github/workflows/ci.yml`

**Interfaces:**
- เรียกใช้: `backend-go/test/integration/postgres_rls_integration_test.go` (Task 2), `frontend-react/package.json`, `mobile-flutter/`
- ผลลัพธ์ที่ได้: CI gate อัตโนมัติสำหรับทุก PR และ Push เข้า `main` แบ่งเป็น 4 jobs ขนานกัน (`backend-go`, `backend-go-rls`, `frontend-react`, `mobile-flutter-test`)

- [ ] **Step 1: สร้างไฟล์ `.github/workflows/ci.yml`**
  - Trigger: `pull_request` (branches: `["main"]`) และ `push` (branches: `["main"]`)
  - `permissions: { contents: read }` (สิทธิ์น้อยที่สุดเท่าที่จำเป็น)
  - `concurrency: { group: ci-${{ github.ref }}, cancel-in-progress: true }`
  - Job `backend-go`: `actions/setup-go@v5` (`go-version: "1.24"`), รัน `go vet ./...` และ `go test -race -v ./...`
  - Job `backend-go-rls`: `services: postgres` (`image: postgres:16`, `POSTGRES_USER: water`, `POSTGRES_PASSWORD: water_test_pw`, `POSTGRES_DB: water_smart_bill_test`, port `5432:5432`, healthcheck ด้วย `pg_isready`), รัน `TEST_DATABASE_URL="postgres://water:water_test_pw@localhost:5432/water_smart_bill_test?sslmode=disable" go test -race -v ./test/integration -run TestPostgresRLS`
  - Job `frontend-react`: `actions/setup-node@v4` (`node-version: "20"`), รัน `npm ci`, `npm test`, `npm run build`
  - Job `mobile-flutter-test`: `subosito/flutter-action@v2` (`channel: stable`), รัน `flutter pub get && flutter test` ใน `mobile-flutter/packages/billing_core`, `mobile-flutter/packages/thermal_printing` และ `flutter pub get && flutter analyze lib/ test/ && flutter test` ใน `mobile-flutter/app`

- [ ] **Step 2: ตรวจสอบความถูกต้องของ YAML**
  คำสั่ง: `python3 -c "import yaml; yaml.safe_load(open('.github/workflows/ci.yml')); print('YAML OK')"`
  ผลลัพธ์ที่คาดหวัง: `YAML OK`

- [ ] **Step 3: Commit**
  ```bash
  git add .github/workflows/ci.yml
  git commit -m "ci: add GitHub Actions CI workflow for Go, Postgres RLS, React, and Flutter"
  ```

---

### Task 4: สร้างสคริปต์ Staging Post-Deployment Smoke Test

**ไฟล์ที่เกี่ยวข้อง:**
- สร้างใหม่: `deploy/scripts/smoke-test-server.sh`

**Interfaces:**
- รับค่า (env vars): `API_BASE_URL` (ค่าเริ่มต้น `https://staging.api.wsbill.tech`), `WEB_BASE_URL` (ไม่บังคับ), `QA_ACCOUNTS_FILE` (ค่าเริ่มต้น `/opt/water-smart-bill/qa-staging-accounts.json` — หากมีไฟล์นี้บนเครื่องจะอ่าน `accounts.admin.username` และ `accounts.admin.password` จาก JSON โดยอัตโนมัติ), หรือ fallback ไปใช้ `STAGING_TEST_USERNAME` (ค่าเริ่มต้น `qa_automate_admin`) + `STAGING_TEST_PASSWORD` จาก GitHub Secrets, และ `SMOKE_SUMMARY_FILE` (ไม่บังคับ)
- ผลลัพธ์ที่ได้: สคริปต์ Bash ที่คืน exit code `0` เมื่อผ่านครบทุกข้อ และคืนค่า non-zero เมื่อมีข้อใดไม่ผ่านหรือขาด credential โดยไม่พิมพ์รหัสผ่านหรือ token ออก log

- [ ] **Step 1: สร้างไฟล์ `deploy/scripts/smoke-test-server.sh`**
  ตั้ง `set -euo pipefail` และ `--max-time 15` เพื่อตรวจตามลำดับดังนี้:
  1. `GET ${API_BASE_URL}/healthz` → ต้องได้ HTTP `200`
  2. หากระบุ `WEB_BASE_URL`:
     - `GET ${WEB_BASE_URL}` → ต้องได้ HTTP `200`
     - `GET ${WEB_BASE_URL}/config.js` → ต้องได้ HTTP `200` และมี `API_BASE_URL`
  3. ตรวจสอบ Credential: หาก `STAGING_TEST_USERNAME` หรือ `STAGING_TEST_PASSWORD` ว่าง ให้พิมพ์ `[FAIL] Missing STAGING_TEST_USERNAME or STAGING_TEST_PASSWORD in staging secrets (see docs/testing/staging-test-account-setup.md)` ไปยัง stderr แล้ว exit `1`
  4. `POST ${API_BASE_URL}/api/v1/auth/login` พร้อม header `X-Device-Id: smoke-device-1`:
     - หากได้ HTTP `200` → ดึง `access_token` และ `refresh_token` เก็บในตัวแปรผ่าน `jq -r` (ห้าม `echo` ออกมา)
     - **Condition กรณี login ด้วย password จาก secret ไม่ได้ (HTTP != 200):** ให้ทำการ **patch/reset password** ของบัญชีนั้นใน Keycloak Staging ผ่าน Admin API (`PUT ${KEYCLOAK_PUBLIC_URL}/admin/realms/water-smart-bill/users/{id}/reset-password`, `temporary: false`, โดยใช้ `KEYCLOAK_ADMIN` / `KEYCLOAK_ADMIN_PASSWORD` จาก staging secrets — และสร้าง user ใน Keycloak/DB ด้วย `ON CONFLICT (username) DO NOTHING` หากยังไม่มี) จากนั้น **retry `POST ${API_BASE_URL}/api/v1/auth/login` 1 ครั้ง** เพื่อทดสอบต่อ (หากยังไม่ได้ให้ fail พร้อมแจ้งสาเหตุชัดเจน)
  5. `GET ${API_BASE_URL}/api/v1/mobile/bootstrap` พร้อม `Authorization: Bearer ${ACCESS_TOKEN}` → ต้องได้ HTTP `200` และมี header `ETag`; ยิงซ้ำพร้อม `If-None-Match: ${ETAG}` → ต้องได้ HTTP `304`
  6. `POST ${API_BASE_URL}/api/v1/tabwater/readings/photo` พร้อม `Authorization: Bearer ${ACCESS_TOKEN}` → ต้องได้ HTTP `410`
  7. `POST ${API_BASE_URL}/api/v1/auth/login` พร้อม `X-Device-Id: smoke-device-2` → ต้องได้ HTTP `200`; จากนั้นยิง `POST ${API_BASE_URL}/api/v1/auth/refresh` ด้วย refresh token ของ `smoke-device-1` → ต้องได้ HTTP `401` และ response body มี `SESSION_REVOKED_OTHER_DEVICE`
  - เขียนข้อความสรุปสั้นๆ (เช่น `6/6 checks passed (healthz, login, bootstrap-etag-304, photo-410, single-device-401)`) ลง `SMOKE_SUMMARY_FILE` หากมีการตั้งค่าไว้

- [ ] **Step 2: ตรวจสอบ syntax ของ Bash**
  คำสั่ง:
  ```bash
  chmod +x deploy/scripts/smoke-test-server.sh
  bash -n deploy/scripts/smoke-test-server.sh
  ```
  ผลลัพธ์ที่คาดหวัง: exit code `0`

- [ ] **Step 3: Commit**
  ```bash
  git add deploy/scripts/smoke-test-server.sh
  git commit -m "test(deploy): add staging post-deployment smoke test script"
  ```

---

### Task 5: เพิ่ม `--type smoke` ในสคริปต์แจ้งเตือน Slack (`notify-slack.sh`)

**ไฟล์ที่เกี่ยวข้อง:**
- แก้ไข: `deploy/scripts/notify-slack.sh:36-60` และ `deploy/scripts/notify-slack.sh:295-307`

**Interfaces:**
- รับค่า: env vars เดิมทั้งหมด + เพิ่ม `SMOKE_SUMMARY` และ `ARTIFACTS_NOTE` (ไม่บังคับ)
- ผลลัพธ์ที่ได้: `./deploy/scripts/notify-slack.sh --type smoke --status success|failed [--dry-run]`

- [ ] **Step 1: เพิ่ม `smoke` ในการตรวจ `--type` และใน `build_payload()` ของ `deploy/scripts/notify-slack.sh`**
  - ขยายค่าที่รองรับของ `--type` เป็น `backend|web|mobile|smoke`
  - เพิ่ม payload `smoke:success` (สี `#2EB67D`, หัวข้อ `✅ Staging Post-Deploy Smoke Test Passed`, แสดง Service, Environment, Checks Summary, Duration, Triggered By, Commit และปุ่ม `View Pipeline & Artifacts`, `Live Endpoint`)
  - เพิ่ม payload `smoke:failed` (สี `#E01E5A`, หัวข้อ `🚨 Staging Post-Deploy Smoke Test Failed`, แสดง Service, Environment, Failed Stage, Duration, Triggered By, Error Details และปุ่ม `View Logs & Artifacts`)
  - ประกอบ JSON ด้วย `jq --arg` ทั้งหมดเพื่อให้ escape ข้อความ error หลายบรรทัดได้อย่างปลอดภัย

- [ ] **Step 2: ทดสอบด้วย `--dry-run` ทั้งกรณี success และ failed**
  คำสั่ง:
  ```bash
  ENVIRONMENT=STAGING SERVICE_NAME=water-smart-bill-backend SMOKE_SUMMARY="6/6 checks passed" \
    ./deploy/scripts/notify-slack.sh --type smoke --status success --dry-run | jq -e '.attachments[0].color == "#2EB67D"'
  ENVIRONMENT=STAGING SERVICE_NAME=water-smart-bill-web FAILED_STAGE="Playwright E2E" ERROR_SUMMARY="TC-05 failed" \
    ./deploy/scripts/notify-slack.sh --type smoke --status failed --dry-run | jq -e '.attachments[0].color == "#E01E5A"'
  ```
  ผลลัพธ์ที่คาดหวัง: ทั้ง 2 คำสั่งพิมพ์ `true` และ exit `0`

- [ ] **Step 3: Commit**
  ```bash
  git add deploy/scripts/notify-slack.sh
  git commit -m "feat(deploy): add smoke test Slack notification type to notify-slack.sh"
  ```

---

### Task 6: ผูก Staging Post-Deploy Smoke Test + Slack ใน `deploy-backend.yml`

**ไฟล์ที่เกี่ยวข้อง:**
- แก้ไข: `.github/workflows/deploy-backend.yml:85-161`

**Interfaces:**
- เรียกใช้: `deploy/scripts/smoke-test-server.sh` (Task 4), `deploy/scripts/notify-slack.sh --type smoke` (Task 5), GitHub Environment `staging` Secrets (`STAGING_TEST_USERNAME`, `STAGING_TEST_PASSWORD`, `SLACK_WEBHOOK_URL`, `SLACK_ALERT_WEBHOOK_URL`)
- ผลลัพธ์ที่ได้: รัน job `post-deploy-smoke` อัตโนมัติทุกครั้งที่ deploy Backend ไปยัง `staging` แล้วแจ้งผลเข้า Slack ทันทีหลังจบ

- [ ] **Step 1: เพิ่ม job `post-deploy-smoke` และอัปเดต `notify-slack` ใน `.github/workflows/deploy-backend.yml`**
  - เพิ่ม job `post-deploy-smoke`:
    - `needs: [deploy-vps]`
    - `if: ${{ needs.deploy-vps.result == 'success' && (github.event.inputs.target_env || 'staging') == 'staging' }}`
    - `environment: staging`
    - `timeout-minutes: 10`
    - ขั้นตอนก่อนรัน smoke test ใน `deploy-backend.yml` (เฉพาะ `staging`): รัน `seed-staging-qa-accounts.sh` บน Staging VPS เพื่อรับประกันว่าบัญชี `qa_automate_<role>` ทั้ง 5 role มีอยู่ใน DB (`ON CONFLICT (username) DO NOTHING` ถ้ามีแล้วไม่เพิ่มซ้ำ), Keycloak พร้อมใช้, และไฟล์ `/opt/water-smart-bill/qa-staging-accounts.json` อัปเดตล่าสุด
    - รัน `./deploy/scripts/smoke-test-server.sh` โดยส่ง `API_BASE_URL: https://staging.api.wsbill.tech`, `STAGING_TEST_USERNAME` (`qa_automate_admin`), `STAGING_TEST_PASSWORD: ${{ secrets.STAGING_TEST_PASSWORD }}`, `KEYCLOAK_PUBLIC_URL: https://staging.auth.wsbill.tech`, `KEYCLOAK_ADMIN: ${{ secrets.KEYCLOAK_ADMIN }}`, `KEYCLOAK_ADMIN_PASSWORD: ${{ secrets.KEYCLOAK_ADMIN_PASSWORD }}` และเก็บข้อความสรุปออกทาง job output
  - อัปเดต job `notify-slack`:
    - `needs: [test-and-build, deploy-vps, post-deploy-smoke]`
    - `if: always()`
    - กรณี `staging`: ส่ง `--type smoke --status success|failed` ตามผลลัพธ์รวมของ deploy และ `post-deploy-smoke`
    - กรณี `prod`: คงการทำงาน `--type backend` เดิมไว้ไม่เปลี่ยนแปลง

- [ ] **Step 2: ตรวจสอบความถูกต้องของ YAML**
  คำสั่ง: `python3 -c "import yaml; yaml.safe_load(open('.github/workflows/deploy-backend.yml')); print('YAML OK')"`
  ผลลัพธ์ที่คาดหวัง: `YAML OK`

- [ ] **Step 3: Commit**
  ```bash
  git add .github/workflows/deploy-backend.yml
  git commit -m "ci(backend): run staging post-deploy smoke test and Slack report on every staging deploy"
  ```

---

### Task 7: ปรับ Playwright E2E ให้รองรับ Staging + อัปโหลด Artifact ทุกครั้ง (ทั้ง Success และ Fail) ใน `deploy-web.yml`

**ไฟล์ที่เกี่ยวข้อง:**
- แก้ไข: `frontend-react/e2e/full_e2e_suite.py`
- แก้ไข: `.github/workflows/deploy-web.yml`

**Interfaces:**
- เรียกใช้: `deploy/scripts/smoke-test-server.sh` (Task 4), `deploy/scripts/notify-slack.sh --type smoke` (Task 5), `E2E_BASE_URL`, `E2E_OUT_DIR`, `E2E_USERNAME`, `E2E_PASSWORD`
- ผลลัพธ์ที่ได้: รัน Smoke Test + Playwright E2E ทุกครั้งที่ deploy Web ไปยัง `staging`, อัปโหลด screenshots/videos/`e2e_report.json` เป็น artifact ด้วย **`if: always()`** (**ทั้งกรณี success และ fail** เก็บ 14 วัน) และแจ้งผลเข้า Slack

- [ ] **Step 1: ปรับปรุง `frontend-react/e2e/full_e2e_suite.py` สำหรับ Staging (ครบทุก Role) และรับประกันการบันทึกวิดีโอ/ภาพหน้าจอ**
  - รองรับการโหลดบัญชีทดสอบครบทุก role (`admin`, `tabwater_staff`, `finance_staff`, `user`) จาก `QA_ACCOUNTS_FILE` (`/opt/water-smart-bill/qa-staging-accounts.json`) หากมีไฟล์อยู่ หรือจาก env vars (`E2E_PASSWORD` / `STAGING_TEST_PASSWORD` คู่กับ `qa_automate_<role>`) และใช้บัญชี demo ของ local เป็นค่าเริ่มต้นเฉพาะเมื่อ `BASE_URL` เป็น localhost/127.0.0.1 เท่านั้น
  - ครอบ desktop และ mobile Playwright contexts ด้วย `try ... finally` เพื่อให้ `desktop_ctx.close()`, `mobile_ctx.close()` และเขียน `e2e_report.json` ทำงานเสมอแม้มี test case ที่ fail ทำให้ไฟล์ `.webm` ถูกบันทึกครบก่อนอัปโหลด artifact
  - เพิ่มการถ่าย screenshot ตอน fail (`<tc_id>_failure.png`) ใน `record_result` เมื่อเกิด exception
  - ห้ามพิมพ์รหัสผ่านใดๆ ออก stdout หรือบันทึกลง `e2e_report.json`

- [ ] **Step 2: ตรวจสอบ syntax ของ Python**
  คำสั่ง: `python3 -m py_compile frontend-react/e2e/full_e2e_suite.py && echo "PY OK"`
  ผลลัพธ์ที่คาดหวัง: `PY OK`

- [ ] **Step 3: เพิ่ม job `post-deploy-e2e` และ `notify-slack` ใน `.github/workflows/deploy-web.yml`**
  - แยกขั้นตอนแจ้ง Slack ออกจาก `build-and-deploy` ไปเป็น job `notify-slack` (`needs: [build-and-deploy, post-deploy-e2e]`, `if: always()`)
  - เพิ่ม job `post-deploy-e2e`:
    - `needs: [build-and-deploy]`
    - `if: ${{ needs.build-and-deploy.result == 'success' && (github.event.inputs.target_env || 'staging') == 'staging' }}`
    - `environment: staging`
    - `timeout-minutes: 15`
    - ขั้นตอนภายใน job:
      1. `actions/checkout@v4`
      2. รัน `deploy/scripts/smoke-test-server.sh` ด้วย `API_BASE_URL: https://staging.api.wsbill.tech`, `WEB_BASE_URL: https://staging.wsbill.tech`, `STAGING_TEST_USERNAME`, `STAGING_TEST_PASSWORD`
      3. `actions/setup-python@v5` (`python-version: "3.12"`), ติดตั้ง `playwright` และ Chromium (`playwright install --with-deps chromium`)
      4. รัน `python3 frontend-react/e2e/full_e2e_suite.py` ด้วย `E2E_BASE_URL: https://staging.wsbill.tech`, `E2E_OUT_DIR: e2e-artifacts`, `E2E_USERNAME`, `E2E_PASSWORD`
      5. **อัปโหลด Playwright screenshots, videos และ report ทั้งกรณี success และ fail:**
         ```yaml
         - name: Upload Playwright E2E artifacts (screenshots, videos, report)
           if: always()
           uses: actions/upload-artifact@v4
           with:
             name: staging-web-e2e-artifacts-${{ github.run_number }}
             path: e2e-artifacts/
             if-no-files-found: warn
             retention-days: 14
         ```
  - ใน job `notify-slack`: สำหรับ `prod` ใช้ `--type web` เหมือนเดิม ส่วน `staging` ใช้ `--type smoke` แจ้งผลรวม Web Deploy + Smoke + Playwright E2E พร้อมลิงก์ไปยัง GitHub Actions run (ที่แนบ artifact ไว้แล้ว)

- [ ] **Step 4: ตรวจสอบความถูกต้องของ YAML**
  คำสั่ง: `python3 -c "import yaml; yaml.safe_load(open('.github/workflows/deploy-web.yml')); print('YAML OK')"`
  ผลลัพธ์ที่คาดหวัง: `YAML OK`

- [ ] **Step 5: Commit**
  ```bash
  git add frontend-react/e2e/full_e2e_suite.py .github/workflows/deploy-web.yml
  git commit -m "ci(web): add staging post-deploy smoke, Playwright E2E, always-upload artifacts, and Slack report"
  ```

---

### Task 8: จัดทำเอกสารคู่มือ Mobile Flutter Real-Device E2E (Deferred Runbook)

**ไฟล์ที่เกี่ยวข้อง:**
- สร้างใหม่: `docs/testing/mobile-flutter-real-device-e2e.md`

**Interfaces:**
- อ้างอิง: `docs/testing/staging-test-account-setup.md` (Task 1) และ flavors ที่มีอยู่ใน `mobile-flutter/app/`
- ผลลัพธ์ที่ได้: เอกสารคู่มือพร้อมใช้งานทันทีเมื่อได้รับเครื่องโทรศัพท์จริง

- [ ] **Step 1: เขียนไฟล์ `docs/testing/mobile-flutter-real-device-e2e.md`**
  ให้ครอบคลุมรายละเอียดต่อไปนี้:
  1. สถานะเอกสาร (`DEFERRED — รอเครื่องทดสอบจริง (Real Device)`)
  2. ความพร้อมของอุปกรณ์และสภาพแวดล้อม (Android 11+ / iOS 15+, เปิด USB Debugging, ตรวจ `adb devices`, เครื่องพิมพ์ Bluetooth ESC/POS ถ้ามี, บัญชี Staging `qa_automate_tabwater_staff` จาก `/opt/water-smart-bill/qa-staging-accounts.json`)
  3. การตั้งค่าที่ต้องเพิ่มเมื่อกลับมาทำ (`integration_test: sdk: flutter` ใน `mobile-flutter/app/pubspec.yaml` และไฟล์เป้าหมาย `mobile-flutter/app/integration_test/app_e2e_test.dart`)
  4. ชุด Test Scenarios ครบ 5 Flows:
     - Flow 1: Native Login ผ่าน Backend BFF → ตั้ง PIN 6 หลัก (2 รอบ) → โหลดรายการมิเตอร์ Bootstrap & เช็ก ETag cache
     - Flow 2: ปิด-เปิดแอปใหม่ (Cold Restart) → ปลดล็อกหน้า `PinLockScreen` → จดมิเตอร์แบบ Offline + ถ่ายรูป OCR และยืนยันว่ารูปชั่วคราวถูกลบทันทีหลังอ่านค่าเสร็จ
     - Flow 3: ซิงค์คิว Offline ขึ้น Staging Server → ยืนยันบันทึกข้อมูลและ idempotent replay ไม่ซ้ำ
     - Flow 4: ทดสอบ Single-Device Session Revocation (`401 SESSION_REVOKED_OTHER_DEVICE`) โดยไม่เกิด infinite refresh loop
     - Flow 5: ทดสอบพิมพ์ใบแจ้งหนี้ผ่านเครื่องพิมพ์ความร้อน Bluetooth ESC/POS บนอุปกรณ์จริง
  5. คำสั่งรันบนเครื่องจริง (`flutter test integration_test/app_e2e_test.dart --flavor staging --dart-define="API_BASE_URL=https://staging.api.wsbill.tech"`) และเช็กลิสต์เก็บหลักฐานการทดสอบ

- [ ] **Step 2: ตรวจสอบว่าไม่มีความลับหลุดในไฟล์เอกสาร**
  คำสั่ง: `grep -nE "password=|Bearer |hooks\.slack\.com/services/" docs/testing/mobile-flutter-real-device-e2e.md || echo "CLEAN"`
  ผลลัพธ์ที่คาดหวัง: `CLEAN`

- [ ] **Step 3: Commit**
  ```bash
  git add docs/testing/mobile-flutter-real-device-e2e.md
  git commit -m "docs(mobile): add deferred Flutter real-device E2E runbook"
  ```

---

### Task 9: อัปเดตลิงก์ในแผนเก่าและรัน Verification เต็มระบบ

**ไฟล์ที่เกี่ยวข้อง:**
- แก้ไข: `docs/superpowers/plans/2026-12-05-post-deploy-test-automation-gaps.md`

- [ ] **Step 1: อัปเดตส่วนหัวของ `2026-12-05-post-deploy-test-automation-gaps.md`**
  เพิ่มลิงก์ชี้มายัง `docs/superpowers/plans/2026-12-06-staging-automated-testing.md` (แผนหลักบน Staging) และ `docs/testing/mobile-flutter-real-device-e2e.md` (เอกสารรอทำ Mobile Real-Device E2E)

- [ ] **Step 2: รันคำสั่งตรวจสอบทั้ง Backend และ Frontend (`verification-before-completion`)**
  คำสั่ง:
  ```bash
  cd backend-go && go vet ./... && go test -race -v ./...
  cd ../frontend-react && npm test && npm run build
  ```
  ผลลัพธ์ที่คาดหวัง: Go tests, Vitest tests และ Vite production build ผ่านทั้งหมดด้วย exit code `0`

- [ ] **Step 3: Commit**
  ```bash
  git add docs/superpowers/plans/2026-12-05-post-deploy-test-automation-gaps.md
  git commit -m "docs(plans): link post-deploy test gap plan to staging automation implementation"
  ```
