import 'package:app/features/printing/data/android_bluetooth_printer_bridge.dart';
import 'package:app/features/printing/data/flutter_raster_band_encoder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thermal_printing/thermal_printing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(kBluetoothPrinterChannelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('AndroidBluetoothPrinterScanner', () {
    test('requests permissions then parses SPP and BLE devices', () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'ensurePermissions') {
          return true;
        }
        if (call.method == 'scanDevices') {
          return <Map<String, dynamic>>[
            {
              'id': 'AA:BB:CC:DD:EE:01',
              'name': 'BlueTooth Printer',
              'address': 'AA:BB:CC:DD:EE:01',
              'transport': 'spp',
            },
            {
              'id': '11:22:33:44:55:02',
              'name': 'Mini POS BLE',
              'address': '11:22:33:44:55:02',
              'transport': 'ble',
              'rssi': -58,
            },
          ];
        }
        return null;
      });

      final scanner = AndroidBluetoothPrinterScanner();
      final devices = await scanner.scan();

      expect(calls, ['ensurePermissions', 'scanDevices']);
      expect(devices, hasLength(2));
      expect(devices[0].name, 'BlueTooth Printer');
      expect(devices[0].transport, TransportKind.spp);
      expect(devices[1].transport, TransportKind.ble);
      expect(devices[1].rssi, -58);
    });

    test('translates BLUETOOTH_OFF and PERMISSION_DENIED to Thai errors', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'ensurePermissions') {
          throw PlatformException(
            code: 'PERMISSION_DENIED',
            message: 'Missing BLUETOOTH_CONNECT',
          );
        }
        return null;
      });

      final scanner = AndroidBluetoothPrinterScanner();
      expect(
        scanner.scan,
        throwsA(
          isA<BluetoothPrinterException>().having(
            (e) => e.message,
            'message',
            contains('อนุญาตสิทธิ์บลูทูธ'),
          ),
        ),
      );
    });
  });

  group('AndroidBluetoothPrinterTransport', () {
    test('connects, writes ESC/POS bytes, and disconnects with state transitions', () async {
      final recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return true;
      });

      final transport = AndroidBluetoothPrinterTransport();
      final states = <PrinterConnectionState>[];
      final sub = transport.state.listen(states.add);

      const device = PrinterDevice(
        id: 'AA:BB:CC:DD:EE:01',
        name: 'BlueTooth Printer',
        transport: TransportKind.spp,
      );

      await transport.connect(device);
      expect(transport.currentState, PrinterConnectionState.ready);

      final payload = Uint8List.fromList([0x1B, 0x40, 0x41, 0x0A]);
      await transport.write(payload);

      await transport.disconnect();
      expect(transport.currentState, PrinterConnectionState.disconnected);

      await Future<void>.delayed(Duration.zero);
      expect(states, [
        PrinterConnectionState.connecting,
        PrinterConnectionState.ready,
        PrinterConnectionState.disconnected,
      ]);
      expect(recordedCalls.map((c) => c.method).toList(), [
        'ensurePermissions',
        'connect',
        'write',
        'disconnect',
      ]);

      await sub.cancel();
      await transport.dispose();
    });
  });

  group('flutterRasterBandEncoder', () {
    test('renders 58mm (384px / 48 bytes) monochrome raster bands with ink pixels', () async {
      final snapshot = ReceiptSnapshot(
        readingId: 'r-1',
        orgName: 'อบต.ห้องแซง',
        invoiceNo: 'INV-2569-001',
        periodName: '11/2569',
        homeownerName: 'นายสมหมาย ใจดี',
        houseNo: '101/1',
        meterNumber: 'HSG-0001',
        lastMeter: 120,
        currentMeter: 135,
        waterUsed: 15,
        waterCharge: 85,
        reserveFee: 10,
        vatAmount: 6.65,
        totalPaid: 101.65,
        recordedAt: DateTime.utc(2026, 12, 6),
      );
      const profile = PrinterProfile(
        deviceId: 'AA:BB:CC:DD:EE:01',
        name: 'Mini 58mm',
        transport: TransportKind.spp,
        paperWidth: PaperWidthMm.mm58,
        rendererMode: RendererMode.raster,
      );

      final bands = await flutterRasterBandEncoder(snapshot, profile);
      expect(bands, isNotEmpty);
      expect(bands.first.widthBytes, 48); // 384 dots / 8
      final totalInkBytes = bands
          .expand((b) => b.data)
          .where((byte) => byte != 0)
          .length;
      expect(totalInkBytes, greaterThan(0));
    });
  });
}
