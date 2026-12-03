import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/route_meters/route_meters.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _seedSampleRouteData(
  AppDatabase db, {
  bool markAllRecorded = false,
}) async {
  final bundle = OfflineBundlePayload.fromJson({
    'organization': {
      'id': 1,
      'org_code': 'OBT-01',
      'org_name': 'อบต. ทดสอบ',
      'org_address': '99 หมู่ 1',
      'org_phone': '02-000-0000',
      'vat': 7.0,
      'meternumbercode': 'TW',
    },
    'periods': [
      {
        'id': 11,
        'org_id': 1,
        'period_name': 'พฤษภาคม 2569',
        'start_date': '2026-05-01',
        'end_date': '2026-05-31',
        'status': 'active',
      },
    ],
    'rate_config': {
      'id': 5,
      'org_id': 1,
      'meter_type_id': 1,
      'meter_type_name': 'มิเตอร์บ้านพักอาศัย 1/2 นิ้ว',
      'pricing_type': 'progressive',
      'reserve_fee': 15.0,
      'vat': 7.0,
      'tiers': [
        {
          'tier_order': 1,
          'min_units': 0,
          'max_units': 10,
          'rate_per_unit': 5.0,
        },
      ],
    },
    'zones': [
      {
        'id': 1,
        'org_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'moo_no': 1,
        'status': 'active',
      },
    ],
    'meters': [
      {
        'meter_id': 101,
        'org_id': 1,
        'homeowner_name': 'สมชาย ใจดี',
        'house_no': '12/1',
        'meternumber': 'TW-00101',
        'undertake_zone_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'subzone_name': 'ซอย 1',
        'metertype_id': 1,
        'status': 'active',
        'cutmeter': '0',
        'last_meter_recording': 120.0,
        'route_id': 7,
      },
      {
        'meter_id': 102,
        'org_id': 1,
        'homeowner_name': 'สมหญิง รักน้ำ',
        'house_no': '12/2',
        'meternumber': 'TW-00102',
        'undertake_zone_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'subzone_name': 'ซอย 1',
        'metertype_id': 1,
        'status': 'active',
        'cutmeter': '0',
        'last_meter_recording': 50.0,
        'route_id': 7,
      },
      {
        'meter_id': 103,
        'org_id': 1,
        'homeowner_name': 'วิชัย น้ำใส',
        'house_no': '99/5',
        'meternumber': 'TW-00103',
        'undertake_zone_id': 1,
        'zone_name': 'หมู่ 2 บ้านใต้',
        'subzone_name': 'ซอย 2',
        'metertype_id': 1,
        'status': 'active',
        'cutmeter': '0',
        'last_meter_recording': 80.0,
        'route_id': 8,
      },
    ],
  });

  final routes = parseMeterRoutesResponse({
    'items': [
      {'id': 7, 'org_id': 1, 'name': 'สายจด A', 'staff_id': 42},
      {'id': 8, 'org_id': 1, 'name': 'สายจด B', 'staff_id': 43},
    ],
  });

  await db.upsertBundle(
    bundle,
    routes,
    syncedAt: DateTime.utc(2026, 5, 2, 8, 0),
  );

  // Seed 1 reading for meter 102 in period 11
  await db.into(db.readings).insert(
        ReadingsCompanion.insert(
          clientReadingId: 'read-102-p11',
          meterId: 102,
          periodId: 11,
          lastMeter: 50.0,
          currentMeter: 62.0,
          waterUsed: 12.0,
          waterCharge: 60.0,
          reserveFee: 15.0,
          vatAmount: 5.25,
          totalPaid: 80.25,
          recordedAt: DateTime.utc(2026, 5, 2, 9, 0),
          syncStatus: const Value('pending'),
          printedCount: const Value(1),
        ),
      );

  if (markAllRecorded) {
    await db.into(db.readings).insert(
          ReadingsCompanion.insert(
            clientReadingId: 'read-101-p11',
            meterId: 101,
            periodId: 11,
            lastMeter: 120.0,
            currentMeter: 130.0,
            waterUsed: 10.0,
            waterCharge: 50.0,
            reserveFee: 15.0,
            vatAmount: 4.55,
            totalPaid: 69.55,
            recordedAt: DateTime.utc(2026, 5, 2, 9, 10),
            syncStatus: const Value('synced'),
          ),
        );
    await db.into(db.readings).insert(
          ReadingsCompanion.insert(
            clientReadingId: 'read-103-p11',
            meterId: 103,
            periodId: 11,
            lastMeter: 80.0,
            currentMeter: 85.0,
            waterUsed: 5.0,
            waterCharge: 25.0,
            reserveFee: 15.0,
            vatAmount: 2.8,
            totalPaid: 42.8,
            recordedAt: DateTime.utc(2026, 5, 2, 9, 20),
            syncStatus: const Value('synced'),
          ),
        );
  }
}

