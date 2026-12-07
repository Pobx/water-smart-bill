import 'dart:math' as math;

import 'package:app/features/bootstrap/domain/offline_bundle_models.dart';
import 'package:drift/drift.dart';

part 'app_database.g.dart';

/// Unsynced statuses whose local readings must never be overwritten by a
/// server bundle pull.
const Set<String> kDirtyReadingStatuses = {'pending', 'syncing'};

/// Statuses considered pending local work (blocks logout and counts toward
/// sync badge).
const Set<String> kUnsyncedReadingStatuses = {'pending', 'syncing', 'failed'};

/// Sync state keys stored in [SyncStates].
abstract final class SyncStateKeys {
  static const String bundleEtag = 'bundle_etag';
  static const String lastBundleAt = 'last_bundle_at';
  static const String lastSyncAt = 'last_sync_at';
}

class OrgProfiles extends Table {
  @override
  String get tableName => 'org_profile';

  IntColumn get orgId => integer()();
  TextColumn get orgCode => text().withDefault(const Constant(''))();
  TextColumn get orgName => text()();
  TextColumn get address => text().withDefault(const Constant(''))();
  TextColumn get phone => text().withDefault(const Constant(''))();
  RealColumn get vatPercent => real().withDefault(const Constant(0.0))();
  TextColumn get liffUrl => text().withDefault(const Constant(''))();
  TextColumn get meterPrefix => text().withDefault(const Constant(''))();

  @override
  Set<Column<Object>> get primaryKey => {orgId};
}

class Periods extends Table {
  @override
  String get tableName => 'periods';

