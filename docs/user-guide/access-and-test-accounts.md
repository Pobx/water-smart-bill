# Water Smart Bill — คู่มือการเข้าใช้งาน (Web & Mobile App) และบัญชีทดสอบ

เอกสารสรุปช่องทางการเข้าใช้งานระบบ **Water Smart Bill (`wsbill.tech`)** ทั้งฝั่ง **Website** และ **Mobile App (Flutter)** พร้อมตารางบัญชีผู้ใช้งานและสิทธิ์การเข้าถึงตามบทบาท (RBAC)

---

## 1. ช่องทางการเข้าใช้งานระบบ (URLs)

| ระบบ | URL / ช่องทาง | รายละเอียด |
| :--- | :--- | :--- |
| **Web Application (อบต. / เจ้าหน้าที่ / ลูกบ้าน)** | https://app.wsbill.tech | ระบบบริหารจัดการค่าน้ำประปา, รับชำระเงิน, ออกรายงาน Excel, แจ้งเหตุขัดข้อง, LINE LIFF |
| **Backend API** | https://api.wsbill.tech | Go REST API + Auth BFF + Offline Sync (`GET /healthz` สำหรับตรวจสถานะ) |
| **Auth / Keycloak Admin Console** | https://auth.wsbill.tech | จัดการผู้ใช้งาน, รหัสผ่าน, Role และ `org_id` (Realm: `water-smart-bill`) |
| **Mobile App (Android — Field Reader)** | Firebase App Distribution (กลุ่ม `qa`) | แอปจดมิเตอร์ภาคสนาม (Native Login + PIN 6 หลัก + ออฟไลน์ + OCR ลบรูปทันที + พิมพ์ Bluetooth) |

---

## 2. ตารางบัญชีผู้ใช้งานและสิทธิ์ (RBAC)

> [!IMPORTANT]
> เพื่อความปลอดภัย (`evidence-hygiene`) ระบบ **Production (`wsbill.tech`)** ไม่ได้ฝังรหัสผ่านตายตัวไว้ในโค้ด — รหัสผ่านของทั้ง 4 บัญชีบน Production คือค่า `SEED_USER_PASSWORD` ที่ผู้ดูแลตั้งไว้ตอนรัน `deploy/scripts/seed-prod-users-and-demo.sh` (หรือเปลี่ยนเองได้ใน Keycloak Admin Console)

| บทบาท (Role) | ชื่อแสดงผล | Username | Password *(Production)* | Password *(Local/Demo)* | `org_id` | ช่องทางหลัก | เมนู/สิทธิ์ที่เข้าถึงได้ |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- | :--- |
| **`admin`** | ผู้ดูแลระบบ อบต.ห้องแซง | `admin_hsg` | `<SEED_USER_PASSWORD>` | `water1234` | `1` | Website (`app.wsbill.tech`) | เข้าถึงได้ทุกเมนู (1–8): ข้อมูล อบต., อัตราค่าน้ำ & มิเตอร์, จดมิเตอร์, การเงิน, LIFF, แจ้งเตือนหนี้, รายงาน Excel, แจ้งเหตุขัดข้อง |
| **`tabwater_staff`** | สมชาย การประปา | `somchai_staff` | `<SEED_USER_PASSWORD>` | `water1234` | `1` | **Mobile App** & Website | **Mobile:** จดมิเตอร์, OCR, พิมพ์บิล Bluetooth, ซิงค์ออฟไลน์<br>**Web:** 3. จดมิเตอร์, 6. แจ้งเตือนหนี้ & ตัด/เปิดมิเตอร์, 8. แจ้งเหตุขัดข้อง *(ไม่เห็นหน้าตั้งค่าอัตราค่าน้ำ)* |
| **`finance_staff`** | นารี การเงิน | `finance_naree` | `<SEED_USER_PASSWORD>` | `water1234` | `1` | Website (`app.wsbill.tech`) | 4. การเงิน & รับชำระ (เคาน์เตอร์/ใบเสร็จ), 7. รายงานการรับชำระ (Excel) |
| **`user`** | สมหมาย ใจดี | `resident_sommai` | `<SEED_USER_PASSWORD>` | `water1234` | `1` | Website / LINE LIFF | 5. LINE LIFF ลูกบ้าน (ตรวจสอบยอดค่าน้ำ, ประวัติการชำระ, แจ้งเหตุท่อแตก) |

