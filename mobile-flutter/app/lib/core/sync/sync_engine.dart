import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:app/core/db/app_database.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:workmanager/workmanager.dart';

/// Maximum number of readings sent per idempotent batch sync request.
const int kSyncBatchSize = 50;

/// Initial exponential backoff duration on retryable sync errors (5xx / offline).
const Duration kSyncInitialBackoff = Duration(seconds: 5);

/// Maximum exponential backoff cap (15 minutes = 900 seconds).
const Duration kSyncMaxBackoff = Duration(minutes: 15);

/// Maximum acceptable currency difference (THB) between local and server totals
/// before marking a reading as `synced_with_diff`.
const double kSyncTotalDiffTolerance = 0.01;

/// Abstraction for reading local meter photo bytes so tests can inject
/// deterministic bytes or temp files without touching platform storage.
typedef PhotoFileReader = Future<Uint8List> Function(String path);

Future<Uint8List> _defaultPhotoFileReader(String path) =>
    File(path).readAsBytes();

/// Computes exponential backoff starting at 5 seconds (`attempts == 1`),
/// doubling on each subsequent attempt, capped at 15 minutes (900 seconds).
///
/// An optional [jitterFactor] (e.g. `0.1` for +10%, `-0.1` for -10%) adjusts
/// the duration while clamping to `[0, 15 minutes]`.
Duration computeSyncBackoff(int attempts, {double jitterFactor = 0.0}) {
  final effectiveAttempts = attempts < 1 ? 1 : attempts;
  final int baseSeconds;
  if (effectiveAttempts >= 10) {
    baseSeconds = kSyncMaxBackoff.inSeconds;
  } else {
    baseSeconds = math.min(
      kSyncMaxBackoff.inSeconds,
      kSyncInitialBackoff.inSeconds * (1 << (effectiveAttempts - 1)),
    );
  }

  final baseMs = baseSeconds * 1000;
  final adjustedMs = (baseMs * (1.0 + jitterFactor)).round();
  final clampedMs = adjustedMs.clamp(0, kSyncMaxBackoff.inMilliseconds);
  return Duration(milliseconds: clampedMs);
}

/// Summary returned by [SyncEngine.syncPending].
@immutable
class SyncRunResult {
  const SyncRunResult({
    this.photosUploaded = 0,
    this.syncedCount = 0,
    this.syncedWithDiffCount = 0,
    this.failedCount = 0,
    this.pendingRemaining = 0,
    this.nextBackoff,
    this.lastError,
  });

  final int photosUploaded;
  final int syncedCount;
  final int syncedWithDiffCount;
  final int failedCount;
  final int pendingRemaining;
  final Duration? nextBackoff;
  final String? lastError;

  bool get hasErrors => failedCount > 0 || nextBackoff != null;
}

/// Optional scheduler hook (e.g. WorkManager on Android / BGTaskScheduler on iOS)
/// for registering periodic or delayed background sync jobs.
abstract interface class BackgroundSyncScheduler {
  Future<void> registerPeriodicSync({
    Duration frequency = const Duration(minutes: 15),
  });

  Future<void> scheduleRetry(Duration delay);
}

/// WorkManager task identifiers for background reading synchronization.
abstract final class SyncBackgroundTasks {
  static const String periodicUniqueName = 'water_smart_bill_periodic_sync';
  static const String retryUniqueName = 'water_smart_bill_retry_sync';
  static const String taskName = 'syncPendingReadings';
}

/// [BackgroundSyncScheduler] backed by Flutter's `workmanager` plugin.
///
/// Safely degrades to a no-op when invoked in headless VM test environments
/// where platform channels are unavailable.
class WorkmanagerSyncScheduler implements BackgroundSyncScheduler {
  WorkmanagerSyncScheduler({Workmanager? workmanager})
      : _workmanager = workmanager ?? Workmanager();

  final Workmanager _workmanager;

