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

  PrintQueueService get queue => _queue!;

  @override
  PrinterSettingsState build() {
    final transport = ref.watch(printerTransportProvider);
    final renderer = ref.watch(receiptRendererProvider);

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
      state = state.copyWith(connectionState: connState);
    });
    _jobsSub = _queue!.watchJobs().listen((jobs) {
      state = state.copyWith(jobs: jobs);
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
    final db = ref.read(appDatabaseProvider);
    final activeDeviceId = await db.getSyncState(kActivePrinterDeviceIdKey);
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
    state = state.copyWith(
      isScanning: true,
      clearErrorMessage: true,
      clearStatusMessage: true,
    );
    try {
      final scanner = ref.read(printerDeviceScannerProvider);
      final devices = await scanner.scan();
      state = state.copyWith(
        discoveredDevices: devices,
        isScanning: false,
        statusMessage: devices.isEmpty
            ? 'ไม่พบเครื่องพิมพ์บลูทูธ'
            : 'พบเครื่องพิมพ์ ${devices.length} เครื่อง',
      );
    } catch (err) {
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
      await _persistProfile(profile);
      state = state.copyWith(
        activeProfile: profile,
        connectionState: transport.currentState,
        statusMessage: 'เชื่อมต่อ ${device.name} สำเร็จ',
      );
    } catch (err) {
      state = state.copyWith(
        activeProfile: profile,
        connectionState: transport.currentState,
        errorMessage: 'เชื่อมต่อ ${device.name} ไม่สำเร็จ: $err',
      );
    }
  }

  /// Updates paper roll width (`58mm` or `80mm`) and persists in Drift.
  Future<void> setPaperWidth(PaperWidthMm width) async {
    final updated = _currentProfileOrDefault().copyWith(paperWidth: width);
    await _persistProfile(updated);
    state = state.copyWith(activeProfile: updated);
  }

  /// Receipt printing is locked to [RendererMode.raster] (ภาพ) so every 58mm/80mm
  /// Bluetooth printer renders crisp Thai text, logos, and QR codes.
  Future<void> setRendererMode(RendererMode _) async {
    final updated = _currentProfileOrDefault().copyWith(
      rendererMode: RendererMode.raster,
    );
    await _persistProfile(updated);
    state = state.copyWith(activeProfile: updated);
  }

  /// Runs the Thai capability test (`"ทดสอบภาษาไทย ก้ำ ผู้ ปี่"`) via
  /// [PrintQueueService] and records elapsed milliseconds in Drift.
  Future<void> runCapabilityTest() async {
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

      final finished = _queue!.jobs.firstWhere(
        (j) => j.id == job.id,
        orElse: () => job,
      );

      if (finished.status == PrintJobStatus.done) {
        final updated = _currentProfileOrDefault().copyWith(
          lastTestMs: stopwatch.elapsedMilliseconds,
        );
        await _persistProfile(updated);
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
