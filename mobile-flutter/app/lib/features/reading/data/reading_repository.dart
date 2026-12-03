import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/reading/domain/reading_form_state.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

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

    final effectiveLast = await _db.effectiveLastMeter(meterId);

    return ReadingFormContext(
      meter: meter,
      period: period,
      orgName: orgProfile?.orgName ?? '',
      effectiveLastMeter: effectiveLast,
      rateConfig: rateConfig,
      rateTiers: List.unmodifiable(tiers),
      reserveFee: rateConfig?.reserveFee ?? 0.0,
      vatPercent: rateConfig?.vatPercent ?? orgProfile?.vatPercent ?? 0.0,
      rateVersionHash: rateConfig?.versionHash ?? '',
    );
  }

  /// Atomically writes the reading (`sync_status = 'pending'`) and—when
  /// [enqueuePrint] is `true`—a queued `print_jobs` row with an immutable
  /// receipt snapshot JSON.
  Future<SavedReadingResult> saveReading({
    required ReadingFormContext context,
    required double currentMeter,
    required billing.WaterBillBreakdown breakdown,
    required bool enqueuePrint,
    String recordedBy = '',
  }) async {
    if (!currentMeter.isFinite || currentMeter < context.effectiveLastMeter) {
      throw ArgumentError(
        'currentMeter ($currentMeter) must be >= effectiveLastMeter (${context.effectiveLastMeter})',
      );
    }

    final clientReadingId = _uuid.v4();
    final sanitizedPeriod = context.period.periodName.replaceAll('/', '');
    final invNo = 'INV-$sanitizedPeriod-${context.meter.meternumber}';
    final recordedAt = _now().toUtc();

    final snapshot = ReadingReceiptSnapshot(
      orgName: context.orgName,
      invNo: invNo,
      periodName: context.period.periodName,
      meterNumber: context.meter.meternumber,
      homeownerName: context.meter.homeownerName,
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
    );

    String? printJobId;

    await _db.transaction(() async {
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
              recordedAt: recordedAt,
              recordedBy: Value(recordedBy),
              syncStatus: const Value('pending'),
            ),
            mode: InsertMode.insertOrReplace,
          );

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
}

final readingRepositoryProvider = Provider<ReadingRepository>((ref) {
  return ReadingRepository(ref.watch(appDatabaseProvider));
});
