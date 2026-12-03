import 'dart:convert';

import 'package:app/core/db/app_database.dart';
import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:flutter/foundation.dart';

/// Severity of a meter reading validation issue.
enum ReadingValidationSeverity { error, warning }

/// Single validation error or warning produced by [ReadingValidator].
@immutable
class ReadingValidationIssue {
  const ReadingValidationIssue({
    required this.severity,
    required this.code,
    required this.message,
  });

  final ReadingValidationSeverity severity;
  final String code;
  final String message;

  bool get isError => severity == ReadingValidationSeverity.error;
  bool get isWarning => severity == ReadingValidationSeverity.warning;
}

/// Immutable JSON-serializable receipt snapshot persisted alongside a queued
/// `print_jobs` row so thermal printing never needs to re-query mutable state.
@immutable
class ReadingReceiptSnapshot {
  const ReadingReceiptSnapshot({
    required this.orgName,
    required this.invNo,
    required this.periodName,
    required this.meterNumber,
    required this.homeownerName,
    required this.houseNo,
    required this.lastMeter,
    required this.currentMeter,
    required this.waterUsed,
    required this.waterCharge,
    required this.reserveFee,
    required this.vatPercent,
    required this.vatAmount,
    required this.totalPaid,
    required this.recordedAt,
  });

  final String orgName;
  final String invNo;
  final String periodName;
  final String meterNumber;
  final String homeownerName;
  final String houseNo;
  final double lastMeter;
  final double currentMeter;
  final double waterUsed;
  final double waterCharge;
  final double reserveFee;
  final double vatPercent;
  final double vatAmount;
  final double totalPaid;
  final DateTime recordedAt;

  Map<String, dynamic> toJson() => {
        'org_name': orgName,
        'inv_no': invNo,
        'period_name': periodName,
        'meter_number': meterNumber,
        'homeowner_name': homeownerName,
        'house_no': houseNo,
        'last_meter': lastMeter,
        'current_meter': currentMeter,
        'water_used': waterUsed,
        'water_charge': waterCharge,
        'reserve_fee': reserveFee,
        'vat_percent': vatPercent,
        'vat_amount': vatAmount,
        'total_paid': totalPaid,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };

  factory ReadingReceiptSnapshot.fromJson(Map<String, dynamic> json) {
    return ReadingReceiptSnapshot(
      orgName: (json['org_name'] as String?) ?? '',
      invNo: (json['inv_no'] as String?) ?? '',
      periodName: (json['period_name'] as String?) ?? '',
      meterNumber: (json['meter_number'] as String?) ?? '',
      homeownerName: (json['homeowner_name'] as String?) ?? '',
      houseNo: (json['house_no'] as String?) ?? '',
      lastMeter: (json['last_meter'] as num?)?.toDouble() ?? 0.0,
      currentMeter: (json['current_meter'] as num?)?.toDouble() ?? 0.0,
      waterUsed: (json['water_used'] as num?)?.toDouble() ?? 0.0,
      waterCharge: (json['water_charge'] as num?)?.toDouble() ?? 0.0,
      reserveFee: (json['reserve_fee'] as num?)?.toDouble() ?? 0.0,
      vatPercent: (json['vat_percent'] as num?)?.toDouble() ?? 0.0,
      vatAmount: (json['vat_amount'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0.0,
      recordedAt: DateTime.parse(json['recorded_at'] as String),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory ReadingReceiptSnapshot.fromJsonString(String raw) {
    return ReadingReceiptSnapshot.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }
}

/// Loaded offline reference context needed to edit and save a meter reading.
@immutable
class ReadingFormContext {
  const ReadingFormContext({
    required this.meter,
    required this.period,
    required this.orgName,
    required this.effectiveLastMeter,
    required this.rateConfig,
    required this.rateTiers,
    required this.reserveFee,
    required this.vatPercent,
    required this.rateVersionHash,
  });

  final Meter meter;
  final Period period;
  final String orgName;
  final double effectiveLastMeter;
  final RateConfig? rateConfig;
  final List<billing.RateTier> rateTiers;
  final double reserveFee;
  final double vatPercent;
  final String rateVersionHash;
}

/// Sealed state machine for the Meter Reading Entry screen.
sealed class ReadingFormState {
  const ReadingFormState();
}

final class ReadingLoading extends ReadingFormState {
  const ReadingLoading();
}

final class ReadingEditing extends ReadingFormState {
  const ReadingEditing({
    required this.context,
    required this.inputText,
    required this.parsedCurrentMeter,
    required this.breakdown,
    required this.issues,
    this.photoLocalPath,
    this.ocrResult,
  });

  final ReadingFormContext context;
  final String inputText;
  final double? parsedCurrentMeter;
  final billing.WaterBillBreakdown? breakdown;
  final List<ReadingValidationIssue> issues;
  final String? photoLocalPath;
  final OcrParseResult? ocrResult;

  List<ReadingValidationIssue> get errors =>
      issues.where((i) => i.isError).toList(growable: false);

  List<ReadingValidationIssue> get warnings =>
      issues.where((i) => i.isWarning).toList(growable: false);

  bool get hasBlockingError => issues.any((i) => i.isError);

  bool get canSave =>
      !hasBlockingError && parsedCurrentMeter != null && breakdown != null;
}

final class ReadingSaving extends ReadingFormState {
  const ReadingSaving({
    required this.editing,
    required this.enqueuePrint,
  });

  final ReadingEditing editing;
  final bool enqueuePrint;
}

final class ReadingSaved extends ReadingFormState {
  const ReadingSaved({
    required this.clientReadingId,
    required this.invNo,
    required this.context,
    required this.currentMeter,
    required this.breakdown,
    required this.receiptSnapshot,
    this.printJobId,
  });

  final String clientReadingId;
  final String invNo;
  final ReadingFormContext context;
  final double currentMeter;
  final billing.WaterBillBreakdown breakdown;
  final ReadingReceiptSnapshot receiptSnapshot;
  final String? printJobId;
}

final class ReadingFailed extends ReadingFormState {
  const ReadingFailed({
    required this.message,
    this.previousEditing,
  });

  final String message;
  final ReadingEditing? previousEditing;
}
