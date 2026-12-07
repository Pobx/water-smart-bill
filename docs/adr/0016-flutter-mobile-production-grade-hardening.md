# ADR 0016: การยกระดับแอปพลิเคชัน Flutter Mobile สู่ระดับ Production-Grade (Auth/Sync, Reading/Printing/Camera และ Native Android Bluetooth/Release Security)

## Status
Accepted (วันที่ 2026-12-07)

## Context
จากการตรวจสอบเชิงลึก (Production-Readiness Audit) ของแอปพลิเคชัน `mobile-flutter/` สำหรับเจ้าหน้าที่จดมิเตอร์ภาคสนาม พบประเด็นความเสี่ยงระดับ **Critical 4 รายการ** และ **High 13 รายการ** ที่ทำให้ยังไม่สามารถขึ้นใช้งานจริงในพื้นที่ (Production Rollout) ได้อย่างปลอดภัย แบ่งเป็น 3 กลุ่มหลัก:

1. **Core, Authentication, Offline Database & Background Sync (`app/lib/core`, `app/lib/features/auth`, `app/lib/features/sync`):**
   - **Critical #1 — WorkManager ไม่ถูก Initialize และไม่ดัก `PlatformException`:** ไม่มี `Workmanager().initialize(...)` / `callbackDispatcher` ใน `main.dart` ทำให้ background sync ไม่ทำงาน และ `WorkmanagerSyncScheduler.scheduleRetry()` ไม่ catch `PlatformException` จนทำให้ error recovery ใน `SyncEngine._runSync()` พังกลางคัน
   - **Critical #2 — HTTP 5xx / 429 ระหว่าง Refresh Token ถูกล้าง Session ทิ้ง:** `BackendAuthRepository._mapDioError` map สถานะ 5xx/429 เป็น `InvalidGrantFailure` ทำให้ `AuthController._performRefresh` ลบ token ออกจาก `SecureTokenStore` และเตะเจ้าหน้าที่ออกจากระบบกลางพื้นที่อับสัญญาณ ขัดกับหลัก Offline-First
   - **High #3 — ขาด Global Error Handling & Crash Telemetry:** `main.dart` ไม่มี `FlutterError.onError`, `PlatformDispatcher.instance.onError`, `runZonedGuarded` และ `ErrorWidget.builder`
   - **High #4 — Batch Sync 401/403 ทำรายการเสียทั้งชุด & ปุ่มซิงค์ข้าม `failed`:** `SyncEngine._isClientError` ตีความ 401/403 เป็น permanent error ทำให้รายการสูงสุด 50 รายการกลายเป็น `failed` ทั้งชุด ขณะที่ปุ่ม "ซิงค์ตอนนี้" ใน `SyncQueueScreen` เรียก `syncPending()` ซึ่งดึงเฉพาะ `pending`
   - **High #5 — ช่องโหว่ `AuthInterceptor` & Cross-User PIN Carryover:** `replayDio` ไม่มี interceptor ตรวจจับ `SESSION_REVOKED_OTHER_DEVICE`, `onRequest`/`onError` ขาด `try/catch` เสี่ยง deadlock `QueuedInterceptor` และ `_performRefresh` เมื่อเจอ `InvalidGrantFailure` ไม่ได้ล้าง PIN ทำให้ผู้ใช้คนถัดไปบนแท็บเล็ตส่วนกลางสืบทอด PIN เดิม
   - **High #6 — Unhandled Keystore `PlatformException`:** `SecureTokenStore.writeSession` และ `PinStorageService` ไม่ดัก exception ทำให้หน้า Login ค้างอยู่ที่ `AuthLoading` หรือหน้า PIN ค้างเมื่อ Android Keystore ล้มเหลว
   - **High #7 — Unawaited Async `VoidCallback` ใน PIN/Login:** callback แบบ synchronous รอ network call นานสูงสุด 20 วินาทีโดยไม่บล็อกปุ่มซ้ำ ทำให้กดซ้ำและเกิด double-navigation race
   - **High #8 — `SyncQueueScreen` Cooldown ค้างและซ่อน `errorMessage`:** ปุ่ม cooldown ไม่ตั้ง `Timer` เพื่อ rebuild เมื่อครบเวลา, ไม่แสดง `syncState.errorMessage` และ `SyncController` ไม่มี `ref.mounted` guard หลัง `await`
   - **High #9 — `AppDatabase` ขาด MigrationStrategy, SQLite WAL/`busy_timeout` และ Cross-Org Pruning:** เสี่ยง `SQLITE_BUSY`, ปัญหาอัปเกรด schema v2+ และข้อมูลมิเตอร์ข้าม อบต. ค้างอยู่บนอุปกรณ์ที่ใช้ร่วมกัน
   - **High/Medium #10 — `AppConfig` Silent Staging Fallback:** ค่า default ชี้ไป staging URLs และ `APP_ENV=staging` โดยไม่ fail-fast เมื่อ release config ตกหล่น

