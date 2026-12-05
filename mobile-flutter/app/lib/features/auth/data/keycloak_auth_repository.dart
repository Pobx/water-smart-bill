import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/core/config/app_config.dart';
import 'package:app/features/auth/domain/auth_models.dart';
import 'package:app/features/auth/domain/auth_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_appauth/flutter_appauth.dart';

/// Keycloak OIDC PKCE configuration for the `water-mobile` public client.
class KeycloakConfig {
  const KeycloakConfig({
    this.issuer = defaultIssuer,
    this.clientId = defaultClientId,
    this.redirectUrl = defaultRedirectUrl,
    this.postLogoutRedirectUrl = defaultPostLogoutRedirectUrl,
    this.scopes = defaultScopes,
  });

  static const String defaultIssuer = AppConfig.keycloakIssuer;
  static const String defaultClientId = 'water-mobile';
  static const String defaultRedirectUrl =
      'th.go.watersmartbill://oauth/callback';
  static const String defaultPostLogoutRedirectUrl =
      'th.go.watersmartbill://oauth/logout';
  static const List<String> defaultScopes = <String>[
    'openid',
    'profile',
    'offline_access',
  ];

  final String issuer;
  final String clientId;
  final String redirectUrl;
  final String postLogoutRedirectUrl;
  final List<String> scopes;
}

/// Thin result DTO returned by [OidcClient] so [KeycloakAuthRepository] is unit-testable.
class OidcTokenResult {
  const OidcTokenResult({
    required this.accessToken,
    required this.refreshToken,
    this.idToken,
    required this.accessTokenExpirationDateTime,
  });

  final String accessToken;
  final String refreshToken;
  final String? idToken;
  final DateTime accessTokenExpirationDateTime;
}

/// Injectable wrapper around [FlutterAppAuth].
abstract interface class OidcClient {
  Future<OidcTokenResult?> authorizeAndExchangeCode(KeycloakConfig config);

  Future<OidcTokenResult?> refreshToken({
    required KeycloakConfig config,
    required String refreshToken,
  });

  Future<void> endSession({
    required KeycloakConfig config,
    required String idToken,
  });
}

/// Production [OidcClient] backed by [FlutterAppAuth].
class FlutterAppAuthOidcClient implements OidcClient {
  FlutterAppAuthOidcClient({FlutterAppAuth? appAuth})
      : _appAuth = appAuth ?? const FlutterAppAuth();

  final FlutterAppAuth _appAuth;

  @override
  Future<OidcTokenResult?> authorizeAndExchangeCode(
    KeycloakConfig config,
  ) async {
    final allowInsecure = config.issuer.startsWith('http://');
    final response = await _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        config.clientId,
        config.redirectUrl,
        issuer: config.issuer,
        scopes: config.scopes,
        allowInsecureConnections: allowInsecure,
      ),
    );
    return _mapTokenResponse(
      accessToken: response.accessToken,
      refreshToken: response.refreshToken,
      idToken: response.idToken,
      expiration: response.accessTokenExpirationDateTime,
    );
  }

  @override
  Future<OidcTokenResult?> refreshToken({
    required KeycloakConfig config,
    required String refreshToken,
  }) async {
    final allowInsecure = config.issuer.startsWith('http://');
    final response = await _appAuth.token(
      TokenRequest(
        config.clientId,
        config.redirectUrl,
        issuer: config.issuer,
        refreshToken: refreshToken,
        scopes: config.scopes,
        allowInsecureConnections: allowInsecure,
      ),
    );
    return _mapTokenResponse(
      accessToken: response.accessToken,
      refreshToken: response.refreshToken ?? refreshToken,
      idToken: response.idToken,
      expiration: response.accessTokenExpirationDateTime,
    );
  }

  @override
  Future<void> endSession({
    required KeycloakConfig config,
    required String idToken,
  }) async {
    final allowInsecure = config.issuer.startsWith('http://');
    await _appAuth.endSession(
      EndSessionRequest(
        idTokenHint: idToken,
        postLogoutRedirectUrl: config.postLogoutRedirectUrl,
        issuer: config.issuer,
        allowInsecureConnections: allowInsecure,
      ),
    );
  }

  OidcTokenResult? _mapTokenResponse({
    required String? accessToken,
    required String? refreshToken,
    required String? idToken,
    required DateTime? expiration,
  }) {
    if (accessToken == null ||
        accessToken.isEmpty ||
        refreshToken == null ||
        refreshToken.isEmpty) {
      return null;
    }
    return OidcTokenResult(
      accessToken: accessToken,
      refreshToken: refreshToken,
      idToken: idToken,
      accessTokenExpirationDateTime: (expiration ??
              DateTime.now().toUtc().add(const Duration(minutes: 5)))
          .toUtc(),
    );
  }
}

