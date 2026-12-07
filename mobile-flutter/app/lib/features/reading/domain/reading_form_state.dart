import 'dart:convert';

import 'package:app/core/db/app_database.dart';
import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:flutter/foundation.dart';
import 'package:thermal_printing/thermal_printing.dart' as tp;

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
    this.orgDeptName = '',
    this.orgAddress = '',
    this.orgPhone = '',
    this.orgLogoBytes,
    required this.invNo,
    required this.periodName,
    required this.meterNumber,
    required this.homeownerName,
    this.customerCode = '',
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
    this.dueDate,
    this.arrears = const [],
    this.qrPayload,
    this.recordedBy = '',
    this.liffUrl,
    this.isCopy = false,
  });

  final String orgName;
  final String orgDeptName;
  final String orgAddress;
  final String orgPhone;
  final Uint8List? orgLogoBytes;
  final String invNo;
  final String periodName;
  final String meterNumber;
  final String homeownerName;
  final String customerCode;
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
  final DateTime? dueDate;
  final List<tp.ReceiptArrearLine> arrears;
  final String? qrPayload;
  final String recordedBy;
  final String? liffUrl;
  final bool isCopy;

  double get arrearsTotal =>
      arrears.fold<double>(0.0, (sum, item) => sum + item.amount);

  double get grandTotal => totalPaid + arrearsTotal;

  ReadingReceiptSnapshot copyWith({
    bool? isCopy,
  }) {
    return ReadingReceiptSnapshot(
      orgName: orgName,
      orgDeptName: orgDeptName,
      orgAddress: orgAddress,
      orgPhone: orgPhone,
      orgLogoBytes: orgLogoBytes,
      invNo: invNo,
      periodName: periodName,
      meterNumber: meterNumber,
      homeownerName: homeownerName,
      customerCode: customerCode,
      houseNo: houseNo,
      lastMeter: lastMeter,
      currentMeter: currentMeter,
      waterUsed: waterUsed,
      waterCharge: waterCharge,
      reserveFee: reserveFee,
      vatPercent: vatPercent,
      vatAmount: vatAmount,
      totalPaid: totalPaid,
      recordedAt: recordedAt,
      dueDate: dueDate,
      arrears: arrears,
      qrPayload: qrPayload,
      recordedBy: recordedBy,
      liffUrl: liffUrl,
      isCopy: isCopy ?? this.isCopy,
    );
  }

  /// Converts to `thermal_printing`'s [tp.ReceiptSnapshot] with all fields intact.
  tp.ReceiptSnapshot toThermalSnapshot({
    required String readingId,
    bool? isCopy,
  }) {
    return tp.ReceiptSnapshot(
      readingId: readingId,
      orgName: orgName,
      orgDeptName: orgDeptName,
      orgAddress: orgAddress,
      orgPhone: orgPhone,
      orgLogoBytes: orgLogoBytes,
      invoiceNo: invNo,
      periodName: periodName,
      homeownerName: homeownerName,
      customerCode: customerCode,
      houseNo: houseNo,
      meterNumber: meterNumber,
      lastMeter: lastMeter,
      currentMeter: currentMeter,
      waterUsed: waterUsed,
      waterCharge: waterCharge,
      reserveFee: reserveFee,
      vatAmount: vatAmount,
      totalPaid: totalPaid,
      recordedAt: recordedAt,
      dueDate: dueDate,
      arrears: arrears,
      qrPayload: qrPayload,
      recordedBy: recordedBy,
      liffUrl: liffUrl,
      isCopy: isCopy ?? this.isCopy,
    );
  }

  Map<String, dynamic> toJson() => {
        'org_name': orgName,
        'org_dept_name': orgDeptName,
        'org_address': orgAddress,
        'org_phone': orgPhone,
        if (orgLogoBytes != null) 'org_logo_base64': base64Encode(orgLogoBytes!),
        'inv_no': invNo,
        'period_name': periodName,
        'meter_number': meterNumber,
        'homeowner_name': homeownerName,
        'customer_code': customerCode,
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
        if (dueDate != null) 'due_date': dueDate!.toUtc().toIso8601String(),
        'arrears': arrears.map((e) => e.toJson()).toList(growable: false),
        'qr_payload': qrPayload,
        'recorded_by': recordedBy,
        'liff_url': liffUrl,
        'is_copy': isCopy,
      };

  factory ReadingReceiptSnapshot.fromJson(Map<String, dynamic> json) {
    Uint8List? decodedLogo;
    final logoBase64 = json['org_logo_base64'] as String?;
    if (logoBase64 != null && logoBase64.isNotEmpty) {
      try {
        decodedLogo = base64Decode(logoBase64);
      } catch (_) {
        decodedLogo = null;
      }
    }
    final dueDateRaw = json['due_date'] as String?;
    final parsedDueDate =
        dueDateRaw != null ? DateTime.tryParse(dueDateRaw) : null;
    final rawArrears = json['arrears'] as List<dynamic>?;
    final parsedArrears = rawArrears
            ?.whereType<Map<String, dynamic>>()
            .map(tp.ReceiptArrearLine.fromJson)
            .toList(growable: false) ??
        const <tp.ReceiptArrearLine>[];

    return ReadingReceiptSnapshot(
      orgName: (json['org_name'] as String?) ?? '',
      orgDeptName: (json['org_dept_name'] as String?) ?? '',
      orgAddress: (json['org_address'] as String?) ?? '',
      orgPhone: (json['org_phone'] as String?) ?? '',
      orgLogoBytes: decodedLogo,
      invNo: (json['inv_no'] as String?) ?? '',
      periodName: (json['period_name'] as String?) ?? '',
      meterNumber: (json['meter_number'] as String?) ?? '',
      homeownerName: (json['homeowner_name'] as String?) ?? '',
      customerCode: (json['customer_code'] as String?) ?? '',
      houseNo: (json['house_no'] as String?) ?? '',
      lastMeter: (json['last_meter'] as num?)?.toDouble() ?? 0.0,
      currentMeter: (json['current_meter'] as num?)?.toDouble() ?? 0.0,
      waterUsed: (json['water_used'] as num?)?.toDouble() ?? 0.0,
      waterCharge: (json['water_charge'] as num?)?.toDouble() ?? 0.0,
      reserveFee: (json['reserve_fee'] as num?)?.toDouble() ?? 0.0,
      vatPercent: (json['vat_percent'] as num?)?.toDouble() ?? 0.0,
      vatAmount: (json['vat_amount'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0.0,
      recordedAt: DateTime.tryParse(json['recorded_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      dueDate: parsedDueDate,
      arrears: parsedArrears,
      qrPayload: json['qr_payload'] as String?,
      recordedBy: (json['recorded_by'] as String?) ?? '',
      liffUrl: json['liff_url'] as String?,
      isCopy: json['is_copy'] as bool? ?? false,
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
    this.orgDeptName = '',
    this.orgAddress = '',
    this.orgPhone = '',
    this.orgLogoBytes,
    this.orgLiffUrl = '',
    this.customerCode = '',
    this.dueDate,
    this.arrears = const [],
    this.qrPaymentMode = '',
    this.qrBillerId = '',
    this.qrPromptpayId = '',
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
  final String orgDeptName;
  final String orgAddress;
  final String orgPhone;
  final Uint8List? orgLogoBytes;
  final String orgLiffUrl;
  final String customerCode;
  final DateTime? dueDate;
  final List<tp.ReceiptArrearLine> arrears;
  final String qrPaymentMode;
  final String qrBillerId;
  final String qrPromptpayId;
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
