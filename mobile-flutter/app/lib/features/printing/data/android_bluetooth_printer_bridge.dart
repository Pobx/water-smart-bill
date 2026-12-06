import 'dart:async';

import 'package:app/features/printing/application/printer_settings_controller.dart';
import 'package:flutter/services.dart';
import 'package:thermal_printing/thermal_printing.dart';

/// Shared MethodChannel name matching Android `BluetoothPrinterChannel.kt`.
const String kBluetoothPrinterChannelName =
    'th.go.watersmartbill/bluetooth_printer';

/// User-friendly Thai exception thrown by native Android Bluetooth operations.
class BluetoothPrinterException implements Exception {
  const BluetoothPrinterException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

BluetoothPrinterException _mapPlatformException(PlatformException e) {
  final message = switch (e.code) {
    'PERMISSION_DENIED' =>
      'กรุณาอนุญาตสิทธิ์บลูทูธ (อุปกรณ์ใกล้เคียง) ในการตั้งค่าแอปแล้วลองใหม่',
    'BLUETOOTH_OFF' => 'กรุณาเปิดบลูทูธบนมือถือแล้วลองใหม่อีกครั้ง',
    'BLUETOOTH_UNAVAILABLE' => 'อุปกรณ์นี้ไม่รองรับการเชื่อมต่อบลูทูธ',
    'CONNECT_FAILED' =>
      'ไม่สามารถเชื่อมต่อเครื่องพิมพ์ได้ กรุณาตรวจสอบว่าเปิดเครื่องพิมพ์และจับคู่ (Pair) ในตั้งค่าบลูทูธแล้ว',
    'WRITE_FAILED' =>
      'ส่งข้อมูลไปยังเครื่องพิมพ์ไม่สำเร็จ กรุณาตรวจสอบการเชื่อมต่อและกระดาษ',
    _ => e.message ?? 'เกิดข้อผิดพลาดในการเชื่อมต่อบลูทูธ (${e.code})',
  };
  return BluetoothPrinterException(e.code, message);
}

/// Native Android Bluetooth printer scanner using `MethodChannel`.
///
/// Requests Android 12+ (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`) or Android
/// 10–11 (`ACCESS_FINE_LOCATION`) runtime permissions before returning paired
/// Classic SPP and nearby BLE printers.
class AndroidBluetoothPrinterScanner implements PrinterDeviceScanner {
  AndroidBluetoothPrinterScanner({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(kBluetoothPrinterChannelName);

  final MethodChannel _channel;

  @override
  Future<List<PrinterDevice>> scan() async {
    try {
      await _channel.invokeMethod<bool>('ensurePermissions');
      final raw = await _channel.invokeMethod<List<dynamic>>('scanDevices');
      if (raw == null) return const [];

      final devices = <PrinterDevice>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final id = (item['id'] ?? item['address'])?.toString().trim() ?? '';
        if (id.isEmpty) continue;
        final name = item['name']?.toString().trim();
        final address = item['address']?.toString().trim();
        final transportWire = item['transport']?.toString() ?? 'spp';
        final rssiRaw = item['rssi'];
        devices.add(
          PrinterDevice(
            id: id,
            name: (name != null && name.isNotEmpty) ? name : id,
            address: (address != null && address.isNotEmpty) ? address : id,
            transport: TransportKind.fromWire(transportWire),
            rssi: rssiRaw is num ? rssiRaw.toInt() : null,
          ),
        );
      }
      return devices;
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    } on MissingPluginException {
      throw const BluetoothPrinterException(
        'UNSUPPORTED_PLATFORM',
        'ระบบเชื่อมต่อบลูทูธรองรับเฉพาะแอปบนอุปกรณ์จริง',
      );
    }
  }
}

/// Persistent native Android Bluetooth SPP/BLE transport backed by
/// `BluetoothPrinterChannel.kt`.
class AndroidBluetoothPrinterTransport implements PrinterTransport {
  AndroidBluetoothPrinterTransport({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(kBluetoothPrinterChannelName);

  final MethodChannel _channel;
  final _stateController =
      StreamController<PrinterConnectionState>.broadcast();
  PrinterConnectionState _currentState = PrinterConnectionState.disconnected;
  TransportKind _activeKind = TransportKind.spp;

  @override
  TransportKind get kind => _activeKind;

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
    _activeKind = device.transport;
    _setState(PrinterConnectionState.connecting);
    try {
      await _channel.invokeMethod<bool>('ensurePermissions');
      await _channel.invokeMethod<bool>('connect', {
        'address': device.address,
        'transport': device.transport.name,
      });
      _setState(PrinterConnectionState.ready);
    } on PlatformException catch (e) {
      _setState(PrinterConnectionState.error);
      throw _mapPlatformException(e);
    } on MissingPluginException {
      _setState(PrinterConnectionState.error);
      throw const BluetoothPrinterException(
        'UNSUPPORTED_PLATFORM',
        'ระบบเชื่อมต่อบลูทูธรองรับเฉพาะแอปบนอุปกรณ์จริง',
      );
    } catch (_) {
      _setState(PrinterConnectionState.error);
      rethrow;
    }
  }

  @override
  Future<void> write(Uint8List data) async {
    if (_currentState != PrinterConnectionState.ready) {
      throw const BluetoothPrinterException(
        'NOT_CONNECTED',
        'ยังไม่ได้เชื่อมต่อเครื่องพิมพ์บลูทูธ',
      );
    }
    try {
      await _channel.invokeMethod<bool>('write', {'bytes': data});
    } on PlatformException catch (e) {
      _setState(PrinterConnectionState.error);
      throw _mapPlatformException(e);
    } catch (_) {
      _setState(PrinterConnectionState.error);
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod<bool>('disconnect');
    } catch (_) {
      // Best-effort native socket cleanup.
    } finally {
      _setState(PrinterConnectionState.disconnected);
    }
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _stateController.close();
  }
}