/// Keycloak PKCE implementation of [AuthRepository].
class KeycloakAuthRepository implements AuthRepository {
  KeycloakAuthRepository({
    OidcClient? oidcClient,
    KeycloakConfig config = const KeycloakConfig(),
  })  : _oidcClient = oidcClient ?? FlutterAppAuthOidcClient(),
        _config = config;

  final OidcClient _oidcClient;
  final KeycloakConfig _config;

  @override
  Future<AuthSession> loginWithPassword({
    required String username,
    required String password,
  }) {
    throw const InvalidGrantFailure(
      'KeycloakAuthRepository uses PKCE browser flow',
    );
  }

  @override
  Future<AuthSession> loginWithPkce() async {
    try {
      final result = await _oidcClient.authorizeAndExchangeCode(_config);
      if (result == null) {
        throw const CancelledFailure();
      }
      return _toSession(result);
    } on AuthFailure {
      rethrow;
    } on SocketException {
      throw const NetworkOfflineFailure();
    } on TimeoutException {
      throw const NetworkOfflineFailure();
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  @override
  Future<AuthSession> refreshSession(String refreshToken) async {
    if (refreshToken.isEmpty) {
      throw const InvalidGrantFailure();
    }
    try {
      final result = await _oidcClient.refreshToken(
        config: _config,
        refreshToken: refreshToken,
      );
      if (result == null) {
        throw const InvalidGrantFailure();
      }
      return _toSession(result);
    } on AuthFailure {
      rethrow;
    } on SocketException {
      throw const NetworkOfflineFailure();
    } on TimeoutException {
      throw const NetworkOfflineFailure();
    } on PlatformException catch (e) {
      throw _mapPlatformException(e, isRefresh: true);
    }
  }

  @override
  Future<void> logoutRemote({String? idToken}) async {
    if (idToken == null || idToken.isEmpty) {
      return;
    }
    try {
      await _oidcClient.endSession(config: _config, idToken: idToken);
    } on SocketException {
      throw const NetworkOfflineFailure();
    } on TimeoutException {
      throw const NetworkOfflineFailure();
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  AuthSession _toSession(OidcTokenResult result) {
    final claims = _extractJwtClaims(result.accessToken) ??
        (result.idToken != null ? _extractJwtClaims(result.idToken!) : null) ??
        const <String, dynamic>{};

    final username = (claims['preferred_username'] as String?) ??
        (claims['sub'] as String?) ??
        'field_reader';

    final roles = _extractRoles(claims);
    final orgId = claims['org_id'] as String?;

    return AuthSession(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      idToken: result.idToken,
      expiresAt: result.accessTokenExpirationDateTime.toUtc(),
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

  AuthFailure _mapPlatformException(
    PlatformException e, {
    bool isRefresh = false,
  }) {
    final combined = '${e.code} ${e.message ?? ''}'.toLowerCase();

    if (combined.contains('cancel') || combined.contains('user_cancelled')) {
      return const CancelledFailure();
    }

    if (combined.contains('invalid_grant') ||
        combined.contains('invalid_token') ||
        combined.contains('unauthorized') ||
        combined.contains('session not active')) {
      return const InvalidGrantFailure();
    }

    if (combined.contains('network') ||
        combined.contains('timeout') ||
        combined.contains('unable to resolve host') ||
        combined.contains('failed to connect') ||
        combined.contains('connection') ||
        combined.contains('offline') ||
        combined.contains('ioexception')) {
      return const NetworkOfflineFailure();
    }

    return isRefresh
        ? const NetworkOfflineFailure()
        : const InvalidGrantFailure();
  }
}