  @override
  Future<void> registerPeriodicSync({
    Duration frequency = const Duration(minutes: 15),
  }) async {
    try {
      final jitterDelay = Duration(seconds: 1 + math.Random().nextInt(5));
      await _workmanager.registerPeriodicTask(
        SyncBackgroundTasks.periodicUniqueName,
        SyncBackgroundTasks.taskName,
        frequency: frequency,
        initialDelay: jitterDelay,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } on MissingPluginException {
      // Platform channel unavailable (e.g., headless unit tests).
    } on PlatformException {
      // WorkManager not initialized or unavailable on this platform.
    } on UnsupportedError {
      // Platform not supported by WorkManager.
    }
  }

  @override
  Future<void> scheduleRetry(Duration delay) async {
    try {
      await _workmanager.registerOneOffTask(
        SyncBackgroundTasks.retryUniqueName,
        SyncBackgroundTasks.taskName,
        initialDelay: delay,
        existingWorkPolicy: ExistingWorkPolicy.replace,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } on MissingPluginException {
      // Platform channel unavailable (e.g., headless unit tests).
    } on PlatformException {
      // WorkManager not initialized or unavailable on this platform.
    } on UnsupportedError {
      // Platform not supported by WorkManager.
    }
  }
}

/// Offline-first outbox sync engine:
/// 1. Uploads pending meter photos (`POST /api/v1/tabwater/readings/photo`).
/// 2. Batches pending readings (`<= 50`, ordered `recordedAt ASC`) and posts
///    idempotently to `POST /api/v1/tabwater/readings/sync`.
/// 3. Matches returned invoices by `client_reading_id` and marks `synced` or
///    `synced_with_diff`.
/// 4. Marks 4xx failures as `failed` and reverts 5xx/network errors to
///    `pending` with exponential backoff.
///
/// Evidence hygiene: never logs bearer tokens, homeowner PII, or GPS coords.
/// Parses an HTTP `Retry-After` header (either integer seconds or HTTP-date)
/// clamped to `[0, kSyncMaxBackoff]`. Returns `null` if absent or invalid.
Duration? parseRetryAfterHeader(Headers? headers, DateTime now) {
  final raw = headers?.value('retry-after')?.trim();
  if (raw == null || raw.isEmpty) {
    return null;
  }
  final seconds = int.tryParse(raw);
  if (seconds != null) {
    final clamped = seconds.clamp(0, kSyncMaxBackoff.inSeconds);
    return Duration(seconds: clamped);
  }
  try {
    final target = HttpDate.parse(raw).toUtc();
    final diff = target.difference(now.toUtc());
    if (diff.isNegative) return Duration.zero;
    if (diff > kSyncMaxBackoff) return kSyncMaxBackoff;
    return diff;
  } catch (_) {
    return null;
  }
}

class SyncEngine {
  SyncEngine({
    required AppDatabase database,
    required Dio dio,
    PhotoFileReader? photoFileReader,
    DateTime Function()? now,
    int batchSize = kSyncBatchSize,
    BackgroundSyncScheduler? backgroundScheduler,
    double Function()? jitterProvider,
  })  : _db = database,
        _dio = dio,
        _photoFileReader = photoFileReader ?? _defaultPhotoFileReader,
        _now = now ?? (() => DateTime.now().toUtc()),
        _batchSize = batchSize,
        _backgroundScheduler = backgroundScheduler,
        _jitterProvider = jitterProvider ?? _defaultJitter;

  static double _defaultJitter() =>
      (math.Random().nextDouble() * 0.4) - 0.2; // [-0.2, +0.2]

  final AppDatabase _db;
  final Dio _dio;
  final PhotoFileReader _photoFileReader;
  final DateTime Function() _now;
  final int _batchSize;
  final BackgroundSyncScheduler? _backgroundScheduler;
  final double Function() _jitterProvider;

  Future<SyncRunResult>? _inFlightSync;

  /// Runs a single-flight sync cycle. Concurrent callers share the in-flight
  /// future so duplicate batches are never transmitted simultaneously.
  Future<SyncRunResult> syncPending() {
    final existing = _inFlightSync;
    if (existing != null) {
      return existing;
    }

    final future = _runSync();
    _inFlightSync = future;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
    });
    return future;
  }

