import 'dart:typed_data';

import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/printing/printing.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thermal_printing/thermal_printing.dart';

class _FakeScanner implements PrinterDeviceScanner {
  _FakeScanner(this.devices);

  final List<PrinterDevice> devices;
  int scanCount = 0;

  @override
  Future<List<PrinterDevice>> scan() async {
    scanCount++;
    return devices;
  }
}

bool _containsBytes(Uint8List haystack, List<int> needle) {
  if (needle.isEmpty || needle.length > haystack.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

Future<void> _unmountAndDrain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

void main() {
  late AppDatabase db;
  late FakePrinterTransport transport;
  late _FakeScanner scanner;

  final sampleDevices = [
    const PrinterDevice(
      id: 'AA:BB:CC:DD:EE:01',
      name: 'XP-P300',
      transport: TransportKind.spp,
    ),
    const PrinterDevice(
      id: '11:22:33:44:55:02',
      name: 'MPT-II BLE',
      transport: TransportKind.ble,
    ),
  ];

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    transport = FakePrinterTransport();
    scanner = _FakeScanner(sampleDevices);
  });

  tearDown(() async {
    await transport.dispose();
    await db.close();
  });

  Widget buildHarness() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        printerTransportProvider.overrideWithValue(transport),
        printerDeviceScannerProvider.overrideWithValue(scanner),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const PrinterSettingsScreen(),
      ),
    );
  }

  group('PrinterSettingsScreen', () {
    testWidgets(
      'scans devices, selects printer, persists paper width & Thai mode in Drift, and runs capability test',
      (tester) async {
        await tester.pumpWidget(buildHarness());
        await tester.pumpAndSettle();

        // Tap สแกนใหม่ to discover devices
        await tester.ensureVisible(find.text('สแกนใหม่'));
        await tester.tap(find.text('สแกนใหม่'));
        await tester.pumpAndSettle();

        expect(scanner.scanCount, greaterThanOrEqualTo(1));
        await tester.scrollUntilVisible(
          find.text('XP-P300'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('XP-P300'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('MPT-II BLE'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('MPT-II BLE'), findsOneWidget);

        // Select XP-P300
        await tester.ensureVisible(find.text('XP-P300'));
        await tester.tap(find.text('XP-P300'));
        await tester.pumpAndSettle();

        expect(transport.connectedDevice?.id, 'AA:BB:CC:DD:EE:01');

        // Scroll back to config controls and change paper width to 80mm
        await tester.scrollUntilVisible(
          find.text('80mm'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('80mm'));
        await tester.pumpAndSettle();

        // Change Thai print mode to ข้อความ (CP874 text mode)
        await tester.ensureVisible(find.text('ข้อความ'));
        await tester.tap(find.text('ข้อความ'));
        await tester.pumpAndSettle();

        // Verify persisted in Drift PrinterProfiles
        final saved = await (db.select(db.printerProfiles)
              ..where((p) => p.deviceId.equals('AA:BB:CC:DD:EE:01')))
            .getSingleOrNull();
        expect(saved, isNotNull);
        expect(saved!.paperMm, 80);
        expect(saved.rendererMode, 'text');

        // Run Thai capability test via ทดสอบพิมพ์ button
        await tester.ensureVisible(find.text('ทดสอบพิมพ์'));
        await tester.tap(find.text('ทดสอบพิมพ์'));
        await tester.pumpAndSettle();

        final expectedThai = Cp874TextRenderer.encodeCp874(
          kThaiCapabilityTestText,
        );
        expect(_containsBytes(transport.writtenBytes, expectedThai), isTrue);

        // Verify lastTestMs was persisted in Drift
        final afterTest = await (db.select(db.printerProfiles)
              ..where((p) => p.deviceId.equals('AA:BB:CC:DD:EE:01')))
            .getSingle();
        expect(afterTest.lastTestMs, isNotNull);

        await _unmountAndDrain(tester);
      },
    );

    testWidgets('GoRouter exposes /settings/printer route', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            printerTransportProvider.overrideWithValue(transport),
            printerDeviceScannerProvider.overrideWithValue(scanner),
          ],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      container.read(appRouterProvider).go('/settings/printer');
      await tester.pumpAndSettle();

      expect(find.byType(PrinterSettingsScreen), findsOneWidget);

      await _unmountAndDrain(tester);
    });
  });
}
