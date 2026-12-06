# ADR 0013: การเสริมความปลอดภัย Redis 3 ชั้น (`go-redis/v9` + ACL + Network Isolation) และการแยก Staging / Production บน VPS และ Firebase Multi-Site

## Status
Accepted (วันที่ 2026-12-06)

## Context
เดิมระบบ Production และ Staging ใช้ Redis 7 โดยพึ่งพาการแยก Docker network (`wsbill_net`) ร่วมกับ Caddy และ Keycloak และสื่อสารผ่าน raw TCP RESP โดยไม่มี `AUTH` / ACL ทำให้หาก container อื่นใน network เดียวกันถูกเจาะ สามารถสั่ง `FLUSHALL` ล้าง JWT blacklist และ active session ได้ รวมถึงนโยบาย `allkeys-lru` มีความเสี่ยงในการเตะคีย์ blacklist ออกก่อนหมดอายุจริง

นอกจากนี้ เว็บไซต์บน Firebase Hosting และ Backend/Keycloak บน Hostinger VPS (8 GB RAM / 2 vCPU) ยังใช้ชุดเดียวร่วมกัน ทำให้การ deploy โค้ดทดสอบขึ้น `staging` ไปเขียนทับหรือกระทบผู้ใช้งานจริงบน `prod`

## Decision
1. **Redis 3-Layer Defense-in-Depth:**
   - **Network Isolation:** แยก Docker network `redis_net` (`internal: true`) เฉพาะ `backend` ↔ `redis` ในแต่ละ stack (`caddy` และ `keycloak` ไม่สามารถเข้าถึง `redis:6379`)
   - **ACL & Eviction Policy:** ปิด user `default` (`user default off`) และสร้าง ACL user `backend` ที่ต้องยืนยันตัวตนด้วย `REDIS_PASSWORD` และจำกัดสิทธิ์เฉพาะ keyspace `~blacklist:* ~active_session:*` กับคำสั่ง `+ping +get +setex +exists +del` (บล็อก `FLUSHALL`, `FLUSHDB`, `CONFIG`, `SHUTDOWN`, `EVAL`) พร้อมใช้ `--maxmemory 256mb --maxmemory-policy volatile-ttl --appendonly yes`
   - **Go Redis Client:** ย้าย `backend-go/adapters/blacklist` และ `backend-go/adapters/session` มาใช้ `github.com/redis/go-redis/v9` (`Protocol: 2`, `DisableIdentity: true`, Connection Pool) รองรับ `REDIS_ADDR`, `REDIS_USER`, `REDIS_PASSWORD` และคง In-Memory fallback เมื่อ `REDIS_ADDR` ว่าง
2. **Staging / Production Full Isolation (VPS + Firebase Multi-Site):**
   - แยก Reverse Proxy (`deploy/docker-compose.proxy.yml`, Shared Caddy 1 ตัว) ออกจาก Application Stacks (`deploy/docker-compose.stack.yml` รันแยก `-p wsbill-prod` ด้วย `deploy/.env.prod` และ `-p wsbill-staging` ด้วย `deploy/.env.staging`) พร้อมแยกโดเมนครบทั้ง 4 จุด (`api.wsbill.tech`, `auth.wsbill.tech`, `staging.api.wsbill.tech`, `staging.auth.wsbill.tech`) และแยก Supabase Database โปรเจกต์ Staging ออกจาก Prod
   - ตั้งค่า Firebase Hosting Multi-Site (`prod` → `water-smart-bill` / `app.wsbill.tech`, `staging` → `water-smart-bill-staging` / `staging.wsbill.tech`) และปรับ GitHub Actions (`deploy-web.yml`, `deploy-backend.yml`, `mobile-release.yml`) ให้ส่งค่า endpoint และ target ตาม environment อัตโนมัติ

## Consequences
- **Positive:** ปิดความเสี่ยง `FLUSHALL` / lateral movement เข้า Redis ได้ครบ 3 ชั้น, ได้ Connection Pool ใน Go Backend, และการ deploy โค้ดใหม่ขึ้น Staging จะไม่กระทบ Production เลยแม้แต่วินาทีเดียว
- **Negative:** ต้องดูแลไฟล์ env แยก 2 ชุดบน VPS (`deploy/.env.prod` และ `deploy/.env.staging`) พร้อมรหัสผ่าน `REDIS_PASSWORD` คนละชุด และต้องแยก Supabase project สำหรับ Staging
- **Constraints (สำหรับ AI Agent):**
  - ห้ามนำ `redis` ไปต่อกับ `wsbill_proxy_net` หรือ `app_net` และห้ามเปิด port `6379` ออกภายนอกใน `deploy/docker-compose.stack.yml`
  - ห้ามเปิดสิทธิ์คำสั่งอันตราย (`FLUSHALL`, `FLUSHDB`, `CONFIG`, `EVAL`, `SHUTDOWN`) ให้ Redis ACL user `backend` และห้าม commit `deploy/.env.prod` หรือ `deploy/.env.staging` ลง Git
  - ห้ามลบ `DisableIdentity: true` ใน `go-redis/v9` config เพราะจะทำให้ client ส่ง `CLIENT SETINFO` ซึ่งขัดกับ least-privilege ACL
