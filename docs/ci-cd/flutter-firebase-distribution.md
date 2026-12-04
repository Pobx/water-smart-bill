# Flutter CI/CD → Firebase App Distribution (fastlane + GitHub Actions)

ออกแบบให้ตรงกับโปรเจกต์จริงที่ `mobile-flutter/`
สคริปต์ bash รัน release ได้เอง และ GitHub Actions (optional) เรียกสคริปต์ตัวเดียวกัน

## 0. สภาพโปรเจกต์ปัจจุบัน (ตรวจแล้ว) และผลต่อการออกแบบ

| สิ่งที่พบ | ผลต่อแผน |
|---|---|
| Flutter app อยู่ที่ `mobile-flutter/app` (มี `packages/billing_core`, `thermal_printing` เป็น path package) | ทุกคำสั่ง flutter รันใน `mobile-flutter/app` |
| มี `android/` **แต่ยังไม่มี `ios/`** | Android ใช้ได้เลย ส่วน iOS ต้องรัน `flutter create --platforms=ios .` ก่อน (Phase 2, ดูหัวข้อ 9) |
| Config ผ่าน `--dart-define-from-file=env/*.json` (`API_BASE_URL`, `KEYCLOAK_ISSUER`, `DEV_DEMO_TOKEN`) มี `local-emulator.json`, `local-usb.json`, `server.example.json` | **ใช้กลไกเดิมต่อ** ไม่ต้องคิดใหม่ สคริปต์แค่เลือก/สร้างไฟล์ json |
| `.gitignore` กัน `env/server.json`, `env/*.local.json`, `key.properties`, `*.jks` ไว้แล้ว | ใช้ชื่อไฟล์ให้ตรงรูปแบบนี้ |
| release signing ยังเป็น debug key (`TODO`) | ต้องทำ release signing จาก `key.properties` (หัวข้อ 6) |
| ไม่มี flavor | เพิ่ม Android flavor `local`/`prod` เพื่อ (1) ติดตั้งคู่กันได้ (2) เปิด cleartext HTTP เฉพาะ local |
| Backend = Go (`:8080`) + Keycloak (`:8081`) | build `local` ต้องชี้ทั้ง API และ Keycloak issuer ไปเครื่อง dev/tunnel |

## 1. ภาพรวม

```mermaid
flowchart LR
    Dev["./mobile-flutter/scripts/release.sh"] --> Cfg["เลือก env json (local/prod)"]
    GH["GitHub Actions (tag qa-* / manual)"] --> Cfg
    Cfg --> Notes["release notes (Jira / git log)"]
    Cfg --> FL["fastlane distribute (android / ios)"]
    FL --> Build["flutter build --dart-define-from-file"]
    Build --> FAD["Firebase App Distribution (group qa)"]
    Notes --> FAD
    FAD --> Slack["Slack webhook"]
```

## 2. Local vs Production

| ENV | Config json | Android flavor / appId | หมายเหตุ |
|---|---|---|---|
| `prod` | `env/server.json` (gitignored; CI สร้างจาก secret) | `prod` → `th.go.watersmartbill.app` | HTTPS เท่านั้น, `DEV_DEMO_TOKEN` ต้องว่าง |
| `local` | `env/lan.local.json` (สคริปต์**สร้างให้**) | `local` → `th.go.watersmartbill.app.local` | ชี้ไป dev machine |

> [!IMPORTANT]
> APK ที่แจกผ่าน Firebase ติดตั้งบน **เครื่องจริงของ QA** `localhost` / `10.0.2.2` ใช้ไม่ได้ (`local-emulator.json`/`local-usb.json` ใช้กับ dev เองเท่านั้น)
> โหมด `local` ของสคริปต์ มี 2 ทาง:
> 1. **LAN** (default): หา IP เครื่อง dev → `http://<IP>:8080` และ `http://<IP>:8081/realms/water-smart-bill` (QA ต้องอยู่ Wi-Fi เดียวกัน, backend/Keycloak ต้อง bind `0.0.0.0`)
> 2. **Tunnel**: ตั้ง `LOCAL_API_URL` และ `LOCAL_KEYCLOAK_ISSUER` ใน `.env` เป็น URL ngrok/cloudflared (ใช้ได้จากทุกที่ และเป็น HTTPS)
>
> Keycloak ที่ issuer เป็น `http://` ต้องให้ redirect URI ของ client `water-mobile` ถูกต้อง และ `allowInsecureOidc` ของแอปรองรับอยู่แล้ว

## 3. โครงสร้างไฟล์ที่จะเพิ่ม

