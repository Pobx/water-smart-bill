import 'dart:convert';
import 'dart:typed_data';

/// Transport mechanism for a Bluetooth thermal printer.
enum TransportKind {
  spp,
  ble;

  static TransportKind fromWire(String value) {
    return switch (value.toLowerCase()) {
      'ble' => TransportKind.ble,
      _ => TransportKind.spp,
    };
  }
}

/// Strategy for rendering Thai text on ESC/POS thermal printers.
enum RendererMode {
  auto,
  text,
  raster;

  static RendererMode fromWire(String value) {
    return switch (value.toLowerCase()) {
      'text' => RendererMode.text,
      'raster' => RendererMode.raster,
      _ => RendererMode.auto,
    };
  }
}

/// Supported thermal receipt paper roll widths and their horizontal dot widths.
enum PaperWidthMm {
  mm58(58, 384, 32),
  mm80(80, 576, 48);

  const PaperWidthMm(this.mm, this.dotWidth, this.charsPerLine);

  final int mm;
  final int dotWidth;
  final int charsPerLine;

  int get rasterWidthBytes => dotWidth ~/ 8;

  static PaperWidthMm fromMm(int mm) {
    return mm >= 80 ? PaperWidthMm.mm80 : PaperWidthMm.mm58;
  }
}

/// Persistent connection lifecycle state for a [PrinterTransport].
enum PrinterConnectionState {
  disconnected,
  connecting,
  ready,
  error,
}

/// Discovered or paired Bluetooth thermal printer device.
class PrinterDevice {
  const PrinterDevice({
    required this.id,
    required this.name,
    required this.transport,
    String? address,
    this.rssi,
  }) : address = address ?? id;

  final String id;
  final String name;
  final TransportKind transport;
  final String address;
  final int? rssi;

  @override
  bool operator ==(Object other) {
    return other is PrinterDevice &&
        other.id == id &&
        other.name == name &&
        other.transport == transport &&
        other.address == address &&
        other.rssi == rssi;
  }

  @override
  int get hashCode => Object.hash(id, name, transport, address, rssi);
}

/// Saved per-device printer configuration and capabilities.
class PrinterProfile {
  const PrinterProfile({
    required this.deviceId,
    required this.name,
    required this.transport,
    this.paperWidth = PaperWidthMm.mm58,
    this.rendererMode = RendererMode.auto,
    this.codePage = 26,
    this.bleMtu,
    this.chunkDelayMs,
    this.lastTestMs,
  });

  final String deviceId;
  final String name;
  final TransportKind transport;
  final PaperWidthMm paperWidth;
  final RendererMode rendererMode;

  /// ESC/POS `ESC t <n>` Thai code page number (e.g. 26 for TIS-620/CP874).
  /// When `null`, [RendererMode.auto] falls back to raster mode.
  final int? codePage;
  final int? bleMtu;
  final int? chunkDelayMs;
  final int? lastTestMs;

  PrinterProfile copyWith({
    String? deviceId,
    String? name,
    TransportKind? transport,
    PaperWidthMm? paperWidth,
    RendererMode? rendererMode,
    int? codePage,
    bool clearCodePage = false,
    int? bleMtu,
    int? chunkDelayMs,
    int? lastTestMs,
  }) {
    return PrinterProfile(
      deviceId: deviceId ?? this.deviceId,
      name: name ?? this.name,
      transport: transport ?? this.transport,
      paperWidth: paperWidth ?? this.paperWidth,
      rendererMode: rendererMode ?? this.rendererMode,
      codePage: clearCodePage ? null : (codePage ?? this.codePage),
      bleMtu: bleMtu ?? this.bleMtu,
      chunkDelayMs: chunkDelayMs ?? this.chunkDelayMs,
      lastTestMs: lastTestMs ?? this.lastTestMs,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PrinterProfile &&
        other.deviceId == deviceId &&
        other.name == name &&
        other.transport == transport &&
        other.paperWidth == paperWidth &&
        other.rendererMode == rendererMode &&
        other.codePage == codePage &&
        other.bleMtu == bleMtu &&
        other.chunkDelayMs == chunkDelayMs &&
        other.lastTestMs == lastTestMs;
  }

  @override
  int get hashCode => Object.hash(
        deviceId,
        name,
        transport,
        paperWidth,
        rendererMode,
        codePage,
        bleMtu,
        chunkDelayMs,
        lastTestMs,
      );
}

/// Previous unpaid invoice line rendered under "รายการค้างชำระเดิม" on receipts.
class ReceiptArrearLine {
  const ReceiptArrearLine({
    required this.periodLabel,
    required this.amount,
  });

