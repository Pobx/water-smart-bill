# เอกสารออกแบบ: ระบบป้องกันการบันทึกซ้อนกันข้ามหลายหน้าจอ / หลาย Tab

**วันที่:** 2026-12-08
**สถานะ:** อนุมัติแล้ว (พร้อมเข้าสู่ขั้น Implementation)
**ขอบเขต:** Full-Stack (`backend-go/`, `frontend-react/`, PostgreSQL migrations, `docs/`)

---

## 1. วัตถุประสงค์และปัญหาที่พบในปัจจุบัน

ปัจจุบันระบบเว็บฝั่ง React (`frontend-react/`) ยังไม่มีกลไกรับรู้การทำงานข้าม Tab และฝั่ง Go Backend (`backend-go/`) มีการป้องกันการชนกันของข้อมูล (concurrency) เพียงบางจุดเท่านั้น เมื่อเจ้าหน้าที่หรือผู้ดูแลระบบเปิดใช้งาน 2 Tab พร้อมกัน (หรือมีผู้ใช้ 2 คนทำงานในองค์กรเดียวกันพร้อมกัน) จะเกิดปัญหาดังต่อไปนี้:

1. **ออกใบเสร็จปลอมเมื่อเกิด `409` (`useFinanceCashier.ts`):** เมื่อ Tab 2 กดชำระบิลเดียวกับที่ Tab 1 ชำระไปแล้ว Backend ตอบ `409 Conflict` กลับมาถูกต้อง แต่ `handleConfirmPayment` จับ error แล้วกลืนทิ้ง แสดงแถบสีเขียวว่าสำเร็จ และสร้างใบเสร็จจำลอง (`RC-...`) ขึ้นมาแสดงแทน
2. **Race Condition ใน Offline Queue และหน้าจดมิเตอร์บนเว็บยังไม่ยิง API จริง (`useFieldReader.ts`, `offlineStore.ts`):** ปัจจุบันการจดมิเตอร์บนเว็บเขียนลงแค่ React state + `localStorage` โดยไม่ได้เรียก `POST /api/v1/tabwater/readings` หรือ `POST /api/v1/tabwater/readings/sync` ทำให้ 2 Tab เขียนทับ `localStorage` queue ของกันและกันได้ และสุ่มสร้าง `client_reading_id` ใหม่ทุกครั้ง
3. **ออกบิลซ้ำในมิเตอร์และรอบบิลเดียวกัน (`tw_invoice`):** ตาราง `tw_invoice` ยังไม่มี unique constraint บน `(org_id, meter_id_fk, inv_period_id_fk)` ทำให้ 2 Tab ที่ส่ง `client_reading_id` และ `inv_no` ต่างกันสามารถสร้างบิลซ้ำในรอบบิลเดียวกันได้ (เช่น บิลใช้น้ำ 0 หน่วยที่คิดค่ารักษามิเตอร์ซ้ำ และบวก `owe_count` เพิ่มซ้ำ)
4. **เขียนทับกันเงียบๆ และสร้างข้อมูลหลัก/งานซ้ำ:** `organizations`, `tw_meter_type_rate_configs`, `incidents`, `debt_notices`, `zones`, และ `invoice_period` ยังไม่มี Optimistic Locking (`version`) หรือ `Idempotency-Key` ทำให้เกิดการเขียนทับแบบใครมาทีหลังชนะ (Last-Write-Wins), ข้อมูลซ้ำ, หรือ error PostgreSQL `23505` หลุดออกไปเป็น `500 Internal Server Error`
5. **ข้อมูลบนหน้าจออีก Tab ไม่อัปเดต:** เมื่อ Tab 1 บันทึกข้อมูลสำเร็จ Tab 2 จะยังเห็นข้อมูลเก่าค้างอยู่จนกว่าจะกดรีเฟรชเอง

---

## 2. เป้าหมาย, สิ่งที่อยู่นอกขอบเขต และข้อห้าม

