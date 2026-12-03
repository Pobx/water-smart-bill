import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Interface for on-device water meter OCR recognition.
///
/// Decouples ML Kit platform channels from UI/application logic so unit and
/// widget tests can provide deterministic fakes.
abstract interface class MeterOcrService {
  Future<OcrParseResult> recognizeFromFile(
    String imagePath, {
    required double lastMeter,
  });

  Future<void> dispose();
}

/// On-device OCR implementation powered by Google ML Kit Text Recognition
/// (`TextRecognitionScript.latin`) paired with [MeterOcrParser].
class MlKitMeterOcrService implements MeterOcrService {
  MlKitMeterOcrService({TextRecognizer? recognizer})
      : _recognizer =
            recognizer ?? TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  @override
  Future<OcrParseResult> recognizeFromFile(
    String imagePath, {
    required double lastMeter,
  }) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizedText = await _recognizer.processImage(inputImage);
    return MeterOcrParser.parse(
      recognizedText.text,
      lastMeter: lastMeter,
    );
  }

  @override
  Future<void> dispose() => _recognizer.close();
}

/// Application-wide [MeterOcrService] provider. Override in tests to avoid
/// native ML Kit platform channel calls.
final meterOcrServiceProvider = Provider<MeterOcrService>((ref) {
  final service = MlKitMeterOcrService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});
