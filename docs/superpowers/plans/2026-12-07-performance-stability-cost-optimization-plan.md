# Comprehensive Optimization Plan: Stability, Queue Resilience & Cost Optimization (3 Sites)

> **Date:** 2026-12-07  
> **Target Scale:** 3 Sites × 50 RPS (Peak 150 RPS combined), < 20 field meter readers total, peak traffic before month-end  
> **Priority:** **Stability & Graceful Queuing > Raw Speed > Minimum Infrastructure Cost**  
> **Current Infra:** Hostinger VPS (`2 vCPU AMD EPYC`, `8 GB RAM`, `100 GB NVMe SSD`, `8 TB Bandwidth`) + Firebase Hosting Multi-Site + Supabase Nano

---

## 1. Executive Summary & Findings from Code Audit

ระบบปัจจุบันทำงานได้ดีสำหรับการใช้งานทั่วไป แต่จากการตรวจสอบโค้ดจริงพบ **4 จุดเสี่ยงสำคัญ** ที่จะทำให้ระบบล่มเมื่อมีโหลดพร้อมกันหรือใช้ระยะยาว และพบ **โอกาสลดค่าใช้จ่ายเหลือ \$0 เพิ่มเติมจากค่า VPS**:

| ปัญหาที่พบในโค้ด / สถาปัตยกรรมปัจจุบัน | ไฟล์อ้างอิง | ผลกระทบเมื่อโหลดพุ่ง / รัน 3 Sites |
| :--- | :--- | :--- |
| **1. `RecordMeterReading` ดึง `tw_invoice` ทั้งองค์กร 2 รอบต่อการจด 1 หลัง** | `backend-go/adapters/sqldb/store.go#L597-L673` | โจมตี DB ด้วย Full Scan (`ListInvoices` JOIN 5 ตารางไม่มี `LIMIT`) 2 ครั้ง/รายการ แม้ `client_reading_id` มี `UNIQUE` index อยู่แล้ว |
| **2. `SyncOfflineReadings` วน loop ยิงทีละรายการ + ไม่จำกัด DB Pool** | `backend-go/application/services/water_bill_service.go#L217-L238` · `store.go#L23` | ซิงค์ 50 หลัง = ยิง DB หลายร้อย round-trips และ `pgxpool.New` ยังไม่ตั้ง `MaxConns` / timeout |
| **3. Mobile `_isClientError` ตี `429 Too Many Requests` เป็น `failed` ถาวร** | `mobile-flutter/app/lib/core/sync/sync_engine.dart#L610-L611` | หาก Backend คืน `429` จาก Rate Limiter มือถือจะหยุด auto-retry ทันที รวมถึงปุ่ม Sync / Cloud Download ยังไม่มี Cooldown กันกดรัว |
| **4. แยก Keycloak ×3 และเช่า Supabase Nano ×3** | `deploy/docker-compose.stack.yml#L42-L68` | กิน RAM VPS (~2.5–3 GB สำหรับ 3 JVM), Latency ข้ามประเทศ (~50–90 ms/query), และค่าใช้จ่าย Supabase Pro ×3 Nano (~$\$45$/เดือน) |

> **จุดแข็งที่มีอยู่แล้วในโค้ด (ไม่ต้องรื้อสร้างใหม่):**
> - Flutter `SyncEngine` มี Offline SQLite Queue + Single-Flight + Idempotent `client_reading_id` (`kSyncBatchSize = 50`) + `WorkManager` retry backoff (`5s → 15m`) และรูปมิเตอร์ทำ OCR บนเครื่องแล้วไม่ได้อัปโหลดขึ้นเซิร์ฟเวอร์ (`sync_engine.dart#L210-L212`)
> - Go `Keycloak Verifier` (`backend-go/adapters/keycloak/verifier.go#L63-L97`) ตรวจ JWT RS256 ใน RAM จาก cached JWKS **ไม่ได้ยิง Keycloak ทุก API request**
> - `backend-go/go.mod` มี `golang.org/x/sync` (`singleflight`) และ `golang.org/x/time` (`rate`) พร้อมใช้งานแล้วไม่ต้องลง package เพิ่ม
> - Web `Export Excel` (`frontend-react/src/features/reports/DailyCollectionReport.tsx#L44-L88`) สร้างไฟล์ในเบราว์เซอร์ด้วย SheetJS ไม่ได้ยิง DB ซ้ำ

---

## 2. Target Architecture (เสถียร + ต่อคิวรอได้ + ต้นทุนต่ำสุด)

