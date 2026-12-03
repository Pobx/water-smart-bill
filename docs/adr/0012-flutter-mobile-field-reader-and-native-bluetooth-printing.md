# ADR 0012: ย้ายระบบจดมิเตอร์ภาคสนามและการพิมพ์บิล Bluetooth ไปสู่ Flutter Mobile App (Android 10+)

## Status
Accepted (วันที่ 2026-12-03) — อ้างอิง [Design Spec](../superpowers/specs/2026-12-03-flutter-mobile-meter-reader-design.md)  
**ยืนยันสเปกฮาร์ดแวร์:** Android เป็นหลัก (`minSdk = 29`, Android 10+), กระดาษความร้อน **58mm** (`384 dots`, `32 chars/line`, default `paper_mm = 58`)  
*(Supersedes ส่วน "Web Bluetooth ESC/POS printing" ของ [ADR 0003](0003-offline-first-sync-bluetooth-escpos-and-hybrid-ocr.md) เมื่อ Phase 1 MVP ขึ้นใช้งานจริง)*

## Context
จากการใช้งานจริงพบว่าการพิมพ์ใบแจ้งหนี้ผ่าน Web Bluetooth บนเบราว์เซอร์ (`frontend-react/src/features/printer/escpos.ts`) ช้าและไม่เหมาะกับการเดินจดมิเตอร์ภาคสนาม เนื่องจาก:
1. Web Bluetooth บังคับเปิด dialog `requestDevice()` และเชื่อมต่อ GATT ใหม่ทุกบิล ไม่สามารถคง connection ค้างไว้ได้
2. การส่ง payload ผ่าน `characteristic.writeValue()` ครั้งเดียวแบบ write-with-response คุม MTU และ flow control เองไม่ได้ และบล็อก UI จนกว่าจะพิมพ์เสร็จ
3. การส่งข้อความภาษาไทยด้วย UTF-8 ตรง ๆ (`TextEncoder`) เสี่ยงพิมพ์เพี้ยนบนเครื่องพิมพ์ ESC/POS ราคาประหยัดที่รองรับเฉพาะ code page TIS-620/CP874 หรือต้องพิมพ์แบบ raster bitmap

ทีมพัฒนาจึงตัดสินใจย้ายฟีเจอร์การจดมิเตอร์ภาคสนาม (Field Meter Reader) ไปพัฒนาเป็น Native Mobile App ด้วย **Flutter** โดยโฟกัส **Android 10+ (`minSdk = 29`)** เป็นหลักใน Phase 1 MVP และยังคงใช้งาน Go Backend API + Keycloak เดิมร่วมกับ Web App

## Decision
1. **Architecture & Patterns (`mobile-flutter/`):**
   - ใช้ **Clean Architecture + Vertical Slice Architecture** (`features/<slice>/{presentation,application,domain,data}` + barrel `<slice>.dart`) ขนานกับ Vertical Slice (React) และ Hexagonal Architecture (Go) ตาม [ADR 0005](0005-frontend-vertical-slice-and-backend-hexagonal-architecture.md)
   - ใช้ **Drift (SQLite + SQLCipher)** เป็น Single Source of Truth (Offline-First) พร้อม **Transactional Outbox** (`readings.sync_status`) และ `client_reading_id` (UUIDv4) สำหรับ idempotent sync
   - ใช้ **Riverpod (`AsyncNotifier` + codegen)** สำหรับ State Management & DI
   - แยกสูตรคำนวณค่าน้ำขั้นบันไดเป็น pure Dart package `mobile-flutter/packages/billing_core` ที่ตรวจสอบด้วย Golden Test Fixture ชุดเดียวกับ Go และ TypeScript (`backend-go/application/testdata/progressive_water_bill.golden.json`)
2. **Native Thermal Printing Subsystem (`mobile-flutter/packages/thermal_printing`):**
   - Pair เครื่องพิมพ์ครั้งเดียวและคง connection ตลอด session พร้อม auto-reconnect
   - ใช้ **Strategy Pattern** แยก `PrinterTransport` (**Classic SPP/RFCOMM** เป็นหลักบน Android และ **BLE GATT** + MTU tuning เป็นทางเลือก/Phase 3 iOS) และ `ReceiptRenderer` (**Text CP874/TIS-620** vs **Raster `GS v 0`** ตามผล capability test ตอน pair)
   - ใช้ **Async Print Queue** (`print_jobs` + `ReceiptSnapshot`) เพื่อไม่ให้การพิมพ์บล็อกการจดมิเตอร์บ้านถัดไป