Widget _buildTestHarness({
  required AppDatabase db,
  ValueChanged<int>? onSelectMeter,
}) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: RouteMetersScreen(onSelectMeter: onSelectMeter),
    ),
  );
}

Future<void> _unmountAndDrain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('RouteMetersScreen', () {
    testWidgets(
        'renders active period, pending sync badge, progress 1/3, and tab counts',
        (tester) async {
      await _seedSampleRouteData(db);

      await tester.pumpWidget(_buildTestHarness(db: db));
      await tester.pumpAndSettle();

      expect(find.textContaining('พฤษภาคม 2569'), findsOneWidget);
      expect(find.textContaining('รอซิงค์ 1'), findsOneWidget);
      expect(find.text('จดแล้ว 1/3'), findsOneWidget);

      expect(find.text('ยังไม่จด (2)'), findsOneWidget);
      expect(find.text('จดแล้ว (1)'), findsOneWidget);

      // Default tab is pending: shows meters 101 & 103, hides 102
      expect(find.textContaining('สมชาย ใจดี'), findsOneWidget);
      expect(find.textContaining('วิชัย น้ำใส'), findsOneWidget);
      expect(find.textContaining('สมหญิง รักน้ำ'), findsNothing);

      await _unmountAndDrain(tester);
    });

    testWidgets(
        'switches between pending and recorded tabs and invokes onSelectMeter',
        (tester) async {
      await _seedSampleRouteData(db);
      int? selectedMeterId;

      await tester.pumpWidget(
        _buildTestHarness(
          db: db,
          onSelectMeter: (id) => selectedMeterId = id,
        ),
      );
      await tester.pumpAndSettle();

      // Switch to recorded tab
      await tester.tap(find.text('จดแล้ว (1)'));
      await tester.pumpAndSettle();

      expect(find.textContaining('สมหญิง รักน้ำ'), findsOneWidget);
      expect(find.textContaining('TW-00102'), findsOneWidget);
      expect(find.textContaining('สมชาย ใจดี'), findsNothing);

      // Tap the recorded meter card
      await tester.tap(find.textContaining('สมหญิง รักน้ำ'));
      await tester.pumpAndSettle();
      expect(selectedMeterId, 102);

      // Switch back to pending tab and tap meter 101
      await tester.tap(find.text('ยังไม่จด (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('สมชาย ใจดี'));
      await tester.pumpAndSettle();
      expect(selectedMeterId, 101);

      await _unmountAndDrain(tester);
    });

    testWidgets(
        'searches by house_no, homeowner_name, and meternumber, and shows empty search state',
        (tester) async {
      await _seedSampleRouteData(db);

      await tester.pumpWidget(_buildTestHarness(db: db));
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);

      // Search by house_no
      await tester.enterText(searchField, '99/5');
      await tester.pumpAndSettle();
      expect(find.textContaining('วิชัย น้ำใส'), findsOneWidget);
      expect(find.textContaining('สมชาย ใจดี'), findsNothing);

      // Search by homeowner_name
      await tester.enterText(searchField, 'สมชาย');
      await tester.pumpAndSettle();
      expect(find.textContaining('สมชาย ใจดี'), findsOneWidget);
      expect(find.textContaining('วิชัย น้ำใส'), findsNothing);

      // Search by meternumber (recorded meter)
      await tester.enterText(searchField, 'TW-00102');
      await tester.pumpAndSettle();
      expect(find.text('ยังไม่จด (0)'), findsOneWidget);
      expect(find.text('จดแล้ว (1)'), findsOneWidget);
      await tester.tap(find.text('จดแล้ว (1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('สมหญิง รักน้ำ'), findsOneWidget);

      // Search with no matches
      await tester.enterText(searchField, 'ไม่มีข้อมูลนี้');
      await tester.pumpAndSettle();
      expect(find.text('ไม่พบมิเตอร์ตามคำค้น'), findsOneWidget);

      // Clear search via clear icon button
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();
      expect(find.text('ยังไม่จด (2)'), findsOneWidget);
      expect(find.text('จดแล้ว (1)'), findsOneWidget);

      await _unmountAndDrain(tester);
    });

    testWidgets('filters by route selector (ทุกเส้นทาง, สายจด A, สายจด B)',
        (tester) async {
      await _seedSampleRouteData(db);

      await tester.pumpWidget(_buildTestHarness(db: db));
      await tester.pumpAndSettle();

      expect(find.text('ทุกเส้นทาง'), findsOneWidget);
      expect(find.text('สายจด A'), findsOneWidget);
      expect(find.text('สายจด B'), findsOneWidget);

      // Select สายจด A (meters 101 pending, 102 recorded)
      await tester.tap(find.text('สายจด A'));
      await tester.pumpAndSettle();

      expect(find.text('จดแล้ว 1/2'), findsOneWidget);
      expect(find.text('ยังไม่จด (1)'), findsOneWidget);
      expect(find.text('จดแล้ว (1)'), findsOneWidget);
      expect(find.textContaining('สมชาย ใจดี'), findsOneWidget);
      expect(find.textContaining('วิชัย น้ำใส'), findsNothing);

      // Select สายจด B (meter 103 pending)
      await tester.tap(find.text('สายจด B'));
      await tester.pumpAndSettle();

      expect(find.text('จดแล้ว 0/1'), findsOneWidget);
      expect(find.text('ยังไม่จด (1)'), findsOneWidget);
      expect(find.text('จดแล้ว (0)'), findsOneWidget);
      expect(find.textContaining('วิชัย น้ำใส'), findsOneWidget);
      expect(find.textContaining('สมชาย ใจดี'), findsNothing);

      // Back to ทุกเส้นทาง
      await tester.tap(find.text('ทุกเส้นทาง'));
      await tester.pumpAndSettle();
      expect(find.text('จดแล้ว 1/3'), findsOneWidget);

      await _unmountAndDrain(tester);
    });

    testWidgets(
        'FAB ถัดไป jumps to nextPendingMeter and hides when all meters are recorded',
        (tester) async {
      await _seedSampleRouteData(db);
      int? jumpedMeterId;

      await tester.pumpWidget(
        _buildTestHarness(
          db: db,
          onSelectMeter: (id) => jumpedMeterId = id,
        ),
      );
      await tester.pumpAndSettle();

      final fabFinder = find.text('ถัดไป');
      expect(fabFinder, findsOneWidget);

      await tester.tap(fabFinder);
      await tester.pumpAndSettle();
      // Sorted by house_no asc: 12/1 (meter 101) comes before 99/5 (meter 103)
      expect(jumpedMeterId, 101);

      await _unmountAndDrain(tester);
    });

    testWidgets(
        'hides FAB ถัดไป and displays จดครบทุกหลังแล้ว when all meters recorded',
        (tester) async {
      await _seedSampleRouteData(db, markAllRecorded: true);

      await tester.pumpWidget(_buildTestHarness(db: db));
      await tester.pumpAndSettle();

      expect(find.text('จดแล้ว 3/3'), findsOneWidget);
      expect(find.text('ยังไม่จด (0)'), findsOneWidget);
      expect(find.text('จดแล้ว (3)'), findsOneWidget);
      expect(find.text('จดครบทุกหลังแล้ว'), findsOneWidget);
      expect(find.text('ถัดไป'), findsNothing);

      await _unmountAndDrain(tester);
    });

    testWidgets('reactively updates counts and cards when Drift reading inserted',
        (tester) async {
      await _seedSampleRouteData(db);

      await tester.pumpWidget(_buildTestHarness(db: db));
      await tester.pumpAndSettle();

      expect(find.text('จดแล้ว 1/3'), findsOneWidget);
      expect(find.text('ยังไม่จด (2)'), findsOneWidget);

      // Insert a new reading directly into Drift
      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'read-101-p11',
              meterId: 101,
              periodId: 11,
              lastMeter: 120.0,
              currentMeter: 135.0,
              waterUsed: 15.0,
              waterCharge: 90.0,
              reserveFee: 15.0,
              vatAmount: 7.35,
              totalPaid: 112.35,
              recordedAt: DateTime.utc(2026, 5, 2, 10, 0),
              syncStatus: const Value('pending'),
            ),
          );
      await tester.pumpAndSettle();

      expect(find.text('จดแล้ว 2/3'), findsOneWidget);
      expect(find.text('ยังไม่จด (1)'), findsOneWidget);
      expect(find.text('จดแล้ว (2)'), findsOneWidget);
      expect(find.textContaining('รอซิงค์ 2'), findsOneWidget);
      expect(find.textContaining('สมชาย ใจดี'), findsNothing);

      await _unmountAndDrain(tester);
    });

    testWidgets('GoRouter exposes /route rendering RouteMetersScreen',
        (tester) async {
      await _seedSampleRouteData(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      container.read(appRouterProvider).go('/route');
      await tester.pumpAndSettle();

      expect(find.byType(RouteMetersScreen), findsOneWidget);

      await _unmountAndDrain(tester);
    });
  });
}
