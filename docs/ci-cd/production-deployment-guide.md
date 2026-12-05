# Production Deployment Guide — `wsbill.tech`

คู่มือการขึ้นระบบ **Water Smart Bill** แบบครบวงจรทั้ง **CI/CD (GitHub Actions)** และ **Bash Script**

| Component | URL | Hosting | Deploy Trigger |
| :--- | :--- | :--- | :--- |
| **Web (React)** | `https://app.wsbill.tech` | Firebase Hosting (`water-smart-bill`) | `.github/workflows/deploy-web.yml` หรือ `./deploy/scripts/deploy-web.sh` |
| **Backend API (Go)** | `https://api.wsbill.tech` | Hostinger VPS (`76.13.220.230`) + Caddy Auto-SSL | `.github/workflows/deploy-backend.yml` (GHCR) หรือ `./deploy/scripts/deploy-vps.sh` |
| **Auth (Keycloak 26)** | `https://auth.wsbill.tech` | Hostinger VPS (`76.13.220.230`) + Caddy Auto-SSL | `deploy/docker-compose.prod.yml` |
| **Database** | Supabase (`ap-southeast-1`) | Supabase PostgreSQL (Session Pooler `:5432`) | Go auto-migrations + RLS on boot |
| **Mobile App (Flutter)** | Firebase App Distribution | Firebase (`water-smart-bill`) | `.github/workflows/mobile-release.yml` หรือ `./mobile-flutter/scripts/release.sh -e prod -p android` |

---

## 1. ตั้งค่าครั้งแรกบน Supabase (ครั้งเดียว)

1. สร้าง Project บน Supabase เลือก Region **Singapore (`ap-southeast-1`)**
2. เปิด **SQL Editor** แล้วรัน 1 คำสั่งเพื่อแยก schema ให้ Keycloak:
   ```sql
   CREATE SCHEMA IF NOT EXISTS keycloak;
   ```
3. กด **Connect → Connection String → Method: Session pooler (พอร์ต `5432`)** แล้วคัดลอก URI ไว้ใส่ใน `deploy/.env.prod` บน VPS *(ห้ามใช้ Transaction pooler พอร์ต 6543)*

---

## 2. ตั้งค่าครั้งแรกบน Hostinger VPS (`76.13.220.230`)

1. SSH เข้า VPS แล้วรันสคริปต์ติดตั้ง Docker + UFW Firewall (เปิดเฉพาะพอร์ต `22`, `80`, `443`):
   ```bash
   ssh root@76.13.220.230
   curl -fsSL https://raw.githubusercontent.com/Pobx/water-smart-bill/main/deploy/scripts/vps-init.sh | bash
   ```
2. แก้ไขไฟล์ความลับบน VPS (ห้าม commit ลง Git):
   ```bash
   nano /opt/water-smart-bill/deploy/.env.prod
   chmod 600 /opt/water-smart-bill/deploy/.env.prod
   ```
   เติมค่า `SUPABASE_DATABASE_URL`, `KEYCLOAK_DB_URL`, `KEYCLOAK_DB_USERNAME`, `KEYCLOAK_DB_PASSWORD`, และตั้ง `KEYCLOAK_ADMIN_PASSWORD` ที่เดายาก
3. Login GHCR บน VPS (ทำครั้งเดียว หาก package เป็น Private):
   - สร้าง GitHub Personal Access Token (Classic) สิทธิ์ `read:packages`
   - รันบน VPS:
     ```bash
     echo '<GITHUB_PAT_READ_PACKAGES>' | docker login ghcr.io -u Pobx --password-stdin
     ```
4. สร้าง SSH Key สำหรับให้ GitHub Actions deploy เข้า VPS:
   ```bash
   ssh-keygen -t ed25519 -C "github-actions-deploy" -f ~/.ssh/github_deploy -N ""
   cat ~/.ssh/github_deploy.pub >> ~/.ssh/authorized_keys
   cat ~/.ssh/github_deploy   # คัดลอก private key นี้ไปใส่ใน GitHub Secret: VPS_SSH_KEY
   ```

