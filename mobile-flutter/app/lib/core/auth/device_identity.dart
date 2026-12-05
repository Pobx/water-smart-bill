import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Persists a unique device identifier in secure storage for single-device
/// session enforcement (`X-Device-Id` header).
class DeviceIdentityService {
  DeviceIdentityService({
    FlutterSecureStorage? storage,
    Uuid? uuid,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _uuid = uuid ?? const Uuid();

  static const String _storageKey = 'wsb_device_id';

  final FlutterSecureStorage _storage;
  final Uuid _uuid;
  String? _cached;

  Future<String> getOrCreateDeviceId() async {
    if (_cached != null && _cached!.isNotEmpty) {
      return _cached!;
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _cached = _uuid.v4();
      return _cached!;
    }
    try {
      final existing = await _storage.read(key: _storageKey);
      if (existing != null && existing.trim().isNotEmpty) {
        _cached = existing.trim();
        return _cached!;
      }
      final generated = _uuid.v4();
      await _storage.write(key: _storageKey, value: generated);
      _cached = generated;
      return generated;
    } catch (_) {
      _cached ??= _uuid.v4();
      return _cached!;
    }
  }
}

final deviceIdentityServiceProvider = Provider<DeviceIdentityService>((ref) {
  return DeviceIdentityService();
});