```
water-smart-bill/
├── .github/workflows/mobile-release.yml
└── mobile-flutter/
    ├── .env.example                 # ใหม่ (gitignored เมื่อเป็น .env)
    ├── Gemfile
    ├── scripts/{release.sh, release_notes.sh, notify_slack.sh}
    └── app/
        ├── env/{lan.local.json (generated), server.json}
        ├── android/{key.properties, fastlane/{Fastfile,Appfile}}
        └── ios/fastlane/{Fastfile,Appfile}      # Phase 2
```

`.gitignore` เพิ่ม: `mobile-flutter/.env`, `mobile-flutter/app/build/release-notes.txt`, `mobile-flutter/firebase-sa.json`, `*.p8`
(`.env` / `.env.*` ครอบคลุมอยู่แล้ว, `.env.example` ถูกยกเว้น)

## 4. `mobile-flutter/.env.example`

```bash
APP_NAME="Water Smart Bill"
FIREBASE_TESTER_GROUPS="qa"                      # คั่น comma

# Firebase
FIREBASE_ANDROID_APP_ID_PROD=""                  # 1:123:android:abc
FIREBASE_ANDROID_APP_ID_LOCAL=""                 # แยก app ต่อ flavor (appId ต่างกัน จึงต้องแยก)
FIREBASE_IOS_APP_ID_PROD=""
FIREBASE_IOS_APP_ID_LOCAL=""
GOOGLE_APPLICATION_CREDENTIALS="./firebase-sa.json"   # service account: Firebase App Distribution Admin

# Local build target
LOCAL_API_URL=""                                 # ว่าง = auto LAN IP
LOCAL_KEYCLOAK_ISSUER=""
LOCAL_API_PORT="8080"
LOCAL_KEYCLOAK_PORT="8081"
LOCAL_DEMO_TOKEN=""                              # optional (local เท่านั้น)

# Android signing → สคริปต์เขียน android/key.properties ให้ใน CI; local ใช้ไฟล์เอง
ANDROID_KEYSTORE_PATH="./app/android/app/upload-keystore.jks"
ANDROID_KEYSTORE_PASSWORD=""
ANDROID_KEY_ALIAS=""
ANDROID_KEY_PASSWORD=""

# iOS (Phase 2)
APPLE_TEAM_ID=""
IOS_BUNDLE_ID="th.go.watersmartbill.app"
ASC_KEY_ID=""
ASC_ISSUER_ID=""
ASC_KEY_PATH="./AuthKey.p8"
MATCH_GIT_URL=""
MATCH_PASSWORD=""

# Jira (optional)
JIRA_BASE_URL=""
JIRA_EMAIL=""
JIRA_API_TOKEN=""
JIRA_PROJECT_KEY=""

# Slack
SLACK_WEBHOOK_URL=""
```

## 5. Scripts (`mobile-flutter/scripts/`)

### `release.sh`

