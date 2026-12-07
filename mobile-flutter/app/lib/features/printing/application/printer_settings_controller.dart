import 'dart:async';

import 'package:app/core/db/app_database.dart'
    hide PrinterProfile;
import 'package:app/core/db/database_provider.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thermal_printing/thermal_printing.dart';

/// Thai vowel/tone capability test phrase printed to verify CP874 vs Raster.
const String kThaiCapabilityTestText = 'ทดสอบภาษาไทย ก้ำ ผู้ ปี่';

/// `SyncStates` key storing the most recently selected/edited printer deviceId.
const String kActivePrinterDeviceIdKey = 'active_printer_device_id';

/// Abstraction for discovering nearby Bluetooth SPP/BLE thermal printers.
abstract interface class PrinterDeviceScanner {
  Future<List<PrinterDevice>> scan();
}

/// Default offline-safe scanner returning empty list until a platform plugin
/// adapter is bound.
class NoopPrinterDeviceScanner implements PrinterDeviceScanner {
  const NoopPrinterDeviceScanner();

  @override
  Future<List<PrinterDevice>> scan() async => const [];
}

/// Overridable transport provider (defaults to in-memory fake transport until
/// native SPP/BLE channel is bound).
final printerTransportProvider = Provider<PrinterTransport>((ref) {
  final transport = FakePrinterTransport();
  ref.onDispose(transport.dispose);
  return transport;
});

/// Overridable receipt renderer provider.
final receiptRendererProvider = Provider<ReceiptRenderer>((ref) {
  return const AutoReceiptRenderer();
});

/// Overridable Bluetooth printer scanner provider.
final printerDeviceScannerProvider = Provider<PrinterDeviceScanner>((ref) {
  return const NoopPrinterDeviceScanner();
});

