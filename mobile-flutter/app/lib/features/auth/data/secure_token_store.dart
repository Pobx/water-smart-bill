import 'dart:convert';

import 'package:app/features/auth/domain/auth_models.dart';
import 'package:app/features/auth/domain/auth_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists [AuthSession] as JSON in hardware-backed Android Keystore / iOS Keychain.
class SecureTokenStore implements TokenStore {
  SecureTokenStore({
    FlutterSecureStorage? storage,
    this.storageKey = defaultStorageKey,
  }) : _storage = storage ?? const FlutterSecureStorage();

  static const String defaultStorageKey = 'water_smart_bill.auth_session.v1';

  final FlutterSecureStorage _storage;
  final String storageKey;

  @override
  Future<AuthSession?> readSession() async {
    final String? raw;
    try {
      raw = await _storage.read(key: storageKey);
    } catch (_) {
      // Android Keystore / Auto Backup mismatch (e.g. AEADBadTagException)
      // or platform channel failure: clear corrupted entry and fall back to login.
      await clearSession();
      return null;
    }

    if (raw == null || raw.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await clearSession();
        return null;
      }
      return AuthSession.fromJson(decoded);
    } on FormatException {
      await clearSession();
      return null;
    } on TypeError {
      await clearSession();
      return null;
    }
  }

  @override
  Future<void> writeSession(AuthSession session) async {
    final encoded = jsonEncode(session.toJson());
    try {
      await _storage.write(key: storageKey, value: encoded);
    } catch (_) {
      // Recover once from Android Keystore corruption by deleting stale entry
      // and retrying before surfacing a typed AuthFailure.
      await clearSession();
      try {
        await _storage.write(key: storageKey, value: encoded);
      } catch (_) {
        throw const ServerFailure(
          'ไม่สามารถบันทึกข้อมูลการเข้าสู่ระบบในพื้นที่ปลอดภัยได้ กรุณาลองใหม่อีกครั้ง',
        );
      }
    }
  }

  @override
  Future<void> clearSession() async {
    try {
      await _storage.delete(key: storageKey);
    } catch (_) {
      // Best-effort cleanup when Keystore is corrupted or unavailable.
    }
  }
}