```bash
#!/usr/bin/env bash
# Usage: ./scripts/release.sh -e <local|prod> -p <android|ios|both> [-n "note"] [-g groups] [--no-slack]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"          # mobile-flutter/
APP="$ROOT/app"
cd "$ROOT"

ENVIRONMENT="prod"; PLATFORM="android"; EXTRA_NOTE=""; SLACK=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    -e) ENVIRONMENT="$2"; shift 2;;
    -p) PLATFORM="$2"; shift 2;;
    -n) EXTRA_NOTE="$2"; shift 2;;
    -g) FIREBASE_TESTER_GROUPS="$2"; shift 2;;
    --no-slack) SLACK=0; shift;;
    *) echo "Unknown arg $1"; exit 1;;
  esac
done
[[ -f .env ]] && { set -a; source .env; set +a; }
[[ "$ENVIRONMENT" =~ ^(local|prod)$ ]]        || { echo "ENV must be local|prod"; exit 1; }
[[ "$PLATFORM" =~ ^(android|ios|both)$ ]]     || { echo "PLATFORM must be android|ios|both"; exit 1; }
command -v jq >/dev/null || { echo "ต้องติดตั้ง jq (brew install jq)"; exit 1; }

# ---- เลือก/สร้าง dart-define file ----
if [[ "$ENVIRONMENT" == "prod" ]]; then
  DEFINE_FILE="$APP/env/server.json"
  [[ -f "$DEFINE_FILE" ]] || { echo "ไม่พบ $DEFINE_FILE (copy จาก server.example.json)"; exit 1; }
  jq -e '.API_BASE_URL|startswith("https://")' "$DEFINE_FILE" >/dev/null || { echo "prod ต้องเป็น https"; exit 1; }
  jq -e '(.DEV_DEMO_TOKEN // "")==""' "$DEFINE_FILE" >/dev/null || { echo "prod ห้ามมี DEV_DEMO_TOKEN"; exit 1; }
  if [[ -z "${CI:-}" ]]; then read -r -p "Release PROD build? (y/N) " a; [[ "$a" == "y" ]] || exit 1; fi
else
  if [[ -n "${LOCAL_API_URL:-}" ]]; then
    API="$LOCAL_API_URL"; KC="${LOCAL_KEYCLOAK_ISSUER:?ตั้ง LOCAL_KEYCLOAK_ISSUER คู่กับ LOCAL_API_URL}"
  else
    IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}')
    [[ -n "$IP" ]] || { echo "หา LAN IP ไม่เจอ ตั้ง LOCAL_API_URL"; exit 1; }
    API="http://$IP:${LOCAL_API_PORT:-8080}"
    KC="http://$IP:${LOCAL_KEYCLOAK_PORT:-8081}/realms/water-smart-bill"
  fi
  DEFINE_FILE="$APP/env/lan.local.json"
  jq -n --arg a "$API" --arg k "$KC" --arg t "${LOCAL_DEMO_TOKEN:-}" \
    '{API_BASE_URL:$a, KEYCLOAK_ISSUER:$k, DEV_DEMO_TOKEN:$t}' > "$DEFINE_FILE"
fi
export DEFINE_FILE ENVIRONMENT
export API_BASE_URL_DISPLAY="$(jq -r .API_BASE_URL "$DEFINE_FILE")"
echo "▶ ENV=$ENVIRONMENT  API=$API_BASE_URL_DISPLAY  PLATFORM=$PLATFORM"

# ---- version / notes ----
mkdir -p "$APP/build"
export BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
export GIT_SHA="$(git rev-parse --short HEAD)"
export GIT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
export FIREBASE_TESTER_GROUPS="${FIREBASE_TESTER_GROUPS:-qa}"
EXTRA_NOTE="$EXTRA_NOTE" ./scripts/release_notes.sh > "$APP/build/release-notes.txt"
export RELEASE_NOTES_FILE="$APP/build/release-notes.txt"
cat "$RELEASE_NOTES_FILE"

( cd "$APP" && flutter pub get )

FAILED=0
if [[ "$PLATFORM" =~ ^(android|both)$ ]]; then ( cd "$APP/android" && bundle exec fastlane distribute env:"$ENVIRONMENT" ) || FAILED=1; fi
if [[ "$PLATFORM" =~ ^(ios|both)$ ]];     then ( cd "$APP/ios"     && bundle exec fastlane distribute env:"$ENVIRONMENT" ) || FAILED=1; fi

[[ $SLACK -eq 1 ]] && STATUS=$([[ $FAILED -eq 0 ]] && echo success || echo failure) ./scripts/notify_slack.sh || true
exit $FAILED
```

### `release_notes.sh`

Jira card → ดึง key (เช่น `WSB-123`) จากชื่อ branch + commit messages ตั้งแต่ tag `qa-*` ล่าสุด แล้วเรียก Jira API (ไม่มี credential จะข้าม) + รวม git log

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

LAST_TAG=$(git describe --tags --abbrev=0 --match "qa-*" 2>/dev/null || true)
RANGE="${LAST_TAG:+$LAST_TAG..HEAD}"; RANGE="${RANGE:-HEAD~10..HEAD}"
COMMITS=$(git log "$RANGE" --no-merges --pretty='• %s (%an)' -- . ../backend-go 2>/dev/null | head -30)

echo "📱 ${APP_NAME:-App} #${BUILD_NUMBER:-?} [${ENVIRONMENT:-?}]"
echo "branch: ${GIT_BRANCH:-?}  sha: ${GIT_SHA:-?}"
echo "api: ${API_BASE_URL_DISPLAY:-?}"
[[ -n "${EXTRA_NOTE:-}" ]] && echo "note: $EXTRA_NOTE"
echo

if [[ -n "${JIRA_PROJECT_KEY:-}" && -n "${JIRA_API_TOKEN:-}" ]]; then
  KEYS=$( (git rev-parse --abbrev-ref HEAD; git log "$RANGE" --pretty=%s%n%b) \
          | grep -oE "${JIRA_PROJECT_KEY}-[0-9]+" | sort -u | head -15 || true)
  if [[ -n "$KEYS" ]]; then
    echo "🎫 Jira cards:"
    for K in $KEYS; do
      RES=$(curl -fsS -u "$JIRA_EMAIL:$JIRA_API_TOKEN" \
        "$JIRA_BASE_URL/rest/api/3/issue/$K?fields=summary,status" 2>/dev/null || true)
      if [[ -n "$RES" ]]; then
        echo "• $K: $(echo "$RES" | jq -r '.fields.summary + " [" + .fields.status.name + "]"')  $JIRA_BASE_URL/browse/$K"
      else echo "• $K"; fi
    done
    echo
  fi