### เป้าหมาย (Goals)
- **เปิดหลาย Tab ทำงานได้ปลอดภัย:** ผู้ใช้สามารถเปิดหลาย Tab พร้อมกันได้ (เช่น Tab 1 จดมิเตอร์, Tab 2 รับชำระเงิน หรือเปิดหน้าเดียวกัน 2 Tab) โดยไม่เตะ session กันออก
- **ซิงค์สถานะข้าม Tab อัตโนมัติ:** เมื่อ Tab หนึ่งบันทึก/แก้ไขข้อมูลสำเร็จ จะส่งสัญญาณแจ้งเตือนให้ Tab อื่นรีเฟรชข้อมูลล่าสุดอัตโนมัติ (รวมถึงรีเฟรชเมื่อสลับกลับมาที่ Tab ผ่าน `visibilitychange`)
- **ไม่มีการเขียนทับเงียบๆ หรือกลืน Error:** แทนที่ข้อความ `HTTP 409` แบบทั่วไปและ `.catch()` ที่แสร้งว่าสำเร็จ ด้วยโครงสร้าง `ApiError` ที่อ่าน `ProblemDetail`, แจ้งเตือนภาษาไทยชัดเจน, และโหลดข้อมูลล่าสุดใหม่ทันที
- **ป้องกันระดับฐานข้อมูลและ Backend:** บังคับใช้ `UNIQUE` constraints, row locking (`FOR UPDATE`), `Idempotency-Key`, Optimistic Locking ด้วย `version` (`409 Conflict`), และแปลง `23505` เป็น `ErrConflict` ในทุก endpoint ที่สร้างหรือแก้ไขข้อมูล
- **เชื่อมต่อ Web Field Reader เข้ากับ API จริง:** เชื่อม `useFieldReader` เข้ากับ `POST /api/v1/tabwater/readings` (ออนไลน์), `PUT /api/v1/tabwater/readings/:id` (แก้ไขบิลที่ยังไม่ชำระ), และ `POST /api/v1/tabwater/readings/sync` (ซิงค์ออฟไลน์) เมื่อมี `token` พร้อมใช้ `navigator.locks` ล็อกการเขียน `localStorage` queue

### สิ่งที่อยู่นอกขอบเขต (Non-Goals)
- **ไม่ล็อกให้เปิดได้แค่ Tab เดียว หรือเตะ session ข้ามเบราว์เซอร์บน Web:** คงระบบ Single-Device Session (`X-Device-Id`) ไว้เฉพาะแอป Mobile Flutter เหมือนเดิม
- **ไม่ทำ Real-time Push (WebSocket/SSE) ข้ามคนละเครื่อง:** การซิงค์ทันทีใช้ `BroadcastChannel` + `storage` event ภายในเบราว์เซอร์เดียวกัน ส่วนคนละเครื่องอาศัย `visibilitychange` refetch ร่วมกับ `409 Conflict` / Optimistic Locking บน Server
- **ไม่ทำให้ API ของ Mobile Flutter พัง:** ฟิลด์ใหม่ใน request (`version`, `Idempotency-Key`) ต้องเป็น optional/backward-compatible เพื่อให้แอป Mobile เวอร์ชันที่มีอยู่ใช้งานต่อได้ปกติ

### ข้อห้าม (Anti-Goals)
- ห้ามทำให้ Unit Test เดิมที่รัน React hooks/screens โดยไม่มี `token` พัง (โหมด fallback สำหรับ demo/unit test ต้องจำกัดไว้เฉพาะกรณี `!token` เท่านั้น)
- ห้ามลดทอนการแยกข้อมูลตามองค์กร (`org_id` RLS และ `ResolveOrgScope`)
- ห้ามเขียน Migration ที่ลบใบแจ้งหนี้ที่ชำระแล้วโดยอัตโนมัติ

---

## 3. ข้อจำกัดและข้อกำหนดด้านความปลอดภัย

- **Multi-Tenant Isolation (`hunt-idor`):** ทุก unique index ใหม่, การค้นหา `ON CONFLICT`, `FOR UPDATE`, และ `WHERE id = $1 AND version = $2` ต้องคงเงื่อนไข `org_id` และสอดคล้องกับ RLS
- **Concurrency & Race Safety (`hunt-race-condition`, `hunt-business-logic`):** ทุกขั้นตอนที่อ่านแล้วตัดสินใจเขียน (check-then-act) ต้องรันใน PostgreSQL transaction พร้อม row lock (`FOR UPDATE` เรียงลำดับ ID จากน้อยไปมากกัน deadlock) หรือ `UPDATE ... WHERE version = $expected` และ unique constraints
- **Backward Compatibility:** ฟิลด์ `version` ใน JSON request เป็น optional (`*int64`) หาก Client เก่าไม่ส่งมา (`nil`) Server จะยังคงบวก `version = version + 1` ให้ แต่ถ้า Client ส่งมา (`!= nil`) แล้วไม่ตรงกับใน DB ต้องตอบ `409 Conflict`
- **Evidence Hygiene:** ห้าม log ค่า JWT, รหัสผ่าน, หรือข้อมูลส่วนบุคคล (PII) ลงใน error response หรือ `ProblemDetail`
- **เอกสารที่ต้องอัปเดตให้ตรงกัน (`AGENTS.md`):** `backend-go/db/migrations/000011_*`, `docs/database/schema.md`, `backend-go/api/openapi.yaml`, และ `docs/adr/0017-*` + `docs/adr/README.md`

