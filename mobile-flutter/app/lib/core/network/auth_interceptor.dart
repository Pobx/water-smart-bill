import 'package:app/features/auth/domain/auth_models.dart';
import 'package:dio/dio.dart';

/// Dio [QueuedInterceptor] that attaches Bearer access tokens and performs a
/// single-flight token refresh + single replay on HTTP 401.
///
/// Security (`evidence-hygiene`): Never logs Authorization headers, tokens, or PII.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required Dio dio,
    required Future<String?> Function() getAccessToken,
    required Future<AuthSession?> Function() refreshSession,
  })  : _dio = dio,
        _getAccessToken = getAccessToken,
        _refreshSession = refreshSession;

  static const String _retriedExtraKey = '_auth_interceptor_retried';

  final Dio _dio;
  final Future<String?> Function() _getAccessToken;
  final Future<AuthSession?> Function() _refreshSession;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final alreadyHasAuth = options.headers['Authorization'] != null;
    if (!alreadyHasAuth) {
      final token = await _getAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final alreadyRetried = err.requestOptions.extra[_retriedExtraKey] == true;

    if (statusCode != 401 || alreadyRetried) {
      handler.next(err);
      return;
    }

    final refreshed = await _refreshSession();
    if (refreshed == null || refreshed.accessToken.isEmpty) {
      handler.next(err);
      return;
    }

    final retryHeaders = Map<String, dynamic>.from(err.requestOptions.headers)
      ..['Authorization'] = 'Bearer ${refreshed.accessToken}';
    final retryExtra = Map<String, dynamic>.from(err.requestOptions.extra)
      ..[_retriedExtraKey] = true;

    final retryOptions = err.requestOptions.copyWith(
      headers: retryHeaders,
      extra: retryExtra,
    );

    // Replay through a separate Dio sharing options & adapter so a 401 on the
    // replayed request does not deadlock this QueuedInterceptor's error queue.
    final replayDio = Dio(_dio.options)
      ..httpClientAdapter = _dio.httpClientAdapter;

    try {
      final response = await replayDio.fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }
}