fi
echo "📝 Changes:"
echo "$COMMITS"
```

> `git log -- . ../backend-go` จำกัดเฉพาะ commit ที่แตะ mobile (และ backend) ตัดออก/เพิ่มได้ตามต้องการ

### `notify_slack.sh`

```bash
#!/usr/bin/env bash
set -euo pipefail
[[ -z "${SLACK_WEBHOOK_URL:-}" ]] && { echo "SLACK_WEBHOOK_URL ว่าง ข้าม"; exit 0; }
cd "$(dirname "$0")/.."
ICON=$([[ "${STATUS:-}" == "success" ]] && echo ":white_check_mark:" || echo ":x:")
NOTES=$(head -40 app/build/release-notes.txt 2>/dev/null || true)
RUN_URL="${GITHUB_SERVER_URL:+$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID}"
jq -n --arg t "$ICON *${APP_NAME:-App}* #${BUILD_NUMBER:-?} (${ENVIRONMENT:-?}) → Firebase App Distribution: ${STATUS:-unknown}
\`\`\`$NOTES\`\`\`
${RUN_URL:-}" '{text:$t}' \
| curl -fsS -X POST -H 'Content-type: application/json' --data @- "$SLACK_WEBHOOK_URL" >/dev/null
```

## 6. Android

### 6.1 Release signing (`app/android/app/build.gradle.kts`) — แทน TODO เดิม

```kotlin
import java.util.Properties
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(f.inputStream())
}

android {
    signingConfigs {
        create("release") {
            if (keyProps.isNotEmpty()) {
                storeFile = file(keyProps["storeFile"] as String)
                storePassword = keyProps["storePassword"] as String
                keyAlias = keyProps["keyAlias"] as String
                keyPassword = keyProps["keyPassword"] as String
            }
        }
    }
    flavorDimensions += "env"
    productFlavors {
        create("prod")  { dimension = "env" }
        create("local") { dimension = "env"; applicationIdSuffix = ".local"; resValue("string", "app_name", "WSB Local") }
    }
    buildTypes {
        release {
            signingConfig = if (keyProps.isNotEmpty()) signingConfigs.getByName("release")
                            else signingConfigs.getByName("debug")   // fallback เฉพาะเครื่อง dev
        }
    }
}
```

`key.properties` (gitignored แล้ว): `storeFile=app/upload-keystore.jks`, `storePassword=…`, `keyAlias=…`, `keyPassword=…`
ใน CI ให้ step สร้างไฟล์นี้จาก secrets (ดูหัวข้อ 8)

> แอปใช้ `app_name`? ถ้า manifest ใช้ `android:label` ตายตัว ให้เปลี่ยนเป็น `@string/app_name` และเพิ่ม `res/values/strings.xml` ใน `main`/`prod`

### 6.2 Network Security Config แยกตาม flavor (แทน `usesCleartextTraffic`)

เนื่องจาก `AndroidManifest.xml` ใช้ `android:networkSecurityConfig="@xml/network_security_config"` (ซึ่ง override `usesCleartextTraffic` บน Android 9+) จึงแยกไฟล์ตาม flavor:
- `app/android/app/src/local/res/xml/network_security_config.xml`: `<base-config cleartextTrafficPermitted="true" />` (อนุญาต HTTP ไป LAN IP / localhost)
- `app/android/app/src/prod/res/xml/network_security_config.xml`: `<base-config cleartextTrafficPermitted="false" />` (บังคับ HTTPS เท่านั้น)

### 6.3 `app/android/fastlane/Fastfile`

```ruby
default_platform(:android)

platform :android do
  desc "Build release APK and upload to Firebase App Distribution"
  lane :distribute do |opts|
    env    = opts[:env] || "prod"
    app_id = ENV["FIREBASE_ANDROID_APP_ID_#{env.upcase}"]
    UI.user_error!("FIREBASE_ANDROID_APP_ID_#{env.upcase} ไม่ได้ตั้ง") if app_id.to_s.empty?

    sh("cd .. && cd .. && flutter build apk --release --flavor #{env} " \
       "--build-number=#{ENV['BUILD_NUMBER']} " \
       "--dart-define-from-file=#{ENV['DEFINE_FILE']}")

    firebase_app_distribution(
      app: app_id,
      android_artifact_type: "APK",
      android_artifact_path: File.expand_path("../../build/app/outputs/flutter-apk/app-#{env}-release.apk", __dir__),
      groups: ENV["FIREBASE_TESTER_GROUPS"],
      release_notes_file: ENV["RELEASE_NOTES_FILE"],
      service_credentials_file: ENV["GOOGLE_APPLICATION_CREDENTIALS"]
    )
  end
end
```

