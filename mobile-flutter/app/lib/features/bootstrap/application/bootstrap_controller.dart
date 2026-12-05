import 'package:app/core/auth/device_identity.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/core/network/auth_interceptor.dart';
import 'package:app/features/auth/auth.dart';
import 'package:app/features/bootstrap/data/bootstrap_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared Dio client configured with [AppConfig.apiBaseUrl] and
/// [AuthInterceptor] (with optional `DEV_DEMO_TOKEN` fallback for local
/// `APP_ENV=development` testing). Override in tests with a mock adapter.
final apiDioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      getAccessToken: () async {
        final authState = ref.read(authControllerProvider);
        if (authState is AuthAuthenticated &&
            authState.session.accessToken.isNotEmpty) {
          return authState.session.accessToken;
        }
        if (AppConfig.devDemoToken.isNotEmpty) {
          return AppConfig.devDemoToken;
        }
        return null;
      },
      refreshSession: () async {
        final authState = ref.read(authControllerProvider);
        if (authState is! AuthAuthenticated) {
          return null;
        }
        return ref
            .read(authControllerProvider.notifier)
            .refreshSessionSingleFlight();
      },
      getDeviceId: () =>
          ref.read(deviceIdentityServiceProvider).getOrCreateDeviceId(),
      onSessionRevoked: (reason) => ref
          .read(authControllerProvider.notifier)
          .forceLogout(reason: reason),
    ),
  );
  return dio;
});

final bootstrapRepositoryProvider = Provider<BootstrapRepository>((ref) {
  return BootstrapRepository(
    dio: ref.watch(apiDioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});

sealed class BootstrapState {
  const BootstrapState();
}

final class BootstrapIdle extends BootstrapState {
  const BootstrapIdle();
}

final class BootstrapLoading extends BootstrapState {
  const BootstrapLoading();
}

final class BootstrapReady extends BootstrapState {
  const BootstrapReady(this.result);

  final BootstrapResult result;
}

final class BootstrapError extends BootstrapState {
  const BootstrapError(this.message);

  final String message;
}

final bootstrapControllerProvider =
    NotifierProvider<BootstrapController, BootstrapState>(
  BootstrapController.new,
);

/// Riverpod controller orchestrating offline bundle download and local DB
/// ingestion.
class BootstrapController extends Notifier<BootstrapState> {
  BootstrapRepository get _repository => ref.read(bootstrapRepositoryProvider);
  bool _silentInFlight = false;

  @override
  BootstrapState build() => const BootstrapIdle();

  Future<BootstrapResult?> refreshBundle({int? zoneId}) async {
    if (state is BootstrapLoading) return null;
    state = const BootstrapLoading();
    try {
      final result = await _repository.fetchAndIngestBundle(zoneId: zoneId);
      if (!ref.mounted) return null;
      state = BootstrapReady(result);
      return result;
    } on DioException catch (e) {
      if (!ref.mounted) return null;
      state = BootstrapError(e.message ?? 'ไม่สามารถดาวน์โหลดข้อมูลออฟไลน์ได้');
      return null;
    } catch (e) {
      if (!ref.mounted) return null;
      state = BootstrapError(e.toString());
      return null;
    }
  }

  /// Background stale-while-revalidate refresh when cached local data already
  /// exists. Never flashes loading skeletons or error screens when offline.
  Future<BootstrapResult?> silentRefresh({int? zoneId}) async {
    if (_silentInFlight || state is BootstrapLoading) return null;
    _silentInFlight = true;
    try {
      final result = await _repository.fetchAndIngestBundle(zoneId: zoneId);
      if (!ref.mounted) return null;
      state = BootstrapReady(result);
      return result;
    } catch (_) {
      // Offline / transient network errors are ignored silently while cached
      // meters remain usable in the field.
      return null;
    } finally {
      _silentInFlight = false;
    }
  }
}
