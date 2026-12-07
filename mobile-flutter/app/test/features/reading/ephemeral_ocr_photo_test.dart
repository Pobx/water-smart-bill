import 'dart:io';

import 'package:app/features/reading/data/mlkit_ocr_service.dart';
import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:app/features/reading/presentation/meter_camera_screen.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

class _FakeOcrService implements MeterOcrService {
  _FakeOcrService({this.result, this.shouldThrow = false});

  final OcrParseResult? result;
  final bool shouldThrow;

  @override
  Future<OcrParseResult> recognizeFromFile(
    String imagePath, {
    required double lastMeter,
  }) async {
    if (shouldThrow) {
      throw StateError('Simulated ML Kit failure');
    }
    return result ??
        const OcrParseResult(digits: '', reading: null, confidence: 0);
  }

  @override
  Future<void> dispose() async {}
}

File _createTempPng(Directory dir, String name) {
  final image = img.Image(width: 64, height: 64);
  final file = File(p.join(dir.path, name));
  file.writeAsBytesSync(img.encodePng(image));
  return file;
}

void main() {
  group('runEphemeralOcrAndDelete', () {
    test('deletes both raw and processed files immediately when OCR succeeds',
        () async {
      final dir = await Directory.systemTemp.createTemp('wsb_ocr_ok_');
      addTearDown(() => dir.delete(recursive: true));

      final raw = _createTempPng(dir, 'raw_capture.png');
      final tempOut = p.join(dir.path, 'processed_ocr.jpg');

      final res = await runEphemeralOcrAndDelete(
        rawPhotoPath: raw.path,
        tempProcessedPath: tempOut,
        lastMeter: 100,
        ocrService: _FakeOcrService(
          result: const OcrParseResult(
            digits: '00125',
            reading: 125,
            confidence: 0.94,
          ),
        ),
      );

      expect(res?.reading, 125);
      expect(await raw.exists(), isFalse);
      expect(await File(tempOut).exists(), isFalse);
    });

    test('deletes both raw and processed files immediately when OCR fails',
        () async {
      final dir = await Directory.systemTemp.createTemp('wsb_ocr_fail_');
      addTearDown(() => dir.delete(recursive: true));

      final raw = _createTempPng(dir, 'raw_capture_fail.png');
      final tempOut = p.join(dir.path, 'processed_ocr_fail.jpg');

      final res = await runEphemeralOcrAndDelete(
        rawPhotoPath: raw.path,
        tempProcessedPath: tempOut,
        lastMeter: 100,
        ocrService: _FakeOcrService(shouldThrow: true),
      );

      expect(res, isNull);
      expect(await raw.exists(), isFalse);
      expect(await File(tempOut).exists(), isFalse);
    });
  });

  group('MeterCameraScreen lifecycle', () {
    testWidgets(
        're-initializes camera loader on AppLifecycleState.inactive -> resumed without throwing',
        (tester) async {
      var loadCalls = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: MeterCameraScreen(
              lastMeter: 100,
              cameraLoader: () async {
                loadCalls++;
                return const [];
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(loadCalls, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(loadCalls, 2);
    });
  });
}
