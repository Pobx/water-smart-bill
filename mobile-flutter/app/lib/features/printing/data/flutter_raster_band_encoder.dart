import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart';
import 'package:qr/qr.dart';
import 'package:thermal_printing/thermal_printing.dart';

const List<String> _thaiFullMonths = [
  'มกราคม',
  'กุมภาพันธ์',
  'มีนาคม',
  'เมษายน',
  'พฤษภาคม',
  'มิถุนายน',
  'กรกฎาคม',
  'สิงหาคม',
  'กันยายน',
  'ตุลาคม',
  'พฤศจิกายน',
  'ธันวาคม',
];

const List<String> _thaiShortMonths = [
  'ม.ค.',
  'ก.พ.',
  'มี.ค.',
  'เม.ย.',
  'พ.ค.',
  'มิ.ย.',
  'ก.ค.',
  'ส.ค.',
  'ก.ย.',
  'ต.ค.',
  'พ.ย.',
  'ธ.ค.',
];

/// Formats `MM/YYYY` or `MM-YYYY` into full Thai month + BE year (e.g. `พฤศจิกายน 2569`).
String formatThaiPeriodName(String raw) {
  final trimmed = raw.trim();
  final match = RegExp(r'^(\d{1,2})[/-](\d{2,4})$').firstMatch(trimmed);
  if (match == null) return trimmed;
  final month = int.tryParse(match.group(1) ?? '');
  final yearRaw = int.tryParse(match.group(2) ?? '');
  if (month == null || month < 1 || month > 12 || yearRaw == null) {
    return trimmed;
  }
  final yearBe = yearRaw < 100
      ? 2500 + yearRaw
      : (yearRaw < 2400 ? yearRaw + 543 : yearRaw);
  return '${_thaiFullMonths[month - 1]} $yearBe';
}

/// Formats a [DateTime] into short Thai BE date (e.g. `2 ธ.ค. 2569`).
String formatThaiShortDate(DateTime dt) {
  final local = dt.toLocal();
  final yearBe = local.year < 2400 ? local.year + 543 : local.year;
  return '${local.day} ${_thaiShortMonths[local.month - 1]} $yearBe';
}

