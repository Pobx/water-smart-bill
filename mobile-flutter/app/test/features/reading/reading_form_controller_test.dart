import 'dart:convert';

import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/printing/printing.dart';
import 'package:app/features/reading/reading.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thermal_printing/thermal_printing.dart' as tp;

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

    test(
        'recovers smoothly from ReadingFailed(previousEditing) on keypad edit and retries save',
        () async {
      await _seedReadingTestData(db);

      final failOnceRepo = _FailOnceReadingRepository(db);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          readingRepositoryProvider.overrideWithValue(failOnceRepo),
        ],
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

      // First save fails -> ReadingFailed with previousEditing preserved
      final firstAttempt = await controller.save(enqueuePrint: false);
      expect(firstAttempt, isNull);
      final failedState = container.read(readingFormControllerProvider(101));
      expect(failedState, isA<ReadingFailed>());
      expect((failedState as ReadingFailed).previousEditing, isNotNull);

      // Keypad edits should recover cleanly back into ReadingEditing
      controller.backspace();
      controller.appendKey('6');
      final recovered = container.read(readingFormControllerProvider(101));
      expect(recovered, isA<ReadingEditing>());
      expect((recovered as ReadingEditing).inputText, '136');

      // Trigger another failure then retry save() directly from ReadingFailed
      failOnceRepo.failNextSave = true;
      final secondFail = await controller.save(enqueuePrint: false);
      expect(secondFail, isNull);
      expect(
        container.read(readingFormControllerProvider(101)),
        isA<ReadingFailed>(),
      );

      final retrySaved = await controller.save(enqueuePrint: false);
      expect(retrySaved, isNotNull);
      expect(retrySaved!.currentMeter, 136.0);
      expect(
        container.read(readingFormControllerProvider(101)),
        isA<ReadingSaved>(),
      );
    });
  });

  group('ReadingRepository overwrite protection', () {
    test('rejects overwriting an already-synced reading (synced & synced_with_diff)',
        () async {
      await _seedReadingTestData(db);
      final repo = ReadingRepository(db);
      final ctx101 = await repo.loadContext(101);
      final ctx102 = await repo.loadContext(102);

      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'synced-101-id',
              meterId: 101,
              periodId: 11,
              invNo: const Value('INV-052569-TW-00101'),
              lastMeter: 120.0,
              currentMeter: 130.0,
              waterUsed: 10.0,
              waterCharge: 50.0,
              reserveFee: 15.0,
              vatAmount: 4.55,
              totalPaid: 69.55,
              recordedAt: DateTime.utc(2026, 5, 2, 9, 0),
              syncStatus: const Value('synced'),
              serverInvoiceId: const Value(999),
              printedCount: const Value(1),
            ),
          );

      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'synced-diff-102-id',
              meterId: 102,
              periodId: 11,
              invNo: const Value('INV-052569-TW-00102'),
              lastMeter: 50.0,
              currentMeter: 60.0,
              waterUsed: 10.0,
              waterCharge: 50.0,
              reserveFee: 15.0,
              vatAmount: 4.55,
              totalPaid: 69.55,
              recordedAt: DateTime.utc(2026, 5, 2, 9, 5),
              syncStatus: const Value('synced_with_diff'),
              serverInvoiceId: const Value(1000),
              printedCount: const Value(2),
            ),
          );

      const breakdown = billing.WaterBillBreakdown(
        unitsUsed: 15.0,
        waterCharge: 80.0,
        reserveFee: 15.0,
        vatAmount: 6.65,
        totalPayable: 101.65,
      );

      await expectLater(
        () => repo.saveReading(
          context: ctx101,
          currentMeter: 135.0,
          breakdown: breakdown,
          enqueuePrint: true,
        ),
        throwsStateError,
      );

      await expectLater(
        () => repo.saveReading(
          context: ctx102,
          currentMeter: 65.0,
          breakdown: breakdown,
          enqueuePrint: false,
        ),
        throwsStateError,
      );

      // Verify original synced rows remain completely intact and no print_jobs added
      final row101 = await (db.select(db.readings)
            ..where((r) => r.meterId.equals(101)))
          .getSingle();
      expect(row101.clientReadingId, 'synced-101-id');
      expect(row101.syncStatus, 'synced');
      expect(row101.serverInvoiceId, 999);
      expect(row101.printedCount, 1);

      final jobs = await db.select(db.printJobs).get();
      expect(jobs, isEmpty);
    });

    test(
        'updates existing pending reading in place preserving clientReadingId and printedCount without orphaning print_jobs',
        () async {
      await _seedReadingTestData(db);
      final repo = ReadingRepository(db);
      final ctx = await repo.loadContext(101);

      const firstBreakdown = billing.WaterBillBreakdown(
        unitsUsed: 15.0,
        waterCharge: 80.0,
        reserveFee: 15.0,
        vatAmount: 6.65,
        totalPayable: 101.65,
      );

      final first = await repo.saveReading(
        context: ctx,
        currentMeter: 135.0,
        breakdown: firstBreakdown,
        enqueuePrint: true,
      );

      // Simulate printedCount = 2 after thermal prints
      await (db.update(db.readings)
            ..where((r) => r.clientReadingId.equals(first.clientReadingId)))
          .write(const ReadingsCompanion(printedCount: Value(2)));

      const secondBreakdown = billing.WaterBillBreakdown(
        unitsUsed: 20.0,
        waterCharge: 110.0,
        reserveFee: 15.0,
        vatAmount: 8.75,
        totalPayable: 133.75,
      );

      final second = await repo.saveReading(
        context: ctx,
        currentMeter: 140.0,
        breakdown: secondBreakdown,
        enqueuePrint: true,
      );

      // Preserves existing clientReadingId & printedCount
      expect(second.clientReadingId, first.clientReadingId);

      final readingRows = await db.select(db.readings).get();
      expect(readingRows, hasLength(1));
      expect(readingRows.single.clientReadingId, first.clientReadingId);
      expect(readingRows.single.currentMeter, 140.0);
      expect(readingRows.single.totalPaid, 133.75);
      expect(readingRows.single.printedCount, 2);
      expect(readingRows.single.syncStatus, 'pending');

      // All print_jobs still point to the preserved clientReadingId (no orphans)
      final jobRows = await db.select(db.printJobs).get();
      expect(jobRows, hasLength(2));
      for (final job in jobRows) {
        expect(job.readingId, first.clientReadingId);
      }
    });

    test(
        're-opening a local pending reading keeps original baseline, allows downward typo fix, and computes accurate waterUsed',
        () async {
      await _seedReadingTestData(db);
      final repo = ReadingRepository(db);
      final initialCtx = await repo.loadContext(101);
      expect(initialCtx.effectiveLastMeter, 120.0);

      // Save an over-typed pending reading: 135 over baseline 120
      await repo.saveReading(
        context: initialCtx,
        currentMeter: 135.0,
        breakdown: const billing.WaterBillBreakdown(
          unitsUsed: 15.0,
          waterCharge: 80.0,
          reserveFee: 15.0,
          vatAmount: 6.65,
          totalPayable: 101.65,
        ),
        enqueuePrint: false,
      );

      // Re-open meter 101 in the same period: baseline must still be 120.0, NOT 135.0
      final reopenedCtx = await repo.loadContext(101);
      expect(reopenedCtx.effectiveLastMeter, 120.0);

      // Lower the typo from 135 -> 130 (waterUsed = 10, not blocked!)
      await repo.saveReading(
        context: reopenedCtx,
        currentMeter: 130.0,
        breakdown: const billing.WaterBillBreakdown(
          unitsUsed: 10.0,
          waterCharge: 50.0,
          reserveFee: 15.0,
          vatAmount: 4.55,
          totalPayable: 69.55,
        ),
        enqueuePrint: false,
      );

      final rowAfterDownward = await (db.select(db.readings)
            ..where((r) => r.meterId.equals(101)))
          .getSingle();
      expect(rowAfterDownward.lastMeter, 120.0);
      expect(rowAfterDownward.currentMeter, 130.0);
      expect(rowAfterDownward.waterUsed, 10.0);

      // Re-open again and raise to 140 -> lastMeter remains 120.0, waterUsed = 20.0
      final reopenedAgain = await repo.loadContext(101);
      expect(reopenedAgain.effectiveLastMeter, 120.0);
      await repo.saveReading(
        context: reopenedAgain,
        currentMeter: 140.0,
        breakdown: const billing.WaterBillBreakdown(
          unitsUsed: 20.0,
          waterCharge: 110.0,
          reserveFee: 15.0,
          vatAmount: 8.75,
          totalPayable: 133.75,
        ),
        enqueuePrint: false,
      );

      final rowAfterUpward = await (db.select(db.readings)
            ..where((r) => r.meterId.equals(101)))
          .getSingle();
      expect(rowAfterUpward.lastMeter, 120.0);
      expect(rowAfterUpward.currentMeter, 140.0);
      expect(rowAfterUpward.waterUsed, 20.0);
    });

    test('ReadingReceiptSnapshot.fromJson guards null and malformed recorded_at',
        () {
      final fromNull = ReadingReceiptSnapshot.fromJson(const {
        'org_name': 'อบต. ทดสอบ',
        'inv_no': 'INV-1',
        'recorded_at': null,
      });
      expect(
        fromNull.recordedAt,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

      final fromBad = ReadingReceiptSnapshot.fromJson(const {
        'org_name': 'อบต. ทดสอบ',
        'inv_no': 'INV-2',
        'recorded_at': 'not-a-date',
      });
      expect(
        fromBad.recordedAt,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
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

      // Tap บันทึก & พิมพ์ -> Confirmation dialog appears first
      await tester.tap(find.text('บันทึก & พิมพ์'));
      await tester.pumpAndSettle();
      expect(find.text('ยืนยันการบันทึกและพิมพ์ใบแจ้งหนี้'), findsOneWidget);

      await tester.tap(find.text('ยืนยันบันทึก'));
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

    testWidgets(
        'ReadingSavedSheet blocks raw Back via PopScope(canPop: false) and invokes safe exit handler',
        (tester) async {
      await _seedReadingTestData(db);
      var exitedToList = false;
      final repo = ReadingRepository(db);
      final ctx = await repo.loadContext(101);
      final savedResult = await repo.saveReading(
        context: ctx,
        currentMeter: 135.0,
        breakdown: const billing.WaterBillBreakdown(
          unitsUsed: 15.0,
          waterCharge: 80.0,
          reserveFee: 15.0,
          vatAmount: 6.65,
          totalPayable: 101.65,
        ),
        enqueuePrint: true,
      );

      final saved = ReadingSaved(
        clientReadingId: savedResult.clientReadingId,
        invNo: savedResult.invNo,
        context: ctx,
        currentMeter: 135.0,
        breakdown: const billing.WaterBillBreakdown(
          unitsUsed: 15.0,
          waterCharge: 80.0,
          reserveFee: 15.0,
          vatAmount: 6.65,
          totalPayable: 101.65,
        ),
        receiptSnapshot: savedResult.receiptSnapshot,
        printJobId: savedResult.printJobId,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ReadingSavedSheet(
              saved: saved,
              onViewList: () => exitedToList = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final popScope = tester.widget<PopScope<Object?>>(
        find.byWidgetPredicate((w) => w is PopScope),
      );
      expect(popScope.canPop, isFalse);
      popScope.onPopInvokedWithResult?.call(false, null);
      expect(exitedToList, isTrue);

      await _unmountAndDrain(tester);
    });
  });

  group('Save & Print end-to-end PrintQueueService wiring', () {
    test(
        'save(enqueuePrint: true) and reprint() enqueue PrintQueueService with full ReceiptSnapshot, update print_jobs to printed, and increment printedCount',
        () async {
      await _seedReadingTestData(db);
      final logoBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      await db.setSyncState(ReceiptSyncStateKeys.orgDeptName, 'กองการประปา');
      await db.setSyncState(
        ReceiptSyncStateKeys.orgLogoBase64,
        base64Encode(logoBytes),
      );
      await db.setSyncState(
        ReceiptSyncStateKeys.qrPaymentMode,
        'promptpay_tag29',
      );
      await db.setSyncState(
        ReceiptSyncStateKeys.qrPromptpayId,
        '0812345678',
      );

      final transport = tp.FakePrinterTransport();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          printerTransportProvider.overrideWithValue(transport),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await transport.dispose();
      });

      final readingSub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      final printerSub = container.listen(
        printerSettingsControllerProvider,
        (_, _) {},
      );
      addTearDown(readingSub.close);
      addTearDown(printerSub.close);

      final readingController = container.read(
        readingFormControllerProvider(101).notifier,
      );
      final printerController = container.read(
        printerSettingsControllerProvider.notifier,
      );
      await readingController.load();
      readingController.setInputText('135');

      final saved = await readingController.save(
        enqueuePrint: true,
        recordedBy: 'จนท. ก้อง',
      );
      expect(saved, isNotNull);
      expect(saved!.printJobId, isNotNull);

      await printerController.queue.waitUntilIdle();
      await printerController.waitForPersistence();

      // Verify PrintQueueService processed the job with full ReceiptSnapshot fields
      expect(printerController.queue.jobs, hasLength(1));
      final firstJob = printerController.queue.jobs.single;
      expect(firstJob.id, saved.printJobId);
      expect(firstJob.status, tp.PrintJobStatus.done);
      expect(firstJob.receipt.orgDeptName, 'กองการประปา');
      expect(firstJob.receipt.orgAddress, '99 หมู่ 1');
      expect(firstJob.receipt.orgPhone, '02-000-0000');
      expect(firstJob.receipt.orgLogoBytes, equals(logoBytes));
      expect(firstJob.receipt.customerCode, 'TW-00101');
      expect(firstJob.receipt.dueDate, DateTime(2026, 5, 31));
      expect(firstJob.receipt.qrPayload, isNotNull);
      expect(firstJob.receipt.qrPayload, contains('A000000677010111'));
      expect(firstJob.receipt.isCopy, isFalse);
      expect(transport.writtenPayloads, hasLength(1));

      // Verify Drift print_jobs updated to 'printed' and readings.printedCount == 1
      final dbJob1 = await (db.select(db.printJobs)
            ..where((p) => p.id.equals(saved.printJobId!)))
          .getSingle();
      expect(dbJob1.status, 'printed');
      expect(dbJob1.attempts, 1);

      final dbReading1 = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals(saved.clientReadingId)))
          .getSingle();
      expect(dbReading1.printedCount, 1);
      expect(dbReading1.lastPrintedAt, isNotNull);

      // Now trigger reprint() -> isCopy: true, printedCount increments to 2
      final reprintJobId = await readingController.reprint();
      expect(reprintJobId, isNotNull);
      await printerController.queue.waitUntilIdle();
      await printerController.waitForPersistence();

      expect(printerController.queue.jobs, hasLength(2));
      final secondJob = printerController.queue.jobs.last;
      expect(secondJob.id, reprintJobId);
      expect(secondJob.status, tp.PrintJobStatus.done);
      expect(secondJob.receipt.isCopy, isTrue);
      expect(secondJob.receipt.qrPayload, firstJob.receipt.qrPayload);
      expect(transport.writtenPayloads, hasLength(2));

      final dbJob2 = await (db.select(db.printJobs)
            ..where((p) => p.id.equals(reprintJobId!)))
          .getSingle();
      expect(dbJob2.status, 'printed');

      final dbReading2 = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals(saved.clientReadingId)))
          .getSingle();
      expect(dbReading2.printedCount, 2);
    });

    test(
        'marks print_jobs row failed and leaves printedCount at 0 when PrintQueueService fails',
        () async {
      await _seedReadingTestData(db);

      final failingTransport = tp.FakePrinterTransport(failNextWrites: 5);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          printerTransportProvider.overrideWithValue(failingTransport),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await failingTransport.dispose();
      });

      final readingSub = container.listen(
        readingFormControllerProvider(101),
        (_, _) {},
      );
      final printerSub = container.listen(
        printerSettingsControllerProvider,
        (_, _) {},
      );
      addTearDown(readingSub.close);
      addTearDown(printerSub.close);

      final readingController = container.read(
        readingFormControllerProvider(101).notifier,
      );
      final printerController = container.read(
        printerSettingsControllerProvider.notifier,
      );
      await readingController.load();
      readingController.setInputText('135');

      final saved = await readingController.save(enqueuePrint: true);
      expect(saved, isNotNull);

      await printerController.queue.waitUntilIdle();
      await printerController.waitForPersistence();

      final dbJob = await (db.select(db.printJobs)
            ..where((p) => p.id.equals(saved!.printJobId!)))
          .getSingle();
      expect(dbJob.status, 'failed');
      expect(dbJob.lastError, isNotNull);

      final dbReading = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals(saved!.clientReadingId)))
          .getSingle();
      expect(dbReading.printedCount, 0);
    });
  });
}

class _FailOnceReadingRepository extends ReadingRepository {
  _FailOnceReadingRepository(super.db);

  bool failNextSave = true;

  @override
  Future<SavedReadingResult> saveReading({
    required ReadingFormContext context,
    required double currentMeter,
    required billing.WaterBillBreakdown breakdown,
    required bool enqueuePrint,
    String recordedBy = '',
    String? photoLocalPath,
    String? ocrText,
    double? ocrConfidence,
  }) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Simulated transient DB error');
    }
    return super.saveReading(
      context: context,
      currentMeter: currentMeter,
      breakdown: breakdown,
      enqueuePrint: enqueuePrint,
      recordedBy: recordedBy,
      photoLocalPath: photoLocalPath,
      ocrText: ocrText,
      ocrConfidence: ocrConfidence,
    );
  }
}
