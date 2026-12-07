import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/features/bootstrap/application/bootstrap_controller.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Statuses displayed in the Sync Queue screen.
const Set<String> kSyncQueueVisibleStatuses = {
  'pending',
  'syncing',
  'failed',
  'synced_with_diff',
};

/// Background sync scheduler provider backed by [WorkmanagerSyncScheduler].
///
/// Override in tests to record scheduled retries without platform channels.
final backgroundSyncSchedulerProvider = Provider<BackgroundSyncScheduler>((
  ref,
) {
  return WorkmanagerSyncScheduler();
});

/// Application-wide [SyncEngine] provider backed by [appDatabaseProvider],
/// [apiDioProvider], and [backgroundSyncSchedulerProvider].
final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    database: ref.watch(appDatabaseProvider),
    dio: ref.watch(apiDioProvider),
    backgroundScheduler: ref.watch(backgroundSyncSchedulerProvider),
  );
});

/// Reactive stream of readings relevant to the sync queue (`pending`,
/// `syncing`, `failed`, and `synced_with_diff`), newest first.
final syncQueueReadingsProvider = StreamProvider<List<Reading>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.readings)
        ..where((r) => r.syncStatus.isIn(kSyncQueueVisibleStatuses))
        ..orderBy([(r) => OrderingTerm.desc(r.recordedAt)]))
      .watch();
});

/// Reactive stream of meters keyed by `meterId` for enriching sync queue cards.
final syncQueueMeterMapProvider = StreamProvider<Map<int, Meter>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchMeters().map(
        (items) => {for (final meter in items) meter.meterId: meter},
      );
});

/// Reactive stream of the last successful sync timestamp from `sync_state`.
final lastSyncAtProvider = StreamProvider<DateTime?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.syncStates)
        ..where((s) => s.key.equals(SyncStateKeys.lastSyncAt)))
      .watchSingleOrNull()
      .map((row) => row == null ? null : DateTime.tryParse(row.value));
});

/// Minimum cooldown after a manual bulk sync run to prevent rapid button spam.
const Duration kSyncManualCooldown = Duration(seconds: 15);

/// Clock provider for sync cooldown calculations (overridable in tests).
final syncClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// UI state for [SyncController].
@immutable
class SyncUiState {
  const SyncUiState({
    this.isSyncing = false,
    this.lastResult,
    this.nextBackoff,
    this.errorMessage,
    this.cooldownUntil,
  });

  final bool isSyncing;
  final SyncRunResult? lastResult;
  final Duration? nextBackoff;
  final String? errorMessage;
  final DateTime? cooldownUntil;

  int cooldownRemainingSecondsAt(DateTime now) {
    final until = cooldownUntil;
    if (until == null) return 0;
    final remaining = until.difference(now);
    if (remaining <= Duration.zero) return 0;
    return remaining.inSeconds + 1;
  }

  int get cooldownRemainingSeconds => cooldownRemainingSecondsAt(DateTime.now());

  bool isInCooldownAt(DateTime now) => cooldownRemainingSecondsAt(now) > 0;

  bool get isInCooldown => cooldownRemainingSeconds > 0;

  SyncUiState copyWith({
    bool? isSyncing,
    SyncRunResult? lastResult,
    Duration? nextBackoff,
    bool clearNextBackoff = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    DateTime? cooldownUntil,
    bool clearCooldownUntil = false,
  }) {
    return SyncUiState(
      isSyncing: isSyncing ?? this.isSyncing,
      lastResult: lastResult ?? this.lastResult,
      nextBackoff: clearNextBackoff ? null : (nextBackoff ?? this.nextBackoff),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      cooldownUntil: clearCooldownUntil
          ? null
          : (cooldownUntil ?? this.cooldownUntil),
    );
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncUiState>(
  SyncController.new,
);

/// Riverpod controller coordinating manual sync runs and failed-item retries.
class SyncController extends Notifier<SyncUiState> {
  SyncEngine get _engine => ref.read(syncEngineProvider);
  AppDatabase get _db => ref.read(appDatabaseProvider);

  @override
  SyncUiState build() => const SyncUiState();

  /// Triggers an immediate single-flight sync run with a 15-second cooldown
  /// after completion (bypassed only for explicit single-item retries).
  ///
  /// When [includeFailed] is `true` (default for manual "ซิงค์ตอนนี้"), any
  /// `failed` items are requeued to `pending` so they are retried alongside
  /// pending items.
  Future<SyncRunResult> syncNow({
    bool bypassCooldown = false,
    bool includeFailed = true,
  }) async {
    final now = ref.read(syncClockProvider)();
    if (state.isSyncing) {
      return state.lastResult ?? const SyncRunResult();
    }
    if (!bypassCooldown && state.isInCooldownAt(now)) {
      return state.lastResult ?? const SyncRunResult();
    }

    state = state.copyWith(
      isSyncing: true,
      clearErrorMessage: true,
    );

    try {
      if (includeFailed) {
        await (_db.update(_db.readings)
              ..where((r) => r.syncStatus.equals('failed')))
            .write(
          const ReadingsCompanion(
            syncStatus: Value('pending'),
            lastError: Value(null),
          ),
        );
      }

      final result = await _engine.syncPending();
      if (!ref.mounted) return result;

      final shouldCooldown = result.syncedCount > 0 ||
          result.syncedWithDiffCount > 0 ||
          result.nextBackoff != null;
      final completedAt = ref.read(syncClockProvider)();
      state = state.copyWith(
        isSyncing: false,
        lastResult: result,
        nextBackoff: result.nextBackoff,
        clearNextBackoff: result.nextBackoff == null,
        errorMessage: result.lastError,
        clearErrorMessage: result.lastError == null,
        cooldownUntil:
            shouldCooldown ? completedAt.add(kSyncManualCooldown) : null,
        clearCooldownUntil: !shouldCooldown,
      );
      return result;
    } catch (_) {
      const fallbackError = 'เกิดข้อผิดพลาดระหว่างการซิงค์ข้อมูล';
      if (ref.mounted) {
        state = state.copyWith(
          isSyncing: false,
          errorMessage: fallbackError,
        );
      }
      return const SyncRunResult(lastError: fallbackError);
    }
  }

  /// Resets a failed reading (and failed photo upload, if any) back to
  /// `pending` and immediately triggers [syncNow] bypassing the bulk cooldown.
  Future<SyncRunResult> retryFailedReading(String clientReadingId) async {
    final existing = await (_db.select(_db.readings)
          ..where((r) => r.clientReadingId.equals(clientReadingId)))
        .getSingleOrNull();
    if (!ref.mounted) return const SyncRunResult();

    if (existing != null && existing.syncStatus == 'failed') {
      final shouldRetryPhoto = existing.photoStatus == 'failed' &&
          (existing.photoLocalPath?.trim().isNotEmpty ?? false);
      await (_db.update(_db.readings)
            ..where((r) => r.clientReadingId.equals(clientReadingId)))
          .write(
        ReadingsCompanion(
          syncStatus: const Value('pending'),
          photoStatus: shouldRetryPhoto
              ? const Value('pending')
              : const Value.absent(),
          lastError: const Value(null),
        ),
      );
    }

    if (!ref.mounted) return const SyncRunResult();
    return syncNow(bypassCooldown: true, includeFailed: false);
  }
}
