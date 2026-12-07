import 'dart:async';

import 'package:app/app/app.dart';
import 'package:app/core/auth/device_identity.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/core/network/auth_interceptor.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/features/auth/data/backend_auth_repository.dart';
import 'package:app/features/auth/data/secure_token_store.dart';
import 'package:app/features/printing/printing.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thermal_printing/thermal_printing.dart';
import 'package:workmanager/workmanager.dart';

/// Top-level WorkManager background isolate entrypoint for periodic and retry
/// offline meter-reading sync.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final db = AppDatabase(openPersistentConnection());
    try {
      final tokenStore = SecureTokenStore();
      var session = await tokenStore.readSession();
      if (session == null || session.accessToken.isEmpty) {
        return true;
      }

      final deviceIdentity = DeviceIdentityService();
      final authRepo = BackendAuthRepository(deviceIdentity: deviceIdentity);
      final dio = Dio(
        BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => session?.accessToken,
          getDeviceId: deviceIdentity.getOrCreateDeviceId,
          refreshSession: () async {
            final current = session;
            if (current == null || current.refreshToken.isEmpty) return null;
            try {
              final refreshed =
                  await authRepo.refreshSession(current.refreshToken);
              session = refreshed;
              try {
                await tokenStore.writeSession(refreshed);
              } catch (_) {}
              return refreshed;
            } catch (_) {
              return null;
            }
          },
        ),
      );

      final engine = SyncEngine(
        database: db,
        dio: dio,
        backgroundScheduler: WorkmanagerSyncScheduler(),
      );
      await engine.syncPending();
      return true;
    } catch (e) {
      debugPrint('[WorkManager] background sync failed: ${e.runtimeType}');
      return true;
    } finally {
      await db.close();
    }
  });
}

Future<void> _initWorkmanagerSafely() async {
  if (kIsWeb) return;
  try {
    await Workmanager().initialize(callbackDispatcher);
    await WorkmanagerSyncScheduler().registerPeriodicSync();
  } on MissingPluginException {
    // Platform channel unavailable (e.g., unit tests).
  } on PlatformException {
    // WorkManager unavailable on this platform/configuration.
  } on UnsupportedError {
    // Platform does not support WorkManager.
  }
}

void _configureGlobalErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    } else {
      debugPrint(
        '[FlutterError] ${details.exception.runtimeType} in ${details.library ?? 'app'}',
      );
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('[PlatformError] ${error.runtimeType}');
    return true;
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    if (!kReleaseMode) {
      return ErrorWidget(details.exception);
    }
    return const Material(
      color: Color(0xFFF8FAFC),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 40, color: Color(0xFFDC2626)),
              SizedBox(height: 12),
              Text(
                'เกิดข้อผิดพลาดในการแสดงผลหน้าจอ',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 6),
              Text(
                'กรุณากดย้อนกลับหรือเปิดแอปใหม่อีกครั้ง',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      ),
    );
  };
}

void main() {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      _configureGlobalErrorHandlers();
      unawaited(_initWorkmanagerSafely());

      final isAndroid =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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
    },
    (Object error, StackTrace stack) {
      debugPrint('[ZoneError] ${error.runtimeType}');
    },
  );
}
