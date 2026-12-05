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
    Future<String?> Function()? getDeviceId,
    Future<void> Function(String reason)? onSessionRevoked,
  })  : _dio = dio,
        _getAccessToken = getAccessToken,
        _refreshSession = refreshSession,
        _getDeviceId = getDeviceId,
        _onSessionRevoked = onSessionRevoked;

  static const String _retriedExtraKey = '_auth_interceptor_retried';
  static const String sessionRevokedOtherDeviceCode =
      'SESSION_REVOKED_OTHER_DEVICE';

  final Dio _dio;
  final Future<String?> Function() _getAccessToken;
  final Future<AuthSession?> Function() _refreshSession;
  final Future<String?> Function()? _getDeviceId;
  final Future<void> Function(String reason)? _onSessionRevoked;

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
    if (options.headers['X-Device-Id'] == null && _getDeviceId != null) {
      final deviceId = await _getDeviceId();
      if (deviceId != null && deviceId.isNotEmpty) {
        options.headers['X-Device-Id'] = deviceId;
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

    // Single-device revocation: never refresh — immediately force auto-logout.
    if (statusCode == 401 && _isRevokedByOtherDevice(err.response?.data)) {
      final data = err.response?.data;
      final message = (data is Map && data['message'] is String)
          ? data['message'] as String
          : 'บัญชีนี้ถูกเข้าสู่ระบบจากอุปกรณ์อื่น ระบบออกจากระบบอัตโนมัติ';
      await _onSessionRevoked?.call(message);
      handler.next(err);
      return;
    }

    if (statusCode != 401 || alreadyRetried) {
      handler.next(err);
      return;
    }

    final failedAuthHeader =
        err.requestOptions.headers['Authorization'] as String?;

    String? nextAccessToken;
    try {
      final latestToken = await _getAccessToken();
      if (latestToken != null &&
          latestToken.isNotEmpty &&
          failedAuthHeader != 'Bearer $latestToken') {
        nextAccessToken = latestToken;
      } else {
        final refreshed = await _refreshSession();
        if (refreshed != null && refreshed.accessToken.isNotEmpty) {
          nextAccessToken = refreshed.accessToken;
        }
      }
    } catch (_) {
      handler.next(err);
      return;
    }

    if (nextAccessToken == null || nextAccessToken.isEmpty) {
      handler.next(err);
      return;
    }

    final retryHeaders = Map<String, dynamic>.from(err.requestOptions.headers)
      ..['Authorization'] = 'Bearer $nextAccessToken';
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

  static bool _isRevokedByOtherDevice(dynamic responseData) {
    if (responseData is Map) {
      return responseData['code'] == sessionRevokedOtherDeviceCode;
    }
    return false;
  }
}
