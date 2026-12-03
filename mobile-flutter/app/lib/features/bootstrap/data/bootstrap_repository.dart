import 'package:app/core/db/app_database.dart';
import 'package:app/features/bootstrap/domain/offline_bundle_models.dart';
import 'package:dio/dio.dart';

/// Summary returned after fetching and persisting an offline bundle.
class BootstrapResult {
  const BootstrapResult({
    required this.meterCount,
    required this.routeCount,
    required this.periodCount,
    required this.syncedAt,
  });

  final int meterCount;
  final int routeCount;
  final int periodCount;
  final DateTime syncedAt;
}

/// Fetches `/api/v1/tabwater/offline-bundle` and `/api/v1/tabwater/meter-routes`
/// and atomically ingests them into [AppDatabase] without overwriting unsynced
/// local readings.
class BootstrapRepository {
  BootstrapRepository({
    required Dio dio,
    required AppDatabase database,
    DateTime Function()? clock,
  })  : _dio = dio,
        _database = database,
        _clock = clock ?? _defaultUtcNow;

  static const String offlineBundlePath = '/api/v1/tabwater/offline-bundle';
  static const String meterRoutesPath = '/api/v1/tabwater/meter-routes';

  final Dio _dio;
  final AppDatabase _database;
  final DateTime Function() _clock;

  static DateTime _defaultUtcNow() => DateTime.now().toUtc();

  Future<BootstrapResult> fetchAndIngestBundle({int? zoneId}) async {
    final queryParams = <String, dynamic>{
      'zone_id': ?zoneId,
    };

    final bundleResponse = await _dio.get<Map<String, dynamic>>(
      offlineBundlePath,
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
    final routesResponse = await _dio.get<Map<String, dynamic>>(
      meterRoutesPath,
    );

    final bundleJson = bundleResponse.data;
    if (bundleJson == null) {
      throw DioException(
        requestOptions: bundleResponse.requestOptions,
        response: bundleResponse,
        message: 'Empty offline-bundle response body',
      );
    }

    final bundle = OfflineBundlePayload.fromJson(bundleJson);
    final routes = parseMeterRoutesResponse(
      routesResponse.data ?? const <String, dynamic>{},
    );

    final syncedAt = _clock().toUtc();
    await _database.upsertBundle(bundle, routes, syncedAt: syncedAt);

    return BootstrapResult(
      meterCount: bundle.meters.length,
      routeCount: routes.length,
      periodCount: bundle.periods.length,
      syncedAt: syncedAt,
    );
  }
}
