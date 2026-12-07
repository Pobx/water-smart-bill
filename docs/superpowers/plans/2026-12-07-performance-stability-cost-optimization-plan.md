# Comprehensive Optimization Plan: Stability, Queue Resilience & Cost Optimization (3 Sites / VPS)

> **Date:** 2026-12-07 (Revised after Solution Architect Review)  
> **Target Scale:** 3 Sites per VPS × 50 RPS (Peak 150 RPS combined), < 20 field meter readers total, peak traffic before month-end  
> **Priority:** **Stability & Graceful Queuing > Strict <= 10s Timeout Budget > Minimum Infrastructure Cost**  
> **Current Infra:** Hostinger VPS (`2 vCPU AMD EPYC`, `8 GB RAM`, `100 GB NVMe SSD`, `8 TB Bandwidth`) + Firebase Hosting Multi-Site + Supabase Nano (to be migrated to VPS Postgres 16)

---

## 1. Executive Summary & Findings from Code Audit

จากการตรวจสอบโค้ดจริงและทบทวนสถาปัตยกรรมพบ **6 จุดเสี่ยงสำคัญ** ที่ต้องแก้ทั้งในระดับ SQL/Transaction, Security Isolation, Cache/Rate-Limit, Client Resilience และ Infra Topology ก่อนเปิดใช้งานจริง:

| ปัญหาที่พบในโค้ด / สถาปัตยกรรมปัจจุบัน | ไฟล์อ้างอิง | ผลกระทบเมื่อโหลดพุ่ง / รัน 3 Sites |
| :--- | :--- | :--- |
| **1. `RecordMeterReading` Full-Scan + ขาด `org_id` Check + TOCTOU Race** | `backend-go/adapters/sqldb/store.go#L597-L673` | ดึง `tw_invoice` ทั้งองค์กร 2 รอบ/รายการ, `SELECT`/`UPDATE tw_meter_infos` ไม่กรอง `AND org_id = $2` (เสี่ยง Cross-Tenant IDOR), และไม่มี `FOR UPDATE` / `23505` guard |
| **2. `SyncOfflineReadings` Loop N+1 + กับดัก Single-TX Rollback** | `backend-go/application/services/water_bill_service.go#L217-L238` · `store.go#L23` | ซิงค์ 50 หลัง = ยิง DB หลายร้อย round-trips, `pgxpool.New` ยังไม่ตั้ง `MaxConns`, และหากรวมเป็น 1 TX โดยไม่มี `SAVEPOINT` รายการผิด 1 หลังจะตีทั้ง 50 หลังเป็น `failed` |
| **3. Full-Scan Traps เพิ่มเติมอีก 6 จุด + ขาด DB Indexes** | `water_bill_service.go#L262,L518` · `store.go#L334,L352,L585,L875,L1653-L1716` | `GetOfflineBundle`, `GetCollectionReport`, `GetLiffPortalData` (public `orgID=nil` + fallback `users[0]`), `PayInvoice`, `CreateMeter`, `CreateHomeowner`, `UpdateHomeownerAvatar` ดึงทั้งตารางเข้า RAM |
| **4. Mobile `_isClientError` ตี `429`/`408` เป็น `failed` ถาวร + Web Date Auto-Fetch** | `sync_engine.dart#L610-L611` · `useReports.ts#L62-L66` | `429` ทำให้มือถือหยุด retry ทันที, ปุ่ม Sync/Bootstrap ขาด cooldown, และหน้าเว็บยิง Report API ทุกครั้งที่แก้ date input โดยไม่ debounce |
| **5. CORS `*` & Cache Eviction / Wildcard Invalidation** | `server.go#L41-L45` · `docker-compose.stack.yml#L31` | `server.go` hardcode `AllowOrigins: ["*"]`, Redis `DEL` ใช้ `*` ไม่ได้, และ `--maxmemory 256mb` + `volatile-ttl` อาจเตะ `blacklist:jwt:*` ออกก่อน cache |
| **6. แยก Keycloak ×3 และเช่า Supabase Nano ×3** | `deploy/docker-compose.stack.yml#L42-L68` | กิน RAM VPS (~2.5–3 GB สำหรับ 3 JVM), Latency ข้ามประเทศ (~50–90 ms/query), และค่าใช้จ่าย Supabase Pro ×3 Nano (~$\$45$/เดือน) |

