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
    this.notModified = false,
  });

  final int meterCount;
  final int routeCount;
  final int periodCount;
  final DateTime syncedAt;

  /// `true` when the server returned `304 Not Modified` for the cached ETag.
  final bool notModified;
}

/// Fetches `/api/v1/tabwater/offline-bundle` (with ETag / `If-None-Match`
/// conditional validation) and `/api/v1/tabwater/meter-routes`, then atomically
/// ingests them into [AppDatabase] without overwriting unsynced local readings.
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

    // Only send If-None-Match for unfiltered full-org bundle pulls so zone-scoped
    // requests do not collide with the org-wide ETag.
    final cachedEtag = zoneId == null ? await _database.getBundleEtag() : null;
    final headers = <String, dynamic>{
      if (cachedEtag != null && cachedEtag.isNotEmpty)
        'If-None-Match': cachedEtag,
    };

    final bundleResponse = await _dio.get<dynamic>(
      offlineBundlePath,
      queryParameters: queryParams.isEmpty ? null : queryParams,
      options: Options(
        headers: headers.isEmpty ? null : headers,
        validateStatus: (status) =>
            status != null && ((status >= 200 && status < 300) || status == 304),
      ),
    );

    final syncedAt = _clock().toUtc();

    if (bundleResponse.statusCode == 304) {
      await _database.touchLastBundleAt(syncedAt);
      return BootstrapResult(
        meterCount: 0,
        routeCount: 0,
        periodCount: 0,
        syncedAt: syncedAt,
        notModified: true,
      );
    }

    final rawData = bundleResponse.data;
    final bundleJson =
        rawData is Map<String, dynamic> ? rawData : null;
    if (bundleJson == null) {
      throw DioException(
        requestOptions: bundleResponse.requestOptions,
        response: bundleResponse,
        message: 'Empty offline-bundle response body',
      );
    }

    final routesResponse = await _dio.get<Map<String, dynamic>>(
      meterRoutesPath,
    );

    final bundle = OfflineBundlePayload.fromJson(bundleJson);
    final routes = parseMeterRoutesResponse(
      routesResponse.data ?? const <String, dynamic>{},
    );
    final responseEtag = zoneId == null
        ? bundleResponse.headers.value('etag')
        : null;

    await _database.upsertBundle(
      bundle,
      routes,
      syncedAt: syncedAt,
      etag: responseEtag,
    );

    return BootstrapResult(
      meterCount: bundle.meters.length,
      routeCount: routes.length,
      periodCount: bundle.periods.length,
      syncedAt: syncedAt,
    );
  }
}