(ใช้ APK ง่ายสุดสำหรับ QA; ถ้าต้องการ AAB ให้เปลี่ยนเป็น `flutter build appbundle` + `android_artifact_type: "AAB"` ซึ่งต้อง link Play ก่อน)

### 6.4 `mobile-flutter/Gemfile`

```ruby
source "https://rubygems.org"
gem "fastlane"
gem "fastlane-plugin-firebase_app_distribution"
```

และสร้าง `app/android/fastlane/Pluginfile` (หรือ `app/ios/fastlane/Pluginfile`): `gem 'fastlane-plugin-firebase_app_distribution'` ทั้งสองแพลตฟอร์มต้องมี Gemfile ที่ค้นเจอ — ให้ย้าย/symlink `Gemfile` ไปไว้ใน `app/android` และ `app/ios` หรือรัน `BUNDLE_GEMFILE=../../Gemfile bundle exec fastlane` (สคริปต์ตั้ง `export BUNDLE_GEMFILE="$ROOT/Gemfile"` ได้)

## 7. Firebase / App Distribution setup

1. สร้าง Firebase project เปิด App Distribution
2. เพิ่ม Android app **2 ตัว**: `th.go.watersmartbill.app` (prod) และ `th.go.watersmartbill.app.local` (local) → เก็บ App ID ลง `.env`
3. สร้างกลุ่ม tester `qa` (หรือกลุ่มแยก `qa-local` ถ้าไม่อยากให้ปนกัน)
4. Service account (role *Firebase App Distribution Admin*) → `mobile-flutter/firebase-sa.json`

> ไม่จำเป็นต้องใส่ `google-services.json` เพื่อ distribution (ใช้เฉพาะถ้าแอปใช้ Firebase SDK)

## 8. GitHub Actions — `.github/workflows/mobile-release.yml`

```yaml
name: Mobile Release (Firebase App Distribution)
on:
  workflow_dispatch:
    inputs:
      env:      { type: choice, options: [prod, local], default: prod }
      platform: { type: choice, options: [android, ios, both], default: android }
      note:     { type: string, required: false }
  push:
    tags: ["qa-*"]

jobs:
  release:
    runs-on: ${{ (github.event.inputs.platform == 'android' || github.event_name == 'push') && 'ubuntu-latest' || 'macos-14' }}
    timeout-minutes: 60
    defaults: { run: { working-directory: mobile-flutter } }
    environment: ${{ github.event.inputs.env || 'prod' }}      # ใส่ required reviewers ที่ environment prod ได้
    env:
      CI: "true"
      BUNDLE_GEMFILE: ${{ github.workspace }}/mobile-flutter/Gemfile
      APP_NAME: Water Smart Bill
      GOOGLE_APPLICATION_CREDENTIALS: ${{ github.workspace }}/mobile-flutter/firebase-sa.json
      BUILD_NUMBER: ${{ github.run_number }}
      FIREBASE_ANDROID_APP_ID_PROD: ${{ secrets.FIREBASE_ANDROID_APP_ID_PROD }}
      FIREBASE_ANDROID_APP_ID_LOCAL: ${{ secrets.FIREBASE_ANDROID_APP_ID_LOCAL }}
      LOCAL_API_URL: ${{ secrets.LOCAL_API_URL }}
      LOCAL_KEYCLOAK_ISSUER: ${{ secrets.LOCAL_KEYCLOAK_ISSUER }}
      JIRA_BASE_URL: ${{ secrets.JIRA_BASE_URL }}
      JIRA_EMAIL: ${{ secrets.JIRA_EMAIL }}
      JIRA_API_TOKEN: ${{ secrets.JIRA_API_TOKEN }}
      JIRA_PROJECT_KEY: ${{ vars.JIRA_PROJECT_KEY }}
      SLACK_WEBHOOK_URL: ${{ secrets.SLACK_WEBHOOK_URL }}
    steps:
      - uses: actions/checkout@v4
        with: { fetch-depth: 0 }
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 17 }
      - uses: subosito/flutter-action@v2
        with: { channel: stable, cache: true }
      - uses: ruby/setup-ruby@v1
        with: { ruby-version: "3.3", bundler-cache: true, working-directory: mobile-flutter }
      - name: Restore secret files
        run: |
          echo "${{ secrets.FIREBASE_SA_JSON_B64 }}" | base64 -d > firebase-sa.json
          echo "${{ secrets.PROD_ENV_JSON_B64 }}"    | base64 -d > app/env/server.json   # เนื้อหาเหมือน server.example.json
          echo "${{ secrets.ANDROID_KEYSTORE_B64 }}" | base64 -d > app/android/app/upload-keystore.jks
          cat > app/android/key.properties <<EOF
          storeFile=app/upload-keystore.jks
          storePassword=${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
          keyAlias=${{ secrets.ANDROID_KEY_ALIAS }}
          keyPassword=${{ secrets.ANDROID_KEY_PASSWORD }}
          EOF
      - name: Release
        run: ./scripts/release.sh -e "${{ github.event.inputs.env || 'prod' }}" -p "${{ github.event.inputs.platform || 'android' }}" -n "${{ github.event.inputs.note }}"
```

