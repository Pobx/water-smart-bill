# ADR 0017: ระบบป้องกันการบันทึกพร้อมกันข้ามแท็บและข้ามหน้าจอ (Multi-Tab Concurrency, Optimistic Locking & Cross-Tab Sync)

## Status
Accepted (วันที่ 2026-12-08)

## Context
จากการตรวจสอบโค้ดทั้งระบบ Web (`frontend-react/`), Backend (`backend-go/`) และฐานข้อมูล PostgreSQL (`db/migrations/`) พบช่องโหว่สำคัญเมื่อเจ้าหน้าที่ อบต. เปิดใช้งาน 2 แท็บในเบราว์เซอร์เดียวกัน หรือ 2 หน้าจอ/2 เครื่องพร้อมกัน:
1. **การจดมิเตอร์ซ้ำในรอบบิลเดียวกัน:** ตาราง `tw_invoice` ยังไม่มี `UNIQUE` constraint ระดับ `(org_id, meter_id_fk, inv_period_id_fk)` สำหรับใบแจ้งหนี้ที่ยัง active ทำให้หาก 2 หน้าจอกดจดมิเตอร์ตัวเดียวกันพร้อมกัน จะออกใบแจ้งหนี้ซ้ำซ้อนได้
2. **การทับข้อมูลเงียบ (Lost Update):** การแก้ข้อมูล อบต. (`organizations`), เรทค่าน้ำ (`tw_rate_configs`), ใบแจ้งเตือนหนี้ (`debt_notices`), ใบแจ้งเหตุ (`incidents`) และการแก้เลขมิเตอร์ที่ยังไม่ชำระเงิน ยังไม่มี Optimistic Locking (`version`) จึงเกิดการเขียนทับกันโดยไม่แจ้งเตือน
3. **ปัญหาฝั่ง Web Frontend:**
   - `useFinanceCashier` มี `.catch()` fallback ที่สลับบิลเป็น `paid` ใน UI แม้ Backend ตอบ `409 Conflict`
   - `useFieldReader` ยังไม่เชื่อมต่อ API จริงและเขียน `localStorage` offline queue โดยไม่ใช้ lock
   - `MasterDataScreen` ยังไม่มีปุ่มบันทึกข้อมูล อบต. กลับเข้า Backend
   - ยังไม่มีระบบซิงค์สถานะข้ามแท็บในเบราว์เซอร์เดียวกัน และยังไม่มี `Idempotency-Key` สำหรับการสร้าง `debt_notices` และ `incidents`
4. **ข้อกำหนดด้าน UX และ Mobile:** เจ้าหน้าที่ยังต้องการเปิดหลายแท็บทำงานคู่กันได้ (ไม่ล็อกให้ใช้ได้แค่แท็บเดียว) และไม่เตะ session ข้ามเบราว์เซอร์บน Web (คง `X-Device-Id` single-device eviction ไว้เฉพาะ Mobile App)

## Decision
วางระบบป้องกันแบบ Defense-in-Depth 3 ชั้น (PostgreSQL → Go Backend → React Web) พร้อมระบบพิสูจน์ผลด้วย Playwright 2-Tab/2-Screen E2E และ Slack Artifact Link:

1. **Database Layer (`000011_multi_tab_concurrency_and_optimistic_locking.up.sql`):**
   - เพิ่ม Partial Unique Index `uq_tw_invoice_active_org_meter_period` บน `tw_invoice (org_id, meter_id_fk, inv_period_id_fk) WHERE status <> 'deleted'`
   - เพิ่มคอลัมน์ `version BIGINT NOT NULL DEFAULT 1` บน 7 ตารางหลัก (`organizations`, `tw_rate_configs`, `tw_invoice`, `tw_meters`, `users`, `debt_notices`, `incidents`)
   - เพิ่ม `idempotency_key` + Unique Index บน `debt_notices` และ `incidents` และ Unique Index ป้องกันชื่อซ้ำบน `zones` และ `invoice_period`
2. **Backend Go Layer (`backend-go/`):**
   - เพิ่ม `PUT /api/v1/tabwater/readings/:id` สำหรับแก้ไขเลขมิเตอร์ที่ยังไม่ชำระเงิน พร้อมตรวจ `version` และปฏิเสธหากบิลถูกชำระแล้ว (`409 Conflict`)
   - บังคับใช้ Optimistic Locking (`WHERE id = $1 AND version = $expected`) บน `organizations`, `tw_rate_configs`, `tw_invoice`, `debt_notices` (`cut`/`restore`) และ `incidents` (`assign`/`resolve`) โดยคง `version` เป็น optional เพื่อ Backward Compatibility กับ Mobile App เดิม (แต่ increment `version = version + 1` ทุกครั้ง)
   - รองรับ `Idempotency-Key` header บน `POST /api/v1/debt-notices` และ `POST /api/v1/incidents`
   - แมป PostgreSQL `23505` (unique violation) เป็น `409 Conflict` (`DUPLICATE_PERIOD_READING`, `CONFLICT`)
