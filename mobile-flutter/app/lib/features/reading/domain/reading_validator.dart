import 'package:app/core/db/app_database.dart';
import 'package:app/features/reading/domain/reading_form_state.dart';
import 'package:flutter/foundation.dart';

/// Stable validation issue codes emitted by [ReadingValidator].
abstract final class ReadingValidationCodes {
  static const String emptyInput = 'empty_input';
  static const String invalidNumber = 'invalid_number';
  static const String belowLastMeter = 'below_last_meter';
  static const String highUsage = 'high_usage';
  static const String meterDisconnected = 'meter_disconnected';
}

/// Output of [ReadingValidator.validate].
@immutable
class ReadingValidationResult {
  const ReadingValidationResult({
    required this.parsedCurrentMeter,
    required this.issues,
  });

  final double? parsedCurrentMeter;
  final List<ReadingValidationIssue> issues;
}

/// Pure Dart validator for meter reading entries.
abstract final class ReadingValidator {
  static const double highUsageThresholdUnits = 100.0;

  static String formatMeterNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  static ReadingValidationResult validate({
    required String inputText,
    required double lastMeter,
    required Meter meter,
  }) {
    final issues = <ReadingValidationIssue>[];

    if (meter.cutmeter == '1' || meter.status == 'disconnected') {
      issues.add(
        const ReadingValidationIssue(
          severity: ReadingValidationSeverity.warning,
          code: ReadingValidationCodes.meterDisconnected,
          message: 'มิเตอร์นี้มีสถานะถูกตัด/งดจ่ายน้ำ',
        ),
      );
    }

    final trimmed = inputText.trim();
    if (trimmed.isEmpty) {
      issues.add(
        const ReadingValidationIssue(
          severity: ReadingValidationSeverity.error,
          code: ReadingValidationCodes.emptyInput,
          message: 'กรุณากรอกเลขมิเตอร์ปัจจุบัน',
        ),
      );
      return ReadingValidationResult(
        parsedCurrentMeter: null,
        issues: List.unmodifiable(issues),
      );
    }

    final parsed = double.tryParse(trimmed);
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      issues.add(
        const ReadingValidationIssue(
          severity: ReadingValidationSeverity.error,
          code: ReadingValidationCodes.invalidNumber,
          message: 'รูปแบบเลขมิเตอร์ไม่ถูกต้อง',
        ),
      );
      return ReadingValidationResult(
        parsedCurrentMeter: null,
        issues: List.unmodifiable(issues),
      );
    }

    if (parsed < lastMeter) {
      issues.add(
        ReadingValidationIssue(
          severity: ReadingValidationSeverity.error,
          code: ReadingValidationCodes.belowLastMeter,
          message:
              'เลขมิเตอร์ปัจจุบันน้อยกว่าครั้งก่อน (${formatMeterNumber(lastMeter)})',
        ),
      );
      return ReadingValidationResult(
        parsedCurrentMeter: parsed,
        issues: List.unmodifiable(issues),
      );
    }

    final unitsUsed = parsed - lastMeter;
    if (unitsUsed > highUsageThresholdUnits) {
      issues.add(
        ReadingValidationIssue(
          severity: ReadingValidationSeverity.warning,
          code: ReadingValidationCodes.highUsage,
          message:
              'ใช้น้ำสูงผิดปกติ (${formatMeterNumber(unitsUsed)} หน่วย) กรุณาตรวจสอบเลขมิเตอร์อีกครั้ง',
        ),
      );
    }

    return ReadingValidationResult(
      parsedCurrentMeter: parsed,
      issues: List.unmodifiable(issues),
    );
  }
}
