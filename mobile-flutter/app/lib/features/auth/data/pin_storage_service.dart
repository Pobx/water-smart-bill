import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key-value secure storage abstraction for unit testing without platform channels.
abstract interface class PinKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecurePinKeyValueStore implements PinKeyValueStore {
  SecurePinKeyValueStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemoryPinKeyValueStore implements PinKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

class PinVerifyResult {
  const PinVerifyResult({
    required this.verified,
    required this.remainingAttempts,
    required this.lockedOut,
  });

  final bool verified;
  final int remainingAttempts;
  final bool lockedOut;
}

class PinStorageException implements Exception {
  const PinStorageException(this.message);

  final String message;

  @override
  String toString() => 'PinStorageException: $message';
}

/// Stores and verifies a 6-digit app PIN using a random salt + SHA-256 hash.
/// Never stores plaintext PINs. Locks out after [maxAttempts] wrong tries.
class PinStorageService {
  PinStorageService({
    PinKeyValueStore? store,
    this.maxAttempts = 5,
  }) : _store = store ?? SecurePinKeyValueStore();

  static const int pinLength = 6;
  static const String _hashKey = 'wsb_app_pin_hash';
  static const String _attemptsKey = 'wsb_app_pin_failed_attempts';

  final PinKeyValueStore _store;
  final int maxAttempts;

  Future<bool> hasPin() async {
    try {
      final stored = await _store.read(_hashKey);
      return stored != null && stored.contains(':');
    } catch (_) {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    if (!_isValidPinFormat(pin)) {
      throw ArgumentError('PIN must be exactly $pinLength digits.');
    }
    final salt = _generateSalt();
    final digest = _hashPin(salt, pin);
    try {
      await _store.write(_hashKey, '$salt:$digest');
    } catch (_) {
      await clearPin();
      try {
        await _store.write(_hashKey, '$salt:$digest');
      } catch (_) {
        throw const PinStorageException(
          'ไม่สามารถบันทึกรหัส PIN ในพื้นที่ปลอดภัยได้ กรุณาลองใหม่อีกครั้ง',
        );
      }
    }
    try {
      await _store.delete(_attemptsKey);
    } catch (_) {
      // Best-effort counter reset.
    }
  }

  Future<PinVerifyResult> verifyPin(String pin) async {
    final String? stored;
    try {
      stored = await _store.read(_hashKey);
    } catch (_) {
      await clearPin();
      return const PinVerifyResult(
        verified: false,
        remainingAttempts: 0,
        lockedOut: true,
      );
    }

    if (stored == null || !stored.contains(':')) {
      return const PinVerifyResult(
        verified: false,
        remainingAttempts: 0,
        lockedOut: true,
      );
    }

    final parts = stored.split(':');
    final salt = parts[0];
    final expectedDigest = parts[1];
    final actualDigest = _hashPin(salt, pin);

    if (_constantTimeEquals(expectedDigest, actualDigest)) {
      try {
        await _store.delete(_attemptsKey);
      } catch (_) {}
      return PinVerifyResult(
        verified: true,
        remainingAttempts: maxAttempts,
        lockedOut: false,
      );
    }

    int prevAttempts = 0;
    try {
      prevAttempts = int.tryParse(await _store.read(_attemptsKey) ?? '') ?? 0;
    } catch (_) {
      prevAttempts = 0;
    }
    final nextAttempts = prevAttempts + 1;
    final remaining = max(0, maxAttempts - nextAttempts);
    final lockedOut = remaining == 0;

    if (lockedOut) {
      await clearPin();
    } else {
      try {
        await _store.write(_attemptsKey, nextAttempts.toString());
      } catch (_) {
        // Best-effort persistence when Keystore write fails transiently.
      }
    }

    return PinVerifyResult(
      verified: false,
      remainingAttempts: remaining,
      lockedOut: lockedOut,
    );
  }

  Future<void> clearPin() async {
    try {
      await _store.delete(_hashKey);
      await _store.delete(_attemptsKey);
    } catch (_) {}
  }

  static bool _isValidPinFormat(String pin) =>
      pin.length == pinLength && RegExp(r'^\d{6}$').hasMatch(pin);

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String _hashPin(String salt, String pin) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
