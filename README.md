# Water Smart Bill — ระบบบริหารจัดการค่าน้ำประปาสำหรับ อบต.

ระบบบริหารจัดการน้ำประปาอัจฉริยะสำหรับองค์การบริหารส่วนตำบล (อบต.) พร้อมระบบจดมิเตอร์ออฟไลน์ (Offline-First), ตัวช่วยอ่านเลขมิเตอร์ AI OCR, เครื่องพิมพ์บิล Bluetooth และพอร์ทัลลูกบ้าน LINE LIFF

---

## ฟีเจอร์หลัก (Key Features)

1. **จัดการข้อมูลพื้นฐาน อบต. และครัวเรือน (`Master Data & Homeowners`)**:
   - บันทึกข้อมูล อบต. (`organizations`), ตำบล/อำเภอ/จังหวัด (`tambons`, `districts`, `provinces`), หมู่บ้าน (`zones`) และสายจดมิเตอร์ (`subzones`)
   - บันทึกบ้านเลขที่และเจ้าของบ้าน (`users`) พร้อมรูป Avatar (หากไม่ได้อัปโหลดรูปเข้ามา ระบบสร้าง **Default Avatar SVG** ให้อัตโนมัติ)
2. **จัดการหน่วยน้ำ อัตราค่าน้ำขั้นบันได และมิเตอร์น้ำ (`Tariffs & Water Meters`)**:
   - กำหนดและแก้ไข **อัตราค่าน้ำแบบขั้นบันได (`tw_meter_type_rate_tiers`)** เพิ่ม/ลบ Tier พร้อมตรวจสอบช่วงว่าง/ซ้อนทับ (Gap/Overlap Validation), แก้ไขค่ารักษามิเตอร์ และ **VAT (%)** ได้จากหน้า Admin
   - เปิดงวดบิลประจำเดือน (`invoice_period`) และขึ้นทะเบียนมิเตอร์น้ำ (`tw_meter_infos`) พร้อมผูกเส้นทางจดมิเตอร์ (`tw_meter_routes`)
3. **จดมิเตอร์แบบ Offline-First + AI OCR + พิมพ์บิล Bluetooth (`Field Meter Reader`)**:
   - ค้นหามิเตอร์น้ำด้วย **Searchable Combobox (`cmdk`)** และกรองตาม **เส้นทางจดมิเตอร์ของเจ้าหน้าที่ (`tw_meter_routes`)**
   - แยกสถานะรายการเป็น 2 แท็บ **บันทึกแล้ว / ยังไม่บันทึก** สำหรับงวดบิลปัจจุบัน พร้อมแก้ไขเลขมิเตอร์ที่จดแล้วได้
   - รองรับการทำงานแบบ **Offline-First** เก็บคิวการจดมิเตอร์ในเครื่องพร้อม `client_reading_id` (`Idempotency-Key`) และซิงค์ขึ้นเซิร์ฟเวอร์เมื่อมีสัญญาณอินเทอร์เน็ต
   - รองรับการถ่ายรูปหน้าปัดมิเตอร์และอ่านเลขหน่วยด้วย **Hybrid OCR**
   - ออกบิลค่าน้ำทันทีหลังบันทึกมิเตอร์ผ่าน **เครื่องพิมพ์ Bluetooth พกพา (Web Bluetooth ESC/POS 58mm/80mm)**
4. **การเงิน รับชำระรวมรอบบิล และรายงาน Excel (`Finance, Bulk Payment & Reports`)**:
   - รวมยอดค้างชำระหลายรอบบิลของผู้ใช้น้ำคนเดียวกันและรับชำระแบบ **Atomic Bulk Payment** พร้อม `batch_id` (`Idempotency-Key`)
   - **รายงานการรับชำระประจำวัน (`Daily Collection Report`)** ค้นหาตามวันปัจจุบันหรือช่วงวันที่ (`from`–`to`) และส่งออก **Excel (`.xlsx`)** ด้วย SheetJS พร้อมป้องกัน Formula Injection