3. **Auth & Security:**
   - ใช้ **Keycloak OIDC Authorization Code + PKCE** (`flutter_appauth`) ผ่าน public client `water-mobile` (BCR-2) พร้อม scope `offline_access` และเก็บ token ใน Android Keystore (`flutter_secure_storage`)
   - รองรับการอัปโหลดรูปหน้าปัดมิเตอร์ผ่าน endpoint เฉพาะ `POST /api/v1/tabwater/readings/photo` (BCR-1) ที่ตรวจสอบ magic-bytes MIME (`image/jpeg`, `image/png`, `image/webp`) และขนาด ≤ 5 MB
4. **UX/UI Design System:**
   - ออกแบบตามแนวทาง `shadcn/ui` (zinc + water-blue `#0369A1`, Sarabun/Kanit bundled offline, Lucide icons) บน Material 3 ด้วย `ThemeExtension` ภายใน (`shared/ui`) เน้นความคมชัดกลางแดด ปุ่มหลัก 56dp โซนนิ้วโป้ง และ flow "บันทึก & พิมพ์ → บ้านถัดไป" ≤ 3 แตะ

## Consequences
- **Positive:**
  - ลดเวลาเชื่อมต่อและพิมพ์บิลหน้างานอย่างมาก (เป้า ≤ 2 วินาทีเมื่อเชื่อมต่อค้างไว้) และแก้ปัญหาภาษาไทยบนเครื่องพิมพ์ ESC/POS ด้วยระบบ Text/Raster Strategy
  - ใช้งาน Offline ได้สมบูรณ์หลายวันด้วย SQLite + Transactional Outbox + Keycloak `offline_access`
  - ใช้ Backend API และสูตรคิดเงินชุดเดียวกันทุกแพลตฟอร์มด้วย Golden Test Vectors ร่วมกัน
- **Negative:**
  - เพิ่ม codebase ฝั่ง `mobile-flutter/` และ CI pipeline ของ Flutter/Dart
  - ต้องดูแล permission Bluetooth 2 รูปแบบบน Android 10–11 (`ACCESS_FINE_LOCATION`) และ Android 12+ (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`)
  - ต้องทำ Phase 0 Hardware Benchmark บนเครื่องพิมพ์จริงของ อบต. ก่อนล็อกค่า default ของ `printer_profiles`
- **Constraints (สำหรับ AI Agent):**
  1. ห้ามให้ UI เรียก remote API โดยตรง — UI ต้อง subscribe Stream จาก Drift เท่านั้น และการเขียนข้อมูลทุกอย่างต้องผ่าน local DB + Outbox
  2. ห้ามให้ OCR บันทึกเลขมิเตอร์อัตโนมัติโดยไม่ผ่านการตรวจสอบและยืนยันจากเจ้าหน้าที่ (สอดคล้อง ADR 0003)
  3. ทุกการส่ง reading ขึ้น server ต้องแนบ `client_reading_id` (UUIDv4) เสมอ และห้ามล้าง/logout โดยไม่เตือนหากยังมีรายการ `pending`/`syncing`
  4. สูตรคำนวณค่าน้ำใน `billing_core` ต้องผ่าน Golden Test เดียวกับ `backend-go/application/testdata/progressive_water_bill.golden.json` 100%
  5. ห้าม log token, PII ของลูกบ้าน หรือพิกัด GPS ใน application logs หรือ crash reports (`evidence-hygiene`)
  6. Endpoint อัปโหลดรูปมิเตอร์ (`POST /api/v1/tabwater/readings/photo`) ต้องตรวจ MIME ด้วย magic bytes (`http.DetectContentType`) และอนุญาตเฉพาะ `image/jpeg`, `image/png`, `image/webp` ขนาด ≤ 5 MB เท่านั้น