  Future<SyncRunResult> _runSync() async {
    var photosUploaded = 0;
    var syncedCount = 0;
    var syncedWithDiffCount = 0;
    var failedCount = 0;
    Duration? nextBackoff;
    String? lastError;

    // Self-heal any stale 'syncing' rows left behind by a prior crash or killed
    // process. Safe here because _inFlightSync guarantees single-flight access.
    await (_db.update(_db.readings)
          ..where((r) => r.syncStatus.equals('syncing')))
        .write(const ReadingsCompanion(syncStatus: Value('pending')));

    // Meter photos are ephemeral for on-device OCR only and are never uploaded.
    // Skip any legacy photo_local_path rows and sync readings directly.
    final pendingPhotos = const <Reading>[];

    for (final reading in pendingPhotos) {
      final localPath = reading.photoLocalPath?.trim() ?? '';
      if (localPath.isEmpty) {
        continue;
      }

      try {
        final bytes = await _photoFileReader(localPath);
        final filename =
            p.basename(localPath).isNotEmpty ? p.basename(localPath) : 'meter.jpg';
        final formData = FormData.fromMap({
          'photo': MultipartFile.fromBytes(bytes, filename: filename),
        });

        final response = await _dio.post<dynamic>(
          '/api/v1/tabwater/readings/photo',
          data: formData,
        );

        final data = response.data;
        final photoUrl = data is Map<String, dynamic>
            ? (data['photo_url'] as String? ?? '')
            : '';
        if (photoUrl.isEmpty) {
          throw DioException(
            requestOptions: response.requestOptions,
            response: response,
            type: DioExceptionType.badResponse,
            message: 'Missing photo_url in upload response',
          );
        }

        await (_db.update(_db.readings)
              ..where((r) => r.clientReadingId.equals(reading.clientReadingId)))
            .write(
          ReadingsCompanion(
            photoRemoteUrl: Value(photoUrl),
            photoStatus: const Value('uploaded'),
          ),
        );
        photosUploaded++;
      } on DioException catch (e) {
        final statusCode = e.response?.statusCode;
        final errorMessage = _sanitizeDioError(e);
        final nextAttempts = reading.syncAttempts + 1;
        lastError = errorMessage;

        if (_isClientError(statusCode)) {
          await (_db.update(_db.readings)
                ..where(
                  (r) => r.clientReadingId.equals(reading.clientReadingId),
                ))
              .write(
            ReadingsCompanion(
              photoStatus: const Value('failed'),
              syncStatus: const Value('failed'),
              syncAttempts: Value(nextAttempts),
              lastError: Value(errorMessage),
            ),
          );
          failedCount++;
        } else {
          await (_db.update(_db.readings)
                ..where(
                  (r) => r.clientReadingId.equals(reading.clientReadingId),
                ))
              .write(
            ReadingsCompanion(
              syncAttempts: Value(nextAttempts),
              lastError: Value(errorMessage),
            ),
          );
          nextBackoff = computeSyncBackoff(nextAttempts);
          await _backgroundScheduler?.scheduleRetry(nextBackoff);
          return _buildResult(
            photosUploaded: photosUploaded,
            syncedCount: syncedCount,
            syncedWithDiffCount: syncedWithDiffCount,
            failedCount: failedCount,
            nextBackoff: nextBackoff,
            lastError: lastError,
          );
        }
      } on FileSystemException {
        const errorMessage = 'ไม่พบไฟล์รูปถ่ายมิเตอร์ในเครื่อง';
        final nextAttempts = reading.syncAttempts + 1;
        lastError = errorMessage;
        await (_db.update(_db.readings)
              ..where((r) => r.clientReadingId.equals(reading.clientReadingId)))
            .write(
          ReadingsCompanion(
            photoStatus: const Value('failed'),
            syncStatus: const Value('failed'),
            syncAttempts: Value(nextAttempts),
            lastError: const Value(errorMessage),
          ),
        );
        failedCount++;
      }
    }

    // Step 2: Load pending readings ordered by recordedAt ASC in batches <= 50.
    while (true) {
      final batch = await (_db.select(_db.readings)
            ..where((r) => r.syncStatus.equals('pending'))
            ..orderBy([
              (r) => OrderingTerm.asc(r.recordedAt),
              (r) => OrderingTerm.asc(r.clientReadingId),
            ])
            ..limit(_batchSize))
          .get();

      if (batch.isEmpty) {
        break;
      }

      final batchIds = batch.map((r) => r.clientReadingId).toList();
      await (_db.update(_db.readings)
            ..where((r) => r.clientReadingId.isIn(batchIds)))
          .write(const ReadingsCompanion(syncStatus: Value('syncing')));

      try {
        final payloadReadings = <Map<String, dynamic>>[];
        for (final reading in batch) {
          final vatPercent = await _resolveVatPercent(reading);
          payloadReadings.add({
            'client_reading_id': reading.clientReadingId,
            'inv_no': reading.invNo,
            'meter_id': reading.meterId,
            'period_id': reading.periodId,
            'current_meter': reading.currentMeter,
            'reserve_fee': reading.reserveFee,
            'vat_percent': vatPercent,
            'reading_photo_url': reading.photoRemoteUrl ?? '',
            'ocr_text': reading.ocrText ?? '',
            'ocr_confidence': reading.ocrConfidence ?? 0.0,
            'recorded_at': reading.recordedAt.toUtc().toIso8601String(),
          });
        }

        final response = await _dio.post<dynamic>(
          '/api/v1/tabwater/readings/sync',
          data: {'readings': payloadReadings},
        );

        final invoiceByClientId = _parseInvoicesByClientId(response.data);
        final failedByClientId = _parseFailedItemsByClientId(response.data);

        // Step 3: Match response invoices & per-item failures by client_reading_id.
        var matchedInBatch = 0;
        var hasUnmatched = false;
        var unmatchedMaxAttempts = 1;
        await _db.transaction(() async {
          for (final reading in batch) {
            final inv = invoiceByClientId[reading.clientReadingId];
            if (inv == null) {
              final failedItem = failedByClientId[reading.clientReadingId];
              if (failedItem != null) {
                final itemMsg = _formatFailedItemMessage(failedItem);
                lastError = itemMsg;
                await (_db.update(_db.readings)
                      ..where(
                        (r) =>
                            r.clientReadingId.equals(reading.clientReadingId),
                      ))
                    .write(
                  ReadingsCompanion(
                    syncStatus: const Value('failed'),
                    syncAttempts: Value(reading.syncAttempts + 1),
                    lastError: Value(itemMsg),
                  ),
                );
                failedCount++;
                continue;
              }
              hasUnmatched = true;
              final nextAttempts = reading.syncAttempts + 1;
              if (nextAttempts > unmatchedMaxAttempts) {
                unmatchedMaxAttempts = nextAttempts;
              }
              await (_db.update(_db.readings)
                    ..where(
                      (r) => r.clientReadingId.equals(reading.clientReadingId),
                    ))
                  .write(
                ReadingsCompanion(
                  syncStatus: const Value('pending'),
                  syncAttempts: Value(nextAttempts),
                  lastError: const Value(
                    'ไม่พบข้อมูลใบแจ้งหนี้ตอบกลับจากเซิร์ฟเวอร์',
                  ),
                ),
              );
              continue;
            }

            final serverInvoiceId = (inv['id'] as num?)?.toInt();
            final serverTotal = (inv['totalpaid'] as num?)?.toDouble() ??
                (inv['total_paid'] as num?)?.toDouble();

            final hasDiff = serverTotal != null &&
                (serverTotal - reading.totalPaid).abs() >
                    kSyncTotalDiffTolerance;

            await (_db.update(_db.readings)
                  ..where(
                    (r) => r.clientReadingId.equals(reading.clientReadingId),
                  ))
                .write(
              ReadingsCompanion(
                syncStatus: Value(hasDiff ? 'synced_with_diff' : 'synced'),
                serverInvoiceId: Value(serverInvoiceId),
                serverTotal: Value(serverTotal),
                lastError: const Value(null),
              ),
            );

            matchedInBatch++;
            if (hasDiff) {
              syncedWithDiffCount++;
            } else {
              syncedCount++;
            }
          }

          // Step 6: Persist last_sync_at after a successful batch.
          if (matchedInBatch > 0) {
            await _db.setSyncState(
              SyncStateKeys.lastSyncAt,
              _now().toUtc().toIso8601String(),
            );
          }
        });

        // Break with backoff if the server omitted any reading in this batch
        // so we never spin in an unbounded re-POST loop.
        if (hasUnmatched) {
          lastError = 'ไม่พบข้อมูลใบแจ้งหนี้ตอบกลับจากเซิร์ฟเวอร์';
          nextBackoff = computeSyncBackoff(unmatchedMaxAttempts);
          await _backgroundScheduler?.scheduleRetry(nextBackoff);
          break;
        }
      } on DioException catch (e) {
        final statusCode = e.response?.statusCode;
        final errorMessage = _sanitizeDioError(e);
        lastError = errorMessage;

        if (_isClientError(statusCode)) {
          // Step 4: 4xx -> mark batch items failed.
          await _db.transaction(() async {
            for (final reading in batch) {
              await (_db.update(_db.readings)
                    ..where(
                      (r) => r.clientReadingId.equals(reading.clientReadingId),
                    ))
                  .write(
                ReadingsCompanion(
                  syncStatus: const Value('failed'),
                  syncAttempts: Value(reading.syncAttempts + 1),
                  lastError: Value(errorMessage),
                ),
              );
            }
          });
          failedCount += batch.length;
        } else {
          // Step 5: 5xx / timeout / connection error -> revert to pending & backoff.
          var maxAttempts = 1;
          await _db.transaction(() async {
            for (final reading in batch) {
              final nextAttempts = reading.syncAttempts + 1;
              if (nextAttempts > maxAttempts) {
                maxAttempts = nextAttempts;
              }
              await (_db.update(_db.readings)
                    ..where(
                      (r) => r.clientReadingId.equals(reading.clientReadingId),
                    ))
                  .write(
                ReadingsCompanion(
                  syncStatus: const Value('pending'),
                  syncAttempts: Value(nextAttempts),
                  lastError: Value(errorMessage),
                ),
              );
            }
          });
          final jitteredBackoff = computeSyncBackoff(
            maxAttempts,
            jitterFactor: _jitterProvider(),
          );
          final retryAfter = parseRetryAfterHeader(e.response?.headers, _now());
          nextBackoff =
              (retryAfter != null && retryAfter > jitteredBackoff)
                  ? retryAfter
                  : jitteredBackoff;
          await _backgroundScheduler?.scheduleRetry(nextBackoff);
          break;
        }
      } catch (_) {
        // Non-DioException (e.g., FormatException / TypeError): never leave
        // rows stuck in 'syncing'; revert to 'pending' and schedule backoff.
        const errorMessage = 'เกิดข้อผิดพลาดระหว่างประมวลผลข้อมูลซิงค์';
        lastError = errorMessage;
        var maxAttempts = 1;
        await _db.transaction(() async {
          for (final reading in batch) {
            final nextAttempts = reading.syncAttempts + 1;
            if (nextAttempts > maxAttempts) {
              maxAttempts = nextAttempts;
            }
            await (_db.update(_db.readings)
                  ..where(
                    (r) => r.clientReadingId.equals(reading.clientReadingId),
                  ))
                .write(
              ReadingsCompanion(
                syncStatus: const Value('pending'),
                syncAttempts: Value(nextAttempts),
                lastError: const Value(errorMessage),
              ),
            );
          }
        });
        nextBackoff = computeSyncBackoff(maxAttempts);
        await _backgroundScheduler?.scheduleRetry(nextBackoff);
        break;
      }
    }

    return _buildResult(
      photosUploaded: photosUploaded,
      syncedCount: syncedCount,
      syncedWithDiffCount: syncedWithDiffCount,
      failedCount: failedCount,
      nextBackoff: nextBackoff,
      lastError: lastError,
    );
  }

