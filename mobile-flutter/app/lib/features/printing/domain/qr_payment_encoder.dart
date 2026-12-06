import 'dart:convert';

/// Offline QR Code Payment payload generator supporting all 3 Thai municipality
/// payment modes (derived from `pios` + Bank of Thailand EMVCo standards).
///
/// Returns `null` when mode is `none`/empty, required IDs are invalid, or
/// `amount <= 0` so receipts omit the QR block cleanly.
abstract final class QrPaymentEncoder {
  static String? buildPayload({
    required String mode,
    required double amount,
    String billerId = '',
    String promptpayId = '',
    String ref1 = '',
    String ref2 = '',
    String merchantName = '',
  }) {
    if (amount <= 0) return null;
    final normalizedMode = mode.trim().toLowerCase();
    if (normalizedMode.isEmpty || normalizedMode == 'none') {
      return null;
    }

    return switch (normalizedMode) {
      'promptpay_tag30' => _buildPromptPayTag30(
          billerId: billerId,
          ref1: ref1,
          ref2: ref2,
          amount: amount,
          merchantName: merchantName,
        ),
      'promptpay_tag29' => _buildPromptPayTag29(
          promptpayId: promptpayId,
          amount: amount,
          merchantName: merchantName,
        ),
      'bot_bill_payment' => _buildBotBillPayment(
          billerId: billerId,
          ref1: ref1,
          ref2: ref2,
          amount: amount,
        ),
      _ => null,
    };
  }

  /// EMVCo Thai QR Bill Payment (Tag 30, AID A000000677010112).
  static String? _buildPromptPayTag30({
    required String billerId,
    required String ref1,
    required String ref2,
    required double amount,
    required String merchantName,
  }) {
    final cleanBiller = billerId.replaceAll(RegExp(r'\D+'), '');
    if (cleanBiller.length != 15) return null;

    final cleanRef1 = _sanitizeAlnum(ref1, maxLen: 20);
    final cleanRef2 = _sanitizeAlnum(ref2, maxLen: 20);
    if (cleanRef1.isEmpty) return null;

    final merchantBuf = StringBuffer()
      ..write(_tlv('00', 'A000000677010112'))
      ..write(_tlv('01', cleanBiller))
      ..write(_tlv('02', cleanRef1));
    if (cleanRef2.isNotEmpty) {
      merchantBuf.write(_tlv('03', cleanRef2));
    }

    final name = _sanitizeAscii(merchantName, maxLen: 25);
    final payloadBuf = StringBuffer()
      ..write(_tlv('00', '01'))
      ..write(_tlv('01', '12'))
      ..write(_tlv('30', merchantBuf.toString()))
      ..write(_tlv('53', '764'))
      ..write(_tlv('54', amount.toStringAsFixed(2)))
      ..write(_tlv('58', 'TH'))
      ..write(_tlv('59', name.isEmpty ? 'WATER SMART BILL' : name))
      ..write(_tlv('60', 'THAILAND'))
      ..write('6304');

    final withoutCrc = payloadBuf.toString();
    return '$withoutCrc${_crc16Hex(withoutCrc)}';
  }

  /// EMVCo PromptPay Credit Transfer (Tag 29, AID A000000677010111) — matches
  /// `pios/app/Support/PromptPayQr.php`.
  static String? _buildPromptPayTag29({
    required String promptpayId,
    required double amount,
    required String merchantName,
  }) {
    var digits = promptpayId.replaceAll(RegExp(r'\D+'), '');
    String proxyType;
    if (digits.length == 10 && digits.startsWith('0')) {
      proxyType = '01';
      digits = '0066${digits.substring(1)}';
    } else if (digits.length == 13) {
      proxyType = '02';
    } else if (digits.length == 15) {
      proxyType = '03';
    } else {
      return null;
    }

    final merchantAccount =
        '${_tlv('00', 'A000000677010111')}${_tlv(proxyType, digits)}';
    final name = _sanitizeAscii(merchantName, maxLen: 25);

    final payloadBuf = StringBuffer()
      ..write(_tlv('00', '01'))
      ..write(_tlv('01', '12'))
      ..write(_tlv('29', merchantAccount))
      ..write(_tlv('52', '0000'))
      ..write(_tlv('53', '764'))
      ..write(_tlv('54', amount.toStringAsFixed(2)))
      ..write(_tlv('58', 'TH'))
      ..write(_tlv('59', name.isEmpty ? 'PROMPTPAY' : name))
      ..write(_tlv('60', 'BANGKOK'))
      ..write('6304');

    final withoutCrc = payloadBuf.toString();
    return '$withoutCrc${_crc16Hex(withoutCrc)}';
  }

  /// BOT Cross-Bank Bill Payment pipe format (`|biller\nref1\nref2\nsatang`) —
  /// matches `pios/resources/views/tabwater/staff/mobile/print_bill.blade.php`.
  static String? _buildBotBillPayment({
    required String billerId,
    required String ref1,
    required String ref2,
    required double amount,
  }) {
    final cleanBiller = billerId.replaceAll(RegExp(r'\D+'), '');
    if (cleanBiller.length != 15) return null;

    final r1 = ref1.replaceAll(RegExp(r'\D+'), '').padLeft(18, '0');
    final r2Digits = ref2.replaceAll(RegExp(r'\D+'), '');
    final r2 = r2Digits.isEmpty ? '' : r2Digits.padLeft(18, '0');
    final satang = (amount * 100).round().toString();
    return '|$cleanBiller\n$r1\n$r2\n$satang';
  }

  static String _tlv(String tag, String value) {
    final len = value.length.toString().padLeft(2, '0');
    return '$tag$len$value';
  }

  static String _sanitizeAlnum(String raw, {required int maxLen}) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    return cleaned.length > maxLen ? cleaned.substring(0, maxLen) : cleaned;
  }

  static String _sanitizeAscii(String raw, {required int maxLen}) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9 .-]'), '').trim();
    return cleaned.length > maxLen ? cleaned.substring(0, maxLen) : cleaned;
  }

  /// CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF) matching EMVCo & `PromptPayQr.php`.
  static String _crc16Hex(String payload) {
    final bytes = utf8.encode(payload);
    var crc = 0xFFFF;
    for (final b in bytes) {
      crc ^= (b << 8);
      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }
}
