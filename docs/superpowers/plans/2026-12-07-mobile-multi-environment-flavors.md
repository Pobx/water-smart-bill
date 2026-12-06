# Implementation Plan: Mobile Multi-Environment Flavors (`local` / `staging` / `prod`)

> **Date:** 2026-12-07 (Planned on 2026-12-06)  
> **Scope:** `mobile-flutter/` (Android Gradle Flavors, iOS Schemes, Fastlane, Firebase App Distribution, GitHub Actions)  
> **Related Docs:** `docs/superpowers/plans/2026-12-06-redis-hardening-and-staging-prod-isolation.md`, `docs/ci-cd/flutter-firebase-distribution.md`

---

## 1. สถานะปัจจุบัน (As of 2026-12-06)

- **Backend (VPS) & Web (Firebase Multi-Site):** แยก `staging` และ `prod` สมบูรณ์แล้ว
  - Staging: `https://staging.wsbill.tech` → `https://staging.api.wsbill.tech` / `https://staging.auth.wsbill.tech`
  - Prod: `https://app.wsbill.tech` → `https://api.wsbill.tech` / `https://auth.wsbill.tech`
- **Mobile App (`mobile-flutter`):**
  - ปรับ default ทั้งหมดให้เชื่อมต่อที่ **`staging`** แล้ว (`AppConfig`, `mobile-flutter/app/env/staging.json`, `scripts/release.sh`, `scripts/install_device.sh`, `build-mobile-release.sh`, `.github/workflows/mobile-release.yml`)
  - **ข้อจำกัดชั่วคราว:** ปัจจุบัน Gradle มีเพียง 2 flavors (`prod` และ `local`) ดังนั้น build ของ `staging` ยังต้องยืม `--flavor prod` (`applicationId = th.go.watersmartbill.app`) และ `FIREBASE_ANDROID_APP_ID_PROD` ร่วมกับ Production อยู่ → **ยังไม่สามารถติดตั้งแอป Staging และ Production คู่กันบนมือถือเครื่องเดียวกันได้**

---

## 2. เป้าหมาย (Target Multi-Environment Matrix)

แยก Mobile App ออกเป็น **3 Environments / Flavors เต็มรูปแบบ** เพื่อให้ QA/ทีมงานติดตั้ง `WSB Staging` และ `Water Smart Bill` (Prod) พร้อมกันบนเครื่องเดียวได้ และแยกช่องทางแจกแอปบน Firebase App Distribution ออกจากกันอย่างชัดเจน:

| Property | `local` | `staging` (เพิ่มใหม่) | `prod` |
| :--- | :--- | :--- | :--- |
| **Gradle Flavor / iOS Scheme** | `local` | `staging` | `prod` |
| **Android `applicationId`** | `th.go.watersmartbill.app.local` | `th.go.watersmartbill.app.staging` | `th.go.watersmartbill.app` |
| **iOS `Bundle ID`** | `th.go.watersmartbill.app.local` | `th.go.watersmartbill.app.staging` | `th.go.watersmartbill.app` |
| **App Display Name** | `WSB Local` | `WSB Staging` | `Water Smart Bill` |
| **OIDC Redirect Scheme** | `th.go.watersmartbill.local` | `th.go.watersmartbill.staging` | `th.go.watersmartbill` |
| **API Base URL** | `http://10.0.2.2:8080` / `localhost:8080` | `https://staging.api.wsbill.tech` | `https://api.wsbill.tech` |
| **Keycloak Issuer** | `http://10.0.2.2:8081/realms/water-smart-bill` | `https://staging.auth.wsbill.tech/realms/water-smart-bill` | `https://auth.wsbill.tech/realms/water-smart-bill` |
| **`APP_ENV` / Footer** | `local` → `v1.1.1(env: local)` | `staging` → `v1.1.1(env: staging)` | `prod` → `v1.1.1` |
| **Cleartext HTTP** | Allowed (LAN/USB) | **Blocked (HTTPS only)** | **Blocked (HTTPS only)** |
| **`DEV_DEMO_TOKEN`** | Optional (local only) | **Forbidden (`""`)** | **Forbidden (`""`)** |
| **Firebase Android App ID Secret** | `FIREBASE_ANDROID_APP_ID_LOCAL` | `FIREBASE_ANDROID_APP_ID_STAGING` | `FIREBASE_ANDROID_APP_ID_PROD` |
| **Firebase iOS App ID Secret** | `FIREBASE_IOS_APP_ID_LOCAL` | `FIREBASE_IOS_APP_ID_STAGING` | `FIREBASE_IOS_APP_ID_PROD` |