```mermaid
flowchart LR
    Internet((Users / Mobile / Web<br/>Peak < 20 Readers)) --> Caddy["Shared Caddy (1 ตัว)<br/>Auto-HTTPS + Security Headers"]

    Caddy --> B1["backend-site1<br/>RateLimit + WaitQueue(5) + Pool(8)"]
    Caddy --> B2["backend-site2<br/>RateLimit + WaitQueue(5) + Pool(8)"]
    Caddy --> B3["backend-site3<br/>RateLimit + WaitQueue(5) + Pool(8)"]
    Caddy --> KC["Shared Keycloak (1 ตัว, 3 Realms)<br/>-Xms512m -Xmx1280m"]

    B1 --- R1["redis-site1 (ACL: blacklist + session + cache)"]
    B2 --- R2["redis-site2 (ACL: blacklist + session + cache)"]
    B3 --- R3["redis-site3 (ACL: blacklist + session + cache)"]

    subgraph PG["PostgreSQL 16 Container (db_net internal, No Public Port)"]
        DB1[("site1_db (user: site1_app)")]
        DB2[("site2_db (user: site2_app)")]
        DB3[("site3_db (user: site3_app)")]
        DBK[("keycloak_db (user: kc_app)")]
    end

    B1 --> DB1
    B2 --> DB2
    B3 --> DB3
    KC --> DBK

    PG -->|"Cron 02:00 (pg_dump + AES-256 encrypt)"| R2B[("Cloudflare R2<br/>Free 10 GB + $0 Egress<br/>30-Day Lifecycle")]
```

### Resource Budget บน VPS (`2 vCPU / 8 GB RAM / 100 GB NVMe`)
- **Shared Keycloak (1 JVM, 3 Realms):** ~`1.0–1.3 GB` RAM
- **PostgreSQL 16 (1 Container, 4 DBs):** `shared_buffers=1GB`, `effective_cache_size=3GB`, `max_connections=100` → ~`1.5 GB` RAM
- **Go Backend ×3 + Redis ×3 + Caddy:** ~`0.6–0.8 GB` RAM
- **รวมใช้จริง:** ~`3.2–3.8 GB` จาก `8 GB` (เหลือ > `4 GB` สำหรับ OS page cache และการรอคิวตอน peak)

---

## 3. Roadmap การปรับปรุง (5 Phases)

### Phase 1: Backend Database Query, Pool Tuning & Bounded Wait Queue (ROI สูงสุด)
**เป้าหมาย:** แก้คอขวด DB และให้ระบบ "ยืนรอคิวอย่างสุภาพ" เมื่อ DB เต็มแทนที่จะล่ม

1. **เลิก Full-Scan `ListInvoices` ใน `RecordMeterReading`** (`backend-go/adapters/sqldb/store.go`)
   - สร้าง helper query เฉพาะทาง:
     - `getInvoiceByClientReadingID(ctx, orgID, clientReadingID)` (`WHERE inv.org_id = $1 AND inv.client_reading_id = $2 AND inv.deleted_at IS NULL LIMIT 1`) ใช้ index `UNIQUE` ที่มีอยู่แล้ว
     - `getInvoiceByID(ctx, orgID, invID)` (`WHERE inv.org_id = $1 AND inv.id = $2 AND inv.deleted_at IS NULL LIMIT 1`)
   - ใช้ `tx, err := s.db.Begin(ctx)` ครอบการอ่าน `last_meter_recording` + insert `tw_invoice` + update `tw_meter_infos` (หรือ `SELECT ... FOR UPDATE` กัน race condition กรณีส่งซ้ำพร้อมกัน)
2. **Batch Transaction สำหรับ `SyncOfflineReadings`** (`backend-go/application/services/water_bill_service.go` & `store.go`)
   - ดึง `GetActiveRateConfig` เพียง **1 ครั้ง** ต่อ 1 batch (แทนที่จะดึงซ้ำ 50 รอบ)
   - ประมวลผลทั้ง batch ใน single database transaction เพื่อลด network round-trip และ lock contention
3. **ปรับจูน `pgxpool` ใน `NewStore`** (`backend-go/adapters/sqldb/store.go#L22-L39`)
   - ใช้ `pgxpool.ParseConfig(databaseURL)` กำหนด:
     - `MaxConns = 8` (หรืออ่านจาก env `DB_MAX_CONNS`, default `8`) ต่อ site เพื่อไม่ให้เปิด connection เกินโควต้า DB
     - `MinConns = 1`, `MaxConnLifetime = 30m`, `MaxConnIdleTime = 5m`, `HealthCheckPeriod = 1m`
     - หากใช้ Supabase Transaction Pooler (`:6543`) รองรับ config `DefaultQueryExecMode = pgx.QueryExecModeSimpleProtocol`
