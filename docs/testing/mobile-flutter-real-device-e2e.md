# คู่มือทดสอบ Mobile Flutter Real-Device E2E (Deferred Runbook)

> **สถานะ:** `DEFERRED — รอเครื่องทดสอบจริง (Physical Android / iOS Device)`
> **เงื่อนไขเริ่มดำเนินการ:** เมื่อได้รับเครื่องทดสอบจริง (และเครื่องพิมพ์ Bluetooth ESC/POS ถ้ามี) ให้ดำเนินการตามขั้นตอนในเอกสารนี้ได้ทันที

---

## 1. เป้าหมาย

ทดสอบแอปพลิเคชัน **Water Smart Bill Mobile (`mobile-flutter/app`)** แบบ End-to-End บนอุปกรณ์จริงเชื่อมต่อกับสภาพแวดล้อม **`staging`** (`https://staging.api.wsbill.tech`) เพื่อยืนยันพฤติกรรมฮาร์ดแวร์ที่ unit test จำลองไม่ได้ครบ ได้แก่ Secure Storage (PIN 6 หลัก), กล้องถ่ายภาพ OCR และการลบรูปชั่วคราวทันที, Offline SQLite Queue + Sync, Single-Device Session Revocation และเครื่องพิมพ์ความร้อน Bluetooth ESC/POS

---

## 2. ความพร้อมก่อนเริ่มทดสอบ (Prerequisites)

- **อุปกรณ์จริง:** Android 11+ (เปิด Developer Options + USB Debugging) หรือ iOS 15+ (ตั้งค่า Signing Profile แล้ว)
- **ตรวจสอบการเชื่อมต่อ:**
  ```bash
  adb devices        # Android ต้องขึ้นสถานะ device
  flutter devices    # ต้องเห็น device id ของเครื่องจริง
  ```
- **บัญชีทดสอบ Staging:** ใช้บัญชี `qa_automate_tabwater_staff` (role: `tabwater_staff`, `org_id: 1`) ที่สร้างไว้ด้วย [seed-staging-qa-accounts.sh](../../deploy/scripts/seed-staging-qa-accounts.sh) และดูรายละเอียดเพิ่มเติมที่ [staging-test-account-setup.md](./staging-test-account-setup.md)
- **เครื่องพิมพ์ Bluetooth (ถ้ามี):** จับคู่ (Pair) เครื่องพิมพ์ความร้อน 58mm/80mm ESC/POS กับเครื่อง Android/iOS ก่อนรัน Flow 5

---

## 3. การตั้งค่าโค้ดเมื่อพร้อมลงมือทำ

1. เพิ่ม `integration_test` ใน `mobile-flutter/app/pubspec.yaml` ใต้ `dev_dependencies`:
   ```yaml
   dev_dependencies:
     integration_test:
       sdk: flutter
   ```
2. สร้างไฟล์ชุดทดสอบที่:
   - `mobile-flutter/app/integration_test/app_e2e_test.dart`
3. หลีกเลี่ยงการ hardcode รหัสผ่านลงในไฟล์ Dart — ส่งผ่าน `--dart-define`:
   - `QA_TEST_USERNAME=qa_automate_tabwater_staff`
   - `QA_TEST_PASSWORD=<staging-qa-password>`
   - `API_BASE_URL=https://staging.api.wsbill.tech`

---

## 4. Test Scenarios ที่ต้องครอบคลุม (5 Flows)

### Flow 1: Native Login → ตั้ง PIN 6 หลัก → โหลดรายการมิเตอร์ (Bootstrap & ETag)
1. เปิดแอปครั้งแรก → ตรวจสอบหน้า Native Login
2. กรอก `qa_automate_tabwater_staff` + รหัสผ่านจาก `--dart-define` → กดเข้าสู่ระบบ
3. ผ่านเข้าหน้าตั้ง PIN 6 หลัก (กรอกยืนยัน 2 รอบ) → บันทึกลง `flutter_secure_storage` สำเร็จ
4. เข้าหน้า Route Meters → ยืนยันว่าโหลดรายการมิเตอร์จาก `GET /api/v1/mobile/bootstrap` ได้สำเร็จ และรีเฟรชรอบถัดไปได้ `304 Not Modified` (ETag caching)

