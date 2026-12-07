import 'package:flutter/foundation.dart';

/// Immutable authenticated session persisted in hardware-backed secure storage.
@immutable
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    this.idToken,
    required this.expiresAt,
    required this.username,
    required this.roles,
    this.orgId,
  });

  final String accessToken;
  final String refreshToken;
  final String? idToken;
  final DateTime expiresAt;
  final String username;
  final List<String> roles;
  final String? orgId;

  bool isExpired({DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc();
    return !expiresAt.toUtc().isAfter(current);
  }

  AuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    String? idToken,
    DateTime? expiresAt,
    String? username,
    List<String>? roles,
    String? orgId,
  }) {
    return AuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      idToken: idToken ?? this.idToken,
      expiresAt: expiresAt ?? this.expiresAt,
      username: username ?? this.username,
      roles: roles ?? this.roles,
      orgId: orgId ?? this.orgId,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'idToken': idToken,
      'expiresAt': expiresAt.toUtc().toIso8601String(),
      'username': username,
      'roles': roles,
      'orgId': orgId,
    };
  }

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'];
    final parsedRoles = rawRoles is List
        ? rawRoles.whereType<String>().toList(growable: false)
        : const <String>[];

    return AuthSession(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      idToken: json['idToken'] as String?,
      expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
      username: json['username'] as String,
      roles: parsedRoles,
      orgId: json['orgId'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthSession &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken &&
        other.idToken == idToken &&
        other.expiresAt.toUtc() == expiresAt.toUtc() &&
        other.username == username &&
        listEquals(other.roles, roles) &&
        other.orgId == orgId;
  }

  @override
  int get hashCode => Object.hash(
        accessToken,
        refreshToken,
        idToken,
        expiresAt.toUtc(),
        username,
        Object.hashAll(roles),
        orgId,
      );

  /// Intentionally redacts all OAuth/OIDC tokens (evidence-hygiene).
  @override
  String toString() {
    return 'AuthSession(username: $username, orgId: $orgId, '
        'roles: $roles, expiresAt: ${expiresAt.toUtc().toIso8601String()}, '
        'tokens: [REDACTED])';
  }
}

/// Authentication state machine for the Field Reader app.
@immutable
sealed class AuthState {
  const AuthState();
}

final class AuthLoading extends AuthState {
  const AuthLoading();
}

final class AuthAuthenticated extends AuthState {
  const AuthAuthenticated(this.session);

  final AuthSession session;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AuthAuthenticated && other.session == session);

  @override
  int get hashCode => session.hashCode;
}

final class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated({this.lastFailure});

  final AuthFailure? lastFailure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AuthUnauthenticated && other.lastFailure == lastFailure);

  @override
  int get hashCode => lastFailure.hashCode;
}

/// Typed authentication failures.
@immutable
sealed class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other.runtimeType == runtimeType &&
          other is AuthFailure &&
          other.message == message);

  @override
  int get hashCode => Object.hash(runtimeType, message);
}

final class NetworkOfflineFailure extends AuthFailure {
  const NetworkOfflineFailure([
    super.message = 'ไม่สามารถเชื่อมต่อเครือข่ายได้ในขณะนี้',
  ]);
}

/// Transient server or rate-limit failure (HTTP 5xx / 429 / storage error)
/// that MUST NOT wipe local auth tokens during offline-first refresh.
final class ServerFailure extends AuthFailure {
  const ServerFailure([
    super.message = 'เซิร์ฟเวอร์ขัดข้องชั่วคราว กรุณาลองใหม่อีกครั้ง',
  ]);
}

final class InvalidGrantFailure extends AuthFailure {
  const InvalidGrantFailure([
    super.message = 'เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่อีกครั้ง',
  ]);
}

final class CancelledFailure extends AuthFailure {
  const CancelledFailure([
    super.message = 'ยกเลิกการเข้าสู่ระบบ',
  ]);
}

final class PendingSyncLogoutBlockedFailure extends AuthFailure {
  const PendingSyncLogoutBlockedFailure([
    super.message =
        'ไม่สามารถออกจากระบบได้ เนื่องจากยังมีข้อมูลจดมิเตอร์รอซิงค์ขึ้นเซิร์ฟเวอร์',
  ]);
}