> **จุดแข็งที่มีอยู่แล้วในโค้ด (ไม่ต้องรื้อสร้างใหม่):**
> - Flutter `SyncEngine` มี Offline SQLite Queue + Single-Flight + Idempotent `client_reading_id` (`kSyncBatchSize = 50`) + `WorkManager` retry backoff (`5s -> 15m`) และรูปมิเตอร์ทำ OCR บนเครื่องแล้วไม่ได้อัปโหลดขึ้นเซิร์ฟเวอร์ (`sync_engine.dart#L210-L212`)
> - Go `Keycloak Verifier` (`backend-go/adapters/keycloak/verifier.go#L63-L97`) ตรวจ JWT RS256 ใน RAM จาก cached JWKS **ไม่ได้ยิง Keycloak ทุก API request**
> - `backend-go/go.mod` มี `golang.org/x/sync` (`singleflight`) และ `golang.org/x/time` (`rate`) พร้อมใช้งานแล้วไม่ต้องลง package เพิ่ม
> - Web `Export Excel` (`frontend-react/src/features/reports/DailyCollectionReport.tsx#L44-L88`) สร้างไฟล์ในเบราว์เซอร์ด้วย SheetJS ไม่ได้ยิง DB ซ้ำ

---

## 2. Target Architecture (3 Isolated Sites per VPS + 1 Shared DB + 1 Shared Keycloak)

