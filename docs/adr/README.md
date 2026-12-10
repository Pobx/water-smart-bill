# Architecture Decision Records (ADRs)

ไดเรกทอรีนี้เก็บรวบรวม Architecture Decision Records (ADRs) สำหรับโปรเจกต์ Water Smart Bill โดยทุกการเปลี่ยนแปลงเชิงสถาปัตยกรรม เทคโนโลยี และการจัดการข้อมูลจะต้องถูกบันทึกไว้ที่นี่เสมอ

## Index of Decisions

| ADR | Title | Date | Status |
| :---: | :--- | :---: | :---: |
| [0001](0001-superpowers-framework-and-git-workflow.md) | มาตรฐานการใช้งาน Superpowers Framework และ Full Autonomous Git Workflow | 2026-11-18 | **Accepted** |
| [0002](0002-water-smart-bill-system-architecture.md) | สถาปัตยกรรมระบบบริหารจัดการน้ำประปา อบต. (Water Smart Bill System Architecture) | 2026-11-18 | **Accepted** |
| [0003](0003-offline-first-sync-bluetooth-escpos-and-hybrid-ocr.md) | ระบบ Offline-First Sync, เครื่องพิมพ์ใบเสร็จ Bluetooth (ESC/POS) และ Hybrid OCR อ่านเลขมิเตอร์ | 2026-11-18 | **Accepted** |
| [0004](0004-keycloak-oidc-redis-jwt-blacklist-and-tailwind-theme.md) | ระบบยืนยันตัวตน Keycloak OIDC, Redis JWT Blacklist เมื่อ Logout และ Custom Tailwind CSS Login Theme | 2026-11-18 | **Accepted** |
| [0005](0005-frontend-vertical-slice-and-backend-hexagonal-architecture.md) | โครงสร้าง Frontend แบบ Vertical Slice Architecture (`piliar.me`) และ Backend แบบ Hexagonal Architecture (`vinisantos.dev`) | 2026-11-18 | **Accepted** |
| [0006](0006-finance-cashier-invoicing-receipts-and-csv-export.md) | ระบบรับชำระเงินค่าน้ำที่สำนักงาน อบต. ออกใบเสร็จรับเงิน และส่งออกรายงานการจัดเก็บ (CSV Export) | 2026-11-18 | **Accepted (Updated by [0009](0009-rbac-left-menu-mobile-card-views-and-cash-only-policy.md))** |
| [0007](0007-hyperframes-and-elevenlabs-thai-video-tutorial.md) | การสร้างวิดีโอสอนใช้งานระบบอัตโนมัติด้วย HeyGen HyperFrames และพากย์เสียงภาษาไทยด้วย ElevenLabs TTS | 2026-11-18 | **Accepted** |
| [0008](0008-integrate-claude-bughunter-security-framework.md) | การผสานรวม Claude-BugHunter Security Framework เข้ากับวงจรการพัฒนา Superpowers | 2026-11-18 | **Accepted** |
| [0009](0009-rbac-left-menu-mobile-card-views-and-cash-only-policy.md) | ระบบควบคุมสิทธิ์รายบทบาท (RBAC Middleware & Left Menu), Mobile Card Views และนโยบายรับชำระด้วยเงินสดเท่านั้น (Cash-Only Policy) | 2026-11-24 | **Accepted** |
| [0010](0010-golden-master-testing-auto-migrations-and-docker-automation.md) | ระบบทดสอบ Golden Master Suite, Auto-Migration Runner ด้วย Checksum และสคริปต์ Docker ข้ามแพลตฟอร์ม | 2026-11-24 | **Accepted** |

| [0011](0011-new-features-debt-incident-report-ux-fixes.md) | ฟีเจอร์ใหม่จาก Feedback Review — Debt Management, Incident Reporting, Report Export และ UX Fixes | 2026-11-28 | **Accepted** |
| [0012](0012-flutter-mobile-field-reader-and-native-bluetooth-printing.md) | ย้ายระบบจดมิเตอร์ภาคสนามและการพิมพ์บิล Bluetooth ไปสู่ Flutter Mobile App (Android 10+) | 2026-12-03 | **Accepted** |
| [0013](0013-redis-hardening-and-staging-prod-isolation.md) | การเสริมความปลอดภัย Redis 3 ชั้น (`go-redis/v9` + ACL + Network Isolation) และการแยก Staging / Production บน VPS และ Firebase Multi-Site | 2026-12-06 | **Accepted** |
| [0014](0014-multisite-vps-isolation-savepoint-sync-and-10s-timeout-budget.md) | โครงสร้าง 3 Sites/VPS (PostgreSQL 16 + Shared Keycloak 3 Realms), Savepoint Batch Sync, Timeout Budget `<= 10s` และ Cloudflare R2 Backup | 2026-12-07 | **Accepted** |
| [0015](0015-api-reliability-concurrency-and-kvm2-hardening.md) | การเสริมความเสถียรของ API, การจัดการ Concurrency/Integrity ฐานข้อมูล และการ Hardening โครงสร้างพื้นฐาน Hostinger KVM 2 | 2026-12-07 | **Accepted** |
| [0016](0016-flutter-mobile-production-grade-hardening.md) | การยกระดับแอปพลิเคชัน Flutter Mobile สู่ระดับ Production-Grade (Auth/Sync, Reading/Printing/Camera และ Native Android Bluetooth/Release Security) | 2026-12-07 | **Accepted** |
| [0017](0017-multi-tab-concurrency-and-optimistic-locking.md) | ระบบป้องกันการบันทึกพร้อมกันข้ามแท็บและข้ามหน้าจอ (Multi-Tab Concurrency, Optimistic Locking & Cross-Tab Sync) | 2026-12-08 | **Accepted** |
| [0018](0018-integrate-openui-framework.md) | การผสานรวม OpenUI (thesysdev/openui) เข้ากับเวิร์กโฟลว์การพัฒนาของ water-smart-bill | 2026-12-10 | **Accepted** |

---

## Standard ADR Template (บังคับใช้ทุกครั้ง)

แม่แบบมาตรฐานถูกจัดเก็บไว้ที่ไฟล์ 👉 [template.md](template.md)  
**ข้อบังคับสำหรับ AI Agent และผู้พัฒนา:** ก่อนทำการเขียน ADR ฉบับใหม่ทุกครั้ง จะต้องอ่าน Pattern จากไฟล์ `template.md` ก่อนเสมอ และต้องมีหัวข้อ `Constraints (สำหรับ AI Agent)` ครบถ้วนทุกฉบับ
