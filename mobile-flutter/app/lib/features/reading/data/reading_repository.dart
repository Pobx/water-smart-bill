import 'dart:convert';

import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/printing/domain/qr_payment_encoder.dart';
import 'package:app/features/reading/domain/reading_form_state.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Optional `sync_state` keys for receipt header & offline QR payment settings.
abstract final class ReceiptSyncStateKeys {
  static const String orgDeptName = 'org_dept_name';
  static const String orgLogoBase64 = 'org_logo_base64';
  static const String qrPaymentMode = 'qr_payment_mode';
  static const String qrBillerId = 'qr_biller_id';
  static const String qrPromptpayId = 'qr_promptpay_id';
}

/// Result returned when a reading (and optional print job) commits to SQLite.
@immutable
class SavedReadingResult {
  const SavedReadingResult({
    required this.clientReadingId,
    required this.invNo,
    required this.receiptSnapshot,
    required this.recordedAt,
    this.printJobId,
  });

  final String clientReadingId;
  final String invNo;
  final ReadingReceiptSnapshot receiptSnapshot;
  final DateTime recordedAt;
  final String? printJobId;
}

/// Offline repository for loading meter context and persisting readings +
/// queued print jobs atomically inside a single Drift transaction.
class ReadingRepository {
  ReadingRepository(
    this._db, {
    Uuid? uuid,
    DateTime Function()? now,
  })  : _uuid = uuid ?? const Uuid(),
        _now = now ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final Uuid _uuid;
  final DateTime Function() _now;

  /// Loads meter metadata, active billing period, rate config + tiers,
  /// organization profile, and `effectiveLastMeter` from Drift.
  Future<ReadingFormContext> loadContext(int meterId) async {
    final meter = await (_db.select(_db.meters)
          ..where((m) => m.meterId.equals(meterId)))
        .getSingleOrNull();
    if (meter == null) {
      throw StateError('ไม่พบข้อมูลมิเตอร์รหัส $meterId');
    }

    final period = await (_db.select(_db.periods)
          ..where((p) => p.status.equals('active'))
          ..orderBy([(p) => OrderingTerm.desc(p.id)])
          ..limit(1))
        .getSingleOrNull();
    if (period == null) {
      throw StateError('ไม่พบรอบบิลที่เปิดใช้งานอยู่');
    }

    OrgProfile? orgProfile = await (_db.select(_db.orgProfiles)
          ..where((o) => o.orgId.equals(meter.orgId))
          ..limit(1))
        .getSingleOrNull();
    orgProfile ??= await (_db.select(_db.orgProfiles)..limit(1))
        .getSingleOrNull();

    RateConfig? rateConfig = await (_db.select(_db.rateConfigs)
          ..where((r) => r.meterTypeId.equals(meter.metertypeId))
          ..limit(1))
        .getSingleOrNull();
    rateConfig ??= await (_db.select(_db.rateConfigs)..limit(1))
        .getSingleOrNull();

    final tiers = <billing.RateTier>[];
    if (rateConfig != null) {
      final tierRows = await (_db.select(_db.rateTiers)
            ..where((t) => t.rateConfigId.equals(rateConfig!.id))
            ..orderBy([(t) => OrderingTerm.asc(t.tierOrder)]))
          .get();
      for (final row in tierRows) {
        tiers.add(
          billing.RateTier(
            tierOrder: row.tierOrder,
            minUnits: row.minUnits,
            maxUnits: row.maxUnits,
            ratePerUnit: row.ratePerUnit,
          ),
        );
      }
    }

    final existingCurrentPeriod = await (_db.select(_db.readings)
          ..where(
            (r) => r.meterId.equals(meterId) & r.periodId.equals(period.id),
          )
          ..limit(1))
        .getSingleOrNull();

    // When editing an existing unsynced reading for the current period, keep
    // its original previous baseline rather than `_db.effectiveLastMeter`
    // (which includes the current period's own pending `currentMeter`).
    final double effectiveLast;
    if (existingCurrentPeriod != null &&
        !_syncedStatuses.contains(existingCurrentPeriod.syncStatus)) {
      effectiveLast = existingCurrentPeriod.lastMeter;
    } else {
      effectiveLast = await _db.effectiveLastMeter(meterId);
    }

    final orgDeptName =
        await _db.getSyncState(ReceiptSyncStateKeys.orgDeptName) ?? '';
    final orgLogoBase64 =
        await _db.getSyncState(ReceiptSyncStateKeys.orgLogoBase64);
    Uint8List? orgLogoBytes;
    if (orgLogoBase64 != null && orgLogoBase64.isNotEmpty) {
      try {
        orgLogoBytes = base64Decode(orgLogoBase64);
      } catch (_) {
        orgLogoBytes = null;
      }
    }
    final qrPaymentMode =
        await _db.getSyncState(ReceiptSyncStateKeys.qrPaymentMode) ?? '';
    final qrBillerId =
        await _db.getSyncState(ReceiptSyncStateKeys.qrBillerId) ?? '';
    final qrPromptpayId =
        await _db.getSyncState(ReceiptSyncStateKeys.qrPromptpayId) ?? '';

    final parsedDueDate = DateTime.tryParse(period.endDate);

    return ReadingFormContext(
      meter: meter,
      period: period,
      orgName: orgProfile?.orgName ?? '',
      orgDeptName: orgDeptName,
      orgAddress: orgProfile?.address ?? '',
      orgPhone: orgProfile?.phone ?? '',
      orgLogoBytes: orgLogoBytes,
      orgLiffUrl: orgProfile?.liffUrl ?? '',
      customerCode: meter.meternumber,
      dueDate: parsedDueDate,
      qrPaymentMode: qrPaymentMode,
      qrBillerId: qrBillerId,
      qrPromptpayId: qrPromptpayId,
      effectiveLastMeter: effectiveLast,
      rateConfig: rateConfig,
      rateTiers: List.unmodifiable(tiers),
      reserveFee: rateConfig?.reserveFee ?? 0.0,
      vatPercent: rateConfig?.vatPercent ?? orgProfile?.vatPercent ?? 0.0,
      rateVersionHash: rateConfig?.versionHash ?? '',
    );
  }

