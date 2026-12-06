import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:thermal_printing/thermal_printing.dart';

/// Flutter `dart:ui` Canvas-based 1-bit monochrome Thai receipt rasterizer for
/// ESC/POS `GS v 0` thermal printers (58mm = 384 dots, 80mm = 576 dots).
///
/// Renders crisp Thai text (vowels + tone marks intact) using the bundled Kanit
/// font so even 58mm mini POS printers without Thai CP874 ROM print cleanly.
Future<List<RasterBand>> flutterRasterBandEncoder(
  ReceiptSnapshot receipt,
  PrinterProfile profile,
) async {
  final dotWidth = profile.paperWidth.dotWidth;
  final widthBytes = profile.paperWidth.rasterWidthBytes;
  final isWide = profile.paperWidth == PaperWidthMm.mm80;
  final baseFontSize = isWide ? 24.0 : 21.0;
  final titleFontSize = isWide ? 28.0 : 24.0;
  const horizontalPadding = 6.0;
  final contentWidth = dotWidth - (horizontalPadding * 2);

  final lines = _buildReceiptLines(receipt);
  final painters = <({TextPainter painter, TextAlign align, double gapAfter})>[];

  var totalHeight = 12.0;
  for (final line in lines) {
    final painter = TextPainter(
      text: TextSpan(
        text: line.text,
        style: TextStyle(
          fontFamily: 'Kanit',
          color: const Color(0xFF000000),
          fontSize: line.isTitle ? titleFontSize : baseFontSize,
          fontWeight: line.isBold ? FontWeight.w700 : FontWeight.w500,
          height: 1.25,
        ),
      ),
      textAlign: line.align,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: contentWidth, maxWidth: contentWidth);

    painters.add((painter: painter, align: line.align, gapAfter: line.gapAfter));
    totalHeight += painter.height + line.gapAfter;
  }
  totalHeight += 16.0;

  final imageHeight = math.max(24, totalHeight.ceil());
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, dotWidth.toDouble(), imageHeight.toDouble()),
  );

  // Solid white paper background
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, dotWidth.toDouble(), imageHeight.toDouble()),
    ui.Paint()..color = const Color(0xFFFFFFFF),
  );

  var y = 10.0;
  for (final entry in painters) {
    entry.painter.paint(canvas, ui.Offset(horizontalPadding, y));
    y += entry.painter.height + entry.gapAfter;
    entry.painter.dispose();
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(dotWidth, imageHeight);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();

  if (byteData == null) {
    return const [];
  }

  final rgba = byteData.buffer.asUint8List();
  const bandHeight = 24;
  final bands = <RasterBand>[];

  for (var bandY = 0; bandY < imageHeight; bandY += bandHeight) {
    final currentHeight = math.min(bandHeight, imageHeight - bandY);
    final bandBytes = Uint8List(widthBytes * currentHeight);

    for (var row = 0; row < currentHeight; row++) {
      final srcY = bandY + row;
      for (var x = 0; x < dotWidth; x++) {
        final pxOffset = (srcY * dotWidth + x) * 4;
        final r = rgba[pxOffset];
        final g = rgba[pxOffset + 1];
        final b = rgba[pxOffset + 2];
        final luminance = (r * 299 + g * 587 + b * 114) ~/ 1000;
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
}

class _RasterLine {
  const _RasterLine(
    this.text, {
    this.align = TextAlign.left,
    this.isBold = false,
    this.isTitle = false,
    this.gapAfter = 4.0,
  });

  final String text;
  final TextAlign align;
  final bool isBold;
  final bool isTitle;
  final double gapAfter;
}

List<_RasterLine> _buildReceiptLines(ReceiptSnapshot receipt) {
  const divider = '--------------------------------';
  final lines = <_RasterLine>[];

  if (receipt.isCopy) {
    lines.add(
      const _RasterLine(
        '*** สำเนา ***',
        align: TextAlign.center,
        isBold: true,
      ),
    );
  }
  lines.add(
    _RasterLine(
      receipt.orgName,
      align: TextAlign.center,
      isBold: true,
      isTitle: true,
    ),
  );
  if (receipt.orgAddress.isNotEmpty) {
    lines.add(_RasterLine(receipt.orgAddress, align: TextAlign.center));
  }
  if (receipt.orgPhone.isNotEmpty) {
    lines.add(_RasterLine('โทร. ${receipt.orgPhone}', align: TextAlign.center));
  }
  lines.add(
    const _RasterLine(
      'ใบแจ้งค่าน้ำประปา',
      align: TextAlign.center,
      isBold: true,
    ),
  );
  lines.add(const _RasterLine(divider, align: TextAlign.center));

  lines.add(_RasterLine('เลขที่: ${receipt.invoiceNo}'));
  lines.add(_RasterLine('รอบบิล: ${receipt.periodName}'));
  lines.add(_RasterLine('ผู้ใช้น้ำ: ${receipt.homeownerName}'));
  lines.add(
    _RasterLine(
      'บ้านเลขที่: ${receipt.houseNo}  มิเตอร์: ${receipt.meterNumber}',
    ),
  );
  lines.add(const _RasterLine(divider, align: TextAlign.center));

  lines.add(
    _RasterLine(
      'มิเตอร์เดิม: ${receipt.lastMeter.toStringAsFixed(0)}  '
      'ปัจจุบัน: ${receipt.currentMeter.toStringAsFixed(0)}',
    ),
  );
  lines.add(
    _RasterLine('ใช้น้ำ: ${receipt.waterUsed.toStringAsFixed(0)} หน่วย'),
  );
  lines.add(
    _RasterLine('ค่าน้ำ: ${receipt.waterCharge.toStringAsFixed(2)} บาท'),
  );
  lines.add(
    _RasterLine(
      'ค่ารักษามิเตอร์: ${receipt.reserveFee.toStringAsFixed(2)} บาท',
    ),
  );
  if (receipt.vatAmount > 0) {
    lines.add(
      _RasterLine(
        'ภาษีมูลค่าเพิ่ม: ${receipt.vatAmount.toStringAsFixed(2)} บาท',
      ),
    );
  }
  lines.add(const _RasterLine(divider, align: TextAlign.center));
  lines.add(
    _RasterLine(
      'รวมทั้งสิ้น: ${receipt.totalPaid.toStringAsFixed(2)} บาท',
      isBold: true,
      isTitle: true,
      gapAfter: 8.0,
    ),
  );

  for (final extra in receipt.extraLines) {
    lines.add(_RasterLine(extra));
  }
  if (receipt.recordedBy.isNotEmpty) {
    lines.add(_RasterLine('ผู้จด: ${receipt.recordedBy}'));
  }

  return lines;
}
