import 'dart:convert';

import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/reading/reading.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _uuidV4Regex = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

Future<void> _seedReadingTestData(AppDatabase db) async {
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
        'period_name': '05/2569',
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
        {
          'tier_order': 2,
          'min_units': 11,
          'max_units': null,
          'rate_per_unit': 6.0,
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
        'homeowner_name': 'สมหญิง ถูกตัด',
        'house_no': '12/2',
        'meternumber': 'TW-00102',
        'undertake_zone_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'subzone_name': 'ซอย 1',
        'metertype_id': 1,
        'status': 'disconnected',
        'cutmeter': '1',
        'last_meter_recording': 50.0,
        'route_id': 7,
      },
    ],
  });

  final routes = parseMeterRoutesResponse({
    'items': [
      {'id': 7, 'org_id': 1, 'name': 'สายจด A', 'staff_id': 42},
    ],
  });

  await db.upsertBundle(
    bundle,
    routes,
    syncedAt: DateTime.utc(2026, 5, 2, 8, 0),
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

  group('ReadingFormController', () {
    test('computes live billing_core breakdown (15 units -> 101.65)', () async {
      await _seedReadingTestData(db);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      // Keep provider alive during test
      final sub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      addTearDown(sub.close);

      final controller = container.read(
        readingFormControllerProvider(101).notifier,
      );
      await controller.load();

      // Type 135 (135 - 120 = 15 units)
      controller.appendKey('1');
      controller.appendKey('3');
      controller.appendKey('5');

      final state = container.read(readingFormControllerProvider(101));
      expect(state, isA<ReadingEditing>());
      final editing = state as ReadingEditing;
      expect(editing.inputText, '135');
      expect(editing.parsedCurrentMeter, 135.0);
      expect(editing.canSave, isTrue);
      expect(editing.errors, isEmpty);
      expect(editing.breakdown, isNotNull);
      expect(editing.breakdown!.unitsUsed, 15.0);
      expect(editing.breakdown!.waterCharge, 80.0);
      expect(editing.breakdown!.reserveFee, 15.0);
      expect(editing.breakdown!.vatAmount, 6.65);
      expect(editing.breakdown!.totalPayable, 101.65);
    });

    test('blocks save when currentMeter < lastMeter with Thai error message',
        () async {
      await _seedReadingTestData(db);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      addTearDown(sub.close);

      final controller = container.read(
        readingFormControllerProvider(101).notifier,
      );
      await controller.load();

      controller.setInputText('110');

      final state =
          container.read(readingFormControllerProvider(101)) as ReadingEditing;
      expect(state.canSave, isFalse);
      expect(state.hasBlockingError, isTrue);
      expect(
        state.errors.any(
          (i) => i.code == ReadingValidationCodes.belowLastMeter,
        ),
        isTrue,
      );
      expect(state.errors.first.message, contains('น้อยกว่าครั้งก่อน'));

      final result = await controller.save(enqueuePrint: true);
      expect(result, isNull);

      final readings = await db.select(db.readings).get();
      final printJobs = await db.select(db.printJobs).get();
      expect(readings, isEmpty);
      expect(printJobs, isEmpty);
    });

    test('emits non-blocking warning when unitsUsed > 100 and allows save',
        () async {
      await _seedReadingTestData(db);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      addTearDown(sub.close);

      final controller = container.read(
        readingFormControllerProvider(101).notifier,
      );
      await controller.load();

      // 250 - 120 = 130 units (> 100)
      controller.setInputText('250');

      final editing =
          container.read(readingFormControllerProvider(101)) as ReadingEditing;
      expect(editing.canSave, isTrue);
      expect(editing.hasBlockingError, isFalse);
      expect(
        editing.warnings.any(
          (i) => i.code == ReadingValidationCodes.highUsage,
        ),
        isTrue,
      );

      final saved = await controller.save(enqueuePrint: false);
      expect(saved, isNotNull);
      expect(
        container.read(readingFormControllerProvider(101)),
        isA<ReadingSaved>(),
      );
    });

    test('emits non-blocking warning for cut/disconnected meter', () async {
      await _seedReadingTestData(db);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        readingFormControllerProvider(102),
        (_, _) {},
      );
      addTearDown(sub.close);

      final controller = container.read(
        readingFormControllerProvider(102).notifier,
      );
      await controller.load();

      controller.setInputText('55');

      final editing =
          container.read(readingFormControllerProvider(102)) as ReadingEditing;
      expect(editing.canSave, isTrue);
      expect(
        editing.warnings.any(
          (i) => i.code == ReadingValidationCodes.meterDisconnected,
        ),
        isTrue,
      );
    });

    test(
        'save(enqueuePrint: true) atomically inserts reading (pending + UUIDv4 + invNo) and queued print_job',
        () async {
      await _seedReadingTestData(db);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      addTearDown(sub.close);

      final controller = container.read(
        readingFormControllerProvider(101).notifier,
      );
      await controller.load();

      controller.setInputText('135');
      final saved = await controller.save(enqueuePrint: true);

      expect(saved, isNotNull);
      expect(_uuidV4Regex.hasMatch(saved!.clientReadingId), isTrue);
      expect(saved.invNo, 'INV-052569-TW-00101');
      expect(saved.printJobId, isNotNull);
      expect(_uuidV4Regex.hasMatch(saved.printJobId!), isTrue);

      final readingRows = await db.select(db.readings).get();
      expect(readingRows, hasLength(1));
      final readingRow = readingRows.single;
      expect(readingRow.clientReadingId, saved.clientReadingId);
      expect(readingRow.meterId, 101);
      expect(readingRow.periodId, 11);
      expect(readingRow.invNo, 'INV-052569-TW-00101');
      expect(readingRow.lastMeter, 120.0);
      expect(readingRow.currentMeter, 135.0);
      expect(readingRow.waterUsed, 15.0);
      expect(readingRow.waterCharge, 80.0);
      expect(readingRow.reserveFee, 15.0);
      expect(readingRow.vatAmount, 6.65);
      expect(readingRow.totalPaid, 101.65);
      expect(readingRow.syncStatus, 'pending');

      final printJobRows = await db.select(db.printJobs).get();
      expect(printJobRows, hasLength(1));
      final job = printJobRows.single;
      expect(job.id, saved.printJobId);
      expect(job.readingId, saved.clientReadingId);
      expect(job.status, 'queued');

      final snapshotMap =
          jsonDecode(job.receiptSnapshotJson) as Map<String, dynamic>;
      expect(snapshotMap['org_name'], 'อบต. ทดสอบ');
      expect(snapshotMap['inv_no'], 'INV-052569-TW-00101');
      expect(snapshotMap['period_name'], '05/2569');
      expect(snapshotMap['meter_number'], 'TW-00101');
      expect(snapshotMap['homeowner_name'], 'สมชาย ใจดี');
      expect(snapshotMap['house_no'], '12/1');
      expect(snapshotMap['last_meter'], 120.0);
      expect(snapshotMap['current_meter'], 135.0);
      expect(snapshotMap['water_used'], 15.0);
      expect(snapshotMap['water_charge'], 80.0);
      expect(snapshotMap['reserve_fee'], 15.0);
      expect(snapshotMap['vat_percent'], 7.0);
      expect(snapshotMap['vat_amount'], 6.65);
      expect(snapshotMap['total_paid'], 101.65);
      expect(snapshotMap['recorded_at'], isA<String>());
    });

    test(
        'save(enqueuePrint: false) inserts reading (pending) and zero print_jobs',
        () async {
      await _seedReadingTestData(db);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      addTearDown(sub.close);

      final controller = container.read(
        readingFormControllerProvider(101).notifier,
      );
      await controller.load();

      controller.setInputText('135');
      final saved = await controller.save(enqueuePrint: false);

      expect(saved, isNotNull);
      expect(saved!.printJobId, isNull);

      final readingRows = await db.select(db.readings).get();
      final printJobRows = await db.select(db.printJobs).get();
      expect(readingRows, hasLength(1));
      expect(readingRows.single.syncStatus, 'pending');
      expect(printJobRows, isEmpty);
    });
  });

  group('ReadingScreen Widget', () {
    testWidgets(
        'keypad input updates live total (101.65) and บันทึก & พิมพ์ opens ReadingSavedSheet',
        (tester) async {
      await _seedReadingTestData(db);

      // Use a realistic tall mobile viewport so keypad + summary are visible
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ReadingScreen(meterId: 101),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('สมชาย ใจดี'), findsOneWidget);
      expect(find.textContaining('บ้านเลขที่ 12/1'), findsOneWidget);

      // Enter 135 via NumericKeypad
      await tester.tap(find.byKey(const ValueKey('keypad_1')));
      await tester.tap(find.byKey(const ValueKey('keypad_3')));
      await tester.tap(find.byKey(const ValueKey('keypad_5')));
      await tester.pumpAndSettle();

      expect(find.text('135'), findsOneWidget);
      expect(find.textContaining('101.65'), findsWidgets);

      // Tap บันทึก & พิมพ์
      await tester.tap(find.text('บันทึก & พิมพ์'));
      await tester.pumpAndSettle();

      // ReadingSavedSheet is shown
      expect(find.byType(ReadingSavedSheet), findsOneWidget);
      expect(find.textContaining('บันทึกแล้ว'), findsOneWidget);
      expect(find.text('ถัดไป'), findsOneWidget);
      expect(find.text('ดูรายการ'), findsOneWidget);

      // Verify DB rows
      final readingRows = await db.select(db.readings).get();
      final printJobRows = await db.select(db.printJobs).get();
      expect(readingRows, hasLength(1));
      expect(printJobRows, hasLength(1));

      await _unmountAndDrain(tester);
    });

    testWidgets(
        'GoRouter navigates from /route to /reading/:meterId when meter tapped',
        (tester) async {
      await _seedReadingTestData(db);

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      container.read(appRouterProvider).go('/route');
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('สมชาย ใจดี'));
      await tester.pumpAndSettle();

      expect(find.byType(ReadingScreen), findsOneWidget);

      await _unmountAndDrain(tester);
    });
  });
}