---

## 4. ทางเลือกที่พิจารณาและการตัดสินใจ

ระหว่างช่วง Brainstorming ได้ตัดสินใจร่วมกันใน 3 ประเด็นหลักดังนี้:

1. **พฤติกรรมเมื่อเปิด 2 Tab บนเบราว์เซอร์เดียวกัน:**
   - **ทางเลือก A (ที่เลือก):** **เปิดหลาย Tab ได้ + ซิงค์สถานะข้าม Tab (`BroadcastChannel`) + Optimistic Locking (`409`) + DB `UNIQUE`** เปิดทำงานเทียบข้อมูลหลายหน้าพร้อมกันได้ และป้องกันการชนกันที่ Server
   - *ทางเลือก B:* ล็อกฟอร์มใน Tab 2 รายหน้าจอ + Server `409` (เพิ่มความฝืดเวลาผู้ใช้เปิดดูเทียบหลายรายการ)
   - *ทางเลือก C:* ล็อกทั้งเว็บให้ใช้ได้ทีละ Tab เดียว (ขัดขวางการทำงานแบบเปิดเทียบหลายหน้า)
2. **หน้าจดมิเตอร์บนเว็บ (`useFieldReader`) ที่ยังบันทึกลง localStorage เป็นหลัก:**
   - **ทางเลือก A (ที่เลือก):** **เชื่อม API จริงเมื่อล็อกอิน + `navigator.locks` สำหรับ `localStorage` + เพิ่ม `UNIQUE (org_id, meter_id_fk, inv_period_id_fk)` ใน DB** พร้อมเพิ่ม API แก้ไขบิลที่ยังไม่ชำระในงวดปัจจุบัน (`PUT /api/v1/tabwater/readings/:id`)
   - *ทางเลือก B:* แก้เฉพาะ `localStorage` โดยไม่เชื่อม API จริง
3. **การคุม 1 Session ข้ามเบราว์เซอร์/ข้ามเครื่องบน Web:**
   - **ทางเลือก A (ที่เลือก):** **คง Single-Device Session (`X-Device-Id`) ไว้เฉพาะ Mobile App** บน Web ใช้ Optimistic Locking และ RBAC แทนการเตะ session ข้ามเบราว์เซอร์
   - *ทางเลือก B:* บังคับ 1 Session บน Web ด้วย

---

## 5. รายละเอียดการออกแบบ (Detailed Design)

### 5.1 ฐานข้อมูลและ Migration (`000011_multi_tab_concurrency_and_optimistic_locking`)

ไฟล์:
- `backend-go/db/migrations/000011_multi_tab_concurrency_and_optimistic_locking.up.sql`
- `backend-go/db/migrations/000011_multi_tab_concurrency_and_optimistic_locking.down.sql`

รายการเปลี่ยนแปลง:
1. **ป้องกันออกบิลซ้ำต่อมิเตอร์และรอบบิล:**
   - เพิ่ม Partial Unique Index:
     ```sql
     CREATE UNIQUE INDEX IF NOT EXISTS uq_tw_invoice_active_org_meter_period
       ON tw_invoice (org_id, meter_id_fk, inv_period_id_fk)
       WHERE deleted_at IS NULL;
     ```
2. **เพิ่มคอลัมน์ `version BIGINT NOT NULL DEFAULT 1` สำหรับ Optimistic Locking บน 7 ตาราง:**
   - `ALTER TABLE tw_invoice ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
   - `ALTER TABLE organizations ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
   - `ALTER TABLE tw_meter_type_rate_configs ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
   - `ALTER TABLE tw_meter_infos ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
   - `ALTER TABLE users ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
   - `ALTER TABLE debt_notices ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
   - `ALTER TABLE incidents ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;`
3. **เพิ่ม `idempotency_key` และ Unique Index ของข้อมูลหลัก:**
   - `debt_notices`: `ADD COLUMN IF NOT EXISTS idempotency_key VARCHAR(100) NULL;` + `CREATE UNIQUE INDEX IF NOT EXISTS uq_debt_notices_active_org_idempotency ON debt_notices (org_id, idempotency_key) WHERE deleted_at IS NULL AND idempotency_key IS NOT NULL;`
   - `incidents`: `ADD COLUMN IF NOT EXISTS idempotency_key VARCHAR(100) NULL;` + `CREATE UNIQUE INDEX IF NOT EXISTS uq_incidents_active_org_idempotency ON incidents (org_id, idempotency_key) WHERE deleted_at IS NULL AND idempotency_key IS NOT NULL;`
   - `zones`: `CREATE UNIQUE INDEX IF NOT EXISTS uq_zones_active_org_name ON zones (org_id, LOWER(BTRIM(zone_name))) WHERE deleted_at IS NULL;`
   - `invoice_period`: `CREATE UNIQUE INDEX IF NOT EXISTS uq_invoice_period_active_org_name ON invoice_period (org_id, LOWER(BTRIM(inv_p_name))) WHERE deleted_at IS NULL;`