---

## 3. Phase 0: Manual Prerequisites (สิ่งที่ต้องเตรียมใน Console / GitHub)

- [ ] **Firebase Console (`water-smart-bill`):**
  1. ไปที่ **Project Settings → General → Your apps → Add app (Android)**
  2. กรอก Android package name: `th.go.watersmartbill.app.staging`, App nickname: `WSB Staging (Android)`
  3. คัดลอก **App ID** (`1:...:android:...`) ไปเก็บเป็น GitHub Secret ชื่อ `FIREBASE_ANDROID_APP_ID_STAGING`
  4. ดาวน์โหลด `google-services.json` (ห้าม commit ลง git — วางไว้ที่ `mobile-flutter/app/android/app/src/staging/google-services.json` สำหรับ local build และเก็บแบบ base64 ใน GitHub Secret ถ้าต้องใช้ใน CI)
  5. *(ถ้าทำ iOS ด้วย)* เพิ่ม iOS App `th.go.watersmartbill.app.staging` และเก็บ App ID ใน `FIREBASE_IOS_APP_ID_STAGING`
- [ ] **GitHub Actions Environments (`staging` vs `prod`):**
  - ตรวจสอบ `vars.STAGING_API_URL`, `vars.STAGING_KEYCLOAK_ISSUER` ใน GitHub Environment `staging`
  - ตรวจสอบ `vars.PROD_API_URL`, `vars.PROD_KEYCLOAK_ISSUER` ใน GitHub Environment `prod`
  - เพิ่ม `FIREBASE_ANDROID_APP_ID_STAGING` (และ `FIREBASE_IOS_APP_ID_STAGING` ถ้าใช้)
- [ ] **Keycloak (`staging.auth.wsbill.tech`):**
  - อัปเดต Client `water-mobile` (และ `deploy/scripts/reconcile-keycloak-prod.sh`) ให้รองรับ Valid Redirect URI `th.go.watersmartbill.staging://*` ควบคู่กับ `th.go.watersmartbill://*`

---

## 4. Implementation Tasks (Bite-Sized Plan)

**Suggested Branch:** `feat/mobile-multi-environment-flavors`

### Phase 1: Android `staging` Product Flavor & Network Security
- [ ] **Task 1.1:** แก้ไข `mobile-flutter/app/android/app/build.gradle.kts`
  - เพิ่ม `create("staging")` ใน `productFlavors`:
    ```kotlin
    create("staging") {
        dimension = "env"
        applicationIdSuffix = ".staging"
        resValue("string", "app_name", "WSB Staging")
        manifestPlaceholders["appAuthRedirectScheme"] = "th.go.watersmartbill.staging"
    }
    ```
  - อัปเดต `local` flavor ให้ใช้ `manifestPlaceholders["appAuthRedirectScheme"] = "th.go.watersmartbill.local"` (ป้องกัน OAuth callback Intent ชนกันเมื่อติดตั้งหลาย flavor บนเครื่องเดียว)
- [ ] **Task 1.2:** สร้าง `mobile-flutter/app/android/app/src/staging/res/xml/network_security_config.xml`
  - บังคับ `cleartextTrafficPermitted="false"` เช่นเดียวกับ `prod`
- [ ] **Task 1.3 (Optional):** เพิ่ม Staging launcher icon (ติดป้าย `STG` บนไอคอน) ใน `mobile-flutter/app/android/app/src/staging/res/mipmap-*/` เพื่อให้แยกแอปบนหน้าจอมือถือได้ทันที

### Phase 2: Flutter `AppConfig` & Dart-Define Files
- [ ] **Task 2.1 (TDD):** เพิ่ม unit test ใน `mobile-flutter/app/test/core/config/app_config_test.dart` สำหรับ `oidcRedirectScheme` (และคง default เป็น `staging`)
- [ ] **Task 2.2:** อัปเดต `mobile-flutter/app/lib/core/config/app_config.dart` และ `keycloak_auth_repository.dart`
  - เพิ่ม `OIDC_REDIRECT_SCHEME` (default `'th.go.watersmartbill.staging'` หรือตาม env) เพื่อให้ OIDC PKCE callback ตรงกับ `manifestPlaceholders["appAuthRedirectScheme"]` ของแต่ละ flavor
