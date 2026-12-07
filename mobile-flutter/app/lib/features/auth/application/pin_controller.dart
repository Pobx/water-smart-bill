import 'package:app/features/auth/data/pin_storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PinStatus { unknown, notSet, locked, unlocked }

final pinStorageServiceProvider = Provider<PinStorageService>((ref) {
  return PinStorageService();
});

/// Grace period before backgrounding requires PIN re-entry on resume.
final pinLockGracePeriodProvider = Provider<Duration>((ref) {
  return const Duration(seconds: 30);
});

/// Clock source for PIN lifecycle grace-period calculations (overridable in tests).
final pinClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

final pinControllerProvider = NotifierProvider<PinController, PinStatus>(
  PinController.new,
);

/// Manages 6-digit PIN setup, lock/unlock state, background grace period,
/// and reset on logout.
class PinController extends Notifier<PinStatus> {
  DateTime? _backgroundedAt;

  PinStorageService get _service => ref.read(pinStorageServiceProvider);

  @override
  PinStatus build() => PinStatus.unknown;

  Future<PinStatus> checkStatus() async {
    final exists = await _service.hasPin();
    if (!ref.mounted) return state;
    final next = exists ? PinStatus.locked : PinStatus.notSet;
    state = next;
    return next;
  }

  Future<void> setupPin(String pin) async {
    await _service.setPin(pin);
    if (!ref.mounted) return;
    _backgroundedAt = null;
    state = PinStatus.unlocked;
  }

  Future<PinVerifyResult> unlockWithPin(String pin) async {
    final result = await _service.verifyPin(pin);
    if (!ref.mounted) return result;
    if (result.verified) {
      _backgroundedAt = null;
      state = PinStatus.unlocked;
    } else if (result.lockedOut) {
      _backgroundedAt = null;
      state = PinStatus.notSet;
    }
    return result;
  }

  void handleAppPaused({DateTime? now}) {
    if (state != PinStatus.unlocked) return;
    _backgroundedAt = now ?? ref.read(pinClockProvider)();
  }

  bool shouldLockOnResume({Duration? gracePeriod, DateTime? now}) {
    final pausedAt = _backgroundedAt;
    _backgroundedAt = null;
    if (pausedAt == null || state != PinStatus.unlocked) {
      return false;
    }
    final Duration threshold =
        gracePeriod ?? ref.read(pinLockGracePeriodProvider);
    final elapsed = (now ?? ref.read(pinClockProvider)()).difference(pausedAt);
    if (elapsed >= threshold) {
      lockIfConfigured();
      return true;
    }
    return false;
  }

  void clearBackgroundTimestamp() {
    _backgroundedAt = null;
  }

  void lockIfConfigured() {
    if (state == PinStatus.unlocked) {
      state = PinStatus.locked;
    }
  }

  Future<void> clearPin() async {
    _backgroundedAt = null;
    await _service.clearPin();
    if (!ref.mounted) return;
    state = PinStatus.notSet;
  }
}