5. **จัดการหนี้ค้างชำระและตัด/เปิดมิเตอร์ (`Debt Management & Meter Disconnection`)**:
   - Admin กำหนดเกณฑ์รอบค้าง (`overdue_threshold`, ค่าเริ่มต้น 2 รอบ) และออกใบแจ้งเตือนหนี้ (`debt_notices`) โดยแสดงแบนเนอร์แจ้งเตือนบน Dashboard ของลูกบ้านทันที
   - เจ้าหน้าที่ออกตัดมิเตอร์พร้อมบันทึกเลขมิเตอร์ล่าสุด (`status = disconnected`) และบันทึกเปิดมิเตอร์คืนได้เมื่อชำระยอดค้างครบถ้วนแล้วเท่านั้น
6. **พอร์ทัลลูกบ้าน LINE LIFF และแจ้งเหตุขัดข้อง (`Resident Portal & Incident Reporting`)**:
   - เจ้าของบ้านตรวจสอบยอดค้างชำระ แบนเนอร์แจ้งเตือนหนี้ ประวัติการใช้น้ำ และใบเสร็จผ่าน LINE LIFF (`/liff`)
   - **แจ้งเหตุขัดข้อง** (น้ำไม่ไหล / น้ำขุ่น / ท่อแตก / อื่น ๆ) พร้อมแนบพิกัด GPS จาก Browser API (optional), ถ่ายรูป 1 ภาพ และข้อความอธิบาย เพื่อให้เจ้าหน้าที่รับงานและปิดงานผ่าน **Incident Dashboard** (พร้อมลิงก์เปิดพิกัดบน Google Maps)
7. **ความปลอดภัย Keycloak OIDC + Session Revocation + Dynamic RBAC + PostgreSQL RLS**:
   - ควบคุมสิทธิ์การเข้าถึงด้วย **Role-Based Access Control (RBAC)** ทั้งในระดับ API Endpoints และเมนูด้านซ้าย (Left Menu) ของหน้าเว็บ
   - แยกข้อมูลระดับองค์กรด้วย **PostgreSQL Row-Level Security (RLS)** ทุกตารางหลัก (`org_id`)
   - เมื่อกด Logout (`POST /api/v1/auth/logout`) ระบบเพิกถอนเซสชัน Token ทันที
   - ปรับแต่งหน้า Login ของ Keycloak ด้วย Tailwind CSS (`deploy/keycloak/themes/water-smart-bill/login/`)
   - เปิดใช้งาน Swagger UI (`/swagger/index.html`) เฉพาะ Non-Production (`APP_ENV != production`)

---

## เอกสารโครงการและสถาปัตยกรรม (Documentation)

- [Product Requirements Document (PRD)](docs/PRD.md)
- [Software Requirements Specification (SRS)](docs/SRS.md)
- [Database Schema Documentation](docs/database/schema.md)
- [OpenAPI Specification](backend-go/api/openapi.yaml)
- [Architecture Decision Records (ADRs)](docs/adr/README.md) (รวม [ADR 0011](docs/adr/0011-new-features-debt-incident-report-ux-fixes.md) · [ADR 0012 Flutter Mobile Field Reader](docs/adr/0012-flutter-mobile-field-reader.md))
- [Approved System Design Spec](docs/superpowers/specs/2026-11-18-water-smart-bill-design.md) · [Flutter Mobile Design Spec](docs/design/2026-12-03-flutter-mobile-meter-reader-design.md)
- Implementation Plans: [Baseline](docs/superpowers/plans/2026-11-18-water-smart-bill-implementation.md) · [P0 UX Fixes](docs/superpowers/plans/2026-11-28-p0-ux-fixes-searchable-meter-tabs-tier-edit.md) · [P1 Debt + Bulk Pay + Reports](docs/superpowers/plans/2026-11-28-p1-debt-management-bulk-payment-reports.md) · [P2 Incident Reporting](docs/superpowers/plans/2026-11-28-p2-incident-reporting-gps-photo.md) · [Flutter Mobile MVP](docs/superpowers/plans/2026-12-03-flutter-mobile-field-reader-implementation.md)

