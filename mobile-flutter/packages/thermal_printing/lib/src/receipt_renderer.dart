import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';

/// Strategy interface that converts a [ReceiptSnapshot] into ESC/POS byte
/// commands suitable for a given [PrinterProfile].
abstract interface class ReceiptRenderer {
  Future<Uint8List> render(ReceiptSnapshot receipt, PrinterProfile profile);
}

/// ESC/POS text-mode renderer using Thai TIS-620 / Windows-874 (CP874) encoding
/// and native ESC/POS QR (`GS ( k`).
class Cp874TextRenderer implements ReceiptRenderer {
  const Cp874TextRenderer({this.defaultCodePage = 26});

  final int defaultCodePage;

  static const List<int> _escInit = [0x1B, 0x40];
  static const List<int> _alignLeft = [0x1B, 0x61, 0x00];
  static const List<int> _alignCenter = [0x1B, 0x61, 0x01];
  static const List<int> _boldOn = [0x1B, 0x45, 0x01];
  static const List<int> _boldOff = [0x1B, 0x45, 0x00];
  static const List<int> _partialCut = [0x1D, 0x56, 0x42, 0x00];

  /// Encodes a Unicode string containing Thai (`U+0E01..U+0E5B`) and ASCII
  /// characters into TIS-620 / CP874 single-byte values (`0xA1..0xFB`).
  static Uint8List encodeCp874(String text) {
    final out = BytesBuilder(copy: false);
    for (final codeUnit in text.codeUnits) {
      if (codeUnit >= 0x0E01 && codeUnit <= 0x0E5B) {
        out.addByte(codeUnit - 0x0E00 + 0xA0);
      } else if (codeUnit == 0x0A ||
          codeUnit == 0x0D ||
          codeUnit == 0x09 ||
          (codeUnit >= 0x20 && codeUnit <= 0x7E)) {
        out.addByte(codeUnit);
      } else {
        out.addByte(0x3F); // '?'
      }
    }
    return out.toBytes();
  }

  @override
  Future<Uint8List> render(
    ReceiptSnapshot receipt,
    PrinterProfile profile,
  ) async {
    final builder = BytesBuilder(copy: false);
    final divider = '-' * profile.paperWidth.charsPerLine;
    final codePage = profile.codePage ?? defaultCodePage;

    // Initialize printer & select Thai code page
    builder.add(_escInit);
    builder.add([0x1B, 0x74, codePage & 0xFF]);

    void writeLine(String line) {
      builder.add(encodeCp874('$line\n'));
    }

    // Header
    builder.add(_alignCenter);
    if (receipt.isCopy) {
      builder.add(_boldOn);
      writeLine('*** สำเนา ***');
      builder.add(_boldOff);
    }
    builder.add(_boldOn);
    writeLine(receipt.orgName);
    builder.add(_boldOff);
    if (receipt.orgAddress.isNotEmpty) {
      writeLine(receipt.orgAddress);
    }
    if (receipt.orgPhone.isNotEmpty) {
      writeLine('โทร. ${receipt.orgPhone}');
    }
    writeLine('ใบแจ้งค่าน้ำประปา');
    builder.add(_alignLeft);
    writeLine(divider);

    // Metadata
    writeLine('เลขที่: ${receipt.invoiceNo}');
    writeLine('รอบบิล: ${receipt.periodName}');
    writeLine('ผู้ใช้น้ำ: ${receipt.homeownerName}');
    writeLine('บ้านเลขที่: ${receipt.houseNo}  มิเตอร์: ${receipt.meterNumber}');
    writeLine(divider);

    // Readings & charges
    writeLine(
      'มิเตอร์เดิม: ${receipt.lastMeter.toStringAsFixed(0)}  '
      'ปัจจุบัน: ${receipt.currentMeter.toStringAsFixed(0)}',
    );
    writeLine('ใช้น้ำ: ${receipt.waterUsed.toStringAsFixed(0)} หน่วย');
    writeLine('ค่าน้ำ: ${receipt.waterCharge.toStringAsFixed(2)} บาท');
    writeLine('ค่ารักษามิเตอร์: ${receipt.reserveFee.toStringAsFixed(2)} บาท');
    if (receipt.vatAmount > 0) {
      writeLine('ภาษีมูลค่าเพิ่ม: ${receipt.vatAmount.toStringAsFixed(2)} บาท');
    }
    writeLine(divider);
    builder.add(_boldOn);
    writeLine('รวมทั้งสิ้น: ${receipt.totalPaid.toStringAsFixed(2)} บาท');
    builder.add(_boldOff);

    for (final extra in receipt.extraLines) {
      writeLine(extra);
    }

    if (receipt.recordedBy.isNotEmpty) {
      writeLine('ผู้จด: ${receipt.recordedBy}');
    }

    // Native ESC/POS QR Code (GS ( k) when LIFF URL is provided
    final url = receipt.liffUrl?.trim();
    if (url != null && url.isNotEmpty) {
      builder.add(_alignCenter);
      _appendEscPosQr(builder, url);
      writeLine('สแกนดูบิลผ่าน LINE');
      builder.add(_alignLeft);
    }

    // Feed and partial cut
    builder.add(const [0x0A, 0x0A]);
    builder.add(_partialCut);

    return builder.toBytes();
  }