---

### 5.2 ฝั่ง Backend Go (`backend-go/`)

#### ก. Domain Models & DTOs (`application/water_bill.go`, `adapters/dto/water_bill_dto.go`)
- เพิ่ม `Version int64 \`json:"version"\`` ใน response structs:
  - `Organization`, `MeterRateConfig`, `WaterMeter`, `HomeownerUser`, `WaterInvoice`, `DebtNotice`, `Incident`
- เพิ่ม `Version *int64 \`json:"version,omitempty"\`` ใน update command/DTO structs:
  - `UpsertOrganizationDTO` / `UpsertOrganizationCommand`
  - `SaveRateConfigDTO` / `SaveRateConfigCommand`
  - `UpdateRateConfigDTO` / `UpdateRateConfigCommand`
  - `UpdateMeterReadingDTO` / `UpdateMeterReadingCommand` (endpoint ใหม่ `PUT /api/v1/tabwater/readings/:id`)
  - `CutMeterDTO` / `CutMeterCommand`
  - `RestoreMeterCommand` (รับ optional `Version *int64` ผ่าน JSON body บน `PATCH /debt-notices/:id/restore` โดยไม่ error เมื่อ body ว่าง/EOF)
  - `AssignIncidentDTO` / `AssignIncidentCommand`
  - `ResolveIncidentDTO` / `ResolveIncidentCommand`
- เพิ่ม `IdempotencyKey string` ใน:
  - `CreateDebtNoticeCommand` (อ่านจาก header `Idempotency-Key` ใน `CreateDebtNoticeDTO.Bind` หากใน JSON ว่าง)
  - `CreateIncidentCommand` (อ่านจาก header `Idempotency-Key` ใน `CreateIncidentDTO.Bind` หากใน JSON ว่าง)
  - คงการตรวจและ deduplicate `client_reading_id` รายรายการใน `OfflineSyncBatchDTO`

#### ข. Persistence & Concurrency Logic (`adapters/sqldb/store.go` และ `adapters/memory/store.go`)
1. **รวมการแปลง PostgreSQL `23505` (Unique Violation) เป็น `ErrConflict` (`409`):**
   - ครอบคลุม `CreateZone`, `CreateHomeowner`, `CreatePeriod`, `CreateMeter`, `SaveRateConfig`, `UpdateRateConfig`, `RecordMeterReading`, `SyncOfflineReadings`, `InsertDebtNotice`, `InsertIncident` เพื่อไม่ให้ error ซ้ำหลุดเป็น `500 Internal Server Error`
2. **การจดมิเตอร์, ซิงค์ออฟไลน์ และแก้ไขบิล (`RecordMeterReading`, `SyncOfflineReadings`, `UpdateMeterReading`):**
   - หลัง lock `tw_meter_infos` `FOR UPDATE` (และภายใน `SAVEPOINT` รายรายการสำหรับ sync) ให้เช็ก `tw_invoice` ของ `(org_id, meter_id_fk, inv_period_id_fk) WHERE deleted_at IS NULL`:
     - หากพบและ `client_reading_id != ""` ตรงกับ `cmd.ClientReadingID`: คืน `WaterInvoice` เดิมแบบ idempotent
     - หากพบแต่ `client_reading_id` ต่างกันหรือว่าง:
       - `RecordMeterReading`: คืน `fmt.Errorf("%w: meter reading already recorded for this period", application.ErrConflict)` (`409`)
       - `SyncOfflineReadings`: บันทึกเข้า `FailedItems` ด้วยโค้ด `DUPLICATE_PERIOD_READING` (ไม่ทำให้รายการอื่นใน batch พังตามกลไก `SAVEPOINT`)
   - จับ error `23505` บน `uq_tw_invoice_active_org_meter_period` เป็นตาข่ายความปลอดภัยระดับ atomic
   - **Endpoint ใหม่ `PUT /api/v1/tabwater/readings/:id` (`UpdateMeterReading`):**
     - จำกัดสิทธิ์ `rolesStaffOrAdmin` และขอบเขต `org_id`
     - ภายใน TX: lock `tw_invoice` (`FOR UPDATE`) และ `tw_meter_infos` (`FOR UPDATE`), ตรวจว่าบิลยังไม่ `paid`/`deleted`, ตรวจว่ารอบบิลที่ผูกอยู่ยัง `active`, ตรวจ `cmd.Version == nil || inv.Version == *cmd.Version` (ไม่ตรงคืน `ErrConflict`), ตรวจ `current_meter >= lastmeter`, คำนวณค่าน้ำขั้นบันได/VAT ใหม่จาก active rate config, อัปเดต `tw_invoice` (`currentmeter`, `water_used`, `paid`, `reserve_meter`, `vat`, `totalpaid`, `ocr_text`, `ocr_confidence`, `version = version + 1`, `updated_at = NOW()`), และอัปเดต `tw_meter_infos.last_meter_recording` หากบิลนี้เป็นรายการล่าสุดของมิเตอร์