### กติกาการจัดสรร Site ต่อ 1 VPS
* **1 VPS รองรับสูงสุด 3 Sites** (`3 Backend + 3 Redis + 1 Shared Keycloak (3 Realms) + 1 PostgreSQL 16 (4 DBs: 3 App DBs + 1 keycloak_db) + 1 Caddy`)
* **VPS เครื่องหลัก (VPS #1 — ยกเลิก `prod` เดิม):**
  * Sites: **`staging`**, **`prod_site1`**, **`prod_site2`** (ยกเลิก environment/realm `prod` เดิม เปลี่ยนเป็น `staging`, `prod_site1`, `prod_site2` ทั้งใน Caddy, Docker Stack, Keycloak Realms, Firebase Multi-Site และ GitHub Environments)
* **VPS เครื่องถัดไป (VPS #2+ — Production-only VPS):**
  * Sites: **`prod_site1`**, **`prod_site2`**, **`prod_site3`** (ไม่มี `staging`)

```mermaid
flowchart LR
    Internet["Users / Mobile / Web (Peak < 20 Readers)"] --> Caddy["Shared Caddy (1 Container) Auto-HTTPS + Security Headers"]

    Caddy --> B1["backend-staging / prod_site1 (RateLimit + Queue 3s + Pool 8)"]
    Caddy --> B2["backend-prod_site1 / prod_site2 (RateLimit + Queue 3s + Pool 8)"]
    Caddy --> B3["backend-prod_site2 / prod_site3 (RateLimit + Queue 3s + Pool 8)"]
    Caddy --> KC["Shared Keycloak (1 Container, 3 Realms: staging, prod_site1, prod_site2)"]

    B1 --- R1["redis-site1 (ACL: blacklist + session + cache)"]
    B2 --- R2["redis-site2 (ACL: blacklist + session + cache)"]
    B3 --- R3["redis-site3 (ACL: blacklist + session + cache)"]

    subgraph PG["PostgreSQL 16 Container (db_net internal, No Public Port)"]
        DB1[("staging_db / site1_db (user: site1_app)")]
        DB2[("prod_site1_db / site2_db (user: site2_app)")]
        DB3[("prod_site2_db / site3_db (user: site3_app)")]
        DBK[("keycloak_db (user: kc_app)")]
    end

    B1 --> DB1
    B2 --> DB2
    B3 --> DB3
    KC --> DBK

    PG -->|"Cron 02:00, 12:30, 18:30 (pg_dump + AES-256-PBKDF2)"| R2B[("Cloudflare R2 (Free 10 GB + $0 Egress, 30-Day Lifecycle)")]
```

### Resource Budget ต่อ 1 VPS (`KVM 2: 2 vCPU / 8 GB RAM` -> Scale Gate `KVM 4: 4 vCPU / 16 GB RAM`)
* **Baseline (Hostinger KVM 2 — `2 vCPU / 8 GB RAM / 100 GB NVMe`):**
  * **Shared Keycloak (1 JVM, 3 Realms):** `-Xms512m -Xmx1280m`, `KC_DB_POOL_INITIAL_SIZE=2`, `KC_DB_POOL_MIN_SIZE=2`, `KC_DB_POOL_MAX_SIZE=15` -> ~`1.0–1.3 GB` RAM
  * **PostgreSQL 16 (1 Container, 4 DBs):** `shared_buffers=1GB`, `effective_cache_size=3GB`, `work_mem=8MB`, `max_connections=100` (`3×8 app + 15 KC + 10 admin/backup = ~49/100`) -> ~`1.5 GB` RAM
  * **Go Backend ×3 + Redis ×3 + Caddy:** Redis `maxmemory 256–512mb` -> ~`0.7–1.0 GB` RAM
  * **รวมใช้จริงทั้งหมด (รวม Staging แล้วบน VPS #1):** ~`3.3–3.8 GB` จาก `8 GB` (เหลือ > `4 GB` สำหรับ OS page cache และการรับ spike)
* **Production Upgrade Plan (Hostinger KVM 4 — `4 vCPU / 16 GB RAM / 200 GB NVMe`, หมายเหตุ: Hostinger ข้ามจาก KVM 2 ไป KVM 4 ไม่มีแผน KVM 3):**
  * **เงื่อนไขการอัปเกรด (Trigger):** หากผลทดสอบ Load Test ใน Phase 5 บน KVM 2 สำหรับ Production 3 Sites (150 RPS รวม) พบ CPU saturation (`> 80%` ต่อเนื่อง), latency ใกล้เพดาน `10s`, หรือ `503` queue เต็มบ่อย ให้ปรับสเปค VPS เป็น **KVM 4 (`4 vCPU / 16 GB RAM`)**
  * **Tuning เมื่อขึ้น KVM 4:**
    * PostgreSQL 16: `shared_buffers=3GB`, `effective_cache_size=10GB`, `work_mem=16MB`, `max_connections=150`
    * Shared Keycloak: `-Xms1024m -Xmx2048m`, `KC_DB_POOL_MAX_SIZE=25`
    * Go Backend (4 vCPU): ปรับ `DB_MAX_CONNS=12` และ `WithConcurrencyQueue(maxConcurrent: 10, maxWait: 3s)` ต่อ site (ยังคง Timeout Budget `<= 10s` ตามเดิม)

---

## 3. Strict Timeout Budget (`<= 10 วินาที` End-to-End บน Server)

ทุก Request ที่เข้ามาที่ Go Backend ต้องจบหรือคืนสถานะอย่างสุภาพภายใน **`<= 10 วินาที`** เสมอ เพื่อไม่ให้ goroutine และ DB connection ค้างสะสมบน `2 vCPU`:

| Layer / Component | Timeout / Limit | พฤติกรรมเมื่อเกินเวลา |
| :--- | :--- | :--- |
| **Go `http.Server`** | `ReadHeaderTimeout: 5s`, `ReadTimeout: 10s`, `WriteTimeout: 10s`, `IdleTimeout: 60s` | ปิดการค้าง connection ระดับ TCP/HTTP |
| **Bounded Wait Queue (`WithConcurrencyQueue`)** | Max concurrent = `5` req/site, **Max Wait = `3s`** | คิวเต็มเกิน `3s` -> คืน **`503 Service Unavailable`** + `Retry-After: 5` ทันที |
| **DB Context (`context.WithTimeout`)** | **`6s`** สำหรับ heavy endpoints (`/readings/sync`, `/offline-bundle`, `/reports/collections`) และ **`4s`** สำหรับ CRUD ทั่วไป (เริ่มนับ **หลังได้ slot ในคิว**) | รวมเวลาในคิว (`<= 3s`) + DB (`<= 6s`) + serialization (`<= 1s`) = **ไม่เกิน `10s`** |
| **Caddy Reverse Proxy** | `dial_timeout 2s`, `response_header_timeout 10s` | Proxy ไม่ stall เกินเพดาน server |
| **Flutter `apiDioProvider`** | `connectTimeout: 8s`, `receiveTimeout: 12s` | ให้ margin 2s เพื่อรับ JSON `503`/`429`/`504` จาก server ได้ครบก่อนตัด socket |

---

## 4. Roadmap การปรับปรุง (5 Phases)

### Phase 1: Backend Database Query, Savepoint Batch TX, Indexes & Bounded Wait Queue
**เป้าหมาย:** แก้คอขวด DB ทั้งหมด, อุดช่องโหว่ IDOR, และบังคับ Timeout Budget `<= 10s`

1. **แก้ `RecordMeterReading` + อุดช่องโหว่ IDOR (`backend-go/adapters/sqldb/store.go`):**
   * สร้าง helper query เฉพาะทาง:
     * `getInvoiceByClientReadingID(ctx, orgID, clientReadingID)` (`WHERE inv.org_id = $1 AND inv.client_reading_id = $2 AND inv.deleted_at IS NULL LIMIT 1`)
     * `getInvoiceByID(ctx, orgID, invID)` (`WHERE inv.org_id = $1 AND inv.id = $2 AND inv.deleted_at IS NULL LIMIT 1`)
   * **แก้จุดเสี่ยง IDOR (`store.go#L615,L648`):** เพิ่ม `AND org_id = $2 AND deleted_at IS NULL FOR UPDATE` ใน `SELECT` และ `AND org_id = $3` ใน `UPDATE tw_meter_infos` (พร้อมดึง `recorderID` จริงจาก `claims.UserID` แทน hardcode `1`)
   * จัดการ PostgreSQL unique violation `23505` บน `client_reading_id` เพื่อคืนข้อมูลเดิมแบบ idempotent (กัน TOCTOU race) และแยกกรณี `inv_no` ชนกันให้คืน `409 Conflict`
2. **แก้ `SyncOfflineReadings` ด้วย Single Batch TX + Per-Item `SAVEPOINT`:**
   * ดึง `GetActiveRateConfig` เพียง **1 ครั้ง** ต่อ 1 batch
   * Lock `tw_meter_infos` เฉพาะ `meter_id` ที่อยู่ใน batch แบบเรียงลำดับ (`ORDER BY meter_id ASC`) ด้วย `FOR UPDATE` เพื่อกัน Deadlock
   * วนประมวลผลแต่ละรายการภายใต้ **PostgreSQL `SAVEPOINT` (`tx.Begin(ctx)` nested sub-tx ใน `pgx/v5`)**:
     * หากรายการที่ `i` ผ่าน -> `subTx.Commit()` (Release Savepoint)
     * หากรายการที่ `i` เกิด `23505` (`client_reading_id` ซ้ำ) -> `subTx.Rollback()` แล้วดึง invoice เดิมมาใส่ผลลัพธ์
     * หากรายการที่ `i` ผิดพลาดเฉพาะตัว (เช่น `CurrentMeter < lastReading` หรือ `ErrNotFound`) -> **`subTx.Rollback()` เฉพาะ savepoint นั้น** แล้วเก็บเข้า `failed_items` โดยไม่ทำให้ 49 รายการที่ถูกต้องถูก rollback ตาม
     * คืน `200 OK` พร้อม `invoices` (รายการที่สำเร็จ/ซ้ำ) + `failed_items` (ถ้ามี) เพื่อให้ Flutter จัดการรายตัวได้แม่นยำ
3. **กำจัด Full-Scan Traps ที่เหลืออีก 6 จุด (`store.go` & `water_bill_service.go`):**
   * **`GetOfflineBundle` (`water_bill_service.go#L262`):** แทนที่ `ListInvoices(ctx, claims, "", nil)` ด้วย `ListUnpaidArrearsByOrg(ctx, orgID, activePeriodID)` (`WHERE org_id = $1 AND deleted_at IS NULL AND status IN ('invoice','owe') AND ($2::bigint IS NULL OR inv_period_id_fk <> $2)`)
   * **`GetCollectionReport` (`water_bill_service.go#L518-L539`):** Push `from`/`to` date filter ลง PostgreSQL SQL (พร้อม `COALESCE(paid_at, recorded_at)` index range) แทนการดึงทั้งหมดมากรองใน Go
   * **`GetLiffPortalData` (`store.go#L1653-L1716`):** เปลี่ยนจาก `ListHomeowners(nil)`/`ListMeters(nil)`/`ListInvoices(nil)` เป็น indexed point-lookup ตาม `line_user_id` / `meternumber` / `house_no` และ **ลบ fallback `users[0]` ทิ้ง** (คืน `ErrNotFound` หากไม่พบ ป้องกัน Cross-Tenant PII Leak และ DoS)
   * **`PayInvoice` (`#L875`), `CreateMeter` (`#L585`), `CreateHomeowner` (`#L334`), `UpdateHomeownerAvatar` (`#L352`):** เปลี่ยนจากเรียก `List*` เป็น `getInvoiceByID` / `getMeterByID` / `getHomeownerByID`
4. **เพิ่ม Database Performance Indexes (`backend-go/db/migrations/000009_performance_indexes.up.sql`):**
   * `tw_invoice (org_id, inv_period_id_fk) WHERE deleted_at IS NULL`
   * `tw_invoice (org_id, meter_id_fk, status) WHERE deleted_at IS NULL`
   * `tw_invoice (org_id, paid_at DESC) WHERE deleted_at IS NULL`
   * `tw_meter_infos (org_id, undertake_zone_id) WHERE deleted_at IS NULL`
   * `tw_meter_infos (user_id, org_id) WHERE deleted_at IS NULL`
   * `users (org_id, line_user_id) WHERE deleted_at IS NULL AND line_user_id <> ''`
5. **ปรับจูน `pgxpool` + Bounded Wait Queue (`<= 10s` Budget):**
   * `MaxConns = 8` (env `DB_MAX_CONNS`), `MinConns = 1`, `MaxConnLifetime = 30m`, `MaxConnIdleTime = 5m`, `HealthCheckPeriod = 1m`
   * `WithConcurrencyQueue(maxConcurrent: 5, maxWait: 3s)` สำหรับ `/tabwater/readings/sync`, `/tabwater/offline-bundle`, `/tabwater/reports/collections` + `context.WithTimeout` (`6s` หลังเข้าคิว) และ `http.Server` timeout (`10s` hard ceiling)

---

### Phase 2: Cache (`singleflight`) + API Rate Limiter + CORS Hardening
**เป้าหมาย:** ลดโหลดอ่าน Config/Bundle บน Postgres 70–90% โดยไม่เสี่ยง Cache Eviction ชน Auth Blacklist

1. **ป้องกัน Cache Stampede + Cache Invalidation แบบไม่ต้องใช้ Wildcard `DEL`:**
   * ใช้ **`golang.org/x/sync/singleflight`** ครอบ query ที่ถูกเรียกบ่อย (`GetOrganization`, `GetActiveRateConfig`, `ListPeriods`, `FindMeterRoutes`, `ListZones`, `GetOfflineBundle`)
   * **ออกแบบ Key ให้ Invalidate ได้ใน O(1) (ไม่ต้องใช้ `KEYS`/`SCAN` ที่ ACL บล็อก):**
     * Cache key เดียวต่อ org: `cache:org:{org_id}:offline_bundle` (เก็บทุก zone แล้ว filter `zone_id` ใน Go RAM, TTL `3 นาที` + ETag check ก่อนส่ง body)
     * **Complete Invalidation List:** สั่งลบ cache ทันทีเมื่อเกิด:
       * Config/Master: `UpsertOrganization`, `SaveRateConfig`, `UpdateRateConfig`, `CreatePeriod`, `CreateZone`, `CreateMeter`
       * Meter/Invoice/User State: `RecordMeterReading`, `SyncOfflineReadings`, `PayInvoice`, `PayInvoicesBulk`, `CutMeter`, `RestoreMeter`, `CreateHomeowner`, `UpdateHomeownerAvatar` -> ลบ `offline_bundle` ของ `org_id` นั้น
   * **ป้องกัน `cache:*` เตะ `blacklist:jwt:*` ออกจาก Redis (`hunt-jwt`):**
     * เนื่องจาก 1 Backend container ต่อ site รันตัวเดียว (ไม่ต้องแชร์ cache ข้าม process) สามารถเลือกใช้ **In-Process Bounded Memory Cache + `singleflight`** สำหรับ `cache:org:*` (0 network hop, 0 risk ต่อ Redis `blacklist:jwt:*` และ `active_session:*`) หรือหากใช้ Redis `~cache:*` ให้เพิ่ม Redis `--maxmemory 512mb` และจำกัดขนาด/จำนวน key ไม่ให้เกิน `20%` ของ memory เพื่อไม่ให้ `volatile-ttl` ไปไล่ลบ JWT Blacklist
   * **Fail-Open Fallback:** สำหรับ `cache:*` เท่านั้น (ห้าม fail-open กับ `blacklist:jwt:*`)
2. **API Rate Limiter ด้วย `golang.org/x/time/rate` (Proxy-Aware + TTL Cleanup):**
   * ตั้งค่า Echo `e.IPExtractor` ให้เชื่อถือ `X-Real-IP` / `X-Forwarded-For` เฉพาะจาก Caddy Docker network (กันมองเห็นเป็น IP Caddy ตัวเดียว)
   * **Authenticated Routes (วางหลัง `authMiddleware`, key ด้วย `claims.Subject`):**
     * General API: `20 req/s`, burst `40`
     * Heavy Endpoints (`/offline-bundle`, `/readings/sync`, `/reports/collections`): `1 req / 3s`, burst `3`
   * **Public Auth Route (`/api/v1/auth/login`):** key ด้วย `IP + username` (e.g. `1 req/s` burst `10` ต่อ IP และ `5 req/min` ต่อ username) เพื่อไม่ให้พนักงานภาคสนามใน Wi-Fi อบต. เดียวกันโดน block พร้อมเปิด `bruteForceProtected: true` ใน Keycloak Realm
   * เพิ่ม background goroutine กวาดลบ stale limiter entries ทุก 5 นาที (ป้องกัน memory leak) และคืน **`429 Too Many Requests`** + `Retry-After: 5`
3. **CORS Enforcement (`backend-go/adapters/web/rest/server.go#L41-L45`):**
   * อ่าน `CORS_ALLOWED_ORIGINS` จาก environment แทน `AllowOrigins: []string{"*"}` (fallback localhost เฉพาะ non-prod local dev)

---

### Phase 3: Mobile App & Web Anti-Spam / Retry Resilience
**เป้าหมาย:** ป้องกันกดรัวจากหน้าจอ และให้มือถือรอคิว/retry สอดคล้องกับเพดาน `<= 10s` ของ Server

1. **Flutter: แก้ `429` / `408` / Partial `failed_items` & Timeout ใน `SyncEngine` (`sync_engine.dart`):**
   * แก้ `_isClientError` (`#L610-L611`): ยกเว้น **`408`** และ **`429`** ไม่ให้เป็น permanent failure (ให้ revert เป็น `pending` + backoff)
   * แก้ `_sanitizeDioError` (`#L615-L631`) ให้แปล `429`/`408` เป็นข้อความไทยที่ชัดเจน
   * อ่าน header `Retry-After` (รองรับทั้งวินาทีและ HTTP-date) และใช้ `max(parsedRetryAfter, computeSyncBackoff(attempts, jitterFactor: random(-0.2..+0.2)))`
   * รองรับ field `failed_items` (ถ้ามี) จาก `POST /tabwater/readings/sync` เพื่อ mark `failed` เฉพาะรายการที่ข้อมูลผิดจริงโดยไม่กระทบรายการอื่นใน batch
   * ปรับ `apiDioProvider` (`bootstrap_controller.dart#L17-L18`): `connectTimeout: 8s`, `receiveTimeout: 12s` (สอดคล้องกับ server budget `<= 10s`)
2. **Flutter: Cooldown & Empty Queue Guard (`sync_controller.dart`, `sync_queue_screen.dart`, `bootstrap_controller.dart`):**
   * ใน `SyncController.syncNow()`: ใส่ `if (state.isSyncing) return ...` และ **Cooldown `15 วินาที`** เฉพาะหลังการกดปุ่ม `ซิงค์ตอนนี้` (ไม่บล็อกการกด retry รายตัว `retryFailedReading` เมื่อแก้ไขข้อมูลแล้ว)
   * ใน `SyncQueueScreen`: Disable ปุ่ม `ซิงค์ตอนนี้` เมื่อ `pendingItems.isEmpty && failedItems.isEmpty` หรืออยู่ในช่วง cooldown
   * ใน `BootstrapController`: ใส่ cooldown `30 วินาที` ทั้งใน `refreshBundle()` และ `silentRefresh()`
   * ใน Android `WorkManager` / Auto-Sync: ใส่ random initial delay `1–5s` กระจายโหลด
3. **Web Frontend (`frontend-react` — `useReports.ts`, `DailyCollectionReport.tsx`):**
   * เพิ่ม **Debounce `400ms` ใน `useEffect`** (`useReports.ts#L62-L66`) พร้อม `AbortController` เมื่อเปลี่ยน `from`/`to` input (แก้ปัญหาแก้ date แล้ว API ยิงทันทีทุก keystroke) และใส่ Export cooldown `2s`

---

### Phase 4: Infrastructure Cost Optimization & Environment Restructuring
**เป้าหมาย:** ลดค่า DB จาก ~$\$45$/เดือน -> **\$0/เดือน** และปรับโครงสร้าง Site ของ VPS #1 เป็น **`staging`, `prod_site1`, `prod_site2`** (ยกเลิก `prod`)

1. **ปรับ CI/CD, Caddy, Firebase และ Deploy Scripts (ยกเลิก `prod` -> `staging`, `prod_site1`, `prod_site2`):**
   * **VPS #1 Stacks & Caddy (`deploy/caddy/Caddyfile`, `deploy/docker-compose.stack.yml`, `deploy/scripts/deploy-vps.sh`):**
     * รองรับ `STACK_ENV` แบบ dynamic สำหรับ `staging`, `prod_site1`, `prod_site2` (และ `prod_site3` บน VPS อื่น)
     * ไฟล์ env แยก: `deploy/.env.staging`, `deploy/.env.prod_site1`, `deploy/.env.prod_site2`
     * Mapping โดเมน: `staging` (`staging.wsbill.tech`, `staging.api.wsbill.tech`), `prod_site1` (`prod-site1.wsbill.tech`, `prod-site1.api.wsbill.tech`), `prod_site2` (`prod-site2.wsbill.tech`, `prod-site2.api.wsbill.tech`), และ Shared Keycloak กลาง `auth.wsbill.tech` (`/realms/staging`, `/realms/prod_site1`, `/realms/prod_site2`)
   * **Firebase Hosting Multi-Site (`frontend-react/.firebaserc`, `frontend-react/firebase.json`):**
     * ลบ target `prod` (`water-smart-bill`) ออกจาก repo (หมายเหตุ: ถ้า `water-smart-bill` เป็น default site ของโปรเจกต์ที่ Firebase Console ไม่ให้ลบ ให้ unlink custom domain แล้วไม่ต้อง deploy ทับ)
     * ผูก 3 targets แยกขาด: `staging` -> `water-smart-bill-staging`, `prod_site1` -> `water-smart-bill-prod-site1`, `prod_site2` -> `water-smart-bill-prod-site2`
   * **GitHub Actions & Mobile Default (`.github/workflows/deploy-backend.yml`, `deploy-web.yml`, `mobile-release.yml`):**
     * เปลี่ยน Web/Backend target จาก `staging | prod` เป็น **`staging | prod_site1 | prod_site2`** (และรองรับ input site สำหรับ multi-VPS)
     * **Mobile App (`mobile-flutter`):** คง default ชี้ที่ **`staging`** (`https://staging.api.wsbill.tech`, `https://auth.wsbill.tech/realms/staging`) ต่อไปก่อนจนกว่าจะทดสอบ services และ Phase 5 ครบถ้วน แล้วค่อยกลับมาขยาย Multi-Env Flavors (`prod_site1`, `prod_site2`) ตาม [2026-12-07-mobile-multi-environment-flavors.md](./2026-12-07-mobile-multi-environment-flavors.md)
2. **Shared Keycloak (1 Container, 3 Realms) + `keycloak_db`:**
   * รัน **1 Keycloak Container** (`wsbill-keycloak`, `-Xms512m -Xmx1280m`, `KC_DB_POOL_MAX_SIZE=15`, `KC_HOSTNAME_STRICT=false`, `KC_PROXY_HEADERS=xforwarded`)
   * **Realms บน VPS #1:** `staging`, `prod_site1`, `prod_site2` (ยกเลิก realm `water-smart-bill` / `prod` เดิม; ส่วน VPS #2+ ใช้ `prod_site1`, `prod_site2`, `prod_site3`)
   * ปรับ `deploy/scripts/reconcile-keycloak-prod.sh` ให้รับ `--realm <staging|prod_site1|prod_site2>` และเปิด `bruteForceProtected: true`
3. **PostgreSQL 16 บน VPS (1 Container, 4 DBs, `db_net internal: true`):**
   * เพิ่ม `deploy/docker-compose.postgres.yml` (ไม่เปิด port `5432` ออก public)
   * แยก Database & Least-Privilege Role ขาดจากกัน:
     * VPS #1: `staging_db` (`staging_app`), `prod_site1_db` (`prod_site1_app`), `prod_site2_db` (`prod_site2_app`), `keycloak_db` (`kc_app`)
     * VPS #2+: `prod_site1_db`, `prod_site2_db`, `prod_site3_db`, `keycloak_db`
   * Tuning สำหรับ KVM 2 (`8 GB`): `shared_buffers=1GB`, `effective_cache_size=3GB`, `work_mem=8MB`, `max_connections=100` (และขยายเป็น `3GB`/`10GB`/`150` เมื่ออัปเกรดเป็น KVM 4)
4. **VPS Postgres Clean Bootstrap & Fresh Seed (แทนการย้ายข้อมูลเก่าจาก Supabase):**
   * เนื่องจากข้อมูลเดิมใน Supabase เป็นข้อมูลทดสอบทั้งหมด ให้สร้างฐานข้อมูลใหม่บน PostgreSQL 16 บน VPS แล้วให้ Go Backend รัน migrations (`000001..000009`) อัตโนมัติ + รันสคริปต์ seed บัญชีและข้อมูลตั้งต้นใหม่แยกตาม `staging`, `prod_site1`, `prod_site2` และปิดใช้งาน Supabase projects เดิมหลัง smoke test ผ่าน
5. **Automated Encrypted Backup -> Cloudflare R2 (RPO <= 6 ชั่วโมง, \$0 Cost):**
   * Bucket `wsbill-pg-backups` พร้อม R2 Lifecycle ลบไฟล์อัตโนมัติหลัง **30 วัน** (อยู่ในโควต้าฟรี 10 GB)
   * ตั้ง Cron **`02:00`, `12:30`, `18:30`** วันละ 3 รอบ (ลด RPO จาก 24 ชม. เหลือ ~6 ชม.):
     * `pg_dump -Fc` ครบทั้ง **3 App DBs + `keycloak_db`**
     * ตรวจขนาดไฟล์ > 0 และรัน `pg_restore --list` ยืนยันความสมบูรณ์ก่อนเข้ารหัส
     * เข้ารหัสด้วย `openssl enc -aes-256-cbc -pbkdf2 -iter 100000` + สร้าง `.sha256` (เก็บ passphrase ทั้งใน VPS `chmod 600` และ **สำรองไว้ใน Password Manager นอก VPS**)
     * อัปโหลดขึ้น R2 และแจ้งเตือน Slack

---

### Phase 5: Verification, Load Test & Restore Drill (รันหลังย้ายและปรับแก้ทั้งหมดเสร็จสิ้น)
**เงื่อนไข:** **รัน Phase 5 หลังจาก Phase 1–4 และ Cutover เสร็จสมบูรณ์แล้วเท่านั้น**

1. **Automated Unit & Integration Tests:**
   * `cd backend-go && go test -race -v ./...` (ทดสอบ Savepoint batch sync, `23505` idempotency, `org_id` isolation, wait queue `3s -> 503 + Retry-After`, rate limiter `429`, CORS, `<= 10s` timeout)
   * `cd mobile-flutter/app && flutter analyze && flutter test` (ทดสอบ `429`/`408`/`503` retry + `Retry-After` + jitter, partial `failed_items`, cooldown ปุ่ม Sync & Bootstrap)
   * `cd frontend-react && npm test && npm run build`
2. **Load & Chaos Test ด้วย `k6` (บน `staging` หรือ synthetic test org เท่านั้น — ห้ามยิงลงข้อมูลจริง):**
   * **Scenario 1 — Realistic Peak:** จำลอง 20–30 concurrent field readers sync batches + 5–10 web cashiers/admins ดูรายงาน & รับชำระพร้อมกัน -> ตรวจว่า response time อยู่ใน budget `<= 10s` และ 0 dropped readings
   * **Scenario 2 — Stress / Queue & Rate-Limit Chaos (150 RPS):** ยิง spike เกิน limit เพื่อยืนยันว่า Rate Limiter คืน `429`, Wait Queue คืน `503 + Retry-After` ภายใน `<= 3s`, ไม่มี Postgres OOM/panic, และมือถือ auto-retry สำเร็จครบ 100%
   * **VPS Sizing Gate (KVM 2 -> KVM 4):** หาก KVM 2 (`2 vCPU / 8 GB`) ไม่ผ่านเกณฑ์ CPU `< 80%` หรือ `p95 <= 10s` สำหรับ 3 Sites ให้ขยับ Production VPS เป็น **Hostinger KVM 4 (`4 vCPU / 16 GB RAM`)** แล้วรันซ้ำเพื่อยืนยันผ่าน 100%
3. **Backup & Restore Drill:**
   * รัน `backup-postgres-r2.sh` -> ดาวน์โหลดไฟล์จาก R2 -> ถอดรหัส & `pg_restore` ลง `staging_db` ทดสอบ -> ยืนยันข้อมูลและ Keycloak login ใช้งานได้ครบ 100%

---

## 5. ลำดับการลงมือทำ (Execution Order)

1. **Sprint 1 (Code Stability & Timeout <= 10s):** Phase 1 (`store.go` IDOR + Savepoint batch + Full-scan 6 จุด + Indexes `000009` + `pgxpool` + Wait Queue `3s/6s`) + Phase 3 (`SyncEngine` `429`/`408` retry + `receiveTimeout: 12s` + Cooldown + Web `useReports` debounce)
2. **Sprint 2 (Cache, Rate Limiter & CORS):** Phase 2 (`singleflight` + Cache invalidation + Rate Limiter proxy-aware + `CORS_ALLOWED_ORIGINS`)
3. **Sprint 3 (Infra Migration & Environment Split):** Phase 4 (ยกเลิก `prod` เปลี่ยนเป็น `staging`, `prod_site1`, `prod_site2` + Postgres 16 VPS + Shared Keycloak 3 Realms + Supabase Cutover + Cloudflare R2 3×/day Backup)
4. **Sprint 4 (Final Sign-off — หลังย้ายทั้งหมดเสร็จ):** Phase 5 (Full Test Suites + `k6` Realistic & 150 RPS Chaos Test + Backup/Restore Drill)