  Future<SyncRunResult> _buildResult({
    required int photosUploaded,
    required int syncedCount,
    required int syncedWithDiffCount,
    required int failedCount,
    Duration? nextBackoff,
    String? lastError,
  }) async {
    final countExp = _db.readings.clientReadingId.count();
    final row = await (_db.selectOnly(_db.readings)
          ..addColumns([countExp])
          ..where(_db.readings.syncStatus.isIn(const {'pending', 'syncing'})))
        .getSingle();
    final pendingRemaining = row.read(countExp) ?? 0;

    return SyncRunResult(
      photosUploaded: photosUploaded,
      syncedCount: syncedCount,
      syncedWithDiffCount: syncedWithDiffCount,
      failedCount: failedCount,
      pendingRemaining: pendingRemaining,
      nextBackoff: nextBackoff,
      lastError: lastError,
    );
  }

  Future<double> _resolveVatPercent(Reading reading) async {
    final meter = await (_db.select(_db.meters)
          ..where((m) => m.meterId.equals(reading.meterId))
          ..limit(1))
        .getSingleOrNull();

    if (meter != null) {
      final rateConfig = await (_db.select(_db.rateConfigs)
            ..where((rc) => rc.meterTypeId.equals(meter.metertypeId))
            ..limit(1))
          .getSingleOrNull();
      if (rateConfig != null) {
        return rateConfig.vatPercent;
      }
      final org = await (_db.select(_db.orgProfiles)
            ..where((o) => o.orgId.equals(meter.orgId))
            ..limit(1))
          .getSingleOrNull();
      if (org != null) {
        return org.vatPercent;
      }
    }

    final fallbackRate =
        await (_db.select(_db.rateConfigs)..limit(1)).getSingleOrNull();
    if (fallbackRate != null) {
      return fallbackRate.vatPercent;
    }

    final subtotal = reading.waterCharge + reading.reserveFee;
    if (subtotal > 0 && reading.vatAmount > 0) {
      return double.parse(
        ((reading.vatAmount / subtotal) * 100.0).toStringAsFixed(2),
      );
    }
    return 0.0;
  }