3. **Optimistic Locking (`applyVersionGuard`):**
   - ใช้กับ `UpsertOrganization`, `SaveRateConfig`, `UpdateRateConfig`, `AssignIncident`, `ResolveIncident`, `CutMeterByDebtNotice`, `RestoreMeterByDebtNotice`
   - Lock แถวด้วย `FOR UPDATE` ภายใน transaction (`SaveRateConfig` และ `UpdateRateConfig` ต้อง lock `tw_meter_type_rate_configs` `FOR UPDATE` ก่อน soft-delete/insert tiers เพื่อปิด race condition ของ `uq_rate_tiers_active_order`)
   - หากไม่พบแถว -> `ErrNotFound`
   - หาก `cmd.Version != nil && currentVersion != *cmd.Version` -> `fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)`
   - บวก `version = version + 1` ทุกครั้งที่ `UPDATE` สำเร็จ
   - สำหรับ `AssignIncident`: ยอมให้เปลี่ยนผู้รับผิดชอบได้เฉพาะเมื่อส่ง `version` ล่าสุดตรงกัน หาก Tab 2 เปิดดูสถานะเก่า (`version=1`) แต่ Tab 1 มอบหมายไปแล้ว (`version=2`) Tab 2 จะได้ `409 Conflict` แทนการเขียนทับเงียบๆ
4. **กันสร้างใบแจ้งเตือนหนี้ซ้ำ (`InsertDebtNotice`):**
   - หากมี `cmd.IdempotencyKey`: ค้นหาด้วย `(org_id, idempotency_key)` เพื่อคืน `DebtNotice` เดิมแบบ idempotent
   - Lock แถว `tw_invoice` เรียงตาม ID จากน้อยไปมากด้วย `FOR UPDATE`
   - ตรวจว่ามี `debt_notices` ที่ยัง active (`deleted_at IS NULL AND status IN ('pending', 'sent', 'cut')`) ทับซ้อนกับ `invoice_ids` (`invoice_ids && $2::bigint[]`) สำหรับ `(org_id, user_id)` อยู่หรือไม่: หากมี คืน `409 Conflict`
   - จับ `23505` บน `uq_debt_notices_active_org_idempotency` เพื่อคืนรายการเดิมแบบ idempotent
5. **กันแจ้งเหตุซ้ำ (`InsertIncident`):**
   - หากมี `cmd.IdempotencyKey`: ตรวจ/จับ `uq_incidents_active_org_idempotency` แล้วคืน `Incident` เดิมแบบ idempotent
6. **ความสอดคล้องของ Memory Store (`adapters/memory/store.go`):**
   - จำลอง `Version` (`1`), บวกค่าเมื่อ update, `ErrConflict` เมื่อ version ไม่ตรง, ตรวจซ้ำ `(org_id, meter_id_fk, inv_period_id_fk)` / `zone` / `period` / `meter`, และ `IdempotencyKey` ใน `adapters/memory/store.go` ให้ตรงกับ PostgreSQL ทุกประการ

---

### 5.3 ฝั่ง Frontend React (`frontend-react/`)

#### ก. โครงสร้าง `ApiError` และ `Idempotency-Key` (`src/shared/api/httpClient.ts`)
- สร้าง class `ApiError` เก็บ `status`, `title`, `detail` (parse จาก JSON `ProblemDetail` ของ Backend):
  ```ts
  export class ApiError extends Error {
    readonly status: number
    readonly title?: string
    readonly detail?: string
    constructor(status: number, message: string, title?: string, detail?: string) { ... }
  }
  ```
- เพิ่ม `idempotencyKey?: string` ใน `ApiRequestOptions` เพื่อส่ง header `Idempotency-Key`
- เพิ่ม helper `isConflictError(err: unknown): boolean` (`err instanceof ApiError && err.status === 409`)

