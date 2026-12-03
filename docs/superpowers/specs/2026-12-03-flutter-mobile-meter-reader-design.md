# Design: Flutter Mobile App — จดมิเตอร์ & พิมพ์บิล (Water Smart Bill Field Reader)

| | |
| :--- | :--- |
| **สถานะ** | Approved (Phase 1 MVP Implemented) — ยืนยัน **Q1 (58mm)**, **Q2 (Android)**, **Q3 (Android 10 / `minSdk = 29`)** แล้ว |
| **วันที่** | 2026-12-03 |
| **ผู้เขียน** | Solution Architect |
| **ขอบเขต** | ออกแบบเท่านั้น (ยังไม่มีการเขียนโค้ด) |
| **เอกสารที่เกี่ยวข้อง** | [ADR 0003](../../adr/0003-offline-first-sync-bluetooth-escpos-and-hybrid-ocr.md) · [ADR 0009](../../adr/0009-rbac-left-menu-mobile-card-views-and-cash-only-policy.md) · [ADR 0011](../../adr/0011-new-features-debt-incident-report-ux-fixes.md) · [OpenAPI](../../../backend-go/api/openapi.yaml) · [Schema](../../database/schema.md) |
| **ผลต่อ ADR เดิม** | เมื่ออนุมัติ ต้องเขียน **ADR 0012** (Proposed) และ supersede ส่วน "Web Bluetooth printing" ของ ADR 0003 |

## สารบัญ