3. **Frontend React Layer (`frontend-react/`):**
   - เพิ่ม `ApiError`, `isConflictError()`, `idempotencyKey` ใน `src/shared/api/httpClient.ts`
   - เพิ่ม `src/shared/sync/crossTabSync.ts` (`BroadcastChannel` + `localStorage` fallback + `visibilitychange` refetch) เพื่อให้แท็บอื่นในเบราว์เซอร์เดียวกันอัปเดตข้อมูลทันที
   - ล็อก `localStorage` offline queue ด้วย `navigator.locks` ใน `src/features/offline/offlineStore.ts` พร้อม upsert ตาม `(meter_id, period_id)` และคง `client_reading_id` ไม่ซ้ำต่อรายการเพื่อให้แท็บที่ 2 ได้ `409` เมื่อชนกัน
   - ถอด `.catch()` fake-success ใน `useFinanceCashier` เมื่อมี `token`, เชื่อม `useFieldReader` เข้ากับ API จริง (`POST /readings`, `PUT /readings/:id`, `POST /readings/sync`), เพิ่มปุ่ม `"💾 บันทึกข้อมูล อบต."` ใน `MasterDataScreen` และส่ง `version`/`Idempotency-Key` ในทุกโมดูลที่เกี่ยวข้อง
4. **Verification & Evidence Pipeline:**
   - เพิ่ม Playwright `TC-12` ใน `frontend-react/e2e/full_e2e_suite.py` ทดสอบ 2 หน้าจอ (`409 Conflict`) และ 2 แท็บ (`BroadcastChannel` sync) พร้อมบันทึกภาพ `.png` และวิดีโอ `.webm`
   - เพิ่ม Staging smoke check `409` stale version ใน `deploy/scripts/smoke-test-server.sh`
   - เพิ่มปุ่ม `View Evidence Artifacts` ใน `deploy/scripts/notify-slack.sh` และส่ง `ARTIFACT_URL` จาก `.github/workflows/deploy-web.yml`

## Consequences
- **Positive:**
  - ป้องกันการจดมิเตอร์ซ้ำ รับชำระเงินซ้ำ และเขียนทับข้อมูลเงียบได้ครบทุกชั้นตั้งแต่ UI จนถึง Database constraint
  - เจ้าหน้าที่เปิดทำงานหลายแท็บพร้อมกันได้อย่างปลอดภัย โดยแท็บอื่นอัปเดตสถานะอัตโนมัติและแจ้งเตือนชัดเจนเมื่อเกิด `409 Conflict`
  - มีหลักฐานภาพนิ่งและวิดีโอ E2E อัตโนมัติแนบลิงก์ตรงผ่าน Slack ทุกครั้งที่ Deploy
- **Negative:**
  - ทุก endpoint ที่อัปเดตข้อมูลต้องส่งและจัดการ `version` เพิ่มเติม และ Frontend ต้องจัดการ `409` reload flow ให้ครบถ้วน
  - การลบ `.catch()` fake-success ทำให้ต้องมั่นใจว่า unit test ที่ไม่มี backend token ใช้ demo fallback เฉพาะเมื่อ `!token` เท่านั้น
- **Constraints (สำหรับ AI Agent):**
  - **ห้าม** ลบหรือผ่อนปรน `uq_tw_invoice_active_org_meter_period` หรือ `version` check บน mutation endpoints
  - **ห้าม** สร้าง `client_reading_id` แบบ deterministic จาก `(meter_id, period_id)` เพราะจะทำให้การบันทึกชนกันจาก 2 แท็บกลายเป็น silent idempotent replay แทนที่จะแจ้ง `409 Conflict` และอาจชนข้าม tenant
  - **ห้าม** ใส่ `.catch()` fallback ที่เปลี่ยนสถานะบิลเป็น `paid` หรือถือว่าบันทึกสำเร็จเมื่อมี `token` อยู่จริง (Authenticated mode ต้อง surface error และ reload เสมอ)
  - **ห้าม** นำ `X-Device-Id` single-device eviction ไปบังคับใช้กับ Web session (ให้ใช้เฉพาะ Mobile App เท่านั้น)