  /// Sync statuses that must never be overwritten locally once accepted by server.
  static const Set<String> _syncedStatuses = {'synced', 'synced_with_diff'};

  /// Atomically writes the reading (`sync_status = 'pending'`) and—when
  /// [enqueuePrint] is `true`—a queued `print_jobs` row with an immutable
  /// receipt snapshot JSON.
  ///
  /// Overwrite protection:
  /// - Rejects overwriting an already-synced reading (`synced` / `synced_with_diff`)
  ///   or an in-flight `syncing` reading with [StateError].
  /// - Updates an existing local (`draft` / `pending` / `failed`) reading in place,
  ///   preserving its `clientReadingId` and `printedCount` so existing `print_jobs`
  ///   are never orphaned.
  Future<SavedReadingResult> saveReading({
    required ReadingFormContext context,
    required double currentMeter,
    required billing.WaterBillBreakdown breakdown,
    required bool enqueuePrint,
    String recordedBy = '',
    String? photoLocalPath,
    String? ocrText,
    double? ocrConfidence,
  }) async {
    if (!currentMeter.isFinite || currentMeter < context.effectiveLastMeter) {
      throw ArgumentError(
        'currentMeter ($currentMeter) must be >= effectiveLastMeter (${context.effectiveLastMeter})',
      );
    }

    final sanitizedPeriod = context.period.periodName.replaceAll('/', '');
    final invNo = 'INV-$sanitizedPeriod-${context.meter.meternumber}';
    final recordedAt = _now().toUtc();
    final customerCode = context.customerCode.isNotEmpty
        ? context.customerCode
        : context.meter.meternumber;
    final arrearsTotal = context.arrears.fold<double>(
      0.0,
      (sum, item) => sum + item.amount,
    );
    final grandTotal = breakdown.totalPayable + arrearsTotal;
    final qrPayload = QrPaymentEncoder.buildPayload(
      mode: context.qrPaymentMode,
      amount: grandTotal,
      billerId: context.qrBillerId,
      promptpayId: context.qrPromptpayId,
      ref1: customerCode,
      ref2: invNo,
      merchantName: context.orgName,
    );

    final snapshot = ReadingReceiptSnapshot(
      orgName: context.orgName,
      orgDeptName: context.orgDeptName,
      orgAddress: context.orgAddress,
      orgPhone: context.orgPhone,
      orgLogoBytes: context.orgLogoBytes,
      invNo: invNo,
      periodName: context.period.periodName,
      meterNumber: context.meter.meternumber,
      homeownerName: context.meter.homeownerName,
      customerCode: customerCode,
      houseNo: context.meter.houseNo,
      lastMeter: context.effectiveLastMeter,
      currentMeter: currentMeter,
      waterUsed: breakdown.unitsUsed,
      waterCharge: breakdown.waterCharge,
      reserveFee: breakdown.reserveFee,
      vatPercent: context.vatPercent,
      vatAmount: breakdown.vatAmount,
      totalPaid: breakdown.totalPayable,
      recordedAt: recordedAt,
      dueDate: context.dueDate,
      arrears: context.arrears,
      qrPayload: qrPayload,
      recordedBy: recordedBy,
      liffUrl: context.orgLiffUrl.isNotEmpty ? context.orgLiffUrl : null,
    );

    late String clientReadingId;
    String? printJobId;

    await _db.transaction(() async {
      final existing = await (_db.select(_db.readings)
            ..where(
              (r) =>
                  r.meterId.equals(context.meter.meterId) &
                  r.periodId.equals(context.period.id),
            )
            ..limit(1))
          .getSingleOrNull();

      if (existing != null) {
        if (_syncedStatuses.contains(existing.syncStatus)) {
          throw StateError(
            'ไม่สามารถแก้ไขรายการที่ซิงค์ขึ้นเซิร์ฟเวอร์แล้วได้ (${existing.invNo})',
          );
        }
        if (existing.syncStatus == 'syncing') {
          throw StateError('รายการนี้กำลังซิงค์อยู่ กรุณารอสักครู่');
        }

        // Preserve clientReadingId & printedCount so print_jobs remain linked.
        clientReadingId = existing.clientReadingId;
        final hasNewPhoto =
            photoLocalPath != null && photoLocalPath.trim().isNotEmpty;
        await (_db.update(_db.readings)
              ..where((r) => r.clientReadingId.equals(clientReadingId)))
            .write(
          ReadingsCompanion(
            invNo: Value(invNo),
            lastMeter: Value(context.effectiveLastMeter),
            currentMeter: Value(currentMeter),
            waterUsed: Value(breakdown.unitsUsed),
            waterCharge: Value(breakdown.waterCharge),
            reserveFee: Value(breakdown.reserveFee),
            vatAmount: Value(breakdown.vatAmount),
            totalPaid: Value(breakdown.totalPayable),
            rateVersionHash: Value(context.rateVersionHash),
            photoLocalPath:
                hasNewPhoto ? Value(photoLocalPath) : const Value.absent(),
            photoStatus:
                hasNewPhoto ? const Value('pending') : const Value.absent(),
            ocrText: ocrText != null ? Value(ocrText) : const Value.absent(),
            ocrConfidence: ocrConfidence != null
                ? Value(ocrConfidence)
                : const Value.absent(),
            recordedAt: Value(recordedAt),
            recordedBy: Value(recordedBy),
            syncStatus: const Value('pending'),
            lastError: const Value(null),
          ),
        );
      } else {
        clientReadingId = _uuid.v4();
        final hasPhoto =
            photoLocalPath != null && photoLocalPath.trim().isNotEmpty;
        await _db.into(_db.readings).insert(
              ReadingsCompanion.insert(
                clientReadingId: clientReadingId,
                meterId: context.meter.meterId,
                periodId: context.period.id,
                invNo: Value(invNo),
                lastMeter: context.effectiveLastMeter,
                currentMeter: currentMeter,
                waterUsed: breakdown.unitsUsed,
                waterCharge: breakdown.waterCharge,
                reserveFee: breakdown.reserveFee,
                vatAmount: breakdown.vatAmount,
                totalPaid: breakdown.totalPayable,
                rateVersionHash: Value(context.rateVersionHash),
                photoLocalPath: Value(hasPhoto ? photoLocalPath : null),
                photoStatus: Value(hasPhoto ? 'pending' : 'none'),
                ocrText: Value(ocrText),
                ocrConfidence: Value(ocrConfidence),
                recordedAt: recordedAt,
                recordedBy: Value(recordedBy),
                syncStatus: const Value('pending'),
              ),
            );
      }

      if (enqueuePrint) {
        printJobId = _uuid.v4();
        await _db.into(_db.printJobs).insert(
              PrintJobsCompanion.insert(
                id: printJobId!,
                readingId: clientReadingId,
                receiptSnapshotJson: snapshot.toJsonString(),
                status: const Value('queued'),
                createdAt: recordedAt,
              ),
            );
      }
    });

    return SavedReadingResult(
      clientReadingId: clientReadingId,
      invNo: invNo,
      receiptSnapshot: snapshot,
      recordedAt: recordedAt,
      printJobId: printJobId,
    );
  }

  /// Persists a queued reprint (`isCopy: true`) job in `print_jobs` and
  /// returns its generated `printJobId`.
  Future<String> createReprintJob({
    required String readingId,
    required ReadingReceiptSnapshot snapshot,
  }) async {
    final printJobId = _uuid.v4();
    final copySnapshot = snapshot.copyWith(isCopy: true);
    await _db.into(_db.printJobs).insert(
          PrintJobsCompanion.insert(
            id: printJobId,
            readingId: readingId,
            receiptSnapshotJson: copySnapshot.toJsonString(),
            status: const Value('queued'),
            createdAt: _now().toUtc(),
          ),
        );
    return printJobId;
  }
}

final readingRepositoryProvider = Provider<ReadingRepository>((ref) {
  return ReadingRepository(ref.watch(appDatabaseProvider));
});