2. **Field Reading, Thermal Printing & Camera (`app/lib/features/reading`, `app/lib/features/printing`, `packages/thermal_printing`):**
   - **Critical #3 — ปุ่ม "บันทึก & พิมพ์" ไม่พิมพ์ใบแจ้งค่าน้ำจริง:** `saveReading()` เขียนแถวลงตาราง `print_jobs` แบบ write-only โดยไม่มีตัวอ่านหรือส่งเข้า `PrintQueueService.enqueue()`, `QrPaymentEncoder` ไม่มี caller และ `ReadingReceiptSnapshot` ขาดฟิลด์สำคัญ (`orgDeptName`, `orgAddress`, `orgPhone`, `orgLogoBytes`, `customerCode`, `dueDate`, `arrears`, `qrPayload`)
   - **High #11 — แก้ไขรายการ `pending` ทำ `lastMeter`/`waterUsed` เพี้ยน:** `effectiveLastMeter` นับรวม `currentMeter` ของรอบปัจจุบันที่ยังไม่ซิงค์ ทำให้แก้ไขตัวเลขลดลงไม่ได้ และการแก้เพิ่มขึ้นคำนวณหน่วยน้ำผิด
   - **High #12 — `ReceiptSnapshot.copyWith` และ JSON Serialization ทำข้อมูลหายเมื่อพิมพ์สำเนา:** ฟิลด์ `arrears`, `qrPayload`, `orgLogoBytes`, `orgDeptName`, `customerCode`, `dueDate` หายไปเมื่อพิมพ์ซ้ำ (`สำเนา`) ทำให้ยอดรวมผิดและไม่มี QR ชำระเงิน
   - **High #13 — Unhandled Renderer Exception ทำ `PrintQueueService` ค้าง:** `_renderer.render(...)` อยู่นอก `try/catch` ใน `unawaited(_processLoop())` ทำให้ job ค้างในสถานะ `rendering` และทิ้งคิวที่เหลือ
   - **High #14 — `MeterCameraScreen` Lifecycle & Resource Leaks:** ขาด `WidgetsBindingObserver`/`didChangeAppLifecycleState`, ไม่ dispose `CameraController` เมื่อ init ล้มเหลว และเรียก `ref.read` หลัง `await` โดยไม่ตรวจ `mounted`