  void _appendEscPosQr(BytesBuilder builder, String content) {
    final data = utf8.encode(content);
    final storeLen = data.length + 3;
    final pL = storeLen & 0xFF;
    final pH = (storeLen >> 8) & 0xFF;

    // Select QR model 2
    builder.add(const [0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]);
    // Set module size = 6
    builder.add(const [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 0x06]);
    // Set error correction level M (49 = 0x31)
    builder.add(const [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]);
    // Store QR data
    builder.add([0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]);
    builder.add(data);
    // Print QR symbol
    builder.add(const [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]);
  }
}

/// A single horizontal 1-bit monochrome raster band ready for `GS v 0`.
class RasterBand {
  const RasterBand({
    required this.widthBytes,
    required this.heightDots,
    required this.data,
  });

  final int widthBytes;
  final int heightDots;
  final Uint8List data;
}

/// Injectable encoder producing 1-bit raster bands for [RasterReceiptRenderer].
///
/// In Flutter UI code this can be backed by `dart:ui` Canvas + Thai font
/// rendering; in pure Dart tests a deterministic fallback encoder is used.
typedef RasterBandEncoder = Future<List<RasterBand>> Function(
  ReceiptSnapshot receipt,
  PrinterProfile profile,
);

/// Default pure-Dart band encoder producing deterministic 1-bit monochrome
/// bands sized to `profile.paperWidth.rasterWidthBytes`.
Future<List<RasterBand>> defaultRasterBandEncoder(
  ReceiptSnapshot receipt,
  PrinterProfile profile,
) async {
  final widthBytes = profile.paperWidth.rasterWidthBytes;
  const bandHeight = 24;
  final data = Uint8List(widthBytes * bandHeight);
  final signature = utf8.encode(
    '${receipt.isCopy ? 'COPY:' : ''}${receipt.invoiceNo}:${receipt.homeownerName}',
  );
  for (var i = 0; i < data.length; i++) {
    data[i] = signature.isEmpty ? 0x00 : signature[i % signature.length];
  }
  return [
    RasterBand(
      widthBytes: widthBytes,
      heightDots: bandHeight,
      data: data,
    ),
  ];
}

/// ESC/POS banded raster renderer emitting `ESC @` + `GS v 0` bands + partial cut.
class RasterReceiptRenderer implements ReceiptRenderer {
  const RasterReceiptRenderer({
    this.bandEncoder = defaultRasterBandEncoder,
  });

  final RasterBandEncoder bandEncoder;

  static const List<int> _escInit = [0x1B, 0x40];
  static const List<int> _partialCut = [0x1D, 0x56, 0x42, 0x00];

  @override
  Future<Uint8List> render(
    ReceiptSnapshot receipt,
    PrinterProfile profile,
  ) async {
    final bands = await bandEncoder(receipt, profile);
    final builder = BytesBuilder(copy: false);

    builder.add(_escInit);

    for (final band in bands) {
      final xL = band.widthBytes & 0xFF;
      final xH = (band.widthBytes >> 8) & 0xFF;
      final yL = band.heightDots & 0xFF;
      final yH = (band.heightDots >> 8) & 0xFF;

      // GS v 0 m xL xH yL yH d1...dk (m = 0 normal mode)
      builder.add([0x1D, 0x76, 0x30, 0x00, xL, xH, yL, yH]);
      builder.add(band.data);
    }

    builder.add(const [0x0A, 0x0A]);
    builder.add(_partialCut);

    return builder.toBytes();
  }
}

/// Strategy facade selecting [Cp874TextRenderer] or [RasterReceiptRenderer]
/// based on [PrinterProfile.rendererMode] and code page capability.
class AutoReceiptRenderer implements ReceiptRenderer {
  const AutoReceiptRenderer({
    this.textRenderer = const Cp874TextRenderer(),
    this.rasterRenderer = const RasterReceiptRenderer(),
  });

  final Cp874TextRenderer textRenderer;
  final RasterReceiptRenderer rasterRenderer;

  @override
  Future<Uint8List> render(ReceiptSnapshot receipt, PrinterProfile profile) {
    return switch (profile.rendererMode) {
      RendererMode.text => textRenderer.render(receipt, profile),
      RendererMode.raster => rasterRenderer.render(receipt, profile),
      RendererMode.auto => profile.codePage != null
          ? textRenderer.render(receipt, profile)
          : rasterRenderer.render(receipt, profile),
    };
  }
}