4. **เพิ่ม Bounded Wait Queue (Semaphore) สำหรับ Heavy Endpoints** (`backend-go/adapters/web/rest/`)
   - สร้าง middleware `WithConcurrencyQueue(maxConcurrent int, maxWait time.Duration)` สำหรับ `/tabwater/readings/sync`, `/tabwater/offline-bundle`, `/tabwater/reports/collections`:
     - ตัวอย่าง: อนุญาตเข้าทำงานกับ DB พร้อมกันได้ **`5` requests/site**, request ที่ `6..N` **ยืนรอคิวได้สูงสุด `15 วินาที`**
     - ถ้ารอครบ 15 วินาทียังไม่ว่าง → ตอบ **`503 Service Unavailable`** พร้อม header **`Retry-After: 5`** เพื่อให้ Flutter `WorkManager` มารับช่วงส่งต่ออัตโนมัติ (ไม่ทำ DB ล่มและไม่ทิ้งข้อมูล)
   - ใส่ `context.WithTimeout` ประจำแต่ละ request (`20s` สำหรับ sync, `10s` สำหรับ endpoints ทั่วไป)

---

### Phase 2: Redis Config Caching (`~cache:*`) + Singleflight + API Rate Limiter
**เป้าหมาย:** ลดโหลดอ่าน Config บน Postgres ลง 70–90% และกันบอท/กดรัวตั้งแต่ชั้น Go

1. **ขยาย Redis ACL อย่างปลอดภัย** (`deploy/docker-compose.stack.yml#L30` & `docs/adr/0013`)
   - ปรับ ACL user `backend` เป็น:
     ```text
     user backend on >$REDIS_PASSWORD ~blacklist:* ~active_session:* ~cache:* +ping +get +setex +exists +del +unlink
     ```
   - ยังคงปิด `user default off` และบล็อก `FLUSHALL`, `FLUSHDB`, `CONFIG`, `SHUTDOWN`, `EVAL` 100%
2. **Redis Config Cache + `singleflight`** (`backend-go/adapters/cache/` + `services/`)
   - นำ `golang.org/x/sync/singleflight` มาใช้ป้องกัน Cache Stampede (หาก cache หมดอายุและมีคนกดพร้อมกัน 20 คน ให้ query DB แค่ 1 ครั้งแล้วแชร์ผลให้ทุกคน)
   - คีย์ที่แคชบน Redis (เก็บเป็น JSON, TTL `5–15 นาที`):
     - `cache:org:{org_id}:info` (`GetOrganization`)
     - `cache:org:{org_id}:rate_config` (`GetActiveRateConfig` + tiers)
     - `cache:org:{org_id}:periods` (`ListPeriods`)
     - `cache:org:{org_id}:routes` (`FindMeterRoutes`)
     - `cache:org:{org_id}:zones` (`ListZones`)
     - `cache:org:{org_id}:offline_bundle:{zone_id}` (TTL `3 นาที` + ETag support)
   - **Auto-Invalidation:** สั่ง `DEL` คีย์ที่เกี่ยวข้องทันทีเมื่อ Admin แก้ไขข้อมูล (`UpsertOrganization`, `SaveRateConfig`, `UpdateRateConfig`, `CreatePeriod`, `CreateZone`, `CreateMeter`)
   - **Fail-Open Fallback:** หาก Redis ชั่วคราวไม่ตอบสนอง ให้ข้ามไปอ่าน Postgres ตามปกติเพื่อไม่ให้ระบบหยุดชะงัก
3. **API Rate Limiter ด้วย `golang.org/x/time/rate`** (`backend-go/adapters/web/rest/`)
   - แยก 2 Tier (keyed by Authenticated `user_sub` หรือ Client IP):
     - **General API:** `20 req/s`, burst `40`
     - **Heavy Endpoints (`/offline-bundle`, `/readings/sync`, `/reports/collections`, `/auth/login`):** `1 req / 3s`, burst `3`
   - เมื่อเกินโควต้า → คืน **`429 Too Many Requests`** + `Retry-After: 5` ก่อนถึง Postgres

---