---

## การรันทดสอบและใช้งาน (Quick Start)

### วิธีที่ 1: รันทั้งระบบ + ตรวจ Migration + ยิง Smoke Test อัตโนมัติ (1-Click Docker Test — แนะนำ)
> ต้องเปิด **Docker Desktop** ให้พร้อมทำงานก่อน

```bash
# สำหรับ Windows (Command Prompt / PowerShell หรือดับเบิลคลิกไฟล์ได้เลย):
test-docker-local.bat           # สตาร์ทระบบ + ตรวจตาราง 000001-000007 + ยิง API smoke test
test-docker-local.bat rebuild   # ล้าง DB เดิม + rebuild --no-cache + ทดสอบใหม่ทั้งหมด

# สำหรับ macOS / Linux / Git Bash:
./test-docker-local.sh
./test-docker-local.sh rebuild
```

### วิธีที่ 2: สตาร์ท/หยุด Docker Compose โดยตรง (Postgres + Redis + Keycloak + API + Frontend + Nginx)
```bash
# macOS / Linux:  ./docker-up.sh [up|down|logs|reset|rebuild]
# Windows:        docker-up.bat [up|down|logs|reset|rebuild]  (rebuild = ล้าง volume + build ใหม่ทั้งหมด)
# เปิดเว็บที่ http://localhost | API: http://localhost:8080 | Swagger: http://localhost:8080/swagger/index.html | Keycloak: http://localhost:8081 (admin/admin)
```

### วิธีที่ 3: รันแบบ Local ไม่ใช้ Docker (1-Click Local Run)
```bash
# สำหรับ macOS / Linux:
./run-local.sh

# สำหรับ Windows:
ดับเบิ้ลคลิกไฟล์ run-local.bat หรือรันใน Command Prompt
```

### วิธีที่ 4: รันชุดทดสอบ (Unit / Integration Tests)
```bash
# รันชุดทดสอบทั้งหมด (Go Backend + React Frontend)
make test

# หรือรันแยกทีละฝั่ง:
cd backend-go && go test -v ./...
cd frontend-react && npm install && npm test && npm run build
cd mobile-flutter/app && flutter analyze && flutter test
```

---

## แอปมือถือจดมิเตอร์น้ำ (Flutter Mobile App — Android 10+)

แอปสำหรับเจ้าหน้าที่จดมิเตอร์ภาคสนาม (`mobile-flutter/`) รองรับการทำงานแบบ Offline-First (Drift/SQLite), AI OCR, และพิมพ์ใบแจ้งหนี้ผ่านเครื่องพิมพ์ความร้อน Bluetooth 58mm (ESC/POS SPP)

### 1. สตาร์ท Backend ที่ Local ก่อน
เลือกสตาร์ทด้วย Docker (`./docker-up.sh` / `docker-up.bat`) หรือแบบ Local (`./run-local.sh` / `run-local.bat`) เพื่อให้ API พร้อมใช้งานที่พอร์ต `8080` (และ Keycloak ที่พอร์ต `8081`)

### 2. รันแอปแบบ Live (เชื่อมต่อ Local Backend)

| รูปแบบการเชื่อมต่อ | macOS / Linux | Windows (CMD / PowerShell) | Endpoint ที่แอปใช้ |
| :--- | :--- | :--- | :--- |
| **Android Emulator** | `./run-mobile-local.sh emulator` | `run-mobile-local.bat emulator` | `http://10.0.2.2:8080` |
| **มือถือ Android ผ่านสาย USB** (แนะนำ — ใช้ `adb reverse`) | `./run-mobile-local.sh usb` | `run-mobile-local.bat usb` | `http://localhost:8080` |