  Map<String, Map<String, dynamic>> _parseInvoicesByClientId(dynamic data) {
    final result = <String, Map<String, dynamic>>{};
    if (data is! Map<String, dynamic>) {
      return result;
    }
    final invoices = data['invoices'];
    if (invoices is! List) {
      return result;
    }
    for (final item in invoices) {
      if (item is Map<String, dynamic>) {
        final clientId = item['client_reading_id'] as String?;
        if (clientId != null && clientId.isNotEmpty) {
          result[clientId] = item;
        }
      }
    }
    return result;
  }

  Map<String, Map<String, dynamic>> _parseFailedItemsByClientId(dynamic data) {
    final result = <String, Map<String, dynamic>>{};
    if (data is! Map<String, dynamic>) {
      return result;
    }
    final failedItems = data['failed_items'];
    if (failedItems is! List) {
      return result;
    }
    for (final item in failedItems) {
      if (item is Map<String, dynamic>) {
        final clientId = item['client_reading_id'] as String?;
        if (clientId != null && clientId.isNotEmpty) {
          result[clientId] = item;
        }
      }
    }
    return result;
  }

  String _formatFailedItemMessage(Map<String, dynamic> failedItem) {
    final code = (failedItem['code'] as String? ?? '').trim();
    return switch (code) {
      'METER_NOT_FOUND' => 'ไม่พบข้อมูลมิเตอร์ในระบบ',
      'INVALID_METER_READING' => 'เลขมิเตอร์น้อยกว่าค่าที่บันทึกไว้ในระบบ',
      'DUPLICATE_INVOICE_NO' => 'เลขที่ใบแจ้งหนี้ซ้ำซ้อนในระบบ',
      'INVALID_READING' => 'ข้อมูลการจดมิเตอร์ไม่ถูกต้อง',
      _ => 'ไม่สามารถซิงค์รายการนี้ได้ กรุณาตรวจสอบข้อมูล',
    };
  }