### Phase 3: Mobile App & Web Anti-Spam / Retry Resilience
**เป้าหมาย:** ป้องกันผู้ใช้กดปุ่ม Sync / Export / Download ซ้ำรัว ๆ และรองรับการรอคิวอย่างถูกต้อง

1. **Flutter: แก้บั๊ก `429` / `408` ใน `SyncEngine`** (`mobile-flutter/app/lib/core/sync/sync_engine.dart`)
   - แก้ `_isClientError` (`#L610-L611`): ยกเว้น **`408` (Request Timeout)** และ **`429` (Too Many Requests)** **ไม่ให้ถือเป็น permanent failure** — ต้องให้เข้า path retry (revert เป็น `pending` + backoff) เช่นเดียวกับ `503`
   - อ่าน header `Retry-After` จาก response (`429`/`503`) หากมี และใช้ร่วมกับ `computeSyncBackoff(attempts, jitterFactor: random(-0.2..+0.2))` เพื่อกระจายเวลาส่งใหม่ไม่ให้ชนกัน
   - ปรับ `receiveTimeout` ใน `apiDioProvider` (`bootstrap_controller.dart#L17`) สำหรับ sync เป็น `45s` เพื่อให้ทัน wait queue ของ server (`15s queue + 20s batch`)
2. **Flutter: Cooldown & Empty Queue Guard** (`sync_controller.dart`, `sync_queue_screen.dart`, `bootstrap_controller.dart`)
   - ใน `SyncController.syncNow()`:
     - ใส่ `if (state.isSyncing) return ...`
     - ใส่ **Cooldown `15 วินาที`** หลังซิงค์สำเร็จแต่ละครั้ง (กันกดปุ่ม `ซิงค์ตอนนี้` รัว ๆ)
     - ใน `SyncQueueScreen`: **Disable ปุ่ม `ซิงค์ตอนนี้`** เมื่อ `pendingItems.isEmpty && failedItems.isEmpty` หรืออยู่ในช่วง cooldown พร้อมข้อความบอกเวลาที่เหลือ
   - ใน `BootstrapController.refreshBundle()` + `RouteMetersScreen` (`bootstrap_refresh_button`):
     - ใส่ single-flight guard + **Cooldown `30 วินาที`** พร้อม SnackBar แจ้งเตือนหากเพิ่งโหลดไป
   - ใน Android `WorkManager` / Auto-Sync: ใส่ random initial delay `1–5s` เพื่อไม่ให้พนักงานทั้งทีมยิงพร้อมกันวินาทีเดียวตอนกลับเข้า อบต.
3. **Web Frontend (`frontend-react`)** (`useReports.ts`, `DailyCollectionReport.tsx`)
   - เพิ่ม cooldown / `disabled={loading}` และ debounce (`400ms`) ที่ปุ่มค้นหา/ดึงข้อมูลรายงาน (`reload`) และเพิ่มปุ่ม Export cooldown `2s` (ป้องกันเผลอเบิ้ลคลิกดาวน์โหลดไฟล์ `.xlsx` ซ้ำ)

---

### Phase 4: Infrastructure Cost Optimization (Shared Keycloak + Postgres 16 on VPS + Cloudflare R2)
**เป้าหมาย:** ลดค่าเช่า DB รายเดือนจาก ~$\$45$/เดือน → **\$0/เดือน** (จ่ายเฉพาะ VPS เดิม) และลด Latency จาก `50–90ms` → `< 0.5ms`

1. **รวม Keycloak เป็น 1 Container (3 Realms) + Local `keycloak_db`**
   - แทนที่จะรัน Keycloak ×3 (`~3 GB RAM`) → รัน **Keycloak 1 Container** (`wsbill-keycloak`, `-Xms512m -Xmx1280m`) สร้างแยก 3 Realms: `wsbill-site1`, `wsbill-site2`, `wsbill-site3`
   - ย้าย `KC_DB` จาก Supabase มาที่ `keycloak_db` บน PostgreSQL 16 บน VPS → ประหยัด connection และ RAM ของ App DB 100%
   - *(สำหรับ Staging ยังคงแยก Keycloak Staging Container หรือ Realm `staging` ตามต้องการได้ บน 8 GB RAM รับได้สบาย)*