3. **Native Android Bluetooth & Release Security (`app/android/`):**
   - **Critical #4 — Android BLE GATT Connect Race & Silent Write Drops:** `BluetoothPrinterChannel.kt` เรียก `gatt.requestMtu(185)` และ `gatt.discoverServices()` ติดกันทันทีโดยไม่รอ `onMtuChanged` (Android GATT อนุญาตเฉพาะ 1 in-flight operation จึงทิ้ง `discoverServices()`), `onServicesDiscovered` ไม่ข้าม GAP (`0x1800`) / GATT (`0x1801`), และ `handleWrite` ไม่ตรวจ return status ของ `gatt.writeCharacteristic()` หรือรอ `onCharacteristicWrite` แต่คืน `true` เสมอ
   - **High #15 — Native SPP Socket Leak, Unsynchronized `closeActiveConnections()` และ Dispose Leak:** `tryOpenSppSocket` ไม่ปิด `BluetoothSocket` ที่เชื่อมต่อล้มเหลวใน `catch` blocks ทำให้รั่ว RFCOMM descriptor, `STATE_DISCONNECTED` บน Binder thread เรียก `closeActiveConnections()` แข่งกับ `ioExecutor` ใน `handleWrite` โดยไม่มี lock, และ `dispose()` ไม่ complete `pendingPermissionResult` ทำให้ Dart Future ค้าง
   - **High #16 — Release Signing Debug Fallback & Android 12+ `dataExtractionRules`:** `app/android/app/build.gradle.kts` fallback ไปใช้ `debug` keystore แบบเงียบๆ เมื่อไม่มี `key.properties` และ `AndroidManifest.xml` ขาด `android:dataExtractionRules` ทำให้ Android 12+ Device-to-Device (D2D) transfer สามารถคัดลอก SQLite database ที่มีข้อมูลประชาชน (PII) ออกได้

## Decision

### 1. Core, Auth, Offline DB & Background Sync Hardening
- **WorkManager Initialization & Safe Retry:** เพิ่ม `@pragma('vm:entry-point')` `callbackDispatcher` และเรียก `Workmanager().initialize(...)` พร้อมลงทะเบียน periodic sync ใน `main.dart`; ดัก `PlatformException` ใน `WorkmanagerSyncScheduler` เพื่อไม่ให้ขัดขวาง error recovery ของ `SyncEngine`
- **Offline-First Token Refresh Classification:** แยก transient server errors (`5xx`, `429`, network timeouts) ออกจาก `InvalidGrantFailure` (`400`/`401` invalid_grant) เพื่อคง token และอนุญาตให้เจ้าหน้าที่ทำงานแบบออฟไลน์ต่อไปได้ระหว่างเซิร์ฟเวอร์ขัดข้องชั่วคราว
- **Global Error Handling:** ติดตั้ง `FlutterError.onError`, `PlatformDispatcher.instance.onError`, `runZonedGuarded` และ custom `ErrorWidget.builder` ใน `main.dart`
- **Resilient Sync Queue & UI Feedback:** ไม่ตีตราทั้ง batch เป็น `failed` เมื่อเจอ `401`/`403` (ให้เป็น retryable/auth-required), รองรับการสั่ง retry รายการ `failed` จากปุ่ม "ซิงค์ตอนนี้", เพิ่ม `Timer` อัปเดต countdown ปุ่ม cooldown, แสดง `syncState.errorMessage` บน `SyncQueueScreen` และเพิ่ม `if (!ref.mounted) return` guard ใน `SyncController`
- **AuthInterceptor, Keystore & Shared-Tablet Hygiene:** หุ้ม `onRequest`/`onError` ด้วย `try/catch` เพื่อให้ `handler.next`/`handler.reject` ถูกเรียกเสมอ, ตรวจ `SESSION_REVOKED_OTHER_DEVICE` บน replayed requests, เรียก `clearPin()` เมื่อ session ถูก revoke/invalid_grant, ดัก `PlatformException` ใน `SecureTokenStore`/`PinStorageService`, และเปลี่ยน PIN/Login callbacks เป็น `Future<void> Function()` ที่มี loading/in-flight guard
- **SQLite WAL, `busy_timeout` & Tenant Pruning:** เปิด `PRAGMA journal_mode=WAL` และ `PRAGMA busy_timeout=5000`, กำหนด `MigrationStrategy` ใน `AppDatabase`, และ prune ข้อมูลมิเตอร์/องค์กรที่ไม่อยู่ในองค์กรปัจจุบันเมื่อ sync หรือ logout เพื่อความปลอดภัยบนแท็บเล็ตส่วนกลาง