  /// Permanent client errors (4xx) EXCEPT auth errors (401/403), 408
  /// (Request Timeout), and 429 (Too Many Requests), which are retryable
  /// transient conditions that must keep readings `pending`.
  bool _isClientError(int? statusCode) =>
      statusCode != null &&
      statusCode >= 400 &&
      statusCode < 500 &&
      statusCode != 401 &&
      statusCode != 403 &&
      statusCode != 408 &&
      statusCode != 429;

  /// Produces a safe, concise error string without ever leaking bearer tokens,
  /// request payloads, homeowner PII, or GPS coordinates.
  String _sanitizeDioError(DioException e) {
    final statusCode = e.response?.statusCode;
    if (statusCode != null) {
      if (statusCode == 400 || statusCode == 422) {
        return 'HTTP $statusCode: ข้อมูลไม่ถูกต้อง';
      }
      if (statusCode == 401 || statusCode == 403) {
        return 'HTTP $statusCode: ไม่มีสิทธิ์เข้าถึงระบบ';
      }
      if (statusCode == 408) {
        return 'หมดเวลาการเชื่อมต่อเซิร์ฟเวอร์ กรุณารอสักครู่';
      }
      if (statusCode == 409) {
        return 'HTTP 409: ข้อมูลซ้ำซ้อนหรือไม่สอดคล้องกับเซิร์ฟเวอร์';
      }
      if (statusCode == 429) {
        return 'เซิร์ฟเวอร์มีคำขอจำนวนมาก ระบบจะส่งให้อัตโนมัติอีกครั้ง';
      }
      if (statusCode >= 400 && statusCode < 500) {
        return 'HTTP $statusCode: คำขอไม่สำเร็จ';
      }
      return 'HTTP $statusCode: เซิร์ฟเวอร์ไม่พร้อมใช้งานชั่วคราว';
    }

    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'หมดเวลาการเชื่อมต่อเซิร์ฟเวอร์',
      DioExceptionType.connectionError => 'ไม่สามารถเชื่อมต่อเครือข่ายได้',
      DioExceptionType.cancel => 'ยกเลิกการซิงค์ข้อมูล',
      _ => 'เกิดข้อผิดพลาดระหว่างการซิงค์ข้อมูล',
    };
  }
}