/// Official Thai Municipality thermal receipt rasterizer (58mm = 384 dots,
/// 80mm = 576 dots) emitting 24px 1-bit monochrome bands for ESC/POS `GS v 0`.
///
/// Conditional rendering rules:
/// - Org logo: drawn ONLY when `receipt.orgLogoBytes != null` and decodable.
/// - Arrears (`รายการค้างชำระเดิม`): drawn ONLY when `receipt.arrears.isNotEmpty`.
/// - QR Code Payment: drawn ONLY when `receipt.qrPayload` is non-empty AND
///   `receipt.grandTotal > 0`.
Future<List<RasterBand>> flutterRasterBandEncoder(
  ReceiptSnapshot receipt,
  PrinterProfile profile,
) async {
  final dotWidth = profile.paperWidth.dotWidth;
  final widthBytes = profile.paperWidth.rasterWidthBytes;
  final isWide = profile.paperWidth == PaperWidthMm.mm80;
  final padX = isWide ? 14.0 : 8.0;
  final contentWidth = dotWidth - (padX * 2);

  final titleSize = isWide ? 30.0 : 24.0;
  final subTitleSize = isWide ? 24.0 : 20.0;
  final bodySize = isWide ? 22.0 : 18.5;
  final smallSize = isWide ? 19.0 : 15.5;
  final moneyFmt = NumberFormat('#,##0.00');

  // Optional Org Logo (skip completely if absent or invalid)
  ui.Image? logoImage;
  ui.Picture? picture;
  ui.Image? image;
  final painters = <TextPainter>[];

  TextPainter createPainter(
    String text, {
    required double fontSize,
    required bool bold,
    required TextAlign align,
    required double maxWidth,
  }) {
    final tp = _makePainter(
      text,
      fontSize: fontSize,
      bold: bold,
      align: align,
      maxWidth: maxWidth,
    );
    painters.add(tp);
    return tp;
  }

  try {
    if (receipt.orgLogoBytes != null && receipt.orgLogoBytes!.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(receipt.orgLogoBytes!);
        final frame = await codec.getNextFrame();
        logoImage = frame.image;
      } catch (_) {
        logoImage = null;
      }
    }

    // Optional QR Code matrix (ONLY when qrPayload present AND grandTotal > 0)
    QrImage? qrImage;
    final qrPayload = receipt.qrPayload?.trim();
    if (qrPayload != null && qrPayload.isNotEmpty && receipt.grandTotal > 0) {
      try {
        final qrCode = QrCode.fromData(
          data: qrPayload,
          errorCorrectLevel: QrErrorCorrectLevel.M,
        );
        qrImage = QrImage(qrCode);
      } catch (_) {
        qrImage = null;
      }
    }

    final ops = <void Function(ui.Canvas canvas, double y)>[];
    final heights = <double>[];

    void addSpace(double h) {
      heights.add(h);
      ops.add((_, _) {});
    }

    void addRule({double thickness = 1.0, double leftRatio = 0.0}) {
      final h = thickness + 10.0;
      heights.add(h);
      ops.add((canvas, y) {
        final paint = ui.Paint()
          ..color = const Color(0xFF000000)
          ..strokeWidth = thickness;
        final startX = padX + (contentWidth * leftRatio);
        final lineY = y + (h / 2);
        canvas.drawLine(
          ui.Offset(startX, lineY),
          ui.Offset(dotWidth - padX, lineY),
          paint,
        );
      });
    }

    void addCentered(
      String text, {
      required double fontSize,
      bool bold = false,
      double gap = 3.0,
    }) {
      final tp = createPainter(
        text,
        fontSize: fontSize,
        bold: bold,
        align: TextAlign.center,
        maxWidth: contentWidth,
      );
      heights.add(tp.height + gap);
      ops.add((canvas, y) {
        tp.paint(canvas, ui.Offset(padX, y));
      });
    }

    void addRow(
      String label,
      String value, {
      double? fontSize,
      bool bold = false,
      double gap = 4.0,
    }) {
      final size = fontSize ?? bodySize;
      final labelWidth = contentWidth * 0.44;
      final valueWidth = contentWidth * 0.56;
      final leftTp = createPainter(
        label,
        fontSize: size,
        bold: bold,
        align: TextAlign.left,
        maxWidth: labelWidth,
      );
      final rightTp = createPainter(
        value,
        fontSize: size,
        bold: bold,
        align: TextAlign.right,
        maxWidth: valueWidth,
      );
      final rowH = math.max(leftTp.height, rightTp.height);
      heights.add(rowH + gap);
      ops.add((canvas, y) {
        leftTp.paint(canvas, ui.Offset(padX, y));
        rightTp.paint(canvas, ui.Offset(padX + labelWidth, y));
      });
    }

    // 1. Optional Org Logo
    if (logoImage != null) {
      final targetW = isWide ? 120.0 : 96.0;
      final targetH = (logoImage.height / logoImage.width) * targetW;
      final img = logoImage;
      heights.add(targetH + 8.0);
      ops.add((canvas, y) {
        final dst = ui.Rect.fromLTWH((dotWidth - targetW) / 2, y, targetW, targetH);
        final src = ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
        canvas.drawImageRect(img, src, dst, ui.Paint());
      });
    }

    // 2. Centered Header
    addCentered(receipt.orgName, fontSize: titleSize, bold: true, gap: 2);
    if (receipt.orgDeptName.trim().isNotEmpty) {
      addCentered(receipt.orgDeptName.trim(), fontSize: bodySize, bold: true, gap: 2);
    }
    if (receipt.orgAddress.trim().isNotEmpty) {
      addCentered(receipt.orgAddress.trim(), fontSize: smallSize, gap: 2);
    }
    if (receipt.orgPhone.trim().isNotEmpty) {
      addCentered('โทร. ${receipt.orgPhone.trim()}', fontSize: smallSize, gap: 6);
    }
    addCentered(
      receipt.isCopy ? 'ใบแจ้งหนี้ / ใบชำระค่าน้ำประปา (สำเนา)' : 'ใบแจ้งหนี้ / ใบชำระค่าน้ำประปา',
      fontSize: subTitleSize,
      bold: true,
      gap: 3,
    );
    addCentered(
      'รอบบิล: ${formatThaiPeriodName(receipt.periodName)}',
      fontSize: bodySize,
      gap: 2,
    );
    addCentered('เลขที่: ${receipt.invoiceNo}', fontSize: smallSize, gap: 4);
    addRule(thickness: 1.0);

    // 3. Customer & Meter Info (2-column)
    addRow('ผู้ใช้น้ำ:', receipt.homeownerName);
    addRow('ที่อยู่:', receipt.houseNo);
    if (receipt.customerCode.trim().isNotEmpty) {
      addRow('เลขผู้ใช้:', receipt.customerCode.trim());
    }
    addRow('เลขมิเตอร์:', receipt.meterNumber);
    addRow('วันที่จด:', formatThaiShortDate(receipt.recordedAt));
    addRule(thickness: 1.0);

    // 4. Readings (2-column)
    addRow('เลขครั้งนี้:', receipt.currentMeter.toStringAsFixed(0));
    addRow('เลขครั้งก่อน:', receipt.lastMeter.toStringAsFixed(0));
    addRow('ปริมาณที่ใช้:', '${receipt.waterUsed.toStringAsFixed(0)} หน่วย', bold: true);
    addRule(thickness: 1.0, leftRatio: 0.52);

    // 5. Charges (2-column)
    addRow('ค่าน้ำประปา:', '${moneyFmt.format(receipt.waterCharge)} บาท');
    addRow('ค่าบริการมิเตอร์:', '${moneyFmt.format(receipt.reserveFee)} บาท');
    addRow('ภาษี (VAT):', '${moneyFmt.format(receipt.vatAmount)} บาท');
    addRow('รวมเป็นเงิน:', '${moneyFmt.format(receipt.totalPaid)} บาท', bold: true);

    // 6. Conditional Arrears (`รายการค้างชำระเดิม`)
    if (receipt.arrears.isNotEmpty) {
      addSpace(4);
      final headerTp = createPainter(
        'รายการค้างชำระเดิม:',
        fontSize: bodySize,
        bold: true,
        align: TextAlign.left,
        maxWidth: contentWidth,
      );
      heights.add(headerTp.height + 3);
      ops.add((canvas, y) {
        headerTp.paint(canvas, ui.Offset(padX, y));
      });
      for (final arrear in receipt.arrears) {
        addRow('• ${arrear.periodLabel}', '${moneyFmt.format(arrear.amount)} บาท');
      }
    }

    addRule(thickness: 2.0);
    addRow(
      'รวมเงินทั้งสิ้น:',
      '${moneyFmt.format(receipt.grandTotal)} บาท',
      fontSize: subTitleSize,
      bold: true,
      gap: 8,
    );

    // 7. Conditional QR Code Payment
    if (qrImage != null) {
      addCentered('สแกนเพื่อชำระเงิน', fontSize: bodySize, gap: 2);
      addCentered(
        'จำนวน ${moneyFmt.format(receipt.grandTotal)} บาท',
        fontSize: bodySize,
        bold: true,
        gap: 6,
      );
      final qrBoxSize = isWide ? 240.0 : 204.0;
      final matrix = qrImage;
      heights.add(qrBoxSize + 10.0);
      ops.add((canvas, y) {
        final count = matrix.moduleCount;
        const quietModules = 2;
        final totalModules = count + (quietModules * 2);
        final modulePx = qrBoxSize / totalModules;
        final originX = (dotWidth - qrBoxSize) / 2;
        final black = ui.Paint()..color = const Color(0xFF000000);
        for (var r = 0; r < count; r++) {
          for (var c = 0; c < count; c++) {
            if (matrix.isDark(r, c)) {
              canvas.drawRect(
                ui.Rect.fromLTWH(
                  originX + (c + quietModules) * modulePx,
                  y + (r + quietModules) * modulePx,
                  modulePx.ceilToDouble(),
                  modulePx.ceilToDouble(),
                ),
                black,
              );
            }
          }
        }
      });
    }

    // 8. Rounded Footer Box (`กำหนดชำระภายใน`)
    final dueDate = receipt.dueDate ?? receipt.recordedAt.add(const Duration(days: 15));
    final dueTitleTp = createPainter(
      'กำหนดชำระภายใน:',
      fontSize: bodySize,
      bold: true,
      align: TextAlign.center,
      maxWidth: contentWidth - 16,
    );
    final dueValTp = createPainter(
      formatThaiShortDate(dueDate),
      fontSize: bodySize,
      bold: true,
      align: TextAlign.center,
      maxWidth: contentWidth - 16,
    );
    final boxH = dueTitleTp.height + dueValTp.height + 20.0;
    heights.add(boxH + 14.0);
    ops.add((canvas, y) {
      final rect = ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(padX, y, contentWidth, boxH),
        const ui.Radius.circular(8.0),
      );
      canvas.drawRRect(
        rect,
        ui.Paint()
          ..color = const Color(0xFF000000)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      dueTitleTp.paint(canvas, ui.Offset(padX + 8, y + 8));
      dueValTp.paint(canvas, ui.Offset(padX + 8, y + 10 + dueTitleTp.height));
    });

    // Render full receipt to offscreen bitmap
    final totalHeight = math.max(24, (14.0 + heights.fold<double>(0, (a, b) => a + b)).ceil());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, dotWidth.toDouble(), totalHeight.toDouble()),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, dotWidth.toDouble(), totalHeight.toDouble()),
      ui.Paint()..color = const Color(0xFFFFFFFF),
    );

    var cursorY = 10.0;
    for (var i = 0; i < ops.length; i++) {
      ops[i](canvas, cursorY);
      cursorY += heights[i];
    }

    picture = recorder.endRecording();
    image = await picture.toImage(dotWidth, totalHeight);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

    if (byteData == null) return const [];

    final rgba = byteData.buffer.asUint8List();
    const bandHeight = 24;
    final bands = <RasterBand>[];

    for (var bandY = 0; bandY < totalHeight; bandY += bandHeight) {
      final currentHeight = math.min(bandHeight, totalHeight - bandY);
      final bandBytes = Uint8List(widthBytes * currentHeight);

      for (var row = 0; row < currentHeight; row++) {
        final srcY = bandY + row;
        for (var x = 0; x < dotWidth; x++) {
          final pxOffset = (srcY * dotWidth + x) * 4;
          final luminance =
              (rgba[pxOffset] * 299 + rgba[pxOffset + 1] * 587 + rgba[pxOffset + 2] * 114) ~/
                  1000;
          if (luminance < 165) {
            final byteIndex = row * widthBytes + (x >> 3);
            bandBytes[byteIndex] |= (0x80 >> (x & 7));
          }
        }
      }

      bands.add(
        RasterBand(
          widthBytes: widthBytes,
          heightDots: currentHeight,
          data: bandBytes,
        ),
      );
    }

    return bands;
  } finally {
    for (final tp in painters) {
      tp.dispose();
    }
    image?.dispose();
    picture?.dispose();
    logoImage?.dispose();
  }
}

TextPainter _makePainter(
  String text, {
  required double fontSize,
  required bool bold,
  required TextAlign align,
  required double maxWidth,
}) {
  return TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Kanit',
        color: const Color(0xFF000000),
        fontSize: fontSize,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        height: 1.25,
      ),
    ),
    textAlign: align,
    textDirection: ui.TextDirection.ltr,
  )..layout(minWidth: maxWidth, maxWidth: maxWidth);
}
