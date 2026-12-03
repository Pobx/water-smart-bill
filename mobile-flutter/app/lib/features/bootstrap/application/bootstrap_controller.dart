import 'package:app/core/db/database_provider.dart';
import 'package:app/features/bootstrap/data/bootstrap_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared Dio client provider (override in app bootstrap or tests with
/// configured baseUrl + [AuthInterceptor]).
final apiDioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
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

  @override
  BootstrapState build() => const BootstrapIdle();

  Future<BootstrapResult?> refreshBundle({int? zoneId}) async {
    state = const BootstrapLoading();
    try {
      final result = await _repository.fetchAndIngestBundle(zoneId: zoneId);
      state = BootstrapReady(result);
      return result;
    } on DioException catch (e) {
      state = BootstrapError(e.message ?? 'ไม่สามารถดาวน์โหลดข้อมูลออฟไลน์ได้');
      return null;
    } catch (e) {
      state = BootstrapError(e.toString());
      return null;
    }
  }
}