  final String periodLabel;
  final double amount;

  Map<String, dynamic> toJson() => {
        'period_label': periodLabel,
        'amount': amount,
      };

  factory ReceiptArrearLine.fromJson(Map<String, dynamic> json) {
    return ReceiptArrearLine(
      periodLabel: json['period_label'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Immutable receipt data snapshot used for both initial printing and reprints.
class ReceiptSnapshot {
  const ReceiptSnapshot({
    required this.readingId,
    required this.orgName,
    this.orgDeptName = '',
    this.orgAddress = '',
    this.orgPhone = '',
    this.orgLogoBytes,
    required this.invoiceNo,
    required this.periodName,
    required this.homeownerName,
    this.customerCode = '',
    required this.houseNo,
    required this.meterNumber,
    required this.lastMeter,
    required this.currentMeter,
    required this.waterUsed,
    required this.waterCharge,
    required this.reserveFee,
    required this.vatAmount,
    required this.totalPaid,
    required this.recordedAt,
    this.dueDate,
    this.arrears = const [],
    this.qrPayload,
    this.recordedBy = '',
    this.liffUrl,
    this.isCopy = false,
    this.extraLines = const [],
  });

  final String readingId;
  final String orgName;
  final String orgDeptName;
  final String orgAddress;
  final String orgPhone;
  final Uint8List? orgLogoBytes;
  final String invoiceNo;
  final String periodName;
  final String homeownerName;
  final String customerCode;
  final String houseNo;
  final String meterNumber;
  final double lastMeter;
  final double currentMeter;
  final double waterUsed;
  final double waterCharge;
  final double reserveFee;
  final double vatAmount;
  final double totalPaid;
  final DateTime recordedAt;
  final DateTime? dueDate;
  final List<ReceiptArrearLine> arrears;
  final String? qrPayload;
  final String recordedBy;
  final String? liffUrl;
  final bool isCopy;
  final List<String> extraLines;

  double get arrearsTotal =>
      arrears.fold<double>(0.0, (sum, item) => sum + item.amount);

  double get grandTotal => totalPaid + arrearsTotal;

  ReceiptSnapshot copyWith({
    String? readingId,
    String? orgName,
    String? orgDeptName,
    String? orgAddress,
    String? orgPhone,
    Uint8List? orgLogoBytes,
    String? invoiceNo,
    String? periodName,
    String? homeownerName,
    String? customerCode,
    String? houseNo,
    String? meterNumber,
    double? lastMeter,
    double? currentMeter,
    double? waterUsed,
    double? waterCharge,
    double? reserveFee,
    double? vatAmount,
    double? totalPaid,
    DateTime? recordedAt,
    DateTime? dueDate,
    List<ReceiptArrearLine>? arrears,
    String? qrPayload,
    String? recordedBy,
    String? liffUrl,
    bool? isCopy,
    List<String>? extraLines,
  }) {
    return ReceiptSnapshot(
      readingId: readingId ?? this.readingId,
      orgName: orgName ?? this.orgName,
      orgDeptName: orgDeptName ?? this.orgDeptName,
      orgAddress: orgAddress ?? this.orgAddress,
      orgPhone: orgPhone ?? this.orgPhone,
      orgLogoBytes: orgLogoBytes ?? this.orgLogoBytes,
      invoiceNo: invoiceNo ?? this.invoiceNo,
      periodName: periodName ?? this.periodName,
      homeownerName: homeownerName ?? this.homeownerName,
      customerCode: customerCode ?? this.customerCode,
      houseNo: houseNo ?? this.houseNo,
      meterNumber: meterNumber ?? this.meterNumber,
      lastMeter: lastMeter ?? this.lastMeter,
      currentMeter: currentMeter ?? this.currentMeter,
      waterUsed: waterUsed ?? this.waterUsed,
      waterCharge: waterCharge ?? this.waterCharge,
      reserveFee: reserveFee ?? this.reserveFee,
      vatAmount: vatAmount ?? this.vatAmount,
      totalPaid: totalPaid ?? this.totalPaid,
      recordedAt: recordedAt ?? this.recordedAt,
      dueDate: dueDate ?? this.dueDate,
      arrears: arrears ?? this.arrears,
      qrPayload: qrPayload ?? this.qrPayload,
      recordedBy: recordedBy ?? this.recordedBy,
      liffUrl: liffUrl ?? this.liffUrl,
      isCopy: isCopy ?? this.isCopy,
      extraLines: extraLines ?? this.extraLines,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'reading_id': readingId,
      'org_name': orgName,
      'org_dept_name': orgDeptName,
      'org_address': orgAddress,
      'org_phone': orgPhone,
      if (orgLogoBytes != null) 'org_logo_base64': base64Encode(orgLogoBytes!),
      'invoice_no': invoiceNo,
      'period_name': periodName,
      'homeowner_name': homeownerName,
      'customer_code': customerCode,
      'house_no': houseNo,
      'meter_number': meterNumber,
      'last_meter': lastMeter,
      'current_meter': currentMeter,
      'water_used': waterUsed,
      'water_charge': waterCharge,
      'reserve_fee': reserveFee,
      'vat_amount': vatAmount,
      'total_paid': totalPaid,
      'recorded_at': recordedAt.toUtc().toIso8601String(),
      if (dueDate != null) 'due_date': dueDate!.toUtc().toIso8601String(),
      'arrears': arrears.map((e) => e.toJson()).toList(growable: false),
      'qr_payload': qrPayload,
      'recorded_by': recordedBy,
      'liff_url': liffUrl,
      'is_copy': isCopy,
      'extra_lines': extraLines,
    };
  }

  factory ReceiptSnapshot.fromJson(Map<String, dynamic> json) {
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
            .map(ReceiptArrearLine.fromJson)
            .toList(growable: false) ??
        const <ReceiptArrearLine>[];

    return ReceiptSnapshot(
      readingId: json['reading_id'] as String? ?? '',
      orgName: json['org_name'] as String? ?? '',
      orgDeptName: json['org_dept_name'] as String? ?? '',
      orgAddress: json['org_address'] as String? ?? '',
      orgPhone: json['org_phone'] as String? ?? '',
      orgLogoBytes: decodedLogo,
      invoiceNo: json['invoice_no'] as String? ?? '',
      periodName: json['period_name'] as String? ?? '',
      homeownerName: json['homeowner_name'] as String? ?? '',
      customerCode: json['customer_code'] as String? ?? '',
      houseNo: json['house_no'] as String? ?? '',
      meterNumber: json['meter_number'] as String? ?? '',
      lastMeter: (json['last_meter'] as num?)?.toDouble() ?? 0.0,
      currentMeter: (json['current_meter'] as num?)?.toDouble() ?? 0.0,
      waterUsed: (json['water_used'] as num?)?.toDouble() ?? 0.0,
      waterCharge: (json['water_charge'] as num?)?.toDouble() ?? 0.0,
      reserveFee: (json['reserve_fee'] as num?)?.toDouble() ?? 0.0,
      vatAmount: (json['vat_amount'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0.0,
      recordedAt: DateTime.tryParse(json['recorded_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      dueDate: parsedDueDate,
      arrears: parsedArrears,
      qrPayload: json['qr_payload'] as String?,
      recordedBy: json['recorded_by'] as String? ?? '',
      liffUrl: json['liff_url'] as String?,
      isCopy: json['is_copy'] as bool? ?? false,
      extraLines: (json['extra_lines'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
    );
  }
}

/// Lifecycle state of an asynchronous print job.
enum PrintJobStatus {
  queued,
  rendering,
  sending,
  done,
  failed,
  needsAttention,
}

/// Immutable record tracking a single queued or completed print job.
class PrintJobRecord {
  const PrintJobRecord({
    required this.id,
    required this.receipt,
    required this.status,
    required this.attempts,
    required this.createdAt,
    required this.updatedAt,
    this.lastError,
  });

  final String id;
  final ReceiptSnapshot receipt;
  final PrintJobStatus status;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;

  PrintJobRecord copyWith({
    PrintJobStatus? status,
    int? attempts,
    String? lastError,
    bool clearLastError = false,
    DateTime? updatedAt,
  }) {
    return PrintJobRecord(
      id: id,
      receipt: receipt,
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