#### ข. ระบบซิงค์ข้าม Tab (`src/shared/sync/crossTabSync.ts`)
- ชื่อ channel: `'wsb_cross_tab_v1'`, คีย์ fallback บน localStorage: `'wsb_cross_tab_event_v1'`
- แต่ละ Tab มี `TAB_ID` เฉพาะตัว (`crypto.randomUUID()` พร้อม fallback)
- กลุ่มข้อมูลที่ซิงค์ (`SyncDomain`): `'invoices' | 'readings' | 'rate_config' | 'master_data' | 'debt_notices' | 'incidents' | 'offline_queue'`
- `broadcastDomainChange(domain)` ส่ง `{ domain, sourceTabId: TAB_ID, ts: Date.now() }` ผ่าน `BroadcastChannel` และอัปเดต `localStorage` fallback
- `useCrossTabSync(domains, onSync, enabled = true)`:
  - รับสัญญาณจาก Tab อื่น (`sourceTabId !== TAB_ID`) เพื่อรีเฟรชข้อมูล
  - ดัก `document` `visibilitychange` (`visibilityState === 'visible'`) เพื่อรีเฟรชเมื่อผู้ใช้สลับกลับมาที่ Tab (มี cooldown อย่างน้อย 2 วินาทีกันยิงซ้ำถี่)

#### ค. การแก้ไขรายหน้าจอ (Feature-by-Feature)
1. **การเงินและรับชำระ (`useFinanceCashier.ts`, `financeCashierApi.ts`):**
   - `payInvoice` รองรับ `idempotencyKey` แบบ optional
   - **ลบ `.catch(() => fallback)` เมื่อมี `token`:** คง local fallback ไว้เฉพาะตอน `!token` (unit test / demo)
   - เมื่อมี `token` และ `payInvoice` throw error:
     - หาก `isConflictError(err)`: แสดงแถบแจ้งเตือน `'บิลนี้ถูกชำระเงินแล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'`, ปิด payment modal, และเรียก `await loadData()`
     - กรณี error อื่น: แสดงข้อความจาก `err.message`
   - เมื่อชำระสำเร็จ: เรียก `broadcastDomainChange('invoices')` และ `broadcastDomainChange('debt_notices')`
   - เชื่อม `useCrossTabSync(['invoices', 'readings'], loadData, Boolean(token))`
2. **คิวออฟไลน์ (`src/features/offline/offlineStore.ts`):**
   - *(การตัดสินใจจาก Builder Check)* คง `client_reading_id` ให้ไม่ซ้ำต่อครั้งที่ส่ง/ต่อรายการคิว (`offline-${Date.now()}-${random}`) แทนที่จะผูกตายตัวด้วย `(meter_id, period_id)` เพื่อให้ 2 Tab ที่กรอกค่าต่างกันได้รับ `409 Conflict` / `DUPLICATE_PERIOD_READING` จริงแทนการชน ID เดียวกันหรือชนข้าม `org_id` (ใช้ ID เดิมซ้ำเฉพาะตอน retry รายการนั้น)
   - ใช้ `withOfflineQueueLock(fn)` ครอบด้วย `navigator.locks.request('wsb_offline_queue_lock', fn)` (fallback แบบ synchronous ใน JSDOM/เบราว์เซอร์เก่า)
   - `enqueueOfflineReading` upsert รายการที่ค้างส่งในเครื่องด้วย `(meter_id, period_id)` ไม่ให้ซ้ำหลายแถว และ broadcast `'offline_queue'`
3. **จดมิเตอร์ (`useFieldReader.ts`, `fieldReaderApi.ts`, `FieldReaderScreen.tsx`):**
   - เพิ่ม `fetchPeriods(token)` (`GET /api/v1/tabwater/periods`), `recordMeterReading(payload, token, idempotencyKey)` (`POST /api/v1/tabwater/readings`), และ `updateMeterReading(invoiceId, payload, token)` (`PUT /api/v1/tabwater/readings/:id`)
   - ใช้ `period_id` จริงจากรายการ `InvoicePeriod` ของ Backend แทนค่า hardcoded `1`
   - เพิ่ม state `isSubmitting` (ปิดปุ่มกันกดซ้ำระหว่างส่ง) และกล่องแสดง error (`role="alert"`)
   - ใน `handleRecordReadingAndOpenBluetooth`:
     - Guard `if (isSubmitting || !activeMeter) return`
     - **โหมดแก้ไข (`editingInvoice`):** ถ้า `token && !isOfflineMode` ให้เรียก `updateMeterReading(editingInvoice.id, { current_meter, version: editingInvoice.version, ... }, token)` หากเจอ `409` แจ้งเตือนและรีเฟรชข้อมูลล่าสุด; ถ้าสำเร็จ broadcast `'readings'` + `'invoices'`
     - **โหมดบันทึกใหม่:** ถ้า `token && !isOfflineMode` ให้สร้าง `client_reading_id` ต่อการส่ง (ใช้ซ้ำเฉพาะตอน retry ครั้งนั้น) แล้วเรียก `recordMeterReading` พร้อม `Idempotency-Key` หากเจอ `409` แสดง `'มิเตอร์นี้ถูกบันทึกในรอบบิลนี้แล้วจากหน้าจออื่น'` และรีเฟรชข้อมูลจาก Server; ถ้า `!token || isOfflineMode` ให้บันทึกลง `offlineStore`
   - ใน `handleSyncOfflineQueue`: เมื่อมี `token` ให้เรียก `fieldReaderApi.syncOfflineReadings` จริง อัปเดตเฉพาะรายการที่ซิงค์สำเร็จ และแจ้งเตือนรายการที่ติด `DUPLICATE_PERIOD_READING` (คง `markReadingsSynced` แบบ local ไว้เฉพาะตอน `!token`)
   - เชื่อม `useCrossTabSync(['readings', 'offline_queue', 'rate_config'], reloadFieldReaderData, Boolean(token))`