> **หมายเหตุ (USB):** สคริปต์จะรัน `adb reverse tcp:8080 tcp:8080` และ `adb reverse tcp:8081 tcp:8081` ให้อัตโนมัติ ทำให้มือถือเชื่อมต่อ Local API และ Keycloak ผ่าน `localhost` ได้ทันทีโดยไม่ต้องเปิด Firewall

### 3. Build ไฟล์ APK สำหรับติดตั้งและทดสอบกับ Local Backend

```bash
# 1) Build APK สำหรับมือถือที่เสียบสาย USB (adb reverse) — ค่าเริ่มต้น:
./run-mobile-local.sh build-apk          # Windows: run-mobile-local.bat build-apk

# 2) Build APK สำหรับติดตั้งบน Android Emulator (10.0.2.2):
./run-mobile-local.sh build-apk-emulator # Windows: run-mobile-local.bat build-apk-emulator

# 3) Build APK สำหรับมือถือบน Wi-Fi วงเดียวกับเครื่อง dev (ไม่ต้องเสียบสาย USB):
./run-mobile-local.sh build-apk-lan 192.168.1.50
# Windows: run-mobile-local.bat build-apk-lan 192.168.1.50
```

ไฟล์ APK จะถูกสร้างที่:
`mobile-flutter/app/build/app/outputs/flutter-apk/app-debug.apk`

ติดตั้งลงเครื่องด้วย ADB:
```bash
# กรณีใช้โหมด USB ให้รัน adb reverse ก่อนเปิดแอป:
adb reverse tcp:8080 tcp:8080 && adb reverse tcp:8081 tcp:8081
adb install -r mobile-flutter/app/build/app/outputs/flutter-apk/app-debug.apk
```

### 4. Build Release App (APK / AAB) สำหรับต่อ Local หรือ Server
ใช้สคริปต์ `build-mobile-release.sh` ที่รากโปรเจกต์:

```bash
# 1) Release APK ต่อกับ Local Backend ผ่าน USB (adb reverse -> localhost:8080):
./build-mobile-release.sh local-usb

# 2) Release APK ต่อกับ Local Backend บน Android Emulator (10.0.2.2:8080):
./build-mobile-release.sh local-emulator

# 3) Release APK ต่อกับ Server จริง (บังคับ HTTPS และปิด DEV_DEMO_TOKEN อัตโนมัติ):
./build-mobile-release.sh server https://api.example.go.th https://auth.example.go.th/realms/water-smart-bill

# 4) Release AAB สำหรับอัปโหลดขึ้น Google Play พร้อมกำหนดเวอร์ชัน:
./build-mobile-release.sh server https://api.example.go.th https://auth.example.go.th/realms/water-smart-bill \
  --format aab --build-name 1.0.0 --build-number 1

# 5) ใช้ไฟล์ตั้งค่า JSON (คัดลอกจาก mobile-flutter/app/env/server.example.json -> server.json):
./build-mobile-release.sh env-file mobile-flutter/app/env/server.json --split-per-abi
```

> ไฟล์ผลลัพธ์: `mobile-flutter/app/build/app/outputs/flutter-apk/app-release.apk` (หรือ `bundle/release/app-release.aab` สำหรับ `--format aab`)

### 5. ดึงข้อมูลสายจดจาก Local Backend ในแอป
- ไฟล์ตั้งค่า `mobile-flutter/app/env/local-emulator.json` และ `env/local-usb.json` แนบ `DEV_DEMO_TOKEN` สำหรับโหมด `APP_ENV=development` ของ Go Backend ไว้ให้ทดสอบได้ทันที (หรือสามารถล็อกอินผ่าน Keycloak PKCE client `water-mobile` ได้เช่นกัน)
- เมื่อเปิดแอปที่แท็บ **จดมิเตอร์** ให้กดไอคอน **ดาวน์โหลดจากเซิร์ฟเวอร์ (Cloud Download)** มุมขวาบน เพื่อดึงสายจดและรายชื่อมิเตอร์จาก Local Backend ลง SQLite ในเครื่อง