### 2. Field Reading, Thermal Printing & Camera Hardening
- **End-to-End Save & Print + QR Slip:** เชื่อม `saveReading()` เข้ากับ `PrintQueueService.enqueue()` และ `QrPaymentEncoder` พร้อมเติมฟิลด์ครบถ้วนใน `ReadingReceiptSnapshot` (`orgDeptName`, `orgAddress`, `orgPhone`, `orgLogoBytes`, `customerCode`, `dueDate`, `arrears`, `qrPayload`)
- **Accurate Pending Reading Edits:** แยกค่า `lastMeter` ของรอบก่อนหน้าออกจาก `currentMeter` ของรายการ `pending` ในรอบปัจจุบัน เพื่อให้แก้ไขตัวเลขทั้งลดลงและเพิ่มขึ้นได้ถูกต้องโดยไม่ทำให้ `waterUsed` เพี้ยน
- **Lossless Receipt Reprint & Resilient Print Queue:** เพิ่มฟิลด์ที่ขาดทั้งหมดใน `ReceiptSnapshot.copyWith`, `toJson`, `fromJson` และหุ้ม `_renderer.render(...)` ด้วย `try/catch` เพื่อ mark job เป็น `failed` อย่างสะอาดและเดินคิวงานถัดไปได้โดยไม่ค้าง
- **Camera Lifecycle Safety:** เพิ่ม `WidgetsBindingObserver` ใน `MeterCameraScreen` เพื่อ dispose/re-initialize `CameraController` ตาม `AppLifecycleState`, dispose controller เสมอเมื่อ `initialize()` ล้มเหลว และตรวจ `mounted` ก่อนใช้ `ref.read` หลัง `await`

### 3. Native Android BLE/SPP & Release Security Hardening
- **Serialized BLE GATT Handshake (`BluetoothPrinterChannel.kt`):**
  - เรียก `gatt.requestMtu(185)` ก่อนแล้วจึงเรียก `gatt.discoverServices()` ภายใน `onMtuChanged` โดยใช้ `AtomicBoolean` รับประกันการเรียก `discoverServices()` เพียงครั้งเดียว พร้อม fallback timer `1500ms` (cancel ใน `finally`) กรณีเครื่องพิมพ์ไม่ส่ง `onMtuChanged`
  - ใน `onServicesDiscovered` ข้าม standard GAP (`00001800-0000-1000-8000-00805F9B34FB`) และ GATT (`00001801-0000-1000-8000-00805F9B34FB`) services ก่อนเลือก writable characteristic
  - ใน `handleWrite` (BLE) ตรวจ return status ของ `gatt.writeCharacteristic(...)` ทั้ง API 33+ (`BluetoothStatusCodes.SUCCESS`, retry สั้นๆ เมื่อเจอ `ERROR_GATT_WRITE_REQUEST_BUSY`) และ legacy API (`Boolean`), รอผลลัพธ์จาก `onCharacteristicWrite` ผ่าน `CountDownLatch` พร้อม timeout `5000ms` และเรียก `postError` ทันทีหาก chunk ใดล้มเหลว
- **Leak-Free SPP & Thread-Safe Connection Management (`BluetoothPrinterChannel.kt`):**
  - ปิด `BluetoothSocket` ที่เชื่อมต่อไม่สำเร็จในทุก `catch` block ของ `tryOpenSppSocket` (`secure`, `insecure`, `fallback`) ด้วย `closeQuietly`
  - ซิงโครไนซ์การอ่าน/เขียนสถานะการเชื่อมต่อ, `closeActiveConnections()`, `onConnectionStateChange`, และ `onCharacteristicWrite` ด้วย `connectionLock` (โดยไม่ถือ lock คร่อม blocking `await`/`sleep` เพื่อป้องกัน deadlock)
  - ใน `dispose()` complete `pendingPermissionResult` ด้วย error code `"DISPOSED"` ก่อนล้างค่า เพื่อไม่ให้ Dart Future ค้าง
