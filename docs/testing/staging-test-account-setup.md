# คู่มือตั้งค่าบัญชี Automated Test บน Staging (Keycloak + Database + `/opt` JSON)

เอกสารนี้อธิบายการเตรียมบัญชีทดสอบอัตโนมัติเฉพาะสำหรับสภาพแวดล้อม **`staging`** เพื่อให้ Post-Deployment Smoke Test และ Playwright E2E ทำงานได้ครบทุก Role โดยไม่กระทบผู้ใช้งานจริง

---

## 1. รายชื่อบัญชีทดสอบอัตโนมัติ (ครบทั้ง 5 Roles)

ทุกบัญชีอยู่ใน Realm `water-smart-bill` (`https://staging.auth.wsbill.tech`) และผูกกับ `org_id = 1`:

| Role | Username | Email | ใช้ทดสอบใน |
| :--- | :--- | :--- | :--- |
| `super_admin` | `qa_automate_super_admin` | `qa_automate_super_admin@staging.wsbill.tech` | Multi-org / Super Admin checks |
| `admin` | `qa_automate_admin` | `qa_automate_admin@staging.wsbill.tech` | Smoke Test, Master Data, Tariffs, Full E2E |
| `tabwater_staff` | `qa_automate_tabwater_staff` | `qa_automate_tabwater_staff@staging.wsbill.tech` | Field Meter Reader, Offline Sync, Mobile E2E |
| `finance_staff` | `qa_automate_finance_staff` | `qa_automate_finance_staff@staging.wsbill.tech` | Finance & Cashier Desk, RBAC isolation |
| `user` | `qa_automate_user` | `qa_automate_user@staging.wsbill.tech` | LINE LIFF Resident Portal, RBAC isolation |

---

## 2. วิธีรันสร้างบัญชีและไฟล์ JSON บน Staging Server (`/opt`)

รันสคริปต์ [seed-staging-qa-accounts.sh](../../deploy/scripts/seed-staging-qa-accounts.sh) บน Staging VPS (เช่น `/opt/water-smart-bill`):

```bash
cd /opt/water-smart-bill
QA_AUTOMATE_PASSWORD='<staging-qa-password>' bash deploy/scripts/seed-staging-qa-accounts.sh
```

สิ่งที่สคริปต์ทำโดยอัตโนมัติ (Idempotent):
1. **Keycloak Staging:**
   - หากยังไม่มี user → สร้างใหม่พร้อมกำหนดรหัสผ่านถาวร (`temporary: false`), `emailVerified: true`, `attributes.org_id = ["1"]` และผูก realm role
   - หากมี user อยู่แล้ว → ทดลอง login ก่อน; **ถ้า login ด้วย `QA_AUTOMATE_PASSWORD` ไม่ผ่าน จะทำการ patch/reset password แล้ว retry login ทันที**
2. **Staging PostgreSQL (`users` table):**
   - ใช้ `INSERT INTO users (...) ... ON CONFLICT (username) DO NOTHING`
   - **หากยังไม่มี account ใน database จะเพิ่มให้ แต่ถ้ามีอยู่แล้วจะไม่เพิ่มซ้ำและไม่เขียนทับ**
3. **JSON Manifest บน Server:**
   - เขียนไฟล์ไว้ที่ `/opt/water-smart-bill/qa-staging-accounts.json` พร้อมกำหนดสิทธิ์ `chmod 600`

### ตัวอย่างโครงสร้าง `/opt/water-smart-bill/qa-staging-accounts.json`

```json
{
  "environment": "staging",
  "api_base_url": "https://staging.api.wsbill.tech",
  "web_base_url": "https://staging.wsbill.tech",
  "keycloak_url": "https://staging.auth.wsbill.tech",
  "realm": "water-smart-bill",
  "org_id": 1,
  "accounts": {
    "super_admin": { "username": "qa_automate_super_admin", "password": "<redacted>", "role": "super_admin", "org_id": 1 },
    "admin": { "username": "qa_automate_admin", "password": "<redacted>", "role": "admin", "org_id": 1 },
    "tabwater_staff": { "username": "qa_automate_tabwater_staff", "password": "<redacted>", "role": "tabwater_staff", "org_id": 1 },
    "finance_staff": { "username": "qa_automate_finance_staff", "password": "<redacted>", "role": "finance_staff", "org_id": 1 },
    "user": { "username": "qa_automate_user", "password": "<redacted>", "role": "user", "org_id": 1 }
  }
}
```

---

## 3. การตั้งค่า GitHub Environment `staging` Secrets

ไปที่ **GitHub Repository → Settings → Environments → `staging` → Environment secrets** และตั้งค่าดังนี้:

| Secret Name | จำเป็น | คำอธิบาย |
| :--- | :---: | :--- |
| `STAGING_TEST_PASSWORD` | จำเป็น | รหัสผ่านกลางของบัญชี `qa_automate_<role>` บน Staging |
| `STAGING_TEST_USERNAME` | ไม่บังคับ | ค่าเริ่มต้นคือ `qa_automate_admin` |
| `KEYCLOAK_ADMIN` | แนะนำ | ใช้สำหรับ auto-patch password เมื่อ login ด้วย secret ไม่ผ่าน |
| `KEYCLOAK_ADMIN_PASSWORD` | แนะนำ | รหัสผ่าน Keycloak Admin ของ Staging สำหรับ auto-patch |
| `SLACK_WEBHOOK_URL` | จำเป็น | Webhook หลักสำหรับแจ้งผล Post-Deploy Smoke Test |
| `SLACK_ALERT_WEBHOOK_URL` | ไม่บังคับ | Webhook ช่อง alert กรณี Smoke Test / E2E ล้มเหลว |

---

## 4. กฎความปลอดภัย (`evidence-hygiene`)

- **ห้าม** commit รหัสผ่านจริง, JWT token, หรือไฟล์ `qa-staging-accounts.json` ลงใน Git repository
- **ห้าม** รัน `seed-staging-qa-accounts.sh` บนสภาพแวดล้อม `prod` (สคริปต์มีตัวล็อกป้องกันไว้แล้ว)
- ไฟล์ `/opt/water-smart-bill/qa-staging-accounts.json` บน server ต้องมีสิทธิ์ `600` เท่านั้น
- ควรหมุนเวียนรหัสผ่านและอัปเดตทั้ง Staging VPS และ GitHub Secret `STAGING_TEST_PASSWORD` ทุกไตรมาส
