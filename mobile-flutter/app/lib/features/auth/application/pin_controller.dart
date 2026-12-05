import 'package:app/features/auth/data/pin_storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PinStatus { unknown, notSet, locked, unlocked }

final pinStorageServiceProvider = Provider<PinStorageService>((ref) {
  return PinStorageService();
});

final pinControllerProvider = NotifierProvider<PinController, PinStatus>(
  PinController.new,
);

/// Manages 6-digit PIN setup, lock/unlock state, and reset on logout.
class PinController extends Notifier<PinStatus> {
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
    state = PinStatus.unlocked;
  }

  Future<PinVerifyResult> unlockWithPin(String pin) async {
    final result = await _service.verifyPin(pin);
    if (!ref.mounted) return result;
    if (result.verified) {
      state = PinStatus.unlocked;
    } else if (result.lockedOut) {
      state = PinStatus.notSet;
    }
    return result;
  }

  void lockIfConfigured() {
    if (state == PinStatus.unlocked) {
      state = PinStatus.locked;
    }
  }

  Future<void> clearPin() async {
    await _service.clearPin();
    if (!ref.mounted) return;
    state = PinStatus.notSet;
  }
}