- **Fail-Closed Release Signing & Android 12+ Data Protection:**
  - ใน `mobile-flutter/app/android/app/build.gradle.kts` ห้าม fallback ไปใช้ `debug` signing สำหรับ `release` build โดยอัตโนมัติ: หากมีการรัน release task โดยไม่มี `key.properties`/keystore ที่สมบูรณ์ (และไม่ได้ส่ง `-PallowDebugReleaseSigning=true` อย่างชัดเจน) ให้โยน `GradleException` ทันที ขณะที่ debug build/test และ CI (`.github/workflows/mobile-release.yml` ที่สร้าง `key.properties` จาก secrets) ยังทำงานได้ตามปกติ 100%
  - สร้าง `mobile-flutter/app/android/app/src/main/res/xml/data_extraction_rules.xml` เพื่อ exclude `sharedpref`, `database`, และ `file` ทั้งใน `<cloud-backup>` และ `<device-transfer>` และผูก `android:dataExtractionRules="@xml/data_extraction_rules"` ใน `AndroidManifest.xml`

## Consequences
- **Positive:**
  - เจ้าหน้าที่ภาคสนามสามารถจดมิเตอร์ แก้ไขรายการ `pending` และพิมพ์ใบแจ้งค่าน้ำพร้อม QR ชำระเงินผ่านทั้ง SPP และ BLE ได้จริงและแม่นยำ รวมถึงพิมพ์สำเนาได้ข้อมูลครบถ้วน
  - การทำงานแบบ Offline-First ทนทานต่อสัญญาณขาดหายหรือเซิร์ฟเวอร์ขัดข้องชั่วคราว (5xx/429 ไม่เตะออกจากระบบ), background sync ทำงานได้จริง และไม่เกิด socket/GATT/camera/keystore leak
  - ป้องกันการปล่อย Release APK ที่เผลอเซ็นด้วย `debug` keystore และปิดช่องทางรั่วไหลของข้อมูลประชาชน (PII) ผ่าน Android 12+ Cloud Backup และ Device-to-Device transfer
- **Negative:**
  - การรอ `onCharacteristicWrite` ทีละ chunk ใน BLE ช่วยรับประกันความถูกต้องของใบเสร็จแต่ใช้เวลาพิมพ์สูงกว่าการยิงแบบ fire-and-forget เล็กน้อย (ซึ่งถูกชดเชยด้วย MTU negotiation 185 bytes)
  - การ build release APK บนเครื่องนักพัฒนาที่ไม่มี `key.properties` จะล้มเหลวทันที เว้นแต่จะตั้งค่า `key.properties` หรือระบุ `-PallowDebugReleaseSigning=true` อย่างชัดเจน
- **Constraints (สำหรับ AI Agent):**
  - ห้ามเรียก `gatt.requestMtu(...)` และ `gatt.discoverServices()` พร้อมกันใน `BluetoothPrinterChannel.kt` และห้ามเขียน BLE characteristic แบบไม่ตรวจ return status หรือไม่รอ `onCharacteristicWrite`
  - ห้ามปล่อย `BluetoothSocket` ที่เชื่อมต่อไม่สำเร็จไว้โดยไม่ปิด (`closeQuietly`) และทุกการเข้าถึง/ปิด active connection ใน `BluetoothPrinterChannel.kt` ต้องอยู่ภายใต้ `connectionLock` (ห้ามถือ lock คร่อม `CountDownLatch.await` หรือ `Thread.sleep`)
  - ห้ามคืนค่า `signingConfigs.getByName("debug")` ให้กับ `buildTypes.release` ใน `app/android/app/build.gradle.kts` โดยไม่มี `-PallowDebugReleaseSigning=true` และห้ามถอด `android:dataExtractionRules="@xml/data_extraction_rules"` หรือ `data_extraction_rules.xml`
  - ห้าม map HTTP 5xx/429 เป็น `InvalidGrantFailure` ที่ลบ token ของผู้ใช้ภาคสนาม และต้องรักษาการเรียก `clearPin()` เมื่อ session ถูก revoke
  - ทุกการเปลี่ยนแปลงฟิลด์ใน `ReceiptSnapshot` ต้องอัปเดต `copyWith`, `toJson`, และ `fromJson` ให้ครบถ้วนเสมอ
