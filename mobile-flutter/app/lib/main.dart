import 'package:app/app/app.dart';
import 'package:app/features/printing/printing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thermal_printing/thermal_printing.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  runApp(
    ProviderScope(
      overrides: [
        requireAuthOnStartProvider.overrideWithValue(true),
        receiptRendererProvider.overrideWithValue(
          const AutoReceiptRenderer(
            rasterRenderer: RasterReceiptRenderer(
              bandEncoder: flutterRasterBandEncoder,
            ),
          ),
        ),
        if (isAndroid) ...[
          printerDeviceScannerProvider.overrideWithValue(
            AndroidBluetoothPrinterScanner(),
          ),
          printerTransportProvider.overrideWith((ref) {
            final transport = AndroidBluetoothPrinterTransport();
            ref.onDispose(transport.dispose);
            return transport;
          }),
        ],
      ],
      child: const WaterSmartBillApp(),
    ),
  );
}