- [ ] **Task 2.3:** อัปเดตไฟล์ `mobile-flutter/app/env/*.json`
  - `staging.json` → `APP_ENV: "staging"`, `OIDC_REDIRECT_SCHEME: "th.go.watersmartbill.staging"`
  - `server.example.json` → `APP_ENV: "prod"`, `OIDC_REDIRECT_SCHEME: "th.go.watersmartbill"`
  - `local-emulator.json` / `local-usb.json` → `APP_ENV: "local"`, `OIDC_REDIRECT_SCHEME: "th.go.watersmartbill.local"`

### Phase 3: Fastlane & Local Build / Install Scripts
- [ ] **Task 3.1:** อัปเดต `mobile-flutter/app/android/fastlane/Fastfile`
  - เปลี่ยน validation จาก `%w[local prod]` เป็น `%w[local staging prod]`
  - ใช้ `FIREBASE_ANDROID_APP_ID_STAGING` อัตโนมัติเมื่อ `env == "staging"`
- [ ] **Task 3.2:** อัปเดต `mobile-flutter/app/ios/fastlane/Fastfile`
  - เปลี่ยน validation เป็น `%w[local staging prod]`
  - Map `bundle_id`: `local` → `.local`, `staging` → `.staging`, `prod` → base bundle ID
- [ ] **Task 3.3:** อัปเดต `mobile-flutter/scripts/release.sh`
  - ลบ workaround ที่ rewrite `staging` → `prod` ออก ให้ส่ง `env:staging` เข้า Fastlane ตรงๆ
- [ ] **Task 3.4:** อัปเดต `mobile-flutter/scripts/install_device.sh` และ `build-mobile-release.sh`
  - ใช้ `--flavor staging` และ `PKG="th.go.watersmartbill.app.staging"` เมื่อ target เป็น `staging`
- [ ] **Task 3.5:** อัปเดต `mobile-flutter/.env.example` เพิ่ม `FIREBASE_ANDROID_APP_ID_STAGING` และ `FIREBASE_IOS_APP_ID_STAGING`

### Phase 4: GitHub Actions & Documentation
- [ ] **Task 4.1:** อัปเดต `.github/workflows/mobile-release.yml`
  - ส่ง `FIREBASE_ANDROID_APP_ID_STAGING` และ `FIREBASE_IOS_APP_ID_STAGING` เข้า env
  - แยก `STAGING_API_URL` / `STAGING_KEYCLOAK_ISSUER` ชัดเจนจาก `PROD_API_URL` / `PROD_KEYCLOAK_ISSUER`
- [ ] **Task 4.2:** อัปเดต `docs/ci-cd/flutter-firebase-distribution.md` และเขียน ADR ใหม่ใน `docs/adr/` (ตาม `docs/adr/template.md` + อัปเดต `docs/adr/README.md`)

---

## 5. Verification & Security Checklist (ก่อน Merge พรุ่งนี้)

- [ ] `cd mobile-flutter/app && flutter test` — ผ่าน 100%
- [ ] `bash -n mobile-flutter/scripts/release.sh mobile-flutter/scripts/install_device.sh build-mobile-release.sh` — syntax ผ่านหมด
- [ ] Build ทดสอบทั้ง 3 flavors:
  - `./build-mobile-release.sh staging` → ได้ `app-staging-release.apk` (`th.go.watersmartbill.app.staging`, ชื่อแอป `WSB Staging`)
  - `./build-mobile-release.sh local-usb` → ได้ `app-local-release.apk` (`th.go.watersmartbill.app.local`, ชื่อแอป `WSB Local`)
  - `./build-mobile-release.sh server https://api.wsbill.tech https://auth.wsbill.tech/realms/water-smart-bill` → ได้ `app-prod-release.apk` (`th.go.watersmartbill.app`, ชื่อแอป `Water Smart Bill`)
- [ ] ติดตั้ง `staging` และ `prod` พร้อมกันบนมือถือ Android 1 เครื่องได้โดยไม่ทับกัน
- [ ] Security Gate (`claude-bughunter` / `evidence-hygiene`):
  - ไม่มี `google-services.json`, keystore, หรือ secrets หลุดเข้า git
  - `staging` และ `prod` บังคับ HTTPS (`cleartextTrafficPermitted="false"`) และ `DEV_DEMO_TOKEN == ""`