4. **อัตราค่าน้ำ & ทะเบียนมิเตอร์ (`useTariffsMeters.ts`, `tariffsMetersApi.ts`):**
   - เก็บ `rateConfigVersion` จาก `GET /api/v1/tabwater/rate-configs` และส่ง `version` ใน `PUT /api/v1/tabwater/rate-configs/:id`
   - หากได้ `409 Conflict` แสดง `'ข้อมูลอัตราค่าน้ำถูกแก้ไขโดยหน้าจออื่น กรุณาตรวจสอบข้อมูลล่าสุด'` และโหลด rate config ใหม่; หากสำเร็จ broadcast `'rate_config'`
   - เมื่อมี `token` ให้เชื่อม `handleRegisterMeter` (`POST /meters`) และ `handleCreatePeriod` (`POST /periods`) พร้อม `isSubmitting` guard, แจ้งเตือน `409`, และ broadcast `'master_data'`
   - เชื่อม `useCrossTabSync(['rate_config', 'master_data'], reloadTariffsData, Boolean(token))`
5. **ข้อมูล อบต. / หมู่บ้าน / ลูกบ้าน (`useMasterData.ts`, `masterDataApi.ts`, `MasterDataScreen.tsx`, `App.tsx`, `golden.test.tsx.snap`):**
   - ส่ง `auth.jwtToken` เข้า `useMasterData(auth.jwtToken)` ใน `App.tsx` (optional เพื่อไม่ให้กระทบ unit tests เดิม)
   - เก็บ `orgInfo.version`, `isSavingOrg`, `isSubmittingZone`, `isSubmittingHomeowner`, และ `masterError`/`masterSuccess`
   - เพิ่มปุ่ม `"บันทึกข้อมูล อบต."` และกล่องแจ้งเตือน (`role="alert"`) บน `MasterDataScreen.tsx` พร้อมอัปเดต `frontend-react/src/e2e/__snapshots__/golden.test.tsx.snap`
   - เมื่อมี `token` ให้โหลด/บันทึกผ่าน `/api/v1/organizations` (ส่ง `version`), `/api/v1/zones`, `/api/v1/users` พร้อมจัดการ `409` และ broadcast `'master_data'`
   - เชื่อม `useCrossTabSync(['master_data'], reloadMasterData, Boolean(token))`
6. **แจ้งเตือนหนี้ & ตัด/เปิดมิเตอร์ (`useDebtManagement.ts`, `debtManagementApi.ts`, `CreateDebtNoticeModal.tsx`, `MeterCutScreen.tsx`):**
   - ส่ง `Idempotency-Key` ประจำการเปิด modal สร้างใบแจ้งเตือน (เปลี่ยนค่าใหม่เมื่อสำเร็จหรือปิด modal)
   - ส่ง `version` ใน `cutMeter` และ `restoreMeter`
   - เมื่อเกิด `409` แสดง `'รายการนี้ถูกดำเนินการแล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'` และเรียก `reload()` พร้อม broadcast `'debt_notices'` + `'invoices'`
   - เชื่อม `useCrossTabSync(['debt_notices', 'invoices'], reload, Boolean(token))`
7. **แจ้งเหตุขัดข้อง (`useIncidents.ts`, `incidentsApi.ts`, `liffPortalApi.ts`, `ReportIncidentForm.tsx`, `IncidentDetailModal.tsx`):**
   - ส่ง `Idempotency-Key` ใน `POST /api/v1/incidents` และส่ง `version` ใน `assignIncident` / `resolveIncident`
   - เมื่อเกิด `409` แสดง `'สถานะงานแจ้งเหตุมีการเปลี่ยนแปลงจากหน้าจออื่น กรุณาตรวจสอบข้อมูลล่าสุด'`, รีเฟรชรายการ/รายละเอียด, และ broadcast `'incidents'`
   - เชื่อม `useCrossTabSync(['incidents'], reload, Boolean(token))`