2. **รัน PostgreSQL 16 บน VPS (1 Container แยก 3 App DBs + `keycloak_db`)**
   - เพิ่ม `deploy/docker-compose.postgres.yml` (เชื่อมผ่าน `db_net` `internal: true`, **ไม่เปิด port `5432` ออกภายนอก**)
   - สร้าง Database และ Role แยกสิทธิ์ขาดจากกัน (Least Privilege — ป้องกัน Cross-Tenant):
     - `site1_db` ← user `site1_app`
     - `site2_db` ← user `site2_app`
     - `site3_db` ← user `site3_app`
     - `keycloak_db` ← user `kc_app`
   - ตั้ง `postgresql.conf` tuning สำหรับ `8 GB VPS`: `shared_buffers=1GB`, `effective_cache_size=3GB`, `work_mem=8MB`, `max_connections=100`
3. **Automated Encrypted Backup → Cloudflare R2 (Free Tier 10 GB / \$0 Egress)**
   - สร้างบัญชี Cloudflare R2 (Bucket: `wsbill-pg-backups`, R2 Token สิทธิ์ `Object Read & Write` เฉพาะ bucket นี้)
   - ตั้ง Lifecycle Rule ใน R2 ให้ลบ backup อัตโนมัติหลัง **30 วัน** (ประหยัดพื้นที่ให้อยู่ในโควต้าฟรี 10 GB ตลอดไป)
   - เขียนสคริปต์ `deploy/scripts/backup-postgres-r2.sh` ตั้ง Cron รันทุกวัน `02:00 น.`:
     - `pg_dump -Fc` แยกทีละ DB → บีบอัด/เข้ารหัสด้วย `openssl enc -aes-256-cbc -pbkdf2` (เก็บ encryption passphrase แยกไว้นอก R2 เช่น Password Manager/Vault) → อัปโหลดขึ้น R2 ผ่าน `rclone` / AWS CLI (`S3-compatible endpoint`) → แจ้งเตือนเข้า Slack หากสำเร็จ/ล้มเหลว
   - เขียนสคริปต์ `deploy/scripts/restore-postgres-r2.sh` และทำ Restore Test เดือนละ 1 ครั้ง
   - **Disk Hygiene บน VPS:** ตรวจสอบ/ตั้งขนาดรูปมิเตอร์ฝั่ง Flutter และตั้ง Retention/Cleanup สำหรับไฟล์ temp หรือ old Docker images (`docker image prune`) เพื่อรักษาพื้นที่ `100 GB NVMe`

---

### Phase 5: Verification, Load Test & Rollout Order
**เกณฑ์ผ่านก่อนเปิดใช้งานจริงทั้ง 3 Sites:**
1. **Automated Unit & Integration Tests:**
   - `cd backend-go && go test -race -v ./...` (ทดสอบ DB batch sync, wait queue semaphore `503 + Retry-After`, Redis cache hit/miss/invalidation, rate limiter `429`)
   - `cd mobile-flutter/app && flutter analyze && flutter test` (ทดสอบ `429`/`503` retry backoff + jitter, cooldown ปุ่ม Sync & Bootstrap)
   - `cd frontend-react && npm test && npm run build`
2. **Load & Chaos Test บน Staging (`k6`):**
   - ยิง `POST /api/v1/tabwater/readings` และ `POST /api/v1/tabwater/readings/sync` ที่ **50 RPS ต่อ site (150 RPS รวม)** นาน 5 นาที → ยืนยันว่า 0 dropped readings,ไม่มี PostgreSQL panic/OOM, response เวลาคิวแน่นคืน `503`/`429` อย่างสุภาพและมือถือ retry สำเร็จครบ 100%
3. **Backup & Restore Drill:**
   - รัน `backup-postgres-r2.sh` → ดาวน์โหลดจาก R2 ลง DB ทดสอบ → verify ข้อมูลครบ 100% ก่อนย้าย traffic จริงจาก Supabase มา Postgres บน VPS

---

## 4. ลำดับการลงมือทำที่แนะนำ (Step-by-Step Priority)

1. **Sprint 1 (Code Stability — ทำได้ทันทีไม่ต้องเปลี่ยน Infra):** Phase 1 (`store.go` fix + `pgxpool` + Wait Queue) + Phase 3 (`SyncEngine` `429` retry + Mobile Cooldown)
2. **Sprint 2 (Redis Cache & Anti-Bot):** Phase 2 (Redis `~cache:*` ACL + `singleflight` + `RateLimiter`)
3. **Sprint 3 (Cost & Infra Migration — ลดงบเหลือ \$0 เพิ่ม):** Phase 4 (Postgres 16 VPS + Cloudflare R2 Backup + Shared Keycloak 3 Realms) + Phase 5 (`k6` Load Test & Restore Drill)