---

## 3. วิธีเข้าใช้งานผ่าน Website (`https://app.wsbill.tech`)

1. เปิดเบราว์เซอร์ (Chrome / Edge / Safari) ไปที่ **https://app.wsbill.tech**
2. กรอก **Username** และ **Password** ตามตารางด้านบน แล้วกด **เข้าสู่ระบบ**
3. ระบบจะแสดงเมนูฝั่งซ้ายตามสิทธิ์ (Role) ของบัญชีนั้นโดยอัตโนมัติ
4. เมื่อใช้งานเสร็จ กดปุ่ม **ออกจากระบบ** มุมซ้ายล่าง (ระบบจะเพิกถอน JWT ทันทีผ่าน Redis Blacklist)

---

## 4. วิธีเข้าใช้งานผ่าน Mobile App (Flutter Android)

### การติดตั้งแอป
- **ผ่าน Firebase App Distribution:** เปิดอีเมลเชิญจาก Firebase (กลุ่ม `qa`) บนมือถือ Android → ดาวน์โหลดและติดตั้งไฟล์ APK ชื่อ **`Water Smart Bill`** (`th.go.watersmartbill.app`)
  - *หมายเหตุสำหรับ Xiaomi / MIUI:* หากกด `Open` ใน App Tester ไม่ได้ ให้เปิดลิงก์ดาวน์โหลดผ่าน Chrome แล้วติดตั้งไฟล์ `.apk` จากโฟลเดอร์ Downloads โดยตรง

### ขั้นตอนเข้าสู่ระบบและใช้งาน
1. เปิดแอป **Water Smart Bill** → หน้า **เข้าสู่ระบบเจ้าหน้าที่** (Native Login)
2. กรอก **`somchai_staff`** และรหัสผ่าน → กด **เข้าสู่ระบบ**
   - *ระบบบังคับ **1 บัญชี = 1 เครื่อง (Single-Device Session)**: หากนำบัญชีเดียวกันไป login เครื่องอื่น เครื่องเดิมจะถูกออกจากระบบอัตโนมัติ*
3. **ตั้งรหัส PIN 6 หลัก** (กรอก 2 รอบเพื่อยืนยัน) — ใช้ปลดล็อกแอปอย่างรวดเร็วในภาคสนามแม้ไม่มีอินเทอร์เน็ต
4. ระบบจะดาวน์โหลดรายการมิเตอร์และสายจดทั้งหมดเก็บไว้ในเครื่องอัตโนมัติ (รองรับ ETag `304 Not Modified` ประหยัดเน็ต)
5. **จดมิเตอร์ + สแกน OCR:**
   - เลือกบ้าน → กดสแกนเลขมิเตอร์ด้วยกล้อง (รูปถ่ายใช้เฉพาะตอน OCR บนเครื่องและ **ถูกลบทิ้งทันทีหลังอ่านค่าเสร็จ** ไม่เก็บรูปไว้ในเครื่องหรือเซิร์ฟเวอร์)
   - กด **บันทึก & พิมพ์** เพื่อออกใบแจ้งหนี้ผ่านเครื่องพิมพ์ Bluetooth และซิงค์ขึ้นเซิร์ฟเวอร์อัตโนมัติเมื่อมีสัญญาณ

---

## 5. การจัดการผู้ใช้งานเพิ่มเติม (Keycloak Admin)

1. เปิด **https://auth.wsbill.tech** → เข้าสู่ระบบด้วย `KEYCLOAK_ADMIN` / `KEYCLOAK_ADMIN_PASSWORD` (ดูได้จาก `/opt/water-smart-bill/deploy/.env.prod` บน VPS)
2. เลือก Realm ด้านซ้ายบนเป็น **`water-smart-bill`**
3. ไปที่ **Users → Create new user** และอย่าลืมตั้งค่าให้ครบ 3 จุด:
   - **Credentials:** ตั้งรหัสผ่าน (`Temporary = Off`)
   - **Role mapping:** กำหนดบทบาท (`admin`, `tabwater_staff`, `finance_staff`, หรือ `user`)
   - **Attributes:** เพิ่ม Key = `org_id`, Value = `1` *(จำเป็นสำหรับ Multi-Tenant RLS)*