  IntColumn get id => integer()();
  IntColumn get orgId => integer().withDefault(const Constant(0))();
  TextColumn get periodName => text()();
  TextColumn get startDate => text()();
  TextColumn get endDate => text()();
  TextColumn get status => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RateConfigs extends Table {
  @override
  String get tableName => 'rate_configs';

  IntColumn get id => integer()();
  IntColumn get meterTypeId => integer()();
  TextColumn get meterTypeName => text().withDefault(const Constant(''))();
  RealColumn get reserveFee => real()();
  RealColumn get vatPercent => real()();
  TextColumn get versionHash => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RateTiers extends Table {
  @override
  String get tableName => 'rate_tiers';

  IntColumn get rateConfigId => integer()();
  IntColumn get tierOrder => integer()();
  IntColumn get minUnits => integer()();
  IntColumn get maxUnits => integer().nullable()();
  RealColumn get ratePerUnit => real()();

  @override
  Set<Column<Object>> get primaryKey => {rateConfigId, tierOrder};
}

class MeterRoutes extends Table {
  @override
  String get tableName => 'routes';

  IntColumn get id => integer()();
  IntColumn get orgId => integer().withDefault(const Constant(0))();
  TextColumn get name => text()();
  IntColumn get staffId => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_meters_route', columns: {#routeId})
@TableIndex(name: 'idx_meters_zone', columns: {#zoneId})
@TableIndex(name: 'idx_meters_search', columns: {#searchText})
class Meters extends Table {
  @override
  String get tableName => 'meters';

  IntColumn get meterId => integer()();
  IntColumn get orgId => integer().withDefault(const Constant(0))();
  TextColumn get homeownerName => text()();
  TextColumn get houseNo => text()();
  TextColumn get meternumber => text()();
  IntColumn get zoneId => integer()();
  TextColumn get zoneName => text()();
  TextColumn get subzoneName => text().withDefault(const Constant(''))();
  IntColumn get routeId => integer().nullable()();
  IntColumn get metertypeId => integer()();
  TextColumn get status => text()();
  TextColumn get cutmeter => text().withDefault(const Constant(''))();
  RealColumn get lastMeterRecording => real()();
  TextColumn get homeownerAvatarUrl => text().withDefault(const Constant(''))();
  TextColumn get searchText => text()();

  @override
  Set<Column<Object>> get primaryKey => {meterId};
}

@TableIndex(name: 'idx_readings_meter_period', columns: {#meterId, #periodId})
@TableIndex(name: 'idx_readings_sync_status', columns: {#syncStatus})
class Readings extends Table {
  @override
  String get tableName => 'readings';

  TextColumn get clientReadingId => text()();
  IntColumn get meterId => integer()();
  IntColumn get periodId => integer()();
  TextColumn get invNo => text().withDefault(const Constant(''))();
  RealColumn get lastMeter => real()();
  RealColumn get currentMeter => real()();
  RealColumn get waterUsed => real()();
  RealColumn get waterCharge => real()();
  RealColumn get reserveFee => real()();
  RealColumn get vatAmount => real()();
  RealColumn get totalPaid => real()();
  TextColumn get rateVersionHash => text().withDefault(const Constant(''))();
  TextColumn get photoLocalPath => text().nullable()();
  TextColumn get photoRemoteUrl => text().nullable()();
  TextColumn get photoStatus => text().withDefault(const Constant('none'))();
  TextColumn get ocrText => text().nullable()();
  RealColumn get ocrConfidence => real().nullable()();
  DateTimeColumn get recordedAt => dateTime()();
  TextColumn get recordedBy => text().withDefault(const Constant(''))();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  IntColumn get syncAttempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  IntColumn get serverInvoiceId => integer().nullable()();
  RealColumn get serverTotal => real().nullable()();
  IntColumn get printedCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastPrintedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {clientReadingId};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {meterId, periodId},
      ];
}

class PrintJobs extends Table {
  @override
  String get tableName => 'print_jobs';

  TextColumn get id => text()();
  TextColumn get readingId => text()();
  TextColumn get receiptSnapshotJson => text()();
  TextColumn get status => text().withDefault(const Constant('queued'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PrinterProfiles extends Table {
  @override
  String get tableName => 'printer_profiles';

  TextColumn get deviceId => text()();
  TextColumn get name => text()();
  TextColumn get transport => text()();
  IntColumn get paperMm => integer().withDefault(const Constant(58))();
  TextColumn get rendererMode => text().withDefault(const Constant('auto'))();
  TextColumn get codepage => text().nullable()();
  IntColumn get bleMtu => integer().nullable()();
  IntColumn get chunkDelayMs => integer().nullable()();
  IntColumn get lastTestMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {deviceId};
}

class SyncStates extends Table {
  @override
  String get tableName => 'sync_state';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    OrgProfiles,
    Periods,
    RateConfigs,
    RateTiers,
    MeterRoutes,
    Meters,
    Readings,
    PrintJobs,
    PrinterProfiles,
    SyncStates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // Schema v1 baseline; future migrations go here.
        },
        beforeOpen: (OpeningDetails details) async {
          await customStatement('PRAGMA journal_mode = WAL;');
          await customStatement('PRAGMA busy_timeout = 5000;');
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );

  /// Persists the offline bundle (org profile, periods, rate config + tiers,
  /// meter routes, and meters) atomically.
  ///
  /// Dirty-row protection: any meter with an unsynced local reading
  /// (`pending` or `syncing`) keeps its existing `lastMeterRecording` intact
  /// while non-reading metadata (e.g. homeowner name, route, status) updates.
  Future<void> upsertBundle(
    OfflineBundlePayload bundle,
    List<MeterRouteDto> routes, {
    DateTime? syncedAt,
    String? etag,
  }) async {
    await transaction(() async {
      // 1. Prune other-org profiles & upsert active organization profile
      if (bundle.organization.orgId > 0) {
        await (delete(orgProfiles)
              ..where((o) => o.orgId.isNotValue(bundle.organization.orgId)))
            .go();
        await into(orgProfiles).insertOnConflictUpdate(
          OrgProfilesCompanion.insert(
            orgId: Value(bundle.organization.orgId),
            orgCode: Value(bundle.organization.orgCode),
            orgName: bundle.organization.orgName,
            address: Value(bundle.organization.address),
            phone: Value(bundle.organization.phone),
            vatPercent: Value(bundle.organization.vatPercent),
            liffUrl: Value(bundle.organization.liffUrl),
            meterPrefix: Value(bundle.organization.meterPrefix),
          ),
        );
      }

      // 2. Replace periods
      await delete(periods).go();
      for (final p in bundle.periods) {
        await into(periods).insertOnConflictUpdate(
          PeriodsCompanion.insert(
            id: Value(p.id),
            orgId: Value(p.orgId),
            periodName: p.periodName,
            startDate: p.startDate,
            endDate: p.endDate,
            status: p.status,
          ),
        );
      }

      // 3. Prune stale/other-org rate configs & upsert active rate config + tiers
      final rc = bundle.rateConfig;
      if (rc.id > 0) {
        await (delete(rateConfigs)..where((c) => c.id.isNotValue(rc.id))).go();
        await (delete(rateTiers)..where((t) => t.rateConfigId.isNotValue(rc.id)))
            .go();
        await into(rateConfigs).insertOnConflictUpdate(
          RateConfigsCompanion.insert(
            id: Value(rc.id),
            meterTypeId: rc.meterTypeId,
            meterTypeName: Value(rc.meterTypeName),
            reserveFee: rc.reserveFee,
            vatPercent: rc.vatPercent,
            versionHash: rc.computeVersionHash(),
          ),
        );
        await (delete(rateTiers)..where((t) => t.rateConfigId.equals(rc.id)))
            .go();
        for (final tier in rc.tiers) {
          await into(rateTiers).insertOnConflictUpdate(
            RateTiersCompanion.insert(
              rateConfigId: rc.id,
              tierOrder: tier.tierOrder,
              minUnits: tier.minUnits,
              maxUnits: Value(tier.maxUnits),
              ratePerUnit: tier.ratePerUnit,
            ),
          );
        }
      }

      // 4. Replace meter routes
      await delete(meterRoutes).go();
      for (final route in routes) {
        await into(meterRoutes).insertOnConflictUpdate(
          MeterRoutesCompanion.insert(
            id: Value(route.id),
            orgId: Value(route.orgId),
            name: route.name,
            staffId: Value(route.staffId),
          ),
        );
      }

      // 5. Upsert meters while protecting lastMeterRecording of dirty meters
      //    and pruning stale/other-org meters that have no unsynced readings.
      final unsyncedReadingRows = await (select(readings)
            ..where((r) => r.syncStatus.isIn(kUnsyncedReadingStatuses)))
          .get();
      final protectedMeterIds =
          unsyncedReadingRows.map((r) => r.meterId).toSet();

      final preservedLastMeterById = <int, double>{};
      if (protectedMeterIds.isNotEmpty) {
        final existingDirtyMeters = await (select(meters)
              ..where((m) => m.meterId.isIn(protectedMeterIds)))
            .get();
        for (final existing in existingDirtyMeters) {
          preservedLastMeterById[existing.meterId] = existing.lastMeterRecording;
        }
      }

      final keepMeterIds = <int>{
        ...bundle.meters.map((m) => m.meterId),
        ...protectedMeterIds,
      };
      if (keepMeterIds.isEmpty) {
        await delete(meters).go();
      } else {
        await (delete(meters)..where((m) => m.meterId.isNotIn(keepMeterIds)))
            .go();
      }

      for (final m in bundle.meters) {
        final effectiveStoredLast =
            preservedLastMeterById[m.meterId] ?? m.lastMeterRecording;
        await into(meters).insertOnConflictUpdate(
          MetersCompanion.insert(
            meterId: Value(m.meterId),
            orgId: Value(m.orgId),
            homeownerName: m.homeownerName,
            houseNo: m.houseNo,
            meternumber: m.meternumber,
            zoneId: m.zoneId,
            zoneName: m.zoneName,
            subzoneName: Value(m.subzoneName),
            routeId: Value(m.routeId),
            metertypeId: m.metertypeId,
            status: m.status,
            cutmeter: Value(m.cutmeter),
            lastMeterRecording: effectiveStoredLast,
            homeownerAvatarUrl: Value(m.homeownerAvatarUrl),
            searchText: m.buildNormalizedSearchText(),
          ),
        );
      }

      // 6. Record last_bundle_at timestamp and optional ETag
      final timestamp = (syncedAt ?? DateTime.now().toUtc()).toIso8601String();
      await into(syncStates).insertOnConflictUpdate(
        SyncStatesCompanion.insert(
          key: SyncStateKeys.lastBundleAt,
          value: timestamp,
        ),
      );
      if (etag != null && etag.trim().isNotEmpty) {
        await into(syncStates).insertOnConflictUpdate(
          SyncStatesCompanion.insert(
            key: SyncStateKeys.bundleEtag,
            value: etag.trim(),
          ),
        );
      }
    });
  }

  /// Returns the last saved `ETag` for `/api/v1/tabwater/offline-bundle`, or `null`.
  Future<String?> getBundleEtag() async {
    final row = await (select(syncStates)
          ..where((s) => s.key.equals(SyncStateKeys.bundleEtag)))
        .getSingleOrNull();
    final value = row?.value.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  /// Updates `last_bundle_at` without rewriting tables (used on HTTP 304 Not Modified).
  Future<void> touchLastBundleAt(DateTime syncedAt) async {
    await into(syncStates).insertOnConflictUpdate(
      SyncStatesCompanion.insert(
        key: SyncStateKeys.lastBundleAt,
        value: syncedAt.toUtc().toIso8601String(),
      ),
    );
  }

  /// Returns `max(meter.lastMeterRecording, max currentMeter of unsynced local readings)`.
  Future<double> effectiveLastMeter(int meterId) async {
    final meter = await (select(meters)
          ..where((m) => m.meterId.equals(meterId)))
        .getSingleOrNull();
    var maxValue = meter?.lastMeterRecording ?? 0.0;

    final unsyncedReadings = await (select(readings)
          ..where(
            (r) =>
                r.meterId.equals(meterId) &
                r.syncStatus.isIn(kUnsyncedReadingStatuses),
          ))
        .get();

    for (final reading in unsyncedReadings) {
      maxValue = math.max(maxValue, reading.currentMeter);
    }
    return maxValue;
  }

  /// Returns `true` if there is any local reading not yet synced to the server.
  Future<bool> hasPendingSyncReadings() async {
    final countExp = readings.clientReadingId.count();
    final query = selectOnly(readings)
      ..addColumns([countExp])
      ..where(readings.syncStatus.isIn(kUnsyncedReadingStatuses));
    final row = await query.getSingle();
    return (row.read(countExp) ?? 0) > 0;
  }

  /// Reactive list of meters optionally filtered by [routeId] and/or [query].
  Stream<List<Meter>> watchMeters({int? routeId, String? query}) {
    final stmt = select(meters);
    if (routeId != null) {
      stmt.where((m) => m.routeId.equals(routeId));
    }
    final normalized = query?.trim().toLowerCase();
    if (normalized != null && normalized.isNotEmpty) {
      stmt.where((m) => m.searchText.contains(normalized));
    }
    stmt.orderBy([
      (m) => OrderingTerm.asc(m.houseNo),
      (m) => OrderingTerm.asc(m.meterId),
    ]);
    return stmt.watch();
  }

  /// Reactive list of readings for a given [periodId], newest first.
  Stream<List<Reading>> watchReadingsForPeriod(int periodId) {
    return (select(readings)
          ..where((r) => r.periodId.equals(periodId))
          ..orderBy([(r) => OrderingTerm.desc(r.recordedAt)]))
        .watch();
  }

  /// Reactive count of readings still awaiting sync (`pending`, `syncing`, `failed`).
  Stream<int> watchPendingSyncCount() {
    final countExp = readings.clientReadingId.count();
    final query = selectOnly(readings)
      ..addColumns([countExp])
      ..where(readings.syncStatus.isIn(kUnsyncedReadingStatuses));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// Reactive list of meter reading routes ordered by id.
  Stream<List<MeterRoute>> watchRoutes() {
    return (select(meterRoutes)..orderBy([(r) => OrderingTerm.asc(r.id)]))
        .watch();
  }

  /// Reactive currently active billing period (`status == 'active'`).
  Stream<Period?> watchActivePeriod() {
    return (select(periods)
          ..where((p) => p.status.equals('active'))
          ..orderBy([(p) => OrderingTerm.desc(p.id)])
          ..limit(1))
        .watchSingleOrNull();
  }

  /// Reads a key from [SyncStates].
  Future<String?> getSyncState(String key) async {
    final row = await (select(syncStates)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  /// Upserts a key/value entry in [SyncStates].
  Future<void> setSyncState(String key, String value) async {
    await into(syncStates).insertOnConflictUpdate(
      SyncStatesCompanion.insert(key: key, value: value),
    );
  }
}