1. [บทสรุปผู้บริหาร & สาเหตุที่การพิมพ์ช้า](#1-บทสรุปผู้บริหาร--สาเหตุที่การพิมพ์ช้า)
2. [เป้าหมาย / ไม่ใช่เป้าหมาย / สมมติฐาน](#2-เป้าหมาย--ไม่ใช่เป้าหมาย--สมมติฐาน)
3. [Architecture & Design Patterns](#3-architecture--design-patterns)
4. [State Management](#4-state-management)
5. [Libraries](#5-libraries)
6. [Data Model (Local DB) & Sync](#6-data-model-local-db--sync)
7. [Printing Architecture](#7-printing-architecture-หัวใจของงานนี้)
8. [OCR & ถ่ายรูปมิเตอร์](#8-ocr--ถ่ายรูปมิเตอร์)
9. [Auth & Security](#9-auth--security)
10. [UX/UI Design](#10-uxui-design)
11. [Wireframes](#11-wireframes)
12. [โครงสร้างโปรเจกต์](#12-โครงสร้างโปรเจกต์)
13. [Testing Strategy](#13-testing-strategy)
14. [CI/CD & Observability](#14-cicd--observability)
15. [สิ่งที่ Backend ต้องเพิ่ม/แก้ (Backend Change Requests)](#15-สิ่งที่-backend-ต้องเพิ่มแก้-backend-change-requests)
16. [Roadmap & Backlog](#16-roadmap--backlog)
17. [ความเสี่ยง & Open Questions](#17-ความเสี่ยง--open-questions)
18. [ภาคผนวก: v0.app Prompts](#18-ภาคผนวก-v0app-prompts)

---

## 1. บทสรุปผู้บริหาร & สาเหตุที่การพิมพ์ช้า

### 1.1 ข้อเสนอ

สร้างแอป **Flutter (Android เป็นหลัก)** สำหรับเจ้าหน้าที่จดมิเตอร์ (`tabwater_staff`, `admin`) โดย:

- **Local database เป็น Single Source of Truth** (Drift/SQLite) — ทำงาน Offline ได้ 100%
- **ใช้ REST API ชุดเดิมของ Go backend** (`/tabwater/offline-bundle`, `/tabwater/readings/sync`, ฯลฯ) ไม่ต้องเขียน backend ใหม่ ยกเว้นรายการใน [หัวข้อ 15](#15-สิ่งที่-backend-ต้องเพิ่มแก้-backend-change-requests)
- **แยกการพิมพ์ออกเป็น subsystem ของตัวเอง**: เชื่อมต่อเครื่องพิมพ์ค้างไว้ (persistent connection) + คิวพิมพ์แบบ async + เลือก transport/renderer ตามความสามารถของเครื่องพิมพ์ — เพื่อให้ **"บันทึก → กระดาษเริ่มออก" ≤ 2 วินาที (p95, เมื่อเชื่อมต่ออยู่แล้ว)**

### 1.2 สาเหตุที่การพิมพ์บน Web ช้า (วิเคราะห์จากโค้ดจริง)

จาก [`frontend-react/src/features/printer/escpos.ts`](../../../frontend-react/src/features/printer/escpos.ts) ฟังก์ชัน `printViaWebBluetooth` (บรรทัด 62–101):

| # | พฤติกรรมในโค้ดปัจจุบัน | ผลกระทบ | ความมั่นใจ |
| :-: | :--- | :--- | :---: |
| 1 | เรียก `requestDevice({acceptAllDevices: true})` **ทุกครั้งที่พิมพ์** | เปิด dialog สแกน/เลือกเครื่องพิมพ์ใหม่ทุกบิล — เสียเวลาและต้องแตะเพิ่ม | สูง (เห็นในโค้ด) |
| 2 | `gatt.connect()` → `getPrimaryService` → `getCharacteristic` **ทุกครั้ง** และไม่ reuse/ไม่ disconnect | เชื่อมต่อ GATT ใหม่ทุกบิล (หลายร้อย ms ถึงหลายวินาที) | สูง |
| 3 | ส่ง payload ทั้งก้อนด้วย `characteristic.writeValue()` ครั้งเดียว (write-with-response) | Browser ต้อง fragment ตาม ATT MTU และรอ ACK ทุก fragment; Web Bluetooth ตั้งค่า MTU/write-without-response เองไม่ได้ | กลาง (ต้องวัดจริงบนเครื่องพิมพ์) |
| 4 | UI `await` การพิมพ์ ไม่มีคิว/ไม่มี retry | เจ้าหน้าที่ต้องรอหน้าจอจนพิมพ์เสร็จก่อนไปบ้านถัดไป | สูง |
| 5 | ข้อความไทยถูกแปลงด้วย `TextEncoder` (**UTF-8**) แล้วส่งเป็น ESC/POS ตรง ๆ | เครื่องพิมพ์ ESC/POS ส่วนใหญ่ใช้ code page แบบ single-byte (TIS-620/CP874) หรือไม่รองรับไทยเลย → อาจพิมพ์ภาษาไทยเพี้ยนบนเครื่องจริง (ปัจจุบันโค้ดมี simulated fallback จึงอาจยังไม่เคยถูกจับได้) | สูง (เป็น **correctness bug** ไม่ใช่แค่ความช้า) |

> **ข้อควรระวัง:** ข้อ 3 เป็นสมมติฐานที่ต้องพิสูจน์ด้วยการวัดบนเครื่องพิมพ์ที่ใช้งานจริง (ดู Phase 0 ใน [หัวข้อ 16](#16-roadmap--backlog)) ห้ามสรุปว่า "Native แล้วจะเร็วขึ้น X เท่า" ก่อนมีตัวเลข

### 1.3 สิ่งที่ Native ช่วยได้จริง

| ข้อจำกัดบน Web | ทางแก้บน Flutter |
| :--- | :--- |
| ต้อง pair ผ่าน dialog ทุกครั้ง | Pair ครั้งเดียวในหน้า Settings เก็บ `deviceId` แล้ว auto-reconnect |
| เชื่อมต่อใหม่ทุกบิล | Connection ค้างไว้ตลอด session (keep-alive + auto-reconnect) |
| BLE-only, MTU คุมไม่ได้ | **Bluetooth Classic SPP (RFCOMM)** บน Android — stream ตรง ไม่มีข้อจำกัด MTU แบบ BLE; หรือ BLE + ขอ MTU สูง + write-without-response |
| UI ถูก block | คิวพิมพ์ async — บันทึกเสร็จไปบ้านถัดไปได้ทันที |
| ภาษาไทยไม่แน่นอน | `ReceiptRenderer` เลือกได้: text mode (CP874) หรือ raster bitmap (ถูกต้อง 100% ทุกเครื่อง) |

---

## 2. เป้าหมาย / ไม่ใช่เป้าหมาย / สมมติฐาน

### 2.1 เป้าหมาย (Goals)

| ID | เป้าหมาย | วัดผลด้วย |
| :-: | :--- | :--- |
| G1 | จดมิเตอร์ + พิมพ์บิลต่อหลังคาเรือน ≤ **30 วินาที** (ตรงกับ PRD §4) | Time-on-task ในการทดสอบภาคสนาม |
| G2 | Tap "บันทึก & พิมพ์" → กระดาษเริ่มออก ≤ **2 s (p95, เชื่อมต่ออยู่แล้ว)**, ≤ 6 s (cold connect) | `print_latency_ms` telemetry + benchmark |
| G3 | Offline 100%: จด/คำนวณ/พิมพ์ได้โดยไม่มีสัญญาณหลายวัน | Integration test โหมดเครื่องบิน |
| G4 | **0 duplicate invoices** แม้ sync ซ้ำ/เน็ตหลุดกลางทาง | `client_reading_id` + Idempotency test |
| G5 | ใช้งานกลางแดด/มือเดียว/ใส่ถุงมือบาง ได้ | Usability test ภาคสนาม (ดู §10.1) |
| G6 | ใช้ API เดิม + Keycloak เดิม ให้มากที่สุด | จำนวน Backend Change Requests ≤ ที่ระบุใน §15 |

### 2.2 ไม่ใช่เป้าหมาย (Non-goals) ของ MVP

- รับชำระเงิน (Finance/Cashier), ใบแจ้งเตือนหนี้, รายงาน/Excel, Master data admin → ยังอยู่บน Web
- iOS (ดู Open Question Q2) — ออกแบบ abstraction ให้รองรับได้ แต่ไม่ commit MVP
- Online payment / PromptPay บนมือถือ (นโยบาย Cash-only ตาม ADR 0009)
- Custom ML model อ่านเลขมิเตอร์ (Phase 2+ ถ้า ML Kit แม่นยำไม่พอ)

### 2.3 Anti-goals

- ห้ามให้ OCR บันทึกบิลอัตโนมัติโดยไม่ผ่านการยืนยันของเจ้าหน้าที่ (ตรงกับ Constraint ใน ADR 0003)
- ห้ามให้ UI ผูกกับเครือข่ายโดยตรง (UI อ่านจาก local DB เท่านั้น)
- ห้ามเก็บ token / PII ของลูกบ้านใน log หรือ crash report

### 2.4 สมมติฐาน (ต้องยืนยัน — ดู §17)

| # | สมมติฐาน |
| :-: | :--- |
| A1 | เจ้าหน้าที่ใช้ **Android** (สมาร์ตโฟนระดับกลาง, Android 10+) เป็นหลัก |
| A2 | เครื่องพิมพ์เป็นแบบความร้อนพกพา 58mm/80mm ราคาประหยัด รองรับ ESC/POS (ยังไม่ทราบรุ่น/ยี่ห้อ) |
| A3 | Backend (Go + Keycloak) ยังเป็นตัวเดิม และทีม Backend รับ Change Requests ใน §15 ได้ |
| A4 | หนึ่งเส้นทางจดมีมิเตอร์ไม่เกินหลักพัน — เก็บทั้งหมดในเครื่องได้ |
| A5 | เจ้าหน้าที่อาจไม่มีสัญญาณหลายวัน (ต้อง sync ย้อนหลังได้) |

---

## 3. Architecture & Design Patterns

### 3.1 ภาพรวม (Layered, Offline-First)

```mermaid
flowchart TD
    UI["Presentation: Screens / Widgets / go_router"]
    CTRL["Application: Riverpod Notifiers / Controllers"]
    UC["Domain: Use Cases + Entities + Repository Interfaces"]
    REPO["Data: Repository Implementations"]
    DB[("Drift / SQLite (SQLCipher) - Single Source of Truth")]
    API["Dio + Auth Interceptor - Remote API"]
    PLAT["Platform Adapters: Camera / ML Kit OCR / Printer / Secure Storage"]
    SYNC["Sync Engine - WorkManager + Connectivity"]

    UI -->|"watch streams / call actions"| CTRL
    CTRL --> UC
    UC --> REPO
    REPO --> DB
    REPO --> API
    UC --> PLAT
    SYNC --> REPO
    SYNC --> API
```

**กฎการไหลของข้อมูล (Unidirectional):** UI → Controller → UseCase → Repository → (Drift | Dio). UI **subscribe Stream จาก Drift เท่านั้น** ไม่เรียก API ตรง; การเขียนข้อมูลทั้งหมดผ่าน local DB แล้วให้ Sync Engine ส่งขึ้นเซิร์ฟเวอร์

### 3.2 Design Patterns ที่ใช้

| Pattern | ใช้ที่ไหน | เหตุผล |
| :--- | :--- | :--- |
| **Clean Architecture + Vertical Slice Architecture** | ทั้งแอป — แต่ละ feature slice (`features/<slice>/`) แยกชั้น `presentation/application/domain/data` จบในตัวเอง สอดคล้อง Vertical Slice (React) และ Hexagonal (Go) ตาม ADR 0005 | ลด coupling ข้ามฟีเจอร์ ทดสอบแยก slice ได้ สลับ adapter (เช่น printer transport) ได้ง่าย |
| **Feature-first modularization** | `features/<name>/{presentation,application,domain,data}` | สอดคล้อง Vertical Slice ฝั่ง React (ADR 0005) |
| **Repository + Local-first (SSOT)** | `MeterRepository`, `ReadingRepository`, `RateRepository` | UI ไม่ขึ้นกับเครือข่าย |
| **Transactional Outbox** | ตาราง `readings` (`sync_status`) ทำหน้าที่เป็น outbox | รับประกันไม่เสียข้อมูล + idempotent resend |
| **Strategy** | `PrinterTransport` (SPP/BLE), `ReceiptRenderer` (Text/Raster) | เลือกตามโปรไฟล์เครื่องพิมพ์ |
| **Command + Queue** | `PrintJob` ถูก enqueue แล้ว worker ประมวลผล | ไม่ block UI, retry/reprint ได้ |
| **State Machine (sealed class)** | Flow จดมิเตอร์ (§4.3), Sync, Printer connection | สถานะชัดเจน ไม่มี boolean ซ้อนกัน |
| **Immutable value objects** | `freezed` สำหรับ Entity/DTO/State | ลด bug จาก mutation |
| **Result/Failure types** | sealed `Failure` แทนการ throw ข้าม layer | จัดการ error ที่คาดเดาได้ (เครือข่าย/ BT/ validation) |
| **Dependency Injection via Riverpod** | ทุก provider; override ใน test | ไม่ต้องใช้ service locator แยก |

### 3.3 กฎโค้ด (Conventions สำหรับทีม)

1. Widget ห้ามมี business logic — ทำใน Controller/UseCase
2. Domain layer เป็น **pure Dart** (ไม่ import Flutter/Drift/Dio) เพื่อ unit test เร็วและ reuse เป็น package ได้
3. สูตรคิดเงินอยู่ใน package แยก `billing_core` (pure Dart) — ห้ามคำนวณใน Widget
4. ทุก side-effect ที่เกี่ยวกับ hardware (printer/camera/ocr) อยู่หลัง interface เพื่อ mock ได้
5. ห้าม `print()`/log ที่มี token, ชื่อ-ที่อยู่ลูกบ้าน, พิกัด (Evidence Hygiene)
6. `analysis_options.yaml` เข้มงวด (`very_good_analysis` หรือ `flutter_lints` + custom rules) และ CI ต้องผ่าน

---

## 4. State Management

### 4.1 ตัดสินใจ: **Riverpod (AsyncNotifier + code generation)**

| ตัวเลือก | ข้อดี | ข้อเสีย | ผล |
| :--- | :--- | :--- | :---: |
| **Riverpod** | DI + state ในตัวเดียว, compile-safe, รองรับ async/stream ดี, override ใน test ง่าย, ไม่ผูก BuildContext | ต้องเรียนรู้ concept provider/ref; codegen เพิ่ม build step | ✅ เลือก |
| flutter_bloc | Event→State ชัดเจน, ทีมที่ชินจะ onboard เร็ว | Boilerplate มาก, DI ต้องแยก | ทางเลือกสำรอง |
| Provider / setState | เรียบง่าย | ไม่เหมาะกับ flow async ซับซ้อน (sync, printer) | ❌ |

> เหตุผลหลัก: แอปนี้ **reactive ต่อ Drift streams** (รายการมิเตอร์, สถานะคิวซิงค์, สถานะเครื่องพิมพ์) ซึ่ง Riverpod `StreamProvider`/`AsyncNotifier` รองรับตรงตัว

### 4.2 การแบ่ง Provider

| ประเภท | ตัวอย่าง | อายุ |
| :--- | :--- | :--- |
| Infrastructure (keepAlive) | `appDatabaseProvider`, `dioProvider`, `secureStoreProvider`, `printServiceProvider`, `syncEngineProvider` | ตลอดแอป |
| Repository | `meterRepositoryProvider`, `readingRepositoryProvider` | ตลอดแอป |
| Query (Stream) | `meterListProvider(filter)`, `routeProgressProvider`, `pendingSyncCountProvider` | autoDispose ตามหน้าจอ |
| Controller (Notifier) | `readingFormControllerProvider(meterId)`, `printerConnectionController` | autoDispose |
| UI-local state | search text, active tab | `StateProvider`/hook ในหน้าจอ |

### 4.3 State Machine ของหน้าจดมิเตอร์

```dart
sealed class ReadingFormState {
  const ReadingFormState();
}

final class ReadingEditing extends ReadingFormState {
  const ReadingEditing({
    required this.meter,
    this.currentInput = '',        // ตัวเลขที่กรอก/OCR
    this.photo,                    // path ไฟล์ในเครื่อง
    this.ocr,                      // OcrResult? (digits, confidence)
    this.preview,                  // BillPreview? คำนวณสดทุกครั้งที่ input เปลี่ยน
    this.validation = const [],    // รายการ ValidationIssue (error/warning)
  });
  final MeterEntity meter;
  final String currentInput;
  final PhotoRef? photo;
  final OcrResult? ocr;
  final BillPreview? preview;
  final List<ValidationIssue> validation;
}

final class ReadingOcrRunning extends ReadingFormState { /* ... */ }
final class ReadingSaving extends ReadingFormState { /* ... */ }

final class ReadingSaved extends ReadingFormState {
  const ReadingSaved({required this.reading, required this.printJobId});
  final ReadingEntity reading;
  final PrintJobId? printJobId; // null ถ้าเลือก "บันทึกอย่างเดียว"
}

final class ReadingFailed extends ReadingFormState { /* Failure */ }
```

**กฎสำคัญ:** `ReadingSaved` เกิดขึ้นทันทีที่ **transaction ลง Drift สำเร็จ** (ไม่รอการพิมพ์/การ sync) แล้วจึงส่งงานพิมพ์เข้าคิว → UI ไปบ้านถัดไปได้ทันที

```mermaid
sequenceDiagram
    actor Staff as เจ้าหน้าที่
    participant UI as ReadingScreen
    participant C as ReadingFormController
    participant B as billing_core
    participant R as ReadingRepository (Drift)
    participant Q as PrintService (queue)
    participant P as PrinterTransport
    participant S as SyncEngine

    Staff->>UI: กรอก/สแกนเลขมิเตอร์
    UI->>C: onChanged(digits)
    C->>B: calculate(units, tiers, reserve, vat)
    B-->>C: BillPreview
    Staff->>UI: กด "บันทึก & พิมพ์"
    UI->>C: saveAndPrint()
    C->>R: insert(reading, status=pending) [DB transaction]
    R-->>C: ReadingEntity
    C->>Q: enqueue(ReceiptSnapshot)
    C-->>UI: ReadingSaved (ไปบ้านถัดไปได้ทันที)
    Q->>P: render + write (background)
    P-->>Q: done / error
    Note over S,R: เมื่อมีเน็ต: Sync Engine ส่ง pending readings (idempotent ด้วย client_reading_id)
```

---

## 5. Libraries

> **หมายเหตุ:** ไม่ระบุเลขเวอร์ชัน — ให้ pin เวอร์ชัน stable ล่าสุดตอน kickoff (Phase 0) และตรวจ compatibility ของ Flutter SDK/Android Gradle ก่อนล็อก `pubspec.lock`

### 5.1 Core

| หมวด | Library | หน้าที่ / เหตุผล |
| :--- | :--- | :--- |
| State + DI | `flutter_riverpod`, `riverpod_annotation`, `riverpod_generator` | ตาม §4 |
| Immutable models | `freezed`, `freezed_annotation`, `json_serializable`, `json_annotation` | Entity/DTO/State + JSON |
| Routing | `go_router` | Declarative routing + auth redirect guard |
| Local DB | `drift`, `drift_dev`, `sqlite3_flutter_libs` (+ `sqlcipher_flutter_libs` ถ้าเข้ารหัส DB) | Relational + reactive streams + migrations; เหมาะกับ join มิเตอร์↔การจด↔งวด (Key-value อย่าง Hive/SharedPreferences ไม่เหมาะ) |
| HTTP | `dio` | Interceptor สำหรับ auth refresh/retry/logging |
| Auth | `flutter_appauth`, `flutter_secure_storage` | OIDC Authorization Code + **PKCE** กับ Keycloak, เก็บ token ใน Keystore |
| Connectivity | `connectivity_plus` | trigger sync เมื่อเครือข่ายกลับมา (ต้องยืนยันด้วยการเรียก `/healthz` จริง เพราะ "มี Wi-Fi" ≠ "ออกเน็ตได้") |
| Background | `workmanager` | Periodic/expedited sync บน Android |
| i18n/format | `flutter_localizations`, `intl` | ARB ไทย/อังกฤษ, รูปแบบวันที่ พ.ศ. |
| Utils | `uuid`, `collection`, `path_provider`, `path`, `package_info_plus`, `logger` | — |

### 5.2 Hardware (ซ่อนหลัง interface เสมอ)

| หมวด | Library | หมายเหตุ |
| :--- | :--- | :--- |
| ESC/POS builder | `esc_pos_utils_plus` | สร้าง byte ของ ESC/POS (ข้อความ, QR, cut, raster image) |
| Printer — Classic SPP (Android) | `print_bluetooth_thermal` (หรือ plugin RFCOMM อื่นที่ผ่านการ benchmark) | ทางเร็วสุดที่คาดไว้ใน Android; ประเมินใน Phase 0 |
| Printer — BLE | `flutter_blue_plus` | ใช้กับเครื่องที่เป็น BLE-only / iOS; คุม MTU + write-without-response เอง |
| Permissions | `permission_handler` | `BLUETOOTH_SCAN/CONNECT` (Android 12+), Camera |
| Camera | `camera` (preview + ROI overlay) + `image_picker` เป็น fallback | ควบคุม overlay/แฟลชได้ |
| Image | `image` (Dart) หรือ `flutter_image_compress` | บีบอัด JPEG ก่อนเก็บ/อัปโหลด |
| OCR | `google_mlkit_text_recognition` | On-device, ออฟไลน์; เลขมิเตอร์เป็นตัวเลขละติน |
| Thai raster rendering | `dart:ui` (`PictureRecorder` + `Canvas` + `TextPainter`) | วาดใบเสร็จเป็นภาพ แล้วแปลงเป็น 1-bit |

### 5.3 UI

| หมวด | Library | หมายเหตุ |
| :--- | :--- | :--- |
| Base | Material 3 (`useMaterial3: true`) | พื้นฐาน accessibility/gesture |
| shadcn-style | **Custom design system + `ThemeExtension`** (แนะนำ) หรือ `shadcn_ui` (ประเมินใน spike) | ดู §10 — หลีกเลี่ยงการผูกกับแพ็กเกจ third-party ที่ maturity ไม่ชัดสำหรับ component ที่ใช้ทุกหน้า |
| Fonts | `google_fonts` (หรือ bundle asset: Sarabun / Kanit) | ตรงกับเว็บ (`@fontsource/sarabun`, `kanit`); **bundle เป็น asset** เพื่อใช้ออฟไลน์ |
| Icons | `lucide_icons_flutter` (หรือ `lucide_icons`) | ตรงกับ shadcn (Lucide) |
| Loading | `shimmer` หรือ widget skeleton เอง | — |

### 5.4 Quality & Tooling

| หมวด | Library |
| :--- | :--- |
| Lint | `very_good_analysis` (หรือ `flutter_lints` + custom_lint + `riverpod_lint`) |
| Test | `flutter_test`, `mocktail`, `integration_test`, `alchemist` (golden), `drift` in-memory DB, `http_mock_adapter` (Dio) |
| Crash/Telemetry | `sentry_flutter` หรือ Firebase Crashlytics (ต้อง scrub PII — §9) |
| Codegen runner | `build_runner` |

---

## 6. Data Model (Local DB) & Sync

### 6.1 ที่มาของข้อมูล (API เดิม)

`GET /api/v1/tabwater/offline-bundle` คืน `OfflineBundle` = `{organization, periods[], rate_config{tiers[]}, zones[], meters[]}` (ดู `backend-go/application/water_bill.go`) และ `POST /api/v1/tabwater/readings/sync` รับ `{readings: RecordMeterReadingCommand[]}` คืน `{total_received, synced_count, invoices[]}`

### 6.2 ตารางใน Drift

| ตาราง | คอลัมน์หลัก | หมายเหตุ |
| :--- | :--- | :--- |
| `org_profile` | `org_id`, `org_name`, `address`, `phone`, `vat_percent`, `liff_url` | ใช้พิมพ์หัวบิล |
| `periods` | `id`, `period_name`, `start_date`, `end_date`, `status` | งวดปัจจุบัน = `status='active'` |
| `rate_configs` | `id`, `meter_type_id`, `reserve_fee`, `vat_percent`, `version_hash` | `version_hash` = hash ของ tiers ใช้ตรวจ mismatch |
| `rate_tiers` | `rate_config_id`, `tier_order`, `min_units`, `max_units?`, `rate_per_unit` | — |
| `routes` | `id`, `name`, `staff_id?` | จาก `/tabwater/meter-routes` |
| `meters` | `meter_id`, `homeowner_name`, `house_no`, `meternumber`, `zone_id/name`, `subzone_name`, `route_id?`, `metertype_id`, `status`, `cutmeter`, `last_meter_recording`, `homeowner_avatar_url`, `search_text` (normalized) | Index: `route_id`, `zone_id`, `search_text` |
| `readings` | `client_reading_id` (PK, UUIDv4), `meter_id`, `period_id`, `inv_no`, `last_meter`, `current_meter`, `water_used`, `water_charge`, `reserve_fee`, `vat_amount`, `total_paid`, `rate_version_hash`, `photo_local_path`, `photo_remote_url?`, `photo_status`, `ocr_text`, `ocr_confidence`, `recorded_at`, `recorded_by`, `sync_status`, `sync_attempts`, `last_error?`, `server_invoice_id?`, `server_total?`, `printed_count`, `last_printed_at?` | **คือ outbox**; Unique(`meter_id`,`period_id`) สำหรับรายการที่ยัง active |
| `print_jobs` | `id`, `reading_id`, `receipt_snapshot_json`, `status`, `attempts`, `last_error?`, `created_at` | snapshot ทำให้ reprint ตรงกับต้นฉบับแม้เรทเปลี่ยน |
| `printer_profiles` | `device_id`, `name`, `transport` (`spp`/`ble`), `paper_mm` (58/80), `renderer_mode` (`auto`/`text`/`raster`), `codepage?`, `ble_mtu?`, `chunk_delay_ms?`, `last_test_ms?` | ผลจาก capability test ตอน pair |
| `sync_state` | `key`, `value` | `bundle_etag`, `last_bundle_at`, `last_sync_at` |

**`sync_status`** = `draft` → `pending` → `syncing` → `synced` | `failed` (ถาวร, ต้องมีคนดู) | `synced_with_diff` (ยอด server ≠ ยอดเครื่อง)

> **เลขมิเตอร์ครั้งก่อนที่ใช้คำนวณ** = `max(meters.last_meter_recording, local reading ของมิเตอร์นั้นที่ยังไม่ sync)` — ต้องคิดผ่าน query เดียวกันทุกที่ เพื่อไม่ให้ค่าเพี้ยนเมื่อจดหลายรอบก่อน sync

### 6.3 สูตรคิดเงิน (`billing_core`) — ต้องตรงกับ Backend 100%

- Port ฟังก์ชัน `calculateProgressiveWaterBill` (ดู `frontend-react/.../waterBillCalculator.ts` และ `CalculateProgressiveWaterBill` ใน Go) เป็น pure Dart package
- **Golden vectors ร่วมกัน** กับ Go/TS: ใช้ไฟล์ `backend-go/application/testdata/progressive_water_bill.golden.json` และ `thermal_receipt.golden.txt` เป็น fixture ของ Dart test ด้วย (ตาม Constraint ADR 0003: สูตรต้องสอดคล้องทุกฝั่ง)
- เงินทอน/ปัดเศษ: ปัด 2 ตำแหน่งตามเดิม (`round2`); ใช้จำนวนเต็มสตางค์หรือ `Decimal` ภายใน เพื่อกัน floating-point drift แต่ **ผลลัพธ์ต้องเท่ากับ golden เสมอ** (กรณีค่าบวก `Math.round` ของ JS และ `round()` ของ Dart ให้ผลเหมือนกัน — ยืนยันด้วย golden)

### 6.4 Sync Engine

```mermaid
flowchart TD
    T["Trigger: บันทึกเสร็จ / เน็ตกลับมา / app resume / กดซิงค์ / WorkManager"] --> A{"มี pending/failed-retryable?"}
    A -- ไม่ --> Z["ตรวจ bundle เก่า? ดึงใหม่"]
    A -- ใช่ --> B["refresh token ถ้าจำเป็น"]
    B --> C["อัปโหลดรูป photo_status=pending (multipart)"]
    C --> D["batch ≤ 50 readings เรียงตาม recorded_at"]
    D --> E["POST /tabwater/readings/sync"]
    E --> F{"ผลลัพธ์"}
    F -- "2xx: จับคู่ invoices ด้วย client_reading_id" --> G["synced / synced_with_diff"]
    F -- "4xx รายการ: validation" --> H["failed + เหตุผล"]
    F -- "5xx / timeout" --> I["backoff 5s→15m + jitter"]
    G --> Z
    H --> Z
    I --> Z
```

กฎสำคัญ:

1. **Idempotent resend:** ส่งซ้ำได้ปลอดภัยเสมอ เพราะ DB บังคับ `UNIQUE(client_reading_id)` ฝั่ง server (ADR 0003) — Sync Engine ไม่ต้องกลัวเน็ตหลุดกลางทาง
2. **ลำดับ:** อัปโหลดรูปก่อน แล้วค่อยส่ง reading พร้อม `reading_photo_url`
3. **ไม่ทับงานค้าง:** ตอน pull bundle ใหม่ ห้ามเขียนทับ `last_meter` ของมิเตอร์ที่มี reading ใน `pending/syncing`
4. **Mismatch detection:** ถ้า `server_total ≠ total_paid` (เช่น Admin แก้เรทระหว่างที่ออฟไลน์) → `synced_with_diff` + แจ้งใน Sync screen (ไม่แก้บิลที่พิมพ์ไปแล้วอัตโนมัติ)
5. **Backoff:** เริ่ม 5 วินาที เพิ่มเท่าตัว สูงสุด 15 นาที + jitter; ถึงเพดานจำนวนครั้ง → `failed` พร้อมปุ่ม "ลองใหม่"
6. **Background:** Android `WorkManager` (periodic ขั้นต่ำ 15 นาที + one-off เมื่อมีเน็ต); foreground trigger เป็นกลไกหลัก
7. **ห้ามลบ/ล้างข้อมูลที่ยังไม่ sync** แม้ logout (เตือนและบล็อกจนกว่าจะ sync หรือ export)

---

## 7. Printing Architecture (หัวใจของงานนี้)

### 7.1 แนวคิด 3 ชั้น

```mermaid
flowchart LR
    R["Receipt Snapshot (immutable)"] --> RR["ReceiptRenderer (Strategy)"]
    RR -->|"Text CP874 bytes"| PS["PrintService - Queue + Worker"]
    RR -->|"Raster GS v 0 bytes"| PS
    PS --> TR["PrinterTransport (Strategy)"]
    TR --> SPP["Classic SPP / RFCOMM (Android)"]
    TR --> BLE["BLE GATT (MTU + write-without-response)"]
```

```dart
/// Snapshot ไม่เปลี่ยนแปลง — reprint ต้องได้ผลเหมือนต้นฉบับ
final class ReceiptSnapshot { /* ฟิลด์เดียวกับ ThermalBillPayload ใน escpos.ts */ }

abstract interface class ReceiptRenderer {
  /// คืน ESC/POS bytes พร้อมส่ง (รวม init + cut)
  Future<Uint8List> render(ReceiptSnapshot receipt, PrinterProfile profile);
}

abstract interface class PrinterTransport {
  TransportKind get kind;                       // spp | ble
  Stream<PrinterConnectionState> get state;     // disconnected/connecting/ready/error
  Future<void> connect(PrinterDevice device, {Duration timeout = const Duration(seconds: 8)});
  Future<void> write(Uint8List bytes);          // chunking/flow-control อยู่ข้างใน
  Future<void> disconnect();
}

abstract interface class PrintService {
  Stream<List<PrintJob>> watchJobs();
  Future<PrintJobId> enqueue(ReceiptSnapshot receipt);
  Future<void> retry(PrintJobId id);
  Future<void> reprint(ReadingId id);
}
```

### 7.2 Connection Management (ตัดต้นทุน #1 และ #2)

| หัวข้อ | ออกแบบ |
| :--- | :--- |
| Pairing | ทำครั้งเดียวที่ **Settings → เครื่องพิมพ์** (สแกน → เลือก → ทดสอบพิมพ์ → บันทึก `printer_profiles`) |
| Auto-connect | เมื่อเข้าหน้ารายการมิเตอร์ ให้ pre-warm connection ในพื้นหลัง; แสดง pill สถานะ (เชื่อมต่อแล้ว/กำลังเชื่อมต่อ/ไม่พบเครื่อง) |
| Keep-alive | คง connection ตลอด session; reconnect อัตโนมัติด้วย backoff สั้น (1s, 2s, 4s, สูงสุด 3 ครั้ง) แล้วค่อยแจ้งผู้ใช้ |
| Lifecycle | ปล่อย connection เมื่อ app อยู่ background นานเกิน N นาที เพื่อประหยัดแบตเตอรี่ |
| Permissions | Android 12+: `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`; Android ≤ 11: ต้อง Location สำหรับ scan — ขอสิทธิ์พร้อมคำอธิบายภาษาไทยก่อนใช้งานครั้งแรก |

### 7.3 Transport Strategy (ตัดต้นทุน #3)

| Transport | แพลตฟอร์ม | วิธีส่ง | ข้อดี | ข้อควรระวัง |
| :--- | :--- | :--- | :--- | :--- |
| **Classic SPP (RFCOMM)** | Android | เขียนลง socket stream ต่อเนื่อง | ไม่มีข้อจำกัด MTU/ATT แบบ BLE, มักเร็วและเสถียรสุดสำหรับเครื่องพิมพ์พกพาราคาประหยัด | ไม่รองรับ iOS (ต้อง MFi); ต้อง pair ในระบบก่อน |
| **BLE GATT** | Android/iOS | `requestMtu` สูงสุดที่เครื่องรับได้ → chunk = `MTU − 3` → **write-without-response** + หน่วงสั้น ๆ (`chunk_delay_ms`) กัน buffer overflow | ใช้ได้ทุกแพลตฟอร์ม, เครื่องที่เป็น BLE-only | UUID service/characteristic ต่างกันตามผู้ผลิต → ต้องมี **printer profile table**; ช้ากว่า SPP |
| (สำรอง) System print / PDF | ทุกแพลตฟอร์ม | Print dialog ของ OS | ใช้เมื่อไม่มีเครื่องพิมพ์ Bluetooth | ช้าและไม่เหมาะภาคสนาม |

**กลไกเลือก:** ถ้า Android และเครื่อง pair แบบ Classic ได้ → ใช้ SPP; มิฉะนั้นใช้ BLE; ผู้ใช้ override ได้ใน Settings (โหมดขั้นสูง) ผลจาก benchmark เก็บใน `last_test_ms`

### 7.4 Renderer Strategy (ตัดปัญหา #5 ภาษาไทย)

| Renderer | วิธีทำงาน | ข้อดี | ข้อเสีย | ใช้เมื่อ |
| :--- | :--- | :--- | :--- | :--- |
| **Text (CP874/TIS-620)** | `ESC t n` เลือก code page ไทย + ส่ง byte ที่ encode เป็น TIS-620 | payload เล็กมาก (หลัก KB) → เร็วสุด, คมชัด | ต้องพึ่ง firmware ของเครื่อง; สระ/วรรณยุกต์อาจซ้อน; เครื่องจีนบางรุ่นไม่มี code page ไทย | Capability test ผ่าน |
| **Raster (bitmap)** | วาดใบเสร็จด้วย Flutter Canvas → 1-bit → `GS v 0` เป็นแถบ (band) | ถูกต้อง 100% ทุกเครื่อง/ฟอนต์ | payload ใหญ่ (หลักสิบ KB) → ช้ากว่า, ต้องใช้ CPU เล็กน้อย | เครื่องไม่รองรับไทย / ผู้ใช้เลือก |

**Capability test ตอน pair:** พิมพ์บรรทัดทดสอบ `ทดสอบภาษาไทย ก้ำ ผู้ ปี่` ด้วย Text mode → ถามผู้ใช้ "ตัวอักษรถูกต้องไหม?" → ถ้าใช่ตั้ง `renderer_mode=text`, ถ้าไม่ใช่ `raster` (โหมด `auto` ทำตามนี้)

**ขนาดข้อมูล Raster (คำนวณจากเรขาคณิต ไม่ใช่ผลวัดจริง):** 58mm ≈ 384 dots ≈ 48 bytes/แถว; 80mm ≈ 576 dots ≈ 72 bytes/แถว; ใบเสร็จสูง ~600 แถว ≈ 29 KB (58mm) / 43 KB (80mm) — ต้องวัดเวลาส่งจริงบนทั้ง SPP/BLE ใน Phase 0

**เทคนิคลดเวลา:**

1. **Hybrid layout:** หัวบิล/ท้ายบิลที่คงที่ → render เป็น bitmap **ครั้งเดียวแล้ว cache**; ตัวเลขบรรทัดสำคัญ (ยอดชำระ) ใช้ฟอนต์ใหญ่ใน raster; **QR ใช้คำสั่ง ESC/POS native (`GS ( k`)** ไม่ต้องทำ bitmap
2. ใช้ threshold 1-bit (ไม่ dither) สำหรับข้อความ — เล็กกว่าและคมกว่า
3. ออกแบบใบเสร็จให้ **สั้นที่สุดเท่าที่ยังครบข้อมูล** (ดู §11.3) — ความสูงคือเวลา
4. ส่งเป็น band (เช่น 24–64 แถว/ชุด) พร้อม flow control แทนการสร้างก้อนใหญ่ก้อนเดียว
5. เมื่อ renderer=text เลือกฟอนต์/ขนาดตัวอักษรที่เครื่องรองรับ (Font A/B, double-height เฉพาะยอดรวม)

> ต้องจำไว้ว่า **ความเร็วเชิงกลของหัวพิมพ์** (เครื่อง 58mm ทั่วไปประมาณหลักสิบ mm/s) ก็เป็นเพดานเวลา "กระดาษออกครบ" — เป้าหมาย G2 วัดที่ "กระดาษเริ่มออก" ไม่ใช่ "พิมพ์จบ"

### 7.5 Print Queue & UX (ตัดต้นทุน #4)

```mermaid
stateDiagram-v2
    [*] --> queued: enqueue
    queued --> rendering
    rendering --> sending
    sending --> done: ส่งครบ + ack
    sending --> failed: error / disconnect
    failed --> queued: retry (อัตโนมัติ ≤ 2 ครั้ง)
    failed --> needs_attention: ครบจำนวนครั้ง
    needs_attention --> queued: ผู้ใช้กด "พิมพ์ซ้ำ"
    done --> [*]
```

- UI แสดง **chip สถานะบนการ์ดมิเตอร์**: 🖨 กำลังพิมพ์ / ✓ พิมพ์แล้ว / ⚠ พิมพ์ไม่สำเร็จ (แตะเพื่อลองใหม่)
- งานพิมพ์ที่ล้มเหลว **ไม่บล็อกการจดบ้านถัดไป**; มีหน้ารวม "งานพิมพ์ที่ค้าง" ใน Sync tab
- Reprint ใช้ `receipt_snapshot_json` เดิม และเพิ่ม `printed_count` (ใบสำเนาแสดงข้อความ "สำเนา" บนบิล)

### 7.6 เนื้อหาใบเสร็จ

อิงฟิลด์เดิมใน `ThermalBillPayload` (`escpos.ts`): ชื่อ อบต., เลขที่บิล, งวด, วันที่จด, เลขมิเตอร์, ชื่อผู้ใช้น้ำ, บ้านเลขที่, เลขครั้งก่อน/ครั้งนี้/หน่วยที่ใช้, ค่าน้ำ, ค่ารักษามิเตอร์, VAT, ยอดสุทธิ, QR ไป LIFF (`liff_url` + ref มิเตอร์)

> **หมายเหตุ:** ใบเสร็จเดิมระบุ "VAT 7%" ตายตัว — ให้ใช้ `vat_percent` จริงจาก `org_profile`/`rate_config` (Admin แก้ได้แล้วตาม ADR 0011)

### 7.7 วิธีวัดผล (Benchmark Protocol — Phase 0)

| ตัวแปร | ค่าที่ทดสอบ |
| :--- | :--- |
| เครื่องพิมพ์ | อย่างน้อย 2–3 รุ่นที่ อบต. ใช้จริง (58mm และ 80mm) |
| Transport | SPP vs BLE (MTU ปริยาย vs ขอ MTU สูงสุด; write-with/without-response) |
| Renderer | Text-CP874 vs Raster (ใบเสร็จเดียวกัน) |
| สถานะ | Cold connect vs warm connection |
| ตัวชี้วัด | `t_render`, `t_transfer`, `t_first_paper` (จับด้วยวิดีโอ/จับเวลา), อัตราพิมพ์ผิด/ขาดหาย, อัตราหลุดการเชื่อมต่อ |
| จำนวน | ≥ 30 ครั้งต่อ combination → รายงาน median / p95 |

ผลลัพธ์จะกำหนด **ค่า default** ของ `printer_profiles` และยืนยัน/ปรับเป้า G2 ก่อนเริ่ม MVP

---

## 8. OCR & ถ่ายรูปมิเตอร์

### 8.1 หลักการ

- **OCR เป็นตัวช่วยกรอก (Assisted Input) เท่านั้น** — ผู้ใช้ต้องเห็นและยืนยัน/แก้ตัวเลขทุกครั้ง (ADR 0003)
- ใช้ `google_mlkit_text_recognition` **on-device** (ออฟไลน์ ไม่ส่งรูปออกนอกเครื่อง) — ไม่ใช้ endpoint `/tabwater/ocr/meter-read` เดิม เพราะรับเพียง `ocr_hint` (ข้อความ) ไม่ใช่รูปภาพ
- **ความเสี่ยง:** OCR ทั่วไปอาจอ่านมิเตอร์แบบกลไก (ตัวเลขหมุน/หลักทศนิยมสีแดง) ได้ไม่แม่น → ต้องทดสอบกับ **รูปมิเตอร์จริงของ อบต.** ใน Phase 0 ก่อนตัดสินใจ

### 8.2 Flow

1. เปิดกล้อง + กรอบ ROI (วางหน้าปัดในกรอบ) + ปุ่มแฟลช
2. ถ่าย → crop ตาม ROI → ส่งเข้า OCR (ทำใน isolate เพื่อไม่ให้ UI กระตุก)
3. กรองผลด้วย regex ตัวเลข เลือกชุดตัวเลขที่ยาวที่สุดตรงรูปแบบจำนวนหลักของมิเตอร์
4. คำนวณ **confidence + sanity check**: ต่ำกว่าเลขครั้งก่อน, สูงกว่าค่าเฉลี่ยการใช้น้ำของมิเตอร์นั้นมากผิดปกติ (เช่น > 3×) → แสดง Warning (ไม่บล็อก ยกเว้นต่ำกว่าครั้งก่อน)
5. กรอกผลลงช่องตัวเลข (แก้ได้) พร้อม badge "อ่านจาก OCR · 96%"

### 8.3 รูปภาพ

| หัวข้อ | ออกแบบ |
| :--- | :--- |
| ขนาด | ด้านยาว ~1280–1600 px, JPEG คุณภาพ ~75% (เป้า ≤ 500 KB — ปรับตาม limit ฝั่ง server; เว็บจำกัด 5 MB) |
| ความเป็นส่วนตัว | ตัด EXIF (โดยเฉพาะพิกัด GPS) ก่อนอัปโหลด; เก็บเวลาถ่ายใน `recorded_at` |
| เก็บในเครื่อง | โฟลเดอร์ private ของแอป; ลบหลัง sync สำเร็จ + ผ่าน N วัน |
| อัปโหลด | Multipart แยกก่อน sync reading (ต้องมี endpoint ใหม่ — §15 BCR-1) |
| Validation | MIME `image/jpeg|png|webp` เท่านั้น (ตรงกับ `hunt-file-upload` ที่ใช้ในเว็บ) |

### 8.4 Edge cases ที่ต้องมี UX รองรับ

- มิเตอร์ **เวียนรอบ** (เช่น 99995 → 00010) และ **เปลี่ยนมิเตอร์ใหม่** — ต้องมีปุ่ม "เลขน้อยกว่าครั้งก่อน เพราะ…" (เวียนรอบ/เปลี่ยนมิเตอร์) พร้อมบันทึกเหตุผล (ต้องคุยกับ Backend — Q5)
- มิเตอร์ชำรุด/อ่านไม่ได้/ไม่พบมิเตอร์ → สถานะ "จดไม่ได้" + เหตุผล + รูป (Phase 2)

---

## 9. Auth & Security

### 9.1 Authentication (Keycloak)

| หัวข้อ | ออกแบบ |
| :--- | :--- |
| Flow | **Authorization Code + PKCE** ผ่าน `flutter_appauth` (system browser/Custom Tab) — **ไม่ใช้ Direct Grant/รหัสผ่านในแอป** |
| Client | สร้าง **public client `water-mobile`** ใน realm `water-smart-bill` (ปัจจุบันมี `water-web`, `water-api` — ดู `deploy/keycloak/realm-water.json`) |
| Redirect URI | Custom scheme เช่น `th.go.watersmartbill://oauth/callback` (หรือ App Links) |
| Scope | `openid profile offline_access` (ให้ได้ refresh token อายุยาวสำหรับงานออฟไลน์หลายวัน) |
| Audience | เพิ่ม audience mapper ให้ token มี `aud=water-api` (Backend ตรวจ `KEYCLOAK_AUDIENCE`) |
| Roles | ใช้ role เดิม (`tabwater_staff`, `admin`); ซ่อนเมนูตาม role ฝั่งแอป แต่ **ยึด RBAC ฝั่ง server เป็นหลักเสมอ** |
| Token storage | `flutter_secure_storage` (Android Keystore) — ห้ามเก็บใน SharedPreferences/DB ปกติ |
| Refresh | Dio interceptor: เจอ 401 → refresh ครั้งเดียว (single-flight) → replay; refresh ล้มเหลวขณะออฟไลน์ **ไม่ logout** (ใช้งานต่อได้ ซิงค์ทีหลัง) |
| App lock | PIN/Biometric (`local_auth`) เมื่อกลับเข้าแอปหลังพักนาน — ป้องกันเครื่องหาย |

### 9.2 ข้อมูลในเครื่อง

- ฐานข้อมูลมี PII ลูกบ้าน (ชื่อ, บ้านเลขที่) → **แนะนำเข้ารหัส DB ด้วย SQLCipher**; key เก็บใน Keystore
- ห้าม log: token, ชื่อ-ที่อยู่ลูกบ้าน, พิกัด; crash reporter ต้องมี `beforeSend` scrub; ตั้ง `FLAG_SECURE` ในหน้าที่แสดงข้อมูลอ่อนไหว (ตัดสินใจร่วมกับ UX)
- Logout: ถ้ามี reading ที่ยังไม่ sync → บล็อกพร้อมคำอธิบาย (ห้ามล้างข้อมูลเงียบ ๆ)

### 9.3 การโจมตี/ความผิดพลาดที่ต้องคิด (สอดคล้อง Claude-BugHunter ใน repo)

| ความเสี่ยง | มาตรการ |
| :--- | :--- |
| ปลอม/แก้ยอดบิลจากฝั่งเครื่อง | Server **คำนวณซ้ำ** ตอน sync (ทำอยู่แล้ว) + mismatch detection (§6.4) |
| ส่งซ้ำ/Replay | `client_reading_id` UNIQUE (hunt-race-condition/business-logic) |
| IDOR ข้าม org/route | Backend scope `org_id` ทุก query (ทำแล้ว) — แอปต้องไม่เชื่อ ID จาก local เพียงอย่างเดียว |
| อัปโหลดไฟล์อันตราย | Validate MIME จริง (magic bytes) ฝั่ง server (BCR-1) |
| Token ถูกขโมยจากเครื่อง root | Keystore + app lock + (ตัวเลือก) root/jailbreak detection |
| Man-in-the-middle | HTTPS เท่านั้น; (ตัวเลือก) certificate pinning ใน production |

---

## 10. UX/UI Design

### 10.1 ผู้ใช้ & บริบท

| ปัจจัย | ผลต่อดีไซน์ |
| :--- | :--- |
| เดินจดกลางแดด | Contrast สูง (AA ≥ 4.5:1), โหมดสว่างเป็นค่าเริ่มต้น, ตัวอักษรไม่เล็กกว่า 16sp |
| ถือมือถือมือเดียว อีกมือถือเครื่องพิมพ์/กระดาษ | ปุ่มหลักอยู่ **โซนนิ้วโป้ง (ล่างจอ)**, ปุ่มใหญ่ ≥ 56dp, แป้นตัวเลขของแอปเอง |
| มือเปียก/เหงื่อ/ถุงมือบาง | Touch target ≥ 48dp, ระยะห่างกันกดผิด, ปุ่มทำลายล้างต้องยืนยัน |
| ไม่มีสัญญาณบ่อย | แสดงสถานะ Offline ชัดเจนแต่ **ไม่ขัดจังหวะงาน**; ไม่มีหน้าจอ spinner ที่รอเครือข่าย |
| ต้องทำซ้ำหลายร้อยครั้ง/วัน | ลดจำนวนการแตะ: **บันทึก & พิมพ์ → ไปบ้านถัดไป ≤ 3 แตะ**, auto-focus ช่องตัวเลข |
| ภาษา | ไทยเป็นหลัก (อังกฤษรอง), วันที่แบบ พ.ศ., ตัวเลขใหญ่อ่านง่าย |

### 10.2 แนวทางดีไซน์ (shadcn/ui → Flutter)

ยึดปรัชญา shadcn/ui: **เรียบ ขอบบางชัด พื้นที่ว่างพอดี สีกลาง (zinc) + สี accent เดียว** และ "เป็นเจ้าของ component เอง" (copy-in ไม่ใช่ black-box) — จึงสร้าง **Design System ภายใน** (`shared/ui`) บน Material 3 ด้วย `ThemeExtension` แทนการพึ่ง UI kit ภายนอกทั้งก้อน

| shadcn/ui | Flutter component (ภายใน) | หมายเหตุ |
| :--- | :--- | :--- |
| Button (default/secondary/outline/ghost/destructive) | `AppButton` (size: md 48dp, **lg 56dp** สำหรับ CTA ภาคสนาม) | มี loading/disabled state |
| Card | `AppCard` | ขอบ 1dp สี border, radius 12, ไม่ใช้เงาหนัก |
| Badge | `AppBadge` (success/warning/destructive/muted) | สถานะมิเตอร์/ซิงค์/พิมพ์ — **ต้องมีไอคอน/ข้อความ ไม่พึ่งสีอย่างเดียว** |
| Input / Textarea | `AppTextField` | label ลอย, error ใต้ช่อง |
| Tabs | `AppSegmentedTabs` | "ยังไม่จด / จดแล้ว" พร้อม count |
| Command (combobox ค้นหา) | `MeterSearchField` | ค้นหาเรียลไทม์ debounce ~150ms (ตรงตามข้อเสนอแนะ PDF: ค้นหามิเตอร์ ไม่ใช่ dropdown) |
| Sheet / Drawer | `showModalBottomSheet` (`DraggableScrollableSheet`) | สรุปผลหลังบันทึก, เลือกเส้นทาง/งวด |
| Dialog / AlertDialog | `AppDialog` | ยืนยันการกระทำเสี่ยง |
| Sonner (toast) | `AppToast` (SnackBar ที่ปรับสไตล์) | feedback เบา ๆ |
| Alert | `AppAlert` (banner) | Offline / Warning อ่านเลขผิดปกติ |
| Skeleton | `AppSkeleton` | ตอนโหลด local ครั้งแรก |
| Progress | `AppProgress` | ความคืบหน้าสาย "จดแล้ว 42/120" |
| Avatar | `AppAvatar` (initials fallback) | ตรงกับ Default Avatar ของ backend |
| (ไม่มีใน shadcn) | `NumericKeypad`, `MeterDigitsInput` | แป้นเลขขนาดใหญ่ + ช่องเลขแบบมิเตอร์ |

> ประเมิน `shadcn_ui` (Flutter port) ในช่วง spike: ถ้า maturity/accessibility/การรองรับฟอนต์ไทยดี สามารถใช้แทนบางส่วนได้ แต่ **ต้องไม่ทำให้ component ที่ใช้ทุกหน้าผูกกับ third-party** (ห่อด้วย `App*` เสมอ)

### 10.3 Design Tokens

**สี** (อิง shadcn *zinc* + accent สีน้ำ; ตรวจ contrast ด้วยเครื่องมือก่อน freeze):

| Token | Light | Dark |
| :--- | :--- | :--- |
| `background` | `#FFFFFF` | `#09090B` |
| `foreground` | `#09090B` | `#FAFAFA` |
| `card` | `#FFFFFF` | `#18181B` |
| `muted` | `#F4F4F5` | `#27272A` |
| `mutedForeground` | `#71717A` | `#A1A1AA` |
| `border` / `input` | `#E4E4E7` | `#27272A` |
| `primary` (น้ำ) | `#0369A1` (≈5.9:1 บนขาว) | `#38BDF8` |
| `primaryForeground` | `#FFFFFF` | `#082F49` |
| `destructive` | `#DC2626` | `#F87171` |
| `success` | `#16A34A` | `#4ADE80` |
| `warning` | `#D97706` | `#FBBF24` |
| `ring` | `#0369A1` | `#38BDF8` |

**Typography:** Sarabun (เนื้อหา) / Kanit (หัวข้อ) — ตรงกับเว็บ, bundle เป็น asset; ตัวเลขที่ต้องเรียงตรงหลัก (เลขมิเตอร์, เงิน) ใช้ `FontFeature.tabularFigures()`

| Style | ขนาด | ใช้ที่ |
| :--- | :-: | :--- |
| `displayMeter` | 40sp, w600, tabular | ช่องเลขมิเตอร์ |
| `title` | 20sp, w600 | หัวหน้าจอ/ยอดรวม |
| `body` | 16sp | เนื้อหา |
| `caption` | 13sp | ข้อมูลรอง (ไม่ใช้กับข้อมูลที่ต้องอ่านกลางแดด) |

**ระยะ/รูปร่าง:** grid 4dp; radius `sm 6 / md 8 / lg 12`; ขอบ 1dp; ขนาด touch ขั้นต่ำ 48dp (CTA 56dp)

**Motion/Feedback:** Haptic เบา ๆ เมื่อบันทึกสำเร็จ, สั่นแรงขึ้นเมื่อ error; animation สั้น (≤ 200ms) เคารพ `reduce motion`

### 10.4 Navigation & Information Architecture

```
Bottom Navigation (3 แท็บ)
├── จดมิเตอร์  (Route)   ← หน้าหลัก
├── คิว/ซิงค์  (Sync)    ← badge จำนวนรอซิงค์/พิมพ์ค้าง
└── ตั้งค่า    (Settings)

Routes (go_router)
/login · /bootstrap (ดาวน์โหลดข้อมูลครั้งแรก)
/route                       รายการมิเตอร์ (tabs: ยังไม่จด / จดแล้ว)
/reading/:meterId            หน้าจดมิเตอร์
/sync                        คิวซิงค์ + งานพิมพ์
/settings · /settings/printer · /settings/printer/pair
```

### 10.5 Flow หลัก

```mermaid
flowchart TD
    L["เปิดแอป"] --> A{"ล็อกอินแล้ว?"}
    A -- ไม่ --> LG["Login (Keycloak PKCE)"] --> BS
    A -- ใช่ --> BS{"มีข้อมูลสาย/งวดในเครื่อง?"}
    BS -- ไม่ --> DL["ดาวน์โหลดข้อมูลสายจด"] --> RT
    BS -- ใช่ --> RT["รายการมิเตอร์ (ยังไม่จด)"]
    RT --> S["ค้นหา/เลือกมิเตอร์"]
    S --> RD["หน้าจดมิเตอร์"]
    RD --> OCR["ถ่ายรูป + OCR (ไม่บังคับ)"]
    RD --> IN["กรอก/ยืนยันเลข"]
    OCR --> IN
    IN --> V{"ตรวจสอบเลข"}
    V -- "ผิดปกติ" --> W["เตือน/ขอเหตุผล"] --> IN
    V -- ปกติ --> SV["บันทึก & พิมพ์"]
    SV --> OK["สำเร็จ: ไปบ้านถัดไปทันที (พิมพ์ในพื้นหลัง)"]
    OK --> RT
```

### 10.6 State ที่ต้องออกแบบให้ครบ

| หน้า | Loading | Empty | Error | Offline | Edge |
| :--- | :--- | :--- | :--- | :--- | :--- |
| รายการมิเตอร์ | Skeleton | "จดครบทุกหลังแล้ว 🎉" / "ไม่พบมิเตอร์ตามคำค้น" | โหลด DB ไม่ได้ → ลองใหม่ | Pill "ออฟไลน์" (ใช้งานต่อได้) | งวดปิดแล้ว → ปุ่มจดถูกปิด + คำอธิบาย |
| จดมิเตอร์ | — | — | OCR ล้มเหลว → ใช้กรอกเอง | ใช้งานได้เต็ม | เลขน้อยกว่าครั้งก่อน, เลขสูงผิดปกติ, มิเตอร์ถูกตัด (`cutmeter=1`/`disconnected`) → เตือน |
| คิวซิงค์ | Skeleton | "ไม่มีรายการรอซิงค์" | `failed` แสดงเหตุผล + ปุ่มลองใหม่ | ปุ่มซิงค์ disabled + คำอธิบาย | `synced_with_diff` แสดงเปรียบเทียบยอด |
| ตั้งค่าเครื่องพิมพ์ | กำลังสแกน | "ไม่พบเครื่องพิมพ์" + คำแนะนำเปิด Bluetooth/ใกล้เครื่อง | Permission ถูกปฏิเสธ → ปุ่มไปตั้งค่าระบบ | — | เครื่องหลุดระหว่างทดสอบ |

### 10.7 Microcopy (ตัวอย่าง)

| สถานการณ์ | ข้อความ |
| :--- | :--- |
| เลขน้อยกว่าครั้งก่อน | "เลขนี้น้อยกว่าครั้งก่อน (1,250) กรุณาตรวจสอบ หรือเลือกเหตุผล: มิเตอร์เวียนรอบ / เปลี่ยนมิเตอร์" |
| ใช้น้ำสูงผิดปกติ | "ใช้น้ำ 85 หน่วย สูงกว่าปกติมาก (เฉลี่ย 18) ยืนยันว่าตัวเลขถูกต้อง?" |
| บันทึกสำเร็จ | "บันทึกแล้ว · กำลังพิมพ์ใบแจ้งหนี้" |
| พิมพ์ไม่สำเร็จ | "พิมพ์ไม่สำเร็จ ข้อมูลถูกบันทึกแล้ว — แตะเพื่อพิมพ์ใหม่" |
| ออฟไลน์ | "ออฟไลน์ — บันทึกไว้ในเครื่อง จะซิงค์อัตโนมัติเมื่อมีสัญญาณ" |
| ขอสิทธิ์ Bluetooth | "ต้องใช้ Bluetooth เพื่อเชื่อมต่อเครื่องพิมพ์ใบแจ้งหนี้" |

### 10.8 Accessibility & i18n

- รองรับ text scale ถึง 1.3× โดย layout ไม่แตก; `Semantics` ครบ (TalkBack) โดยเฉพาะ badge/ปุ่มไอคอน
- ไม่ใช้สีเป็นตัวบอกสถานะเพียงอย่างเดียว (ไอคอน + ข้อความ)
- ARB: `app_th.arb` (หลัก), `app_en.arb`; รูปแบบวันที่ พ.ศ. (เช่น งวด `12/2569`)

---

## 11. Wireframes

> ใช้เป็นแนวทางโครงสร้าง (low-fi) — ภาพ high-fi ให้สร้างด้วย v0.app จาก prompt ใน [§18](#18-ภาคผนวก-v0app-prompts) แล้วนำมาแปลงเป็น Flutter

### 11.1 รายการมิเตอร์ (หน้าหลัก)

```
┌─ Status bar ─────────────────────
│ ● ออนไลน์   ซิงค์รอ 3   🖨 พร้อมพิมพ์
├──────────────────────────────────
│ งวด 12/2569 ▾        สาย A · หมู่ 1 ▾
│ จดแล้ว 42/120   ▓▓▓▓▓░░░░░░░  35%
├──────────────────────────────────
│ 🔍 ค้นหา บ้านเลขที่ / ชื่อ / เลขมิเตอร์
├──────────────────────────────────
│ [ ยังไม่จด (78) ]  [ จดแล้ว (42) ]
├──────────────────────────────────
│ ▌ 101/1   นายสมหมาย ใจดี
│ ▌ HSG-0001 · ครั้งก่อน 105     [ ยังไม่จด ]
│ ─────────────────────────────────
│ ▌ 101/2   นางมาลี ศรีสุข
│ ▌ HSG-0002 · ครั้งก่อน 75      [ ยังไม่จด ]
│   ...
├──────────────────────────────────
│                       [ ถัดไป ▸ ]   ← FAB: ข้ามไปมิเตอร์ที่ยังไม่จดถัดไป
├──────────────────────────────────
│  จดมิเตอร์     คิว/ซิงค์ ③     ตั้งค่า
└──────────────────────────────────
```

### 11.2 หน้าจดมิเตอร์

```
┌─ ←  101/1 · นายสมหมาย ใจดี ──────
│ HSG-0001 · สาย A · ครั้งก่อน 105
├──────────────────────────────────
│ ┌────────────────────────────────┐
│ │   [  📷 ถ่ายรูปมิเตอร์  ]       │   ← หรือ thumbnail + "ถ่ายใหม่"
│ └────────────────────────────────┘
│ อ่านจาก OCR · 96%  (แก้ไขได้)
│
│   เลขมิเตอร์ครั้งนี้
│   ┌───┬───┬───┬───┬───┐
│   │ 0 │ 0 │ 1 │ 2 │ 0 │   ← displayMeter 40sp
│   └───┴───┴───┴───┴───┘
│ ⚠ (ถ้ามี) คำเตือน
│
│ ┌─ สรุปค่าน้ำ (คำนวณสด) ─────────┐
│ │ ใช้น้ำ            15 หน่วย      │
│ │ ค่าน้ำ ▾ (ขั้นบันได)    85.00   │
│ │ ค่ารักษามิเตอร์         10.00   │
│ │ VAT 7%                   6.65   │
│ │ ───────────────────────────────│
│ │ ยอดรวม              101.65 บาท │
│ └────────────────────────────────┘
│  ┌─┬─┬─┐
│  │1│2│3│   NumericKeypad ขนาดใหญ่
│  │4│5│6│
│  │7│8│9│
│  │.│0│⌫│
│  └─┴─┴─┘
├──────────────────────────────────  (sticky bottom bar)
│ [ บันทึก ]   [ 🖨 บันทึก & พิมพ์ ]  ← CTA หลัก 56dp
└──────────────────────────────────
```

### 11.3 สรุปหลังบันทึก (Bottom Sheet) และใบเสร็จ

```
┌─ ✓ บันทึกแล้ว ───────────────────
│ 101/1 · ใช้น้ำ 15 หน่วย · 101.65 บาท
│ 🖨 กำลังพิมพ์…  ▓▓▓▓░░
│
│ [  ถัดไป: 101/2 นางมาลี ▸  ]   ← CTA หลัก
│ [ ดูรายการ ]  [ พิมพ์ซ้ำ ]
└──────────────────────────────────

ใบแจ้งหนี้ (58mm — ตัวอย่างโครงสร้าง ให้สั้นที่สุด)
  อบต.ห้องแซง
  ใบแจ้งหนี้ค่าน้ำประปา  งวด 12/2569
  --------------------------------
  101/1 นายสมหมาย ใจดี  HSG-0001
  ก่อน 105  นี้ 120  ใช้ 15 หน่วย
  ค่าน้ำ 85.00  รักษา 10.00  VAT 6.65
  ยอดสุทธิ 101.65 บาท        (ตัวใหญ่)
  [QR → LIFF]
  เลขที่ INV-…  จด 03/12/2569 14:20
```

### 11.4 คิว/ซิงค์

```
┌─ คิว / ซิงค์ ────────────────────
│ อัปเดตล่าสุด 14:32     [ ซิงค์ตอนนี้ ]
├──────────────────────────────────
│ รอซิงค์ (3) · ส่งไม่สำเร็จ (1) · พิมพ์ค้าง (0)
│
│ ● 101/1  HSG-0001   รอซิงค์
│ ● 101/2  HSG-0002   รอซิงค์
│ ⚠ 205/4  HSG-0004   ส่งไม่สำเร็จ: เลขมิเตอร์ไม่ถูกต้อง   [ ลองใหม่ ] [ แก้ไข ]
│ ◐ 110/3  HSG-0010   ยอดต่างจากเซิร์ฟเวอร์ (101.65 → 104.30) [ ดูรายละเอียด ]
└──────────────────────────────────
```

### 11.5 ตั้งค่าเครื่องพิมพ์

```
┌─ ← เครื่องพิมพ์ ─────────────────
│ เครื่องที่ใช้:  XP-P300 (SPP)  ● เชื่อมต่อแล้ว
│ ขนาดกระดาษ:   (•) 58mm  ( ) 80mm
│ โหมดพิมพ์ไทย:  (•) อัตโนมัติ  ( ) ข้อความ  ( ) ภาพ
│ [ ทดสอบพิมพ์ ]   ผลล่าสุด: 1.4 วินาที
│ ─ ค้นหาเครื่องพิมพ์ ──────────────
│  ○ XP-P300      ○ BT-58 …
│ [ สแกนใหม่ ]
└──────────────────────────────────
```

---

## 12. โครงสร้างโปรเจกต์

วางที่ราก repo เป็น `mobile-flutter/` (ขนานกับ `backend-go/`, `frontend-react/`):

```
mobile-flutter/
├── app/                              # แอปหลัก
│   ├── lib/
│   │   ├── main.dart · bootstrap.dart
│   │   ├── app/                      # router, theme, l10n, DI root
│   │   ├── core/                     # network(dio), db(drift), error(Failure), sync, logging, security
│   │   ├── shared/ui/                # Design System: App* widgets, tokens, theme extensions
│   │   └── features/
│   │       ├── auth/                 # login, token store, app lock
│   │       ├── bootstrap/            # ดาวน์โหลด offline-bundle
│   │       ├── route_meters/         # รายการมิเตอร์, ค้นหา, tabs, progress
│   │       ├── reading/              # หน้าจด, OCR, validation, keypad
│   │       ├── printing/             # PrintService, queue, pairing UI
│   │       ├── sync/                 # SyncEngine, หน้าคิว
│   │       └── settings/
│   │           (แต่ละ feature: presentation/ application/ domain/ data/)
│   ├── test/ · integration_test/
│   └── pubspec.yaml
├── packages/
│   ├── billing_core/                 # pure Dart: คำนวณค่าน้ำ + golden tests
│   └── thermal_printing/             # Renderer + Transport interfaces/implementations + FakeTransport
├── analysis_options.yaml
└── README.md
```

- `billing_core` และ `thermal_printing` เป็น package แยกเพื่อ test เร็ว/แยกจาก Flutter และ reuse ได้ (ใช้ pub workspace หรือ melos)
- Flavors: `dev` / `staging` / `prod` ผ่าน `--dart-define-from-file` (API base URL, Keycloak issuer/client, feature flags)

---

## 13. Testing Strategy

| ระดับ | ครอบคลุม | เครื่องมือ |
| :--- | :--- | :--- |
| Unit | `billing_core` (golden ร่วมกับ Go/TS), validators, sync backoff, receipt renderer (ตรวจ byte sequence) | `flutter_test`, `mocktail` |
| Repository/DB | Query, migration, unique constraints, "เลขครั้งก่อนที่มีผล" | Drift in-memory DB |
| Sync Engine | idempotent resend, partial failure, token refresh, mismatch | `http_mock_adapter` + in-memory DB + fake clock |
| Printing | `FakePrinterTransport` เก็บ bytes → ตรวจ ESC/POS; จำลอง disconnect/ช้า/เขียนล้มเหลว | `flutter_test` |
| Widget | หน้าจด (validation/warnings), tabs, search, sync list | `flutter_test` |
| Golden (visual) | หน้าจอหลักทั้ง light/dark, text scale 1.0/1.3 | `alchemist` |
| Integration | โหมดเครื่องบิน: login → bundle → จด → พิมพ์(fake) → ออนไลน์ → sync | `integration_test` |
| Hardware-in-the-loop | Benchmark เครื่องพิมพ์จริง (§7.7) — สคริปต์ที่รันบนอุปกรณ์ + บันทึกผล | แอป debug/benchmark mode |
| Contract | DTO ↔ `openapi.yaml`/ตัวอย่าง response จริงของ backend | JSON fixtures จาก backend test |
| Security | ไม่มี token/PII ใน log, SQLCipher เปิดอยู่, MIME validation | Checklist + test อัตโนมัติ |

> **หมายเหตุ OpenAPI:** `openapi.yaml` ปัจจุบันระบุ response แบบอธิบายสั้น (ยังไม่มี schema เต็ม) จึง **เขียน DTO ด้วยมือ** (`json_serializable`) แล้วใช้ JSON fixture จริงจาก backend เป็น contract test; ถ้าทีม backend เติม schema ภายหลัง ค่อยพิจารณา codegen

---

## 14. CI/CD & Observability

- **CI (GitHub Actions):** `flutter analyze` → `dart format --set-exit-if-changed` → `flutter test --coverage` → `build apk`/`appbundle` (flavor staging) — บังคับ pass ก่อน merge (สอดคล้อง `git-workflow` ของ repo)
- **Distribution:** Firebase App Distribution หรือ Google Play Internal Testing (หรือ MDM ถ้า อบต. มี) — ต้องมีวิธีบังคับอัปเดต (BCR-8)
- **Versioning:** SemVer + build number; ส่ง `X-App-Version` ทุก request
- **Telemetry (scrub PII):** `print_latency_ms`, `print_failure_reason`, `ocr_confidence`, `sync_duration`, `sync_failure_reason`, ขนาดคิวค้าง — ใช้ติดตาม G1/G2/G4
- **Diagnostics:** ปุ่ม "ส่งออกบันทึกการทำงาน" (rotating log, redact แล้ว) ให้เจ้าหน้าที่ส่งให้ทีม support
- **ADR:** เมื่ออนุมัติ เขียน ADR 0012 + อัปเดต `docs/adr/README.md` ตามกฎ repo

---

## 15. สิ่งที่ Backend ต้องเพิ่ม/แก้ (Backend Change Requests)

ตรวจจากโค้ดปัจจุบันของ backend แล้วพบช่องว่างที่แอปมือถือต้องการ:

| ID | รายการ | สถานะปัจจุบัน | ความเร่งด่วน |
| :-: | :--- | :--- | :-: |
| **BCR-1** | **Endpoint อัปโหลดรูปมิเตอร์** (multipart, validate MIME ด้วย magic bytes, ≤ N MB) เช่น `POST /api/v1/tabwater/readings/photo` → คืน URL | มี `uploads/meters/` ใน `server.go` แต่ไม่มี route รับ; `RecordMeterReadingCommand` มีเพียง `reading_photo_url` (string) | 🔴 บล็อก MVP (ถ้าต้องส่งรูป) |
| **BCR-2** | **Keycloak client `water-mobile`** (public, PKCE, redirect URI custom scheme, `offline_access`, audience `water-api`, อายุ offline session เหมาะกับงานหลายวัน) | มีเฉพาะ `water-web`, `water-api` | 🔴 บล็อก MVP |
| **BCR-3** | **Sync response แบบรายรายการ**: `[{client_reading_id, status, invoice_id?, error_code?}]` | คืนเพียง `total_received`, `synced_count`, `invoices[]` → ตรวจรายการที่ล้มเหลวยาก | 🟠 สูง |
| **BCR-4** | **นิยามการ "แก้ไข" reading ที่ sync แล้ว**: upsert/`PUT /readings/:id` หรือ `supersedes_client_reading_id` | การส่ง `client_reading_id` เดิมซ้ำ = ถูก dedupe → การแก้ไขที่ sync แล้วจะไม่ถูกบันทึก | 🟠 สูง |
| **BCR-5** | **กติกา `inv_no`**: client สร้างอย่างไรให้ไม่ชนข้ามเครื่อง (`inv_no` เป็น UNIQUE และ validate ว่าห้ามว่าง) — เสนอให้ server เป็นผู้ออกเลข หรือใช้รูปแบบ deterministic `INV-{period}-{meternumber}` | client เป็นผู้ส่ง `inv_no` | 🟠 สูง |
| **BCR-6** | **Bundle แบบกรองสาย/เพิ่มประสิทธิภาพ**: `?route_id=` / `mine=true` (ตาม `staff_id` ของเส้นทาง), `ETag`/`updated_since`; `GET /tabwater/meter-routes?mine=true` | `offline-bundle` กรองด้วย `zone_id`; routes คืนทั้ง org | 🟡 กลาง |
| **BCR-7** | **บันทึก `rate_config` version/hash ใน invoice** เพื่อตรวจ mismatch และ audit | ไม่มี | 🟡 กลาง |
| **BCR-8** | **`GET /api/v1/mobile/config`**: `min_supported_version`, feature flags, ค่า default ของ printer, `liff_url` | ไม่มี | 🟡 กลาง |
| **BCR-9** | กติกามิเตอร์ **เวียนรอบ/เปลี่ยนมิเตอร์** (field `reading_reason`) | `current_meter < last` ถูกคำนวณเป็น `water_used = max(0, …)` ตามฝั่ง client | 🟡 กลาง |

---

## 16. Roadmap & Backlog

### 16.1 เฟส

| Phase | เป้าหมาย | Exit criteria |
| :-: | :--- | :--- |
| **0 — Spikes (ทำก่อนทุกอย่าง)** | ลดความเสี่ยงสูงสุด 3 ข้อ: (1) **Printer benchmark** §7.7, (2) **OCR accuracy** กับรูปมิเตอร์จริง, (3) Keycloak PKCE + token offline | มีตัวเลข/ผลทดสอบ → ปรับ G2, เลือก default transport/renderer, ตัดสินใจ OCR (ML Kit vs custom) |
| **1 — MVP** | Login, bootstrap, รายการ+ค้นหา+tabs, หน้าจด, billing_core, save→outbox, พิมพ์ (queue + 1 transport + renderer ที่ผ่าน spike), sync + idempotency | ผ่าน G1–G4 ในการทดสอบภาคสนาม 1 สาย |
| **2 — Hardening** | OCR polish, edit reading (หลัง BCR-4), กรณีเวียนรอบ/เปลี่ยนมิเตอร์, SQLCipher+app lock, telemetry, force-update, reprint | Pilot 1 หมู่บ้าน 1 รอบบิล |
| **3 — Expansion** | iOS (BLE), ตัดมิเตอร์/แจ้งเหตุสำหรับ Staff (ต่อยอด ADR 0011), ตั้งเวลา sync, MDM | ตามความต้องการ |

> ไม่ใส่ประมาณการเวลาในเอกสารนี้ — ให้ทีมประเมินหลังจบ Phase 0 เมื่อรู้ความเสี่ยงจริง

### 16.2 Epics (ตั้งต้น Backlog)

| Epic | เนื้อหา | พึ่งพา | Acceptance (ย่อ) |
| :-: | :--- | :--- | :--- |
| E0 | Project scaffold, lint, CI, theme/tokens, `shared/ui` | — | CI เขียว, golden ของ component หลักผ่าน |
| E1 | Auth (PKCE), secure storage, app lock | BCR-2 | ล็อกอิน/refresh/ออฟไลน์ไม่ถูก logout |
| E2 | Drift schema + bootstrap จาก offline-bundle | — | ดาวน์โหลดแล้วใช้งานโหมดเครื่องบินได้ |
| E3 | รายการมิเตอร์: ค้นหา, tabs, progress, route filter | E2 | ค้นหา 2,000 รายการลื่น (< 100ms ต่อคีย์) |
| E4 | `billing_core` + หน้าจด + validation + keypad | E2 | ผ่าน golden ทุก vector; ตรง Go/TS |
| E5 | Printing subsystem: transport, renderer, queue, pairing UI | Spike §7.7 | ผ่าน G2 บนเครื่องที่ อบต. ใช้ |
| E6 | Sync Engine (outbox, backoff, photo) | BCR-1, 3, 5 | ไม่มี duplicate; ส่งซ้ำปลอดภัย; mismatch แสดงผล |
| E7 | OCR + กล้อง | Spike OCR | แม่นยำตามเกณฑ์ที่ตกลงหลัง spike; ผู้ใช้แก้ได้เสมอ |
| E8 | Settings, Sync screen, diagnostics, telemetry | E5, E6 | ส่งออก log ได้โดยไม่มี PII |
| E9 | Hardening: SQLCipher, force-update, edit reading | BCR-4, 8 | Security checklist ผ่าน |

---

## 17. ความเสี่ยง & Open Questions

### 17.1 ความเสี่ยง

| ความเสี่ยง | ผลกระทบ | โอกาส | มาตรการ |
| :--- | :--- | :-: | :--- |
| เครื่องพิมพ์ราคาประหยัดไม่รองรับไทย/ไม่เสถียร | พิมพ์เพี้ยน/ช้า | สูง | Raster renderer + capability test + printer profile + benchmark |
| ปลั๊กอิน Bluetooth ไม่รองรับบางเครื่อง/Android version | เชื่อมต่อไม่ได้ | กลาง | Interface `PrinterTransport` สลับได้; ทดสอบหลายรุ่น; มี BLE+SPP |
| OCR อ่านมิเตอร์กลไกไม่แม่น | ผู้ใช้เสียเวลาแก้เลข | สูง | OCR เป็นตัวช่วย + ROI + sanity check; พิจารณา custom model Phase 2+ |
| สูตรคิดเงินเพี้ยนระหว่าง Go/TS/Dart | ยอดไม่ตรง | กลาง | Golden vectors ร่วม + mismatch detection |
| ข้อมูล PII บนมือถือรั่วเมื่อเครื่องหาย | ละเมิดข้อมูลส่วนบุคคล | กลาง | SQLCipher + app lock + Keystore + remote revoke (ปิด user ใน Keycloak) |
| Background sync ถูก OS จำกัด (battery optimization) | ข้อมูลค้างนาน | กลาง | Foreground trigger + คำแนะนำปิด battery optimization + แสดงคิวค้างชัดเจน |
| Backend BCR ล่าช้า | บล็อก MVP | กลาง | จัดลำดับ BCR-1/2 เป็นงานแรก; เตรียม mock server |

### 17.2 Open Questions & Confirmed Decisions

| # | คำถาม | สถานะ / คำตอบ | ผลต่อดีไซน์ |
| :-: | :--- | :--- | :--- |
| Q1 | **เครื่องพิมพ์ที่ใช้อยู่รุ่นอะไร** (58/80mm, Classic หรือ BLE)? พิมพ์ภาษาไทยบนเว็บได้ถูกต้องไหม? | ✅ **58mm** *(กำลังยืนยันรุ่น/transport ปลีกย่อยตอนทดสอบหน้างาน)* | ล็อก default `paper_mm = 58` (**384 dots / 32 ตัวอักษรต่อบรรทัด / 48 bytes ต่อแถว raster**, ใบเสร็จ ~29 KB); คง `PrinterTransport` (SPP เป็นหลัก + BLE สำรอง) และ `AutoReceiptRenderer` (Text CP874 + Raster) รองรับผล capability test ตอน pair |
| Q2 | เจ้าหน้าที่ใช้ **Android ล้วน** หรือมี iPhone ด้วย? | ✅ **Android เป็นหลัก** | ยืนยัน Phase 1 MVP โฟกัส **Android เท่านั้น** ใช้ **Classic SPP (RFCOMM)** เป็น transport หลัก (คง abstraction `PrinterTransport` + BLE ไว้สำหรับ Phase 3 iOS) |
| Q3 | เวอร์ชัน Android ต่ำสุดและสเปกเครื่องของเจ้าหน้าที่? | ✅ **Android 10 (`minSdk = 29`)** | ใช้ได้ทั้ง `google_mlkit_text_recognition`, `sqlcipher_flutter_libs`, `local_auth` (BiometricPrompt), Android Keystore และ Scoped Storage ได้เต็มรูปแบบ; permission Bluetooth ต้องรองรับทั้ง Android 10–11 (`ACCESS_FINE_LOCATION`) และ Android 12+ (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`) |
| Q4 | ออฟไลน์นานสุดกี่วัน? จำนวนมิเตอร์ต่อเจ้าหน้าที่? | ⏳ รอคำตอบ | ตั้งอายุ offline token, ขนาด DB, นโยบาย bundle |
| Q5 | กติกามิเตอร์เวียนรอบ/เปลี่ยนมิเตอร์/จดไม่ได้ ในทางปฏิบัติของ อบต.? | ⏳ รอคำตอบ | BCR-9 และหน้าจอ edge case |
| Q6 | ต้องให้เจ้าหน้าที่ **แก้ไขการจดที่ sync แล้ว** ได้หรือไม่ (ใครอนุมัติ)? | ⏳ รอคำตอบ | BCR-4 และสิทธิ์ |
| Q7 | แอปจะแจกจ่ายอย่างไร (Play Store / ไฟล์ APK / MDM)? | ⏳ รอคำตอบ | กลไกอัปเดตและ force-update |
| Q8 | ต้องการให้ฟีเจอร์ตัดมิเตอร์/แจ้งเหตุ (ADR 0011) ของ Staff อยู่ในแอปนี้ด้วยเมื่อไร? | ⏳ รอคำตอบ | จัดลำดับ Phase 3 |

---

## 18. ภาคผนวก: v0.app Prompts

> v0.app สร้างโค้ด React + Tailwind + shadcn/ui — ใช้เป็น **ภาพอ้างอิง visual/ interaction** แล้วแปลงเป็น Flutter ด้วย token ใน §10.3 (ไม่ได้นำโค้ดไปใช้ตรง ๆ) ตั้งค่า preview เป็นมือถือ 390×844

**Prompt 0 — Design tokens (ใส่ก่อนทุกหน้า)**
```
Mobile-first app (390px wide), Thai language UI, shadcn/ui zinc theme with a water-blue
primary (#0369A1). Fonts: Sarabun for body, Kanit for headings. Minimum body text 16px,
minimum touch target 48px, primary actions 56px tall, high contrast for outdoor sunlight.
Rounded corners 8–12px, 1px borders, no heavy shadows. Use lucide icons.
```

**Prompt 1 — รายการมิเตอร์**
```
Meter reading list screen for a water utility field reader. Top: status pills (online,
3 pending sync, printer ready). Period dropdown "งวด 12/2569" and route dropdown
"สาย A · หมู่ 1". Progress bar "จดแล้ว 42/120". Sticky search input (house no / name /
meter number). Segmented tabs "ยังไม่จด (78)" and "จดแล้ว (42)". List of cards: house no,
homeowner name, meter number "HSG-0001", previous reading, status badge. A floating
button "ถัดไป". Bottom nav: จดมิเตอร์, คิว/ซิงค์ (badge 3), ตั้งค่า.
```

**Prompt 2 — หน้าจดมิเตอร์**
```
Meter reading entry screen. Header with house no, owner name, meter no, previous reading.
A camera card ("ถ่ายรูปมิเตอร์") and an OCR chip "อ่านจาก OCR · 96% (แก้ไขได้)". Large
5-digit odometer-style input (40px tabular numerals). Amber warning alert area. A
collapsible bill summary card: units used, water charge (expandable tier breakdown),
meter fee, VAT 7%, total bold. Large numeric keypad. Sticky bottom bar with two buttons:
"บันทึก" (outline) and "บันทึก & พิมพ์" (primary, 56px).
```

**Prompt 3 — สรุปหลังบันทึก**
```
Bottom sheet shown after saving a reading: green check "บันทึกแล้ว", summary line (house,
units, total), printing progress indicator "กำลังพิมพ์…", primary button "ถัดไป: 101/2
นางมาลี ▸", secondary buttons "ดูรายการ" and "พิมพ์ซ้ำ". Variant: print failed with
warning badge and "ลองพิมพ์ใหม่" button (data already saved).
```

**Prompt 4 — คิว/ซิงค์**
```
Sync queue screen: header with last sync time and "ซิงค์ตอนนี้" button. Filter chips:
รอซิงค์ (3), ส่งไม่สำเร็จ (1), พิมพ์ค้าง (0). List items with status badge (pending,
failed with reason and retry/edit actions, "ยอดต่างจากเซิร์ฟเวอร์" with old→new total).
Empty state "ไม่มีรายการรอซิงค์".
```

**Prompt 5 — ตั้งค่าเครื่องพิมพ์**
```
Printer settings screen: connected printer card with status dot, paper width radio
(58mm/80mm), Thai print mode radio (อัตโนมัติ/ข้อความ/ภาพ), "ทดสอบพิมพ์" button with last
result time, list of discovered Bluetooth devices, "สแกนใหม่" button, permission-denied
empty state with "ไปที่ตั้งค่า".
```

---

## ขั้นตอนถัดไป (หลังอนุมัติเอกสารนี้)

1. ตอบ Open Questions §17.2 (โดยเฉพาะ Q1–Q3)
2. เริ่ม **Phase 0 spikes** (printer benchmark / OCR / Keycloak PKCE) และส่ง BCR-1, BCR-2 ให้ทีม backend
3. เขียน **ADR 0012** (Proposed → Accepted หลัง spike) และอัปเดต `docs/adr/README.md`
4. ใช้ `writing-plans` แตก Epic E0–E9 เป็น task ย่อยพร้อมเริ่ม implement
