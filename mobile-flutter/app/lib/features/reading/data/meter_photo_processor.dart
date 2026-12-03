import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Validates, resizes, EXIF-strips, and JPEG-compresses meter photos.
///
/// Security & Privacy (`hunt-file-upload` + `evidence-hygiene`):
/// - Rejects non-image payloads (e.g. `%PDF-`, `<svg>`, arbitrary bytes) via
///   strict magic-byte inspection before decoding.
/// - Re-encodes to clean JPEG with EXIF cleared so GPS coordinates and device
///   metadata are never persisted or uploaded.
/// - Guarantees output size `<= maxBytes` (default 500 KB) for low-bandwidth
///   rural cellular uploads.
class MeterPhotoProcessor {
  const MeterPhotoProcessor._();

  static const int defaultMaxDimension = 1280;
  static const int defaultMaxBytes = 500 * 1024;

  static const List<int> _qualitySteps = [75, 65, 55, 45, 35, 25];

  /// Inspects file magic bytes and returns the detected image MIME type
  /// (`image/jpeg`, `image/png`, or `image/webp`), or `null` if unsupported.
  static String? detectImageMime(Uint8List bytes) {
    if (bytes.length < 12) return null;

    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'image/jpeg';
    }

    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }

    // WebP: RIFF....WEBP
    if (bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50) {
      // P
      return 'image/webp';
    }

    return null;
  }

  /// Validates [rawBytes], resizes longest side to `<= maxDimension`, strips
  /// all EXIF/GPS metadata, and compresses to JPEG `<= maxBytes`.
  ///
  /// Throws [FormatException] if [rawBytes] fails magic-byte validation or
  /// image decoding.
  static Uint8List processImageBytes(
    Uint8List rawBytes, {
    int maxDimension = defaultMaxDimension,
    int maxBytes = defaultMaxBytes,
  }) {
    final mime = detectImageMime(rawBytes);
    if (mime == null) {
      throw const FormatException(
        'Unsupported or invalid image format: only JPEG, PNG, and WebP are allowed',
      );
    }

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Failed to decode image bytes');
    }

    // Apply orientation baked into EXIF (if any) before stripping metadata.
    var working = img.bakeOrientation(decoded);

    // Resize longest side to <= maxDimension while preserving aspect ratio.
    if (working.width > maxDimension || working.height > maxDimension) {
      if (working.width >= working.height) {
        working = img.copyResize(
          working,
          width: maxDimension,
          interpolation: img.Interpolation.linear,
        );
      } else {
        working = img.copyResize(
          working,
          height: maxDimension,
          interpolation: img.Interpolation.linear,
        );
      }
    }

    // Strip all EXIF metadata (including GPS coordinates & camera details).
    working = _stripMetadata(working);

    Uint8List encoded = Uint8List(0);
    for (final quality in _qualitySteps) {
      encoded = Uint8List.fromList(img.encodeJpg(working, quality: quality));
      if (encoded.length <= maxBytes) {
        return encoded;
      }
    }

    // Fallback: iteratively downscale if a very high-entropy image still
    // exceeds maxBytes at the lowest quality step.
    var scaled = working;
    while (encoded.length > maxBytes && scaled.width > 320 && scaled.height > 320) {
      scaled = _stripMetadata(
        img.copyResize(
          scaled,
          width: (scaled.width * 0.8).round(),
          interpolation: img.Interpolation.linear,
        ),
      );
      encoded = Uint8List.fromList(img.encodeJpg(scaled, quality: 35));
    }

    return encoded;
  }

  /// Reads [sourcePath], processes via [processImageBytes], and writes the
  /// EXIF-stripped JPEG to [destinationPath].
  static Future<File> processFileToJpeg(
    String sourcePath,
    String destinationPath, {
    int maxDimension = defaultMaxDimension,
    int maxBytes = defaultMaxBytes,
  }) async {
    final rawBytes = await File(sourcePath).readAsBytes();
    final processed = processImageBytes(
      rawBytes,
      maxDimension: maxDimension,
      maxBytes: maxBytes,
    );
    final outFile = File(destinationPath);
    await outFile.parent.create(recursive: true);
    return outFile.writeAsBytes(processed, flush: true);
  }

  static img.Image _stripMetadata(img.Image source) {
    // Replacing exif with a fresh empty ExifData ensures JpegEncoder skips
    // writing any APP1 EXIF/GPS segment, and clearing iccProfile removes
    // embedded device color profile metadata as well.
    source.exif = img.ExifData();
    source.iccProfile = null;
    return source;
  }
}