- ใช้ `ubuntu-latest` สำหรับ Android (ถูกกว่า macOS มาก) และ macOS เฉพาะเมื่อมี iOS
- `local` บน CI ต้องมี `LOCAL_API_URL` + `LOCAL_KEYCLOAK_ISSUER` (tunnel) เพราะ runner ไม่รู้ LAN IP ของ dev
- Tag ที่ push `qa-*` → build prod Android; tag ใช้เป็นจุดอ้างอิง release notes รอบถัดไป

## 9. iOS (Phase 2 — ยังไม่มี `ios/` ใน repo)

1. `cd mobile-flutter/app && flutter create --platforms=ios --org th.go.watersmartbill .` แล้วตรวจ bundle id ให้ตรงกับ `th.go.watersmartbill.app`
2. ใน Xcode สร้าง configuration/scheme `local`, `prod` (Debug/Release/Profile ต่อ env) + bundle id `.local` สำหรับ local
3. `Info.plist` ของ local: ATS `NSAllowsLocalNetworking` (หรือ `NSAllowsArbitraryLoads` ถ้าใช้ HTTP กับ LAN IP) **ห้ามใน prod** (แยกด้วย xcconfig หรือใช้ tunnel HTTPS แล้วไม่ต้องแก้)
4. Ad-hoc signing → ลงทะเบียน UDID ของเครื่อง QA กับ Apple Developer; ใช้ `fastlane match adhoc`
5. `app/ios/fastlane/Fastfile`:

```ruby
default_platform(:ios)
platform :ios do
  lane :distribute do |opts|
    env     = opts[:env] || "prod"
    bundle  = ENV["IOS_BUNDLE_ID"] + (env == "local" ? ".local" : "")
    app_id  = ENV["FIREBASE_IOS_APP_ID_#{env.upcase}"]
    api_key = app_store_connect_api_key(key_id: ENV["ASC_KEY_ID"], issuer_id: ENV["ASC_ISSUER_ID"],
                                        key_filepath: ENV["ASC_KEY_PATH"])
    match(type: "adhoc", app_identifier: bundle, api_key: api_key,
          readonly: is_ci, force_for_new_devices: !is_ci)

    sh("cd ../.. && flutter build ios --release --no-codesign --config-only --flavor #{env} " \
       "--build-number=#{ENV['BUILD_NUMBER']} --dart-define-from-file=#{ENV['DEFINE_FILE']}")

    build_app(workspace: "Runner.xcworkspace", scheme: env, export_method: "ad-hoc",
              output_directory: "../build/ios", output_name: "app-#{env}.ipa",
              export_options: { provisioningProfiles: { bundle => "match AdHoc #{bundle}" } })

    firebase_app_distribution(app: app_id, ipa_path: "../build/ios/app-#{env}.ipa",
                              groups: ENV["FIREBASE_TESTER_GROUPS"],
                              release_notes_file: ENV["RELEASE_NOTES_FILE"],
                              service_credentials_file: ENV["GOOGLE_APPLICATION_CREDENTIALS"])
  end
end
```

`Appfile`: `app_identifier(ENV["IOS_BUNDLE_ID"]); team_id(ENV["APPLE_TEAM_ID"])`

## 10. การใช้งาน

```bash
cd mobile-flutter && chmod +x scripts/*.sh && cp .env.example .env     # กรอกค่า
./scripts/release.sh -e local -p android --no-slack          # ทดสอบก่อน (LAN IP auto)
./scripts/release.sh -e prod  -p android -n "regression sprint 12"
LOCAL_API_URL=https://x.ngrok.app LOCAL_KEYCLOAK_ISSUER=https://k.ngrok.app/realms/water-smart-bill \
  ./scripts/release.sh -e local -p android
```

Convention เพื่อให้ดึง Jira ได้: branch `feature/WSB-123-meter-sync`, commit `WSB-123 fix offline sync`

## 11. Checklist ลำดับลงมือ

1. [ ] Firebase: สร้าง 2 Android apps + กลุ่ม qa + service account
2. [ ] แก้ `build.gradle.kts` (flavor + signing) และ manifest cleartext, ตรวจว่า `flutter build apk --flavor local --dart-define-from-file=env/local-usb.json` ผ่าน
3. [ ] เพิ่ม scripts + fastlane + Gemfile + `.env`
4. [ ] ทดสอบ `local` → `prod` แบบ manual
5. [ ] ตั้ง GitHub secrets + workflow
6. [ ] Phase 2: iOS

