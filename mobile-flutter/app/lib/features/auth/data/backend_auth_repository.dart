import 'dart:convert';

import 'package:app/core/auth/device_identity.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/features/auth/domain/auth_models.dart';
import 'package:app/features/auth/domain/auth_repository.dart';
import 'package:dio/dio.dart';

/// Native mobile authentication repository backed by the Go Backend BFF
/// (`POST /api/v1/auth/login` and `POST /api/v1/auth/refresh`).
///
/// Security (`evidence-hygiene`): Never logs passwords, refresh tokens, or
/// access tokens.
class BackendAuthRepository implements AuthRepository {
  BackendAuthRepository({
    Dio? dio,
    DeviceIdentityService? deviceIdentity,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
              ),
            ),
        _deviceIdentity = deviceIdentity ?? DeviceIdentityService();

  final Dio _dio;
  final DeviceIdentityService _deviceIdentity;

  @override
  Future<AuthSession> loginWithPkce() {
    throw const InvalidGrantFailure(
      'กรุณาเข้าสู่ระบบด้วยชื่อผู้ใช้งานและรหัสผ่าน',
    );
  }

  @override
  Future<AuthSession> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final deviceId = await _deviceIdentity.getOrCreateDeviceId();
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/api/v1/auth/login',
        data: <String, dynamic>{
          'username': username.trim(),
          'password': password,
          'device_id': deviceId,
        },
        options: Options(headers: {'X-Device-Id': deviceId}),
      );
      return _parseTokenResponse(resp.data);
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        unauthorizedFallback: 'ชื่อผู้ใช้งานหรือรหัสผ่านไม่ถูกต้อง',
      );
    }
  }

  @override
  Future<AuthSession> refreshSession(String refreshToken) async {
    final deviceId = await _deviceIdentity.getOrCreateDeviceId();
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: <String, dynamic>{
          'refresh_token': refreshToken,
          'device_id': deviceId,
        },
        options: Options(headers: {'X-Device-Id': deviceId}),
      );
      return _parseTokenResponse(resp.data, fallbackRefreshToken: refreshToken);
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        unauthorizedFallback: 'เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่',
      );
    }
  }

  @override
  Future<void> logoutRemote({String? idToken}) async {
    // Local token clearing is authoritative; backend logout is best-effort.
  }

  AuthSession _parseTokenResponse(
    Map<String, dynamic>? data, {
    String? fallbackRefreshToken,
  }) {
    final accessToken = (data?['access_token'] as String? ?? '').trim();
    final refreshToken =
        (data?['refresh_token'] as String? ?? fallbackRefreshToken ?? '').trim();
    final idToken = (data?['id_token'] as String? ?? '').trim();
    final expiresIn = (data?['expires_in'] as num?)?.toInt() ?? 300;
    if (accessToken.isEmpty) {
      throw const InvalidGrantFailure('ไม่ได้รับโทเคนจากเซิร์ฟเวอร์');
    }
    final claims = _extractJwtClaims(accessToken) ??
        (idToken.isNotEmpty ? _extractJwtClaims(idToken) : null) ??
        const <String, dynamic>{};
    final username = (claims['preferred_username'] as String?) ??
        (claims['sub'] as String?) ??
        'field_reader';
    final roles = _extractRoles(claims);
    final rawOrgId = claims['org_id'];
    final orgId = rawOrgId?.toString();

    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      idToken: idToken.isEmpty ? null : idToken,
      expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
      username: username,
      roles: roles,
      orgId: orgId,
    );
  }

  List<String> _extractRoles(Map<String, dynamic> claims) {
    final realmAccess = claims['realm_access'];
    if (realmAccess is Map<String, dynamic>) {
      final rawRoles = realmAccess['roles'];
      if (rawRoles is List) {
        return rawRoles.whereType<String>().toList(growable: false);
      }
    }
    return const <String>[];
  }

  Map<String, dynamic>? _extractJwtClaims(String token) {
    final parts = token.split('.');
    if (parts.length != 3) {
      return null;
    }
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final jsonMap = jsonDecode(decoded);
      if (jsonMap is Map<String, dynamic>) {
        return jsonMap;
      }
      return null;
    } on FormatException {
      return null;
    }
  }

  AuthFailure _mapDioError(
    DioException e, {
    required String unauthorizedFallback,
  }) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (status == null ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const NetworkOfflineFailure(
        'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้ กรุณาตรวจสอบอินเทอร์เน็ตหรือ Wi-Fi',
      );
    }
    if (status == 401 || status == 400) {
      final detail = data is Map
          ? (data['message'] as String? ??
              data['detail'] as String? ??
              unauthorizedFallback)
          : unauthorizedFallback;
      return InvalidGrantFailure(detail);
    }
    if (status == 429) {
      return const ServerFailure(
        'มีคำขอจำนวนมาก กรุณารอสักครู่แล้วลองใหม่อีกครั้ง',
      );
    }
    if (status >= 500 || status == 408) {
      return ServerFailure(
        'เซิร์ฟเวอร์ขัดข้องชั่วคราว (HTTP $status) กรุณาลองใหม่',
      );
    }
    return ServerFailure('ไม่สามารถดำเนินการได้ (HTTP $status) กรุณาลองใหม่');
  }
}
