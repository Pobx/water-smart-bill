import 'package:app/features/reading/domain/reading_validator.dart';
import 'package:flutter/foundation.dart';

/// Parsed on-device OCR output for a water meter reading.
///
/// Per ADR 0003, OCR is strictly **Assisted Input** only — results pre-fill
/// the editable reading field and never auto-save.
@immutable
class OcrParseResult {
  const OcrParseResult({
    required this.digits,
    required this.reading,
    required this.confidence,
    this.warning,
  });

  /// Cleaned numeric string ready to populate the reading input (e.g. `'135'`).
  final String digits;

  /// Parsed numeric meter reading, or `null` if no valid digits were found.
  final double? reading;

  /// Estimated confidence score in `[0.0, 1.0]`.
  final double confidence;

  /// Optional Thai sanity warning when reading is `< lastMeter` or
  /// `> lastMeter + 100`.
  final String? warning;

  bool get hasReading => reading != null && digits.isNotEmpty;

  int get confidencePercent => (confidence.clamp(0.0, 1.0) * 100).round();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OcrParseResult &&
        other.digits == digits &&
        other.reading == reading &&
        other.confidence == confidence &&
        other.warning == warning;
  }

  @override
  int get hashCode => Object.hash(digits, reading, confidence, warning);
}

/// Pure Dart parser that extracts candidate numeric sequences from noisy ML Kit
/// OCR text, picks the most plausible water meter reading relative to
/// [lastMeter], and emits Thai sanity warnings.
class MeterOcrParser {
  const MeterOcrParser._();

  static const double highUsageThreshold = 100.0;
  static final RegExp _numericCandidateRegex = RegExp(r'\d+(?:\.\d{1,2})?');

  /// Extracts candidate numeric sequences from [rawText] and selects the best
  /// meter reading candidate relative to [lastMeter].
  static OcrParseResult parse(
    String rawText, {
    required double lastMeter,
    double? confidenceOverride,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return const OcrParseResult(
        digits: '',
        reading: null,
        confidence: 0.0,
      );
    }

    final candidates = <_OcrCandidate>[];
    for (final match in _numericCandidateRegex.allMatches(trimmed)) {
      final rawToken = match.group(0)!;
      // Skip 8+ digit serial numbers unless the previous reading itself is huge.
      final integerPart = rawToken.split('.').first;
      if (integerPart.length >= 8 && lastMeter < 1000000) {
        continue;
      }

      // Skip tiny unit markers like `m3` (single digit directly after 'm'/'M')
      // or pipe-size fractions like `1/2"`.
      final start = match.start;
      final end = match.end;
      if (rawToken.length == 1) {
        final prevChar = start > 0 ? trimmed[start - 1] : '';
        final nextChar = end < trimmed.length ? trimmed[end] : '';
        if (prevChar == 'm' ||
            prevChar == 'M' ||
            prevChar == '/' ||
            nextChar == '/') {
          continue;
        }
      }

      final value = double.tryParse(rawToken);
      if (value == null || !value.isFinite) continue;

      candidates.add(
        _OcrCandidate(
          rawToken: rawToken,
          value: value,
          hasLeadingZero:
              integerPart.length > 1 && integerPart.startsWith('0'),
        ),
      );
    }

    if (candidates.isEmpty) {
      return const OcrParseResult(
        digits: '',
        reading: null,
        confidence: 0.0,
      );
    }

    final best = _pickBestCandidate(candidates, lastMeter: lastMeter);
    final normalizedDigits = _normalizeDigits(best.value);

    String? warning;
    var heuristicConfidence = 0.90;

    if (best.value < lastMeter) {
      warning =
          'เลขที่อ่านได้น้อยกว่าครั้งก่อน (${ReadingValidator.formatMeterNumber(lastMeter)}) กรุณาตรวจสอบและแก้ไข';
      heuristicConfidence = 0.60;
    } else if (best.value > lastMeter + highUsageThreshold) {
      final delta = ReadingValidator.formatMeterNumber(best.value - lastMeter);
      warning =
          'ใช้น้ำสูงผิดปกติ (+$delta หน่วย) กรุณาตรวจสอบก่อนบันทึก';
      heuristicConfidence = 0.65;
    } else if (best.hasLeadingZero) {
      heuristicConfidence = 0.94;
    }

    final confidence =
        (confidenceOverride ?? heuristicConfidence).clamp(0.0, 1.0);

    return OcrParseResult(
      digits: normalizedDigits,
      reading: best.value,
      confidence: confidence,
      warning: warning,
    );
  }

  static _OcrCandidate _pickBestCandidate(
    List<_OcrCandidate> candidates, {
    required double lastMeter,
  }) {
    // Tier 1: Plausible normal consumption range [lastMeter, lastMeter + 100]
    final normalRange = candidates
        .where(
          (c) => c.value >= lastMeter && c.value <= lastMeter + highUsageThreshold,
        )
        .toList();
    if (normalRange.isNotEmpty) {
      normalRange.sort((a, b) {
        if (a.hasLeadingZero != b.hasLeadingZero) {
          return a.hasLeadingZero ? -1 : 1;
        }
        return (a.value - lastMeter).compareTo(b.value - lastMeter);
      });
      return normalRange.first;
    }

    // Tier 2: Above lastMeter (high usage, closest to lastMeter)
    final aboveLast = candidates.where((c) => c.value >= lastMeter).toList();
    if (aboveLast.isNotEmpty) {
      aboveLast.sort(
        (a, b) => (a.value - lastMeter).compareTo(b.value - lastMeter),
      );
      return aboveLast.first;
    }

    // Tier 3: Fallback — closest value below lastMeter
    final belowLast = List<_OcrCandidate>.of(candidates);
    belowLast.sort((a, b) {
      if (a.hasLeadingZero != b.hasLeadingZero) {
        return a.hasLeadingZero ? -1 : 1;
      }
      return (lastMeter - a.value).compareTo(lastMeter - b.value);
    });
    return belowLast.first;
  }

  static String _normalizeDigits(double value) {
    return ReadingValidator.formatMeterNumber(value);
  }
}

class _OcrCandidate {
  const _OcrCandidate({
    required this.rawToken,
    required this.value,
    required this.hasLeadingZero,
  });

  final String rawToken;
  final double value;
  final bool hasLeadingZero;
}