## 12. Security

- ห้าม commit `.env`, keystore, `key.properties`, `server.json`, `*.p8`, service account (ส่วนใหญ่อยู่ใน `.gitignore` แล้ว; เพิ่ม `firebase-sa.json`, `*.p8`)
- สคริปต์ปฏิเสธ build `prod` ที่ไม่ใช่ HTTPS หรือมี `DEV_DEMO_TOKEN`
- `DEV_DEMO_TOKEN` ฝังอยู่ใน APK (decompile ได้) → ใช้เฉพาะ `local`; build local อย่าให้ถึงผู้ใช้จริง และแจกกลุ่ม QA เท่านั้น
- Jira token สิทธิ์ read-only; ใช้ GitHub Environment protection สำหรับ prod

## 13. ข้อมูลที่ยังต้องการจากคุณ

1. iOS ต้องทำจริงเมื่อไหร่ (ตอนนี้ repo ไม่มี `ios/`) และมี Apple Developer account แบบ paid หรือยัง
2. QA ทดสอบ `local` ผ่าน **Wi-Fi เดียวกันหรือ tunnel**? Keycloak ที่ local เข้าถึงจากมือถือ QA ได้ไหม
3. Package name `th.go.watersmartbill.app` เป็น id ที่จะใช้ขึ้น prod จริงหรือยัง (เปลี่ยนทีหลังยาก)
4. Jira Cloud หรือ Server/DC และ project key คืออะไร (ตัวอย่างสมมติเป็น `WSB`)
5. Slack: channel เดียวหรือแยกตาม env, mention QA ไหม
6. GitHub repo นี้ใช้ Actions ได้เลยไหม (จะใช้ ubuntu runner สำหรับ Android)
7. ต้องการ staging server เพิ่มจาก local/prod ไหม

## 14. ติดตั้งลงเครื่องจริงผ่านสาย USB — `scripts/install_device.sh`

ใช้ตอน dev อยากลองบนเครื่องจริงทันที ไม่ผ่าน Firebase

| แพลตฟอร์ม | local (ต่อ backend บนเครื่อง dev) | prod |
|---|---|---|
| Android | `adb reverse` พอร์ต 8080/8081 → ใช้ `env/local-usb.json` (`localhost`) **ไม่ต้องใช้ Wi-Fi** | `env/server.json` |
| iOS | ไม่มี `adb reverse` เทียบเท่า → ใช้ LAN IP ของเครื่อง dev (เครื่อง iPhone ต้อง Wi-Fi เดียวกัน) | `env/server.json` |

ข้อกำหนด: Android เปิด USB debugging และกด Allow; iOS ต้องมี `ios/`, Xcode, เปิด Developer Mode, Trust คอมพิวเตอร์ และตั้ง Team ใน Xcode (automatic signing)