---

### 5.4 เอกสาร, หลักฐานการทำงาน (Visual Evidence), การทดสอบ และแจ้งผล Slack
- **เอกสารที่ต้องอัปเดตให้ตรงกัน:**
  - `docs/database/schema.md` (เพิ่ม `version`, `idempotency_key`, และ unique indexes ใหม่)
  - `backend-go/api/openapi.yaml` (ระบุ `version`, header `Idempotency-Key`, และ `409 Conflict` `ProblemDetail` รวมถึง `PUT /api/v1/tabwater/readings/:id`)
  - `docs/adr/0017-multi-tab-concurrency-and-optimistic-locking.md` และ `docs/adr/README.md`
- **การทดสอบยืนยันผล (Automated Verification):**
  - Backend: `cd backend-go && go test -race -v ./...` และ `go test -race -v ./test/integration -run TestPostgresRLS` (เพิ่ม concurrent goroutine tests กรณี `version` mismatch `409`, ออกบิลซ้ำในรอบบิลเดียวกัน, `PUT /readings/:id`, `idempotency_key`, และการ map `23505`)
  - Frontend: `cd frontend-react && npm test && npm run build` (เพิ่ม unit tests สำหรับ `ApiError`, `crossTabSync`, `offlineStore` lock/dedup, `useFinanceCashier` `409`, `useFieldReader` `409`/edit/sync, การรีโหลดเมื่อชน `version`, และอัปเดต Golden Snapshot)
  - Staging Smoke (`deploy/scripts/smoke-test-server.sh`): เพิ่ม curl check ทดสอบ `version` mismatch -> `409` และจดมิเตอร์ซ้ำต่าง `client_reading_id` -> `409`
- **หลักฐานภาพและคลิปวิดีโอการทำงานจริง (Playwright 2-Tab Visual Evidence):**
  - เพิ่ม test cases 2-Tab ใน `frontend-react/e2e/full_e2e_suite.py` เปิด `tab1` และ `tab2` พร้อมกันบน Chromium จริง (เปิด `record_video_dir` บันทึก `.webm` และถ่าย `.png` ทั้ง 2 Tab):
    1. **2-Tab Cashier:** `tab1` ชำระบิล → `tab2` รีเฟรชอัตโนมัติ (หรือถ้ายิงแข่งกันก่อนรีเฟรช `tab2` ต้องขึ้นแจ้งเตือน `409` โดยไม่ออกใบเสร็จปลอม)
    2. **2-Tab Field Reader (Create & Edit):** `tab1` บันทึก/แก้ไขมิเตอร์ → `tab2` ยิงซ้ำหรือแก้ด้วย `version` เก่า → ต้องขึ้นแจ้งเตือน `409` และอัปเดตข้อมูลล่าสุด
    3. **2-Tab Rate Config / Master Data / Debt / Incident:** `tab1` บันทึก → `tab2` กดบันทึกด้วย `version` เก่า → ต้องขึ้น `409` ไม่เขียนทับเงียบๆ
  - จัดเก็บไฟล์ภาพ (`.png`), คลิปวิดีโอ (`.webm`), และ `e2e_report.json` ไว้เป็นหลักฐานที่ `docs/test-evidence/e2e/` (พร้อมอัปโหลดเป็น GitHub Actions Artifact เมื่อ Deploy Staging)
- **การแจ้งผลเข้า Slack (`deploy/scripts/notify-slack.sh` และ `.github/workflows/deploy-web.yml`):**
  - อัปโหลด `e2e-artifacts/` (รูป `.png`, คลิป `.webm`, `e2e_report.json`) ขึ้น GitHub Actions Artifact (`if: always()`, เก็บ 14 วัน) และส่งค่า `steps.upload_e2e_artifacts.outputs.artifact-url` (fallback เป็น `${RUN_URL}#artifacts`) ข้าม job ไปยัง `notify-slack`
  - เพิ่มการรองรับ `ARTIFACT_URL` ใน `deploy/scripts/notify-slack.sh` (`smoke:success` / `smoke:failed`) เพื่อสร้างปุ่ม **`"View Evidence Artifacts"`** (เปิดตรงไปยัง GitHub Actions Artifact ที่มีรูป/คลิป) คู่กับปุ่ม `"View Pipeline"` ในข้อความ Slack ทำให้กดเข้าไปตรวจรูปและคลิปจาก Slack ได้ทันที (โดยใช้ `SLACK_WEBHOOK_URL` ผ่าน secret/env var ตามกฎ `evidence-hygiene`)
