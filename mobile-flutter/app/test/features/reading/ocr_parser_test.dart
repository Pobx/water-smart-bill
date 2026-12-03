import 'dart:convert';
import 'dart:typed_data';

import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/printing/printing.dart';
import 'package:app/features/reading/reading.dart';
import 'package:app/features/route_meters/route_meters.dart';
import 'package:app/features/sync/sync.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Future<void> _seedMeterForOcrTest(AppDatabase db) async {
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

Uint8List _createSyntheticPng({int width = 1600, int height = 1200}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y += 8) {
    for (var x = 0; x < width; x += 8) {
      image.setPixelRgb(x, y, (x * 7) % 256, (y * 11) % 256, (x + y) % 256);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _createJpegWithFakeExif({int width = 400, int height = 300}) {
  final image = img.Image(width: width, height: height);
  image.exif.gpsIfd.gpsLatitude = 13.7563;
  image.exif.gpsIfd.gpsLongitude = 100.5018;
  image.exif.imageIfd.make = 'TestCamera';
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

void main() {
  group('MeterOcrParser', () {
    test('extracts best meter reading from noisy OCR text without warning', () {
      final result = MeterOcrParser.parse(
        'SANWA m3\n00135\nSN: 20249988\n1/2"',
        lastMeter: 120.0,
      );

      expect(result.hasReading, isTrue);
      expect(result.digits, '135');
      expect(result.reading, 135.0);
      expect(result.confidence, greaterThanOrEqualTo(0.8));
      expect(result.warning, isNull);
    });

    test('emits Thai warning when parsed reading is < lastMeter', () {
      final result = MeterOcrParser.parse(
        'METER 00110 m3',
        lastMeter: 120.0,
      );

      expect(result.hasReading, isTrue);
      expect(result.digits, '110');
      expect(result.reading, 110.0);
      expect(result.warning, isNotNull);
      expect(result.warning, contains('น้อยกว่าครั้งก่อน'));
    });

    test('emits Thai warning when parsed reading is > lastMeter + 100', () {
      final result = MeterOcrParser.parse(
        'm3 00265',
        lastMeter: 120.0,
      );

      expect(result.hasReading, isTrue);
      expect(result.digits, '265');
      expect(result.reading, 265.0);
      expect(result.warning, isNotNull);
      expect(result.warning, contains('สูงผิดปกติ'));
    });

    test('returns empty result when no digits exist in OCR text', () {
      final result = MeterOcrParser.parse(
        'NO DIGITS HERE',
        lastMeter: 120.0,
      );

      expect(result.hasReading, isFalse);
      expect(result.digits, isEmpty);
      expect(result.reading, isNull);
      expect(result.confidence, 0.0);
    });
  });

  group('MeterPhotoProcessor', () {
    test('rejects %PDF-1.7 and <svg> payloads with FormatException', () {
      final pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.7\n1 0 obj\n'));
      final svgBytes = Uint8List.fromList(
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>'),
      );

      expect(
        () => MeterPhotoProcessor.processImageBytes(pdfBytes),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => MeterPhotoProcessor.processImageBytes(svgBytes),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => MeterPhotoProcessor.processImageBytes(Uint8List(0)),
        throwsA(isA<FormatException>()),
      );
    });

    test('resizes and compresses valid PNG to JPEG <= 500 KB', () {
      final rawPng = _createSyntheticPng(width: 1600, height: 1200);
      final processed = MeterPhotoProcessor.processImageBytes(rawPng);

      // JPEG magic bytes FF D8 FF
      expect(processed.length, lessThanOrEqualTo(500 * 1024));
      expect(processed[0], 0xFF);
      expect(processed[1], 0xD8);
      expect(processed[2], 0xFF);

      final decoded = img.decodeJpg(processed);
      expect(decoded, isNotNull);
      expect(decoded!.width, lessThanOrEqualTo(1280));
      expect(decoded.height, lessThanOrEqualTo(1280));
    });

    test('strips EXIF metadata including GPS from JPEG', () {
      final jpegWithExif = _createJpegWithFakeExif();
      final decodedBefore = img.decodeJpg(jpegWithExif);
      expect(decodedBefore, isNotNull);
      expect(decodedBefore!.exif.isEmpty, isFalse);
      expect(decodedBefore.exif.gpsIfd.isEmpty, isFalse);
      expect(
        latin1.decode(jpegWithExif, allowInvalid: true),
        contains('Exif\x00\x00'),
      );

      final processed = MeterPhotoProcessor.processImageBytes(jpegWithExif);
      final decodedAfter = img.decodeJpg(processed);
      expect(decodedAfter, isNotNull);
      expect(decodedAfter!.exif.isEmpty, isTrue);
      expect(decodedAfter.exif.gpsIfd.isEmpty, isTrue);
      expect(decodedAfter.exif.imageIfd.isEmpty, isTrue);
      expect(
        latin1.decode(processed, allowInvalid: true),
        isNot(contains('Exif\x00\x00')),
      );
    });
  });

  group('ReadingFormController.applyOcrCapture (ADR 0003 Assisted Input)', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'pre-fills inputText and photoLocalPath while staying in ReadingEditing (never auto-saves)',
      () async {
        await _seedMeterForOcrTest(db);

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

        const ocrResult = OcrParseResult(
          digits: '135',
          reading: 135.0,
          confidence: 0.92,
        );

        controller.applyOcrCapture(
          photoLocalPath: '/tmp/meter_101.jpg',
          ocr: ocrResult,
        );

        final state = container.read(readingFormControllerProvider(101));
        expect(state, isA<ReadingEditing>());
        final editing = state as ReadingEditing;
        expect(editing.inputText, '135');
        expect(editing.parsedCurrentMeter, 135.0);
        expect(editing.photoLocalPath, '/tmp/meter_101.jpg');
        expect(editing.ocrResult, ocrResult);
        expect(editing.breakdown?.totalPayable, 101.65);

        // Must NOT auto-save to DB
        final readingsBeforeSave = await db.select(db.readings).get();
        expect(readingsBeforeSave, isEmpty);

        // Staff can still edit digits manually while preserving photoLocalPath
        controller.backspace();
        controller.appendKey('6');
        final edited =
            container.read(readingFormControllerProvider(101)) as ReadingEditing;
        expect(edited.inputText, '136');
        expect(edited.photoLocalPath, '/tmp/meter_101.jpg');
      },
    );
  });

  group('MeterCameraScreen Widget', () {
    testWidgets('renders ROI guide overlay and deterministic fallback when no camera', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: MeterCameraScreen(
              lastMeter: 120.0,
              cameraLoader: () async => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('วางหน้าปัดมิเตอร์ให้อยู่ในกรอบ'), findsOneWidget);
      expect(find.byKey(const ValueKey('camera_fallback_view')), findsOneWidget);
      expect(find.text('กลับไปกรอกเลขด้วยมือ'), findsOneWidget);
    });

    testWidgets(
      'ReadingScreen displays OCR camera card and assisted badge after applyOcrCapture',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await _seedMeterForOcrTest(db);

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

        expect(find.text('ถ่ายรูปมิเตอร์ (OCR)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('open_ocr_camera_button')),
          findsOneWidget,
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(ReadingScreen)),
        );
        container
            .read(readingFormControllerProvider(101).notifier)
            .applyOcrCapture(
              photoLocalPath: '/tmp/meter_101.jpg',
              ocr: const OcrParseResult(
                digits: '135',
                reading: 135.0,
                confidence: 0.92,
              ),
            );
        await tester.pumpAndSettle();

        expect(find.text('อ่านจาก OCR · 92% (แก้ไขได้)'), findsOneWidget);
        expect(find.text('135'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets('WaterSmartBillApp 3-tab bottom navigation switches routes', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedMeterForOcrTest(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Default tab: จดมิเตอร์ (/route)
      expect(find.byKey(const ValueKey('app_bottom_nav')), findsOneWidget);
      expect(find.byType(RouteMetersScreen), findsOneWidget);

      // Switch to คิว/ซิงค์ (/sync)
      await tester.tap(find.text('คิว/ซิงค์'));
      await tester.pumpAndSettle();
      expect(find.byType(SyncQueueScreen), findsOneWidget);

      // Switch to ตั้งค่า (/settings/printer)
      await tester.tap(find.text('ตั้งค่า'));
      await tester.pumpAndSettle();
      expect(find.byType(PrinterSettingsScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