---

## 3. ตั้งค่า GitHub Secrets (`Settings → Environments → prod`)

| Secret Name | ใช้กับ Workflow | ค่าที่ต้องใส่ |
| :--- | :--- | :--- |
| `VPS_HOST` | `deploy-backend.yml` | `76.13.220.230` |
| `VPS_USER` | `deploy-backend.yml` | `root` (หรือ deploy user) |
| `VPS_SSH_KEY` | `deploy-backend.yml` | เนื้อหา Private SSH Key (`~/.ssh/github_deploy`) |
| `FIREBASE_SERVICE_ACCOUNT` | `deploy-web.yml` | JSON ของ Firebase Service Account ที่มีสิทธิ์ Hosting Admin |
| `FIREBASE_ANDROID_APP_ID_PROD` | `mobile-release.yml` | Android App ID จาก Firebase Console |
| `FIREBASE_SA_JSON_BASE64` | `mobile-release.yml` | Base64 ของ Service Account JSON (App Distribution Admin) |
| `ANDROID_KEYSTORE_BASE64` | `mobile-release.yml` | Base64 ของ `upload-keystore.jks` |
| `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_PASSWORD` / `ANDROID_KEY_ALIAS` | `mobile-release.yml` | รหัสผ่านและ alias ของ Android release keystore |

---

## 4. วิธี Deploy & Rollback (ทั้ง CI/CD และ Bash Script)

### Backend → Hostinger VPS
- **ผ่าน CI/CD:** push เข้า `main` (เมื่อแก้ `backend-go/**` หรือ `deploy/**`) หรือกดรันใน GitHub Actions → **Deploy Backend to Hostinger VPS (GHCR)**
- **ผ่าน Bash Script จากเครื่องเรา:**
  ```bash
  VPS_HOST=76.13.220.230 VPS_USER=root ./deploy/scripts/deploy-vps.sh
  ```
- **Rollback กลับเวอร์ชันเก่า (ระบุ tag SHA):**
  ```bash
  VPS_HOST=76.13.220.230 VPS_USER=root ./deploy/scripts/deploy-vps.sh --rollback sha-abc1234
  ```

### Web → Firebase Hosting (`https://app.wsbill.tech`)
- **ผ่าน CI/CD:** push เข้า `main` (เมื่อแก้ `frontend-react/**`) หรือกดรัน **Deploy Web to Firebase Hosting**
- **ผ่าน Bash Script จากเครื่องเรา:**
  ```bash
  firebase login   # ทำครั้งแรกครั้งเดียว
  ./deploy/scripts/deploy-web.sh
  ```

### Mobile App → Firebase App Distribution
- **ผ่าน CI/CD:** กดรัน **Mobile Release (Firebase App Distribution)** เลือก `env: prod`, `platform: android` หรือ push tag `qa-v1.0.0`
- **ผ่าน Bash Script จากเครื่องเรา:**
  ```bash
  ./mobile-flutter/scripts/release.sh -e prod -p android -g qa --no-slack
  ```

---

## 5. ตรวจเช็คหลังขึ้น Server (Post-Deploy Verification)

```bash
curl -fsS https://api.wsbill.tech/healthz
curl -fsS https://auth.wsbill.tech/realms/water-smart-bill/.well-known/openid-configuration | jq '.issuer'
curl -fsS -I https://app.wsbill.tech | head -n 5
```

1. เข้า `https://auth.wsbill.tech` ด้วย `KEYCLOAK_ADMIN` → สร้างบัญชีเจ้าหน้าที่จริงพร้อม Attribute `org_id = 1` และ Role (`admin`, `tabwater_staff`, `finance_staff`)
2. ตรวจสอบว่า `https://api.wsbill.tech/swagger/index.html` คืน **404** (ปิด Swagger บน Production แล้ว)
3. กลับมาดำเนินการตามแผน [2026-12-05-post-deploy-test-automation-gaps.md](../superpowers/plans/2026-12-05-post-deploy-test-automation-gaps.md) เพื่อเปิด Automated CI + Postgres RLS + Flutter E2E