/// Immutable UI state for [PrinterSettingsController].
@immutable
class PrinterSettingsState {
  const PrinterSettingsState({
    this.activeProfile,
    this.discoveredDevices = const [],
    this.connectionState = PrinterConnectionState.disconnected,
    this.jobs = const [],
    this.isScanning = false,
    this.isTesting = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PrinterProfile? activeProfile;
  final List<PrinterDevice> discoveredDevices;
  final PrinterConnectionState connectionState;
  final List<PrintJobRecord> jobs;
  final bool isScanning;
  final bool isTesting;
  final String? statusMessage;
  final String? errorMessage;

  PaperWidthMm get paperWidth =>
      activeProfile?.paperWidth ?? PaperWidthMm.mm58;

  RendererMode get rendererMode => RendererMode.raster;

  PrinterSettingsState copyWith({
    PrinterProfile? activeProfile,
    List<PrinterDevice>? discoveredDevices,
    PrinterConnectionState? connectionState,
    List<PrintJobRecord>? jobs,
    bool? isScanning,
    bool? isTesting,
    String? statusMessage,
    bool clearStatusMessage = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return PrinterSettingsState(
      activeProfile: activeProfile ?? this.activeProfile,
      discoveredDevices: discoveredDevices ?? this.discoveredDevices,
      connectionState: connectionState ?? this.connectionState,
      jobs: jobs ?? this.jobs,
      isScanning: isScanning ?? this.isScanning,
      isTesting: isTesting ?? this.isTesting,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PrinterSettingsController extends Notifier<PrinterSettingsState> {
  PrintQueueService? _queue;
  StreamSubscription<PrinterConnectionState>? _connSub;
  StreamSubscription<List<PrintJobRecord>>? _jobsSub;
  final Map<String, String> _trackedReadingIdByJobId = <String, String>{};
  final Set<String> _persistedDoneJobIds = <String>{};
  final Map<String, String> _lastPersistedFailureByJobId = <String, String>{};
  Future<void> _persistenceChain = Future<void>.value();

  PrintQueueService get queue => _queue!;

  /// Waits for any in-flight Drift `print_jobs` / `printedCount` updates to finish.
  Future<void> waitForPersistence() => _persistenceChain;

  @override
  PrinterSettingsState build() {
    final transport = ref.watch(printerTransportProvider);
    final renderer = ref.watch(receiptRendererProvider);

    _trackedReadingIdByJobId.clear();
    _persistedDoneJobIds.clear();
    _lastPersistedFailureByJobId.clear();
    _persistenceChain = Future<void>.value();

    _queue = PrintQueueService(
      transport: transport,
      renderer: renderer,
      profileProvider: _currentProfileOrDefault,
      deviceProvider: () {
        final profile = state.activeProfile;
        if (profile == null) return null;
        return PrinterDevice(
          id: profile.deviceId,
          name: profile.name,
          transport: profile.transport,
        );
      },
    );

    _connSub = transport.state.listen((connState) {
      if (!ref.mounted) return;
      state = state.copyWith(connectionState: connState);
    });
    _jobsSub = _queue!.watchJobs().listen((jobs) {
      if (!ref.mounted) return;
      state = state.copyWith(jobs: jobs);
      _syncTrackedPrintJobs(jobs);
    });

    ref.onDispose(() {
      unawaited(_connSub?.cancel());
      unawaited(_jobsSub?.cancel());
      unawaited(_queue?.dispose());
    });

    unawaited(_loadSavedProfile());

    return PrinterSettingsState(
      connectionState: transport.currentState,
    );
  }

  /// Enqueues a reading receipt into [PrintQueueService] and links it to the
  /// corresponding Drift `print_jobs` row + `readings.printedCount`.
  Future<PrintJobRecord> enqueueReceiptPrint({
    required String dbPrintJobId,
    required String readingId,
    required ReceiptSnapshot snapshot,
    bool isCopy = false,
  }) {
    _trackedReadingIdByJobId[dbPrintJobId] = readingId;
    if (isCopy) {
      return _queue!.reprint(snapshot, jobId: dbPrintJobId);
    }
    return _queue!.enqueue(snapshot, jobId: dbPrintJobId);
  }

  void _syncTrackedPrintJobs(List<PrintJobRecord> jobs) {
    for (final job in jobs) {
      final readingId = _trackedReadingIdByJobId[job.id];
      if (readingId == null) continue;

      if (job.status == PrintJobStatus.done) {
        if (_persistedDoneJobIds.add(job.id)) {
          _lastPersistedFailureByJobId.remove(job.id);
          _enqueuePersistence(() => _markDbPrintJobPrinted(job, readingId));
        }
      } else if (job.status == PrintJobStatus.failed ||
          job.status == PrintJobStatus.needsAttention) {
        final sig = '${job.status.name}:${job.attempts}:${job.lastError ?? ''}';
        if (_lastPersistedFailureByJobId[job.id] != sig) {
          _lastPersistedFailureByJobId[job.id] = sig;
          _enqueuePersistence(() => _markDbPrintJobFailed(job));
        }
      }
    }
  }

  void _enqueuePersistence(Future<void> Function() task) {
    _persistenceChain = _persistenceChain.then((_) async {
      if (!ref.mounted) return;
      try {
        await task();
      } catch (_) {
        // Keep queue persistence non-fatal if DB is closed during teardown.
      }
    });
  }

  Future<void> _markDbPrintJobPrinted(
    PrintJobRecord job,
    String readingId,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.printJobs)..where((p) => p.id.equals(job.id))).write(
        PrintJobsCompanion(
          status: const Value('printed'),
          attempts: Value(job.attempts),
          lastError: const Value(null),
        ),
      );

      final reading = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals(readingId)))
          .getSingleOrNull();
      if (reading != null) {
        await (db.update(db.readings)
              ..where((r) => r.clientReadingId.equals(readingId)))
            .write(
          ReadingsCompanion(
            printedCount: Value(reading.printedCount + 1),
            lastPrintedAt: Value(now),
          ),
        );
      }
    });
  }

