import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'models.dart';

/// Strategy interface for persistent Bluetooth thermal printer transports.
abstract interface class PrinterTransport {
  TransportKind get kind;
  PrinterConnectionState get currentState;
  Stream<PrinterConnectionState> get state;

  Future<void> connect(PrinterDevice device);
  Future<void> write(Uint8List data);
  Future<void> disconnect();
  Future<void> dispose();
}

/// Utility for splitting ESC/POS payloads into BLE GATT write chunks sized by
/// `max(20, mtu - 3)`.
abstract final class ChunkedBleTransportHelper {
  static List<Uint8List> chunk(Uint8List bytes, {required int mtu}) {
    if (bytes.isEmpty) return const [];
    final chunkSize = math.max(20, mtu - 3);
    final chunks = <Uint8List>[];
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final end = math.min(offset + chunkSize, bytes.length);
      chunks.add(Uint8List.sublistView(bytes, offset, end));
    }
    return chunks;
  }
}

/// Persistent Classic Bluetooth SPP (RFCOMM) transport strategy.
class SppPrinterTransport implements PrinterTransport {
  SppPrinterTransport({
    required Future<void> Function(PrinterDevice device) onConnect,
    required Future<void> Function(Uint8List data) onWrite,
    required Future<void> Function() onDisconnect,
  })  : _onConnect = onConnect,
        _onWrite = onWrite,
        _onDisconnect = onDisconnect;

  final Future<void> Function(PrinterDevice device) _onConnect;
  final Future<void> Function(Uint8List data) _onWrite;
  final Future<void> Function() _onDisconnect;

  final _stateController =
      StreamController<PrinterConnectionState>.broadcast();
  PrinterConnectionState _currentState = PrinterConnectionState.disconnected;

  @override
  TransportKind get kind => TransportKind.spp;

  @override
  PrinterConnectionState get currentState => _currentState;

  @override
  Stream<PrinterConnectionState> get state => _stateController.stream;

  void _setState(PrinterConnectionState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    _setState(PrinterConnectionState.connecting);
    try {
      await _onConnect(device);
      _setState(PrinterConnectionState.ready);
    } catch (_) {
      _setState(PrinterConnectionState.error);
      rethrow;
    }
  }

  @override
  Future<void> write(Uint8List data) async {
    if (_currentState != PrinterConnectionState.ready) {
      throw StateError('SPP printer transport is not connected');
    }
    try {
      await _onWrite(data);
    } catch (_) {
      _setState(PrinterConnectionState.error);
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _onDisconnect();
    } finally {
      _setState(PrinterConnectionState.disconnected);
    }
  }

  @override
  Future<void> dispose() async {
    await _stateController.close();
  }
}

/// Persistent BLE GATT chunked transport strategy.
class BlePrinterTransport implements PrinterTransport {
  BlePrinterTransport({
    required Future<void> Function(PrinterDevice device) onConnect,
    required Future<void> Function(Uint8List chunk) onWriteChunk,
    required Future<void> Function() onDisconnect,
    this.mtu = 23,
    this.chunkDelay = const Duration(milliseconds: 15),
  })  : _onConnect = onConnect,
        _onWriteChunk = onWriteChunk,
        _onDisconnect = onDisconnect;

  final Future<void> Function(PrinterDevice device) _onConnect;
  final Future<void> Function(Uint8List chunk) _onWriteChunk;
  final Future<void> Function() _onDisconnect;
  final int mtu;
  final Duration chunkDelay;

  final _stateController =
      StreamController<PrinterConnectionState>.broadcast();
  PrinterConnectionState _currentState = PrinterConnectionState.disconnected;

  @override
  TransportKind get kind => TransportKind.ble;

  @override
  PrinterConnectionState get currentState => _currentState;

  @override
  Stream<PrinterConnectionState> get state => _stateController.stream;

  void _setState(PrinterConnectionState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    _setState(PrinterConnectionState.connecting);
    try {
      await _onConnect(device);
      _setState(PrinterConnectionState.ready);
    } catch (_) {
      _setState(PrinterConnectionState.error);
      rethrow;
    }
  }

  @override
  Future<void> write(Uint8List data) async {
    if (_currentState != PrinterConnectionState.ready) {
      throw StateError('BLE printer transport is not connected');
    }
    try {
      final chunks = ChunkedBleTransportHelper.chunk(data, mtu: mtu);
      for (var i = 0; i < chunks.length; i++) {
        await _onWriteChunk(chunks[i]);
        if (chunkDelay > Duration.zero && i < chunks.length - 1) {
          await Future<void>.delayed(chunkDelay);
        }
      }
    } catch (_) {
      _setState(PrinterConnectionState.error);
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _onDisconnect();
    } finally {
      _setState(PrinterConnectionState.disconnected);
    }
  }

  @override
  Future<void> dispose() async {
    await _stateController.close();
  }
}

/// Deterministic in-memory transport for unit/widget tests and offline demos.
class FakePrinterTransport implements PrinterTransport {
  FakePrinterTransport({
    this.kind = TransportKind.spp,
    this.failNextConnects = 0,
    this.failNextWrites = 0,
    this.disconnectOnWriteFailure = false,
  });

  @override
  final TransportKind kind;

  int failNextConnects;
  int failNextWrites;
  bool disconnectOnWriteFailure;

  final List<Uint8List> writtenPayloads = [];
  int connectCount = 0;
  int disconnectCount = 0;
  int writeCount = 0;
  PrinterDevice? connectedDevice;

  final _stateController =
      StreamController<PrinterConnectionState>.broadcast();
  PrinterConnectionState _currentState = PrinterConnectionState.disconnected;

  Uint8List get writtenBytes {
    final builder = BytesBuilder(copy: false);
    for (final payload in writtenPayloads) {
      builder.add(payload);
    }
    return builder.toBytes();
  }

  @override
  PrinterConnectionState get currentState => _currentState;

  @override
  Stream<PrinterConnectionState> get state => _stateController.stream;

  void _setState(PrinterConnectionState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    connectCount++;
    _setState(PrinterConnectionState.connecting);
    if (failNextConnects > 0) {
      failNextConnects--;
      _setState(PrinterConnectionState.error);
      throw StateError('Simulated Bluetooth connect failure');
    }
    connectedDevice = device;
    _setState(PrinterConnectionState.ready);
  }

  @override
  Future<void> write(Uint8List data) async {
    writeCount++;
    if (_currentState != PrinterConnectionState.ready) {
      throw StateError('FakePrinterTransport is not connected');
    }
    if (failNextWrites > 0) {
      failNextWrites--;
      if (disconnectOnWriteFailure) {
        _setState(PrinterConnectionState.disconnected);
      } else {
        _setState(PrinterConnectionState.error);
      }
      throw StateError('Simulated Bluetooth write failure');
    }
    writtenPayloads.add(Uint8List.fromList(data));
  }

  @override
  Future<void> disconnect() async {
    disconnectCount++;
    connectedDevice = null;
    _setState(PrinterConnectionState.disconnected);
  }

  @override
  Future<void> dispose() async {
    await _stateController.close();
  }
}