### Flow 2: Cold Restart → ปลดล็อก PIN → จดมิเตอร์ Offline + ลบรูป OCR ทันที
1. ปิดและเปิดแอปใหม่ → ยืนยันว่าติดหน้า `PinLockScreen`
2. ปลดล็อกด้วย PIN 6 หลัก → กลับเข้าหน้า Route Meters สำเร็จ
3. เปิดโหมด Airplane / ตัดอินเทอร์เน็ต → เลือกมิเตอร์ 1 หลัง → ถ่ายภาพ/สแกนเลขมิเตอร์ด้วย OCR
4. **ตรวจ Zero-Storage Invariant:** ตรวจสอบโฟลเดอร์ temp/cache ของแอปว่า **ไฟล์รูปหน้าปัดมิเตอร์ถูกลบออกทันทีหลังอ่านเลข OCR เสร็จ (0 files remaining)**
5. บันทึกเลขมิเตอร์ลง Offline Queue สำเร็จ

### Flow 3: Offline Queue Sync & Idempotent Replay
1. เปิดอินเทอร์เน็ตกลับมา → สั่งซิงค์คิว Offline ขึ้น `https://staging.api.wsbill.tech`
2. ยืนยันว่าสถานะรายการเปลี่ยนเป็น Synced และจำนวนคิวค้างเป็น `0`
3. ยิงซิงค์ซ้ำด้วย `client_reading_id` เดิม → ยืนยันว่าไม่เกิดบิลซ้ำบน Staging Server

### Flow 4: Single-Device Session Revocation (`401 SESSION_REVOKED_OTHER_DEVICE`)
1. ขณะที่เครื่องทดสอบล็อกอินอยู่ ให้ยิง `POST https://staging.api.wsbill.tech/api/v1/auth/login` ด้วยบัญชีเดียวกันจากเครื่องที่ 2 (`X-Device-Id: smoke-device-override`)
2. กลับไปกดดึงข้อมูลหรือรีเฟรช token บนเครื่องทดสอบ
3. ยืนยันว่าแอปได้รับ `401 SESSION_REVOKED_OTHER_DEVICE`, เด้งกลับหน้า Login อย่างสะอาด และ **ไม่เกิด infinite refresh retry loop**

### Flow 5: พิมพ์ใบแจ้งหนี้ผ่าน Bluetooth ESC/POS (Real Hardware)
1. เลือกบิลที่เพิ่งจดสำเร็จ → กดเชื่อมต่อเครื่องพิมพ์ Bluetooth ESC/POS
2. สั่งพิมพ์ใบแจ้งหนี้/ใบเสร็จ → ยืนยันภาษาไทย, QR Code พร้อมเพย์, ยอดรวม และตัวเลขมิเตอร์พิมพ์ออกมาถูกต้องครบถ้วน

---

## 5. คำสั่งรันทดสอบบนเครื่องจริง

```bash
cd mobile-flutter/app
flutter pub get

flutter test integration_test/app_e2e_test.dart \
  --flavor staging \
  --dart-define="API_BASE_URL=https://staging.api.wsbill.tech" \
  --dart-define="QA_TEST_USERNAME=qa_automate_tabwater_staff" \
  --dart-define="QA_TEST_PASSWORD=${STAGING_TEST_PASSWORD}"
```

---

## 6. เช็กลิสต์เก็บหลักฐานการทดสอบ (`evidence-hygiene`)

- [ ] บันทึกผลรัน `flutter test integration_test/...` (ห้ามมี `STAGING_TEST_PASSWORD` หรือ raw JWT ปรากฏใน log)
- [ ] เก็บภาพหน้าจอหรือคลิปวิดีโอการทดสอบทั้ง 5 Flows ไว้ใน `docs/test-evidence/mobile-e2e/`
- [ ] ถ่ายภาพใบเสร็จจริงจากเครื่องพิมพ์ Bluetooth ESC/POS ยืนยันสระภาษาไทยและ QR Code
- [ ] อัปเดตสถานะในเอกสารนี้เป็น `COMPLETED` เมื่อทดสอบผ่านครบทั้ง 5 Flows