```bash
#!/usr/bin/env bash
# Usage: ./scripts/install_device.sh -p <android|ios> -e <local|prod> [-d <device_id>] [-m release|debug] [--run]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; APP="$ROOT/app"
PLATFORM=""; ENVIRONMENT="local"; DEVICE=""; MODE="release"; RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -p) PLATFORM="$2"; shift 2;;
    -e) ENVIRONMENT="$2"; shift 2;;
    -d) DEVICE="$2"; shift 2;;
    -m) MODE="$2"; shift 2;;
    --run) RUN=1; shift;;
    *) echo "Unknown arg $1"; exit 1;;
  esac
done
[[ "$PLATFORM" =~ ^(android|ios)$ ]]   || { echo "-p android|ios"; exit 1; }
[[ "$ENVIRONMENT" =~ ^(local|prod)$ ]] || { echo "-e local|prod"; exit 1; }
command -v jq >/dev/null || { echo "brew install jq"; exit 1; }
[[ -f "$ROOT/.env" ]] && { set -a; source "$ROOT/.env"; set +a; }
cd "$APP"

# ---- เลือกเครื่อง (เฉพาะเครื่องจริง ไม่ใช่ emulator) ----
TARGET_PLATFORM=$([[ "$PLATFORM" == "android" ]] && echo "android" || echo "ios")
mapfile -t DEVS < <(flutter devices --machine | jq -r --arg p "$TARGET_PLATFORM" \
  '.[] | select(.emulator==false and (.targetPlatform|startswith($p))) | "\(.id)|\(.name)"')
[[ ${#DEVS[@]} -gt 0 ]] || { echo "ไม่พบเครื่องจริง ($PLATFORM): เสียบสาย/กด Allow/Trust แล้วลองใหม่"; exit 1; }
if [[ -z "$DEVICE" ]]; then
  if [[ ${#DEVS[@]} -eq 1 ]]; then DEVICE="${DEVS[0]%%|*}"
  else
    echo "พบหลายเครื่อง:"; i=1; for d in "${DEVS[@]}"; do echo "  $i) ${d#*|} (${d%%|*})"; i=$((i+1)); done
    read -r -p "เลือกหมายเลข: " n; DEVICE="${DEVS[$((n-1))]%%|*}"
  fi
fi
echo "▶ device=$DEVICE platform=$PLATFORM env=$ENVIRONMENT mode=$MODE"

# ---- เลือก/สร้าง define file ----
lan_ip() { ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}'; }
if [[ "$ENVIRONMENT" == "prod" ]]; then
  DEFINE_FILE="$APP/env/server.json"; [[ -f "$DEFINE_FILE" ]] || { echo "ไม่พบ env/server.json"; exit 1; }
elif [[ "$PLATFORM" == "android" ]]; then
  DEFINE_FILE="$APP/env/local-usb.json"                         # localhost + adb reverse
  P1="${LOCAL_API_PORT:-8080}"; P2="${LOCAL_KEYCLOAK_PORT:-8081}"
  adb -s "$DEVICE" reverse "tcp:$P1" "tcp:$P1"
  adb -s "$DEVICE" reverse "tcp:$P2" "tcp:$P2"
  echo "✔ adb reverse tcp:$P1, tcp:$P2"
else
  IP="$(lan_ip)"; [[ -n "$IP" ]] || { echo "หา LAN IP ไม่ได้"; exit 1; }
  DEFINE_FILE="$APP/env/lan.local.json"
  jq -n --arg a "${LOCAL_API_URL:-http://$IP:${LOCAL_API_PORT:-8080}}" \
        --arg k "${LOCAL_KEYCLOAK_ISSUER:-http://$IP:${LOCAL_KEYCLOAK_PORT:-8081}/realms/water-smart-bill}" \
        --arg t "${LOCAL_DEMO_TOKEN:-}" '{API_BASE_URL:$a,KEYCLOAK_ISSUER:$k,DEV_DEMO_TOKEN:$t}' > "$DEFINE_FILE"
  echo "ℹ iOS local ใช้ $(jq -r .API_BASE_URL "$DEFINE_FILE") — เครื่อง iPhone ต้องอยู่ Wi-Fi เดียวกัน และ backend ต้อง bind 0.0.0.0"
fi
if [[ "$ENVIRONMENT" == "prod" ]]; then
  jq -e '.API_BASE_URL|startswith("https://")' "$DEFINE_FILE" >/dev/null || { echo "prod ต้อง https"; exit 1; }
fi

flutter pub get
COMMON=(--flavor "$ENVIRONMENT" "--$MODE" --dart-define-from-file="$DEFINE_FILE")

if [[ $RUN -eq 1 ]]; then
  exec flutter run -d "$DEVICE" "${COMMON[@]}"        # hot reload (ใช้ --debug จะได้ hot reload เต็ม)
fi

if [[ "$PLATFORM" == "android" ]]; then
  flutter build apk "${COMMON[@]}"
  APK="build/app/outputs/flutter-apk/app-$ENVIRONMENT-$MODE.apk"
  adb -s "$DEVICE" install -r "$APK"
  PKG="th.go.watersmartbill.app$([[ $ENVIRONMENT == local ]] && echo .local)"
  adb -s "$DEVICE" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 && echo "✔ เปิดแอป $PKG"
else
  [[ -d ios ]] || { echo "ยังไม่มี ios/ (ดูหัวข้อ 9)"; exit 1; }
  flutter build ios "${COMMON[@]}"                    # ใช้ automatic signing ของ Xcode
  flutter install -d "$DEVICE" "--$MODE" --flavor "$ENVIRONMENT"
fi
echo "✅ ติดตั้งเสร็จ"
```

หมายเหตุ
- รองรับ macOS bash 3.2 แล้ว (ใช้ `while IFS= read -r` แทน `mapfile`)
- `--run` = `flutter run` แบบ attach (เหมาะ debug/hot reload) ไม่ใส่ = build แล้ว install แล้วถอดสายใช้งานต่อได้
- ตัวอย่าง:
  ```bash
  ./scripts/install_device.sh -p android -e local            # APK release + adb reverse ต่อ backend บนเครื่อง dev ผ่านสาย
  ./scripts/install_device.sh -p android -e local -m debug --run
  ./scripts/install_device.sh -p ios -e prod -d 00008110-XXXX
  ```
- Flavor `local` ของ Android มี `src/local/res/xml/network_security_config.xml` เปิด cleartext แล้ว ส่วน `prod` บังคับ HTTPS เท่านั้น
