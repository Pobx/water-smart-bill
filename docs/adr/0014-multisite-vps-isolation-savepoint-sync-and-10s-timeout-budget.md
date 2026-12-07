# ADR 0014: โครงสร้าง 3 Sites/VPS (PostgreSQL 16 + Shared Keycloak 3 Realms), Savepoint Batch Sync, Timeout Budget `<= 10s` และ Cloudflare R2 Backup

## Status
Accepted (วันที่ 2026-12-07)

## Context
จากการตรวจสอบโค้ดและสถาปัตยกรรมเพื่อรองรับ 3 Sites ต่อ 1 VPS (Peak 150 RPS รวม, พนักงานภาคสนาม < 20 คน) พบปัญหาหลัก 4 ประการ:
1. `RecordMeterReading`, `GetOfflineBundle`, `GetCollectionReport`, `GetLiffPortalData` และ write endpoints อื่นๆ ทำ Full-Table Scan (`ListInvoices`/`ListMeters`/`ListHomeowners`) และ `RecordMeterReading` ยังขาด `org_id` + `FOR UPDATE` ในการล็อกมิเตอร์ ส่วน `SyncOfflineReadings` ถ้าทำ Single TX โดยไม่มี Savepoint จะทำให้ข้อมูลผิด 1 หลังตีทั้ง 50 หลังใน batch เป็น `failed`
2. ยังไม่มีการคุม `pgxpool` (`MaxConns`), ไม่มี Bounded Concurrency Queue, ไม่มี Rate Limiter และ `server.go` ยังเปิด CORS `*`
3. มือถือ (`SyncEngine`) ตี `429`/`408` เป็น permanent failure และหน้าเว็บยิง Report API ทุกครั้งที่เปลี่ยน date โดยไม่ debounce
4. การเช่า Supabase Nano ×3 และรัน Keycloak ×3 มีค่าใช้จ่ายและกิน RAM เกินจำเป็นบน Hostinger KVM 2 (`2 vCPU / 8 GB`)

## Decision
1. **3 Isolated Sites ต่อ 1 VPS (ยกเลิก `prod` เดิมบน VPS #1):**
   - **VPS #1:** `staging`, `prod_site1`, `prod_site2` (VPS #2+ ใช้ `prod_site1`, `prod_site2`, `prod_site3`)
   - **Shared PostgreSQL 16 (1 Container, `wsbill_db_net` `internal: true`, ไม่เปิดพอร์ต `5432`):** แยก 4 DBs + Least-Privilege Roles (`staging_db`, `prod_site1_db`, `prod_site2_db`, `keycloak_db`)
   - **Shared Keycloak 26 (1 Container, 3 Realms: `staging`, `prod_site1`, `prod_site2`):** `-Xms512m -Xmx1280m`, `KC_DB_POOL_MAX_SIZE=15`, เปิด `bruteForceProtected: true`
   - **Firebase Hosting Multi-Site:** ลบ target `prod` (`water-smart-bill`) ออกจาก repo config และใช้ 3 targets (`water-smart-bill-staging`, `water-smart-bill-prod-site1`, `water-smart-bill-prod-site2`)
   - **VPS Sizing Gate:** เริ่มบน Hostinger KVM 2 (`2 vCPU / 8 GB`) และหากผลทดสอบ `k6` (Phase 5) สำหรับ 3 Sites ไม่ผ่านเกณฑ์ CPU `< 80%` / `p95 <= 10s` ให้ขยับเป็น **Hostinger KVM 4 (`4 vCPU / 16 GB`)**
2. **Backend Stability & Strict Timeout Budget (`<= 10s`):**
   - `SyncOfflineReadings` ใช้ 1 Outer TX + sorted `FOR UPDATE` (`ORDER BY meter_id ASC`) + Per-Item `SAVEPOINT` (`tx.Begin`) คืน `invoices` + `failed_items`
   - กำจัด Full-Scan ครบทุกจุด + เพิ่ม Migration `000009_performance_indexes` + จูน `pgxpool` (`MaxConns=8`)
   - `WithConcurrencyQueue(5, 3s wait -> 503 + Retry-After: 5, 6s exec)` + `WithRequestTimeout(4s)` + `http.Server` (`ReadTimeout`/`WriteTimeout: 10s`) + Caddy (`response_header_timeout: 10s`)
   - In-process `OrgCache` + `singleflight` (ไม่แย่ง memory กับ Redis `blacklist:jwt:*`) + Proxy-Aware `RateLimiterStore` (`20 req/s` general, `1 req/3s` heavy per user+route, login IP+username limit) + Strict `CORS_ALLOWED_ORIGINS`
3. **Mobile & Web Resilience:**
   - Flutter `SyncEngine`: ยกเว้น `408`/`429` จาก `_isClientError`, อ่าน `Retry-After` + `±20%` jitter, รองรับ `failed_items`, `receiveTimeout: 12s`, cooldown `15s` (Sync) / `30s` (Bootstrap)
   - React `useReports`: `400ms` debounce + `AbortController` + Export cooldown `2s`
4. **Cloudflare R2 Encrypted Backup (Graceful No-Op):**
   - สคริปต์ `backup-postgres-r2.sh` / `restore-postgres-r2.sh` เข้ารหัส `AES-256-CBC PBKDF2 (100k)` + `.sha256` แต่จะ **skip (`exit 0`) อัตโนมัติ** หากยังไม่ได้ตั้งค่า `deploy/.env.backup`

## Consequences
- **Positive:** ลดค่า DB รายเดือนเหลือ \$0 เพิ่มเติมจาก VPS, ลด query latency จาก `50–90ms` เหลือ `< 0.5ms`, ระบบรอคิวและคืน `429`/`503` อย่างสุภาพภายใน `<= 10s` โดยไม่ทำข้อมูลมิเตอร์สูญหาย
- **Negative:** ต้องดูแล backup/restore ของ PostgreSQL บน VPS เอง (ชดเชยด้วย R2 3 รอบ/วัน + Restore Drill) และต้องบำรุงรักษา 3 environments (`staging`, `prod_site1`, `prod_site2`)
- **Constraints (สำหรับ AI Agent):**
  - ห้ามเปิดพอร์ต `5432` ของ `wsbill-postgres` ออกภายนอก ต้องอยู่บน `wsbill_db_net` (`internal: true`) เท่านั้น
  - ห้ามปล่อยให้ Server request timeout เกิน `10s` และห้ามเพิ่ม Full-Table Scan (`ListInvoices`/`ListMeters`/`ListHomeowners`) ใน write paths หรือ public LIFF endpoints
  - ห้ามใช้ wildcard `CORS` (`*`) ใน `APP_ENV=production` และห้ามนำ `cache:*` มาปะปนจนอาจ evict `blacklist:jwt:*` ใน Redis
  - ห้ามเพิ่ม environment/target ชื่อ `prod` กลับมาบน VPS #1 ให้ใช้ `staging`, `prod_site1`, `prod_site2` ตามมาตรฐานใหม่เท่านั้น