  Future<void> _markDbPrintJobFailed(PrintJobRecord job) async {
    final db = ref.read(appDatabaseProvider);
    await (db.update(db.printJobs)..where((p) => p.id.equals(job.id))).write(
      PrintJobsCompanion(
        status: const Value('failed'),
        attempts: Value(job.attempts),
        lastError: Value(job.lastError),
      ),
    );
  }

  PrinterProfile _currentProfileOrDefault() {
    return state.activeProfile ??
        const PrinterProfile(
          deviceId: 'default-printer',
          name: 'เครื่องพิมพ์เริ่มต้น',
          transport: TransportKind.spp,
          paperWidth: PaperWidthMm.mm58,
          rendererMode: RendererMode.raster,
          codePage: 26,
        );
  }

  Future<void> _loadSavedProfile() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final activeDeviceId = await db.getSyncState(kActivePrinterDeviceIdKey);
      if (!ref.mounted) return;
      final rows = await db.select(db.printerProfiles).get();
      if (!ref.mounted || state.activeProfile != null) return;
      if (rows.isEmpty) return;

      final row = activeDeviceId != null
          ? rows.firstWhere(
              (r) => r.deviceId == activeDeviceId,
              orElse: () => rows.last,
            )
          : rows.last;
      final profile = PrinterProfile(
        deviceId: row.deviceId,
        name: row.name,
        transport: TransportKind.fromWire(row.transport),
        paperWidth: PaperWidthMm.fromMm(row.paperMm),
        rendererMode: RendererMode.raster,
        codePage: int.tryParse(row.codepage ?? '') ?? 26,
        bleMtu: row.bleMtu,
        chunkDelayMs: row.chunkDelayMs,
        lastTestMs: row.lastTestMs,
      );
      state = state.copyWith(activeProfile: profile);
    } catch (_) {
      // Ignore startup load errors if DB is closed during disposal/teardown.
    }
  }

  Future<void> _persistProfile(PrinterProfile profile) async {
    final db = ref.read(appDatabaseProvider);
    await db.transaction(() async {
      await db.into(db.printerProfiles).insertOnConflictUpdate(
            PrinterProfilesCompanion.insert(
              deviceId: profile.deviceId,
              name: profile.name,
              transport: profile.transport.name,
              paperMm: Value(profile.paperWidth.mm),
              rendererMode: Value(profile.rendererMode.name),
              codepage: Value(profile.codePage?.toString()),
              bleMtu: Value(profile.bleMtu),
              chunkDelayMs: Value(profile.chunkDelayMs),
              lastTestMs: Value(profile.lastTestMs),
            ),
          );
      await db.setSyncState(kActivePrinterDeviceIdKey, profile.deviceId);
    });
  }

  /// Scans nearby Bluetooth printers using [printerDeviceScannerProvider].
  Future<void> scanDevices() async {
    if (state.isScanning) return;
    state = state.copyWith(
      isScanning: true,
      clearErrorMessage: true,
      clearStatusMessage: true,
    );
    try {
      final scanner = ref.read(printerDeviceScannerProvider);
      final devices = await scanner.scan();
      if (!ref.mounted) return;
      state = state.copyWith(
        discoveredDevices: devices,
        isScanning: false,
        statusMessage: devices.isEmpty
            ? 'ไม่พบเครื่องพิมพ์บลูทูธ'
            : 'พบเครื่องพิมพ์ ${devices.length} เครื่อง',
      );
    } catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isScanning: false,
        errorMessage: 'สแกนเครื่องพิมพ์ไม่สำเร็จ: $err',
      );
    }
  }

  /// Connects to [device] and persists its [PrinterProfile] in Drift.
  Future<void> selectDevice(PrinterDevice device) async {
    final transport = ref.read(printerTransportProvider);
    state = state.copyWith(
      clearErrorMessage: true,
      clearStatusMessage: true,
    );

    final existing = state.activeProfile;
    final profile = PrinterProfile(
      deviceId: device.id,
      name: device.name,
      transport: device.transport,
      paperWidth: existing?.paperWidth ?? PaperWidthMm.mm58,
      rendererMode: RendererMode.raster,
      codePage: existing?.codePage ?? 26,
      bleMtu: existing?.bleMtu,
      chunkDelayMs: existing?.chunkDelayMs,
      lastTestMs: existing?.lastTestMs,
    );

    try {
      await transport.connect(device);
      if (!ref.mounted) return;
      await _persistProfile(profile);
      if (!ref.mounted) return;
      state = state.copyWith(
        activeProfile: profile,
        connectionState: transport.currentState,
        statusMessage: 'เชื่อมต่อ ${device.name} สำเร็จ',
      );
    } catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        connectionState: transport.currentState,
        errorMessage: 'เชื่อมต่อ ${device.name} ไม่สำเร็จ: $err',
      );
    }
  }

  /// Updates paper roll width (`58mm` or `80mm`) and persists in Drift.
  Future<void> setPaperWidth(PaperWidthMm width) async {
    final updated = _currentProfileOrDefault().copyWith(paperWidth: width);
    await _persistProfile(updated);
    if (!ref.mounted) return;
    state = state.copyWith(activeProfile: updated);
  }

  /// Receipt printing is locked to [RendererMode.raster] (ภาพ) so every 58mm/80mm
  /// Bluetooth printer renders crisp Thai text, logos, and QR codes.
  Future<void> setRendererMode(RendererMode _) async {
    final updated = _currentProfileOrDefault().copyWith(
      rendererMode: RendererMode.raster,
    );
    await _persistProfile(updated);
    if (!ref.mounted) return;
    state = state.copyWith(activeProfile: updated);
  }

  /// Runs the Thai capability test (`"ทดสอบภาษาไทย ก้ำ ผู้ ปี่"`) via
  /// [PrintQueueService] and records elapsed milliseconds in Drift.
  Future<void> runCapabilityTest() async {
    if (state.isTesting) return;
    state = state.copyWith(
      isTesting: true,
      clearErrorMessage: true,
      clearStatusMessage: true,
    );

    final stopwatch = Stopwatch()..start();
    try {
      final snapshot = ReceiptSnapshot(
        readingId: 'capability-test',
        orgName: 'ทดสอบเครื่องพิมพ์ใบเสร็จ',
        invoiceNo: 'TEST-001',
        periodName: 'ทดสอบระบบ',
        homeownerName: kThaiCapabilityTestText,
        houseNo: '1/1',
        meterNumber: 'TEST-METER',
        lastMeter: 100,
        currentMeter: 110,
        waterUsed: 10,
        waterCharge: 50,
        reserveFee: 15,
        vatAmount: 0,
        totalPaid: 65,
        recordedAt: DateTime.now().toUtc(),
        extraLines: const [kThaiCapabilityTestText],
      );

      final job = await _queue!.enqueue(snapshot);
      await _queue!.waitUntilIdle();
      stopwatch.stop();
      if (!ref.mounted) return;

      final finished = _queue!.jobs.firstWhere(
        (j) => j.id == job.id,
        orElse: () => job,
      );

      if (finished.status == PrintJobStatus.done) {
        final updated = _currentProfileOrDefault().copyWith(
          lastTestMs: stopwatch.elapsedMilliseconds,
        );
        await _persistProfile(updated);
        if (!ref.mounted) return;
        state = state.copyWith(
          activeProfile: updated,
          isTesting: false,
          statusMessage:
              'ทดสอบพิมพ์สำเร็จ (${stopwatch.elapsedMilliseconds} ms)',
        );
      } else {
        state = state.copyWith(
          isTesting: false,
          errorMessage:
              'ทดสอบพิมพ์ไม่สำเร็จ: ${finished.lastError ?? finished.status.name}',
        );
      }
    } catch (err) {
      stopwatch.stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        isTesting: false,
        errorMessage: 'ทดสอบพิมพ์ไม่สำเร็จ: $err',
      );
    }
  }
}

final printerSettingsControllerProvider =
    NotifierProvider<PrinterSettingsController, PrinterSettingsState>(
  PrinterSettingsController.new,
);
