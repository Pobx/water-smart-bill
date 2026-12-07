import 'package:app/features/auth/application/pin_controller.dart';
import 'package:app/features/auth/data/pin_storage_service.dart';
import 'package:app/features/auth/presentation/pin_screen.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThrowingPinKeyValueStore implements PinKeyValueStore {
  int deleteCount = 0;

  @override
  Future<String?> read(String key) async {
    throw PlatformException(
      code: 'read_error',
      message: 'AEADBadTagException: keystore mismatch',
    );
  }

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {
    deleteCount++;
  }
}

class _ThrowingWritePinKeyValueStore implements PinKeyValueStore {
  final Map<String, String> _data = {};
  bool failWrite = true;

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) {
      throw PlatformException(
        code: 'write_error',
        message: 'Android Keystore write failed',
      );
    }
    _data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
  }
}

void main() {
  group('PinStorageService', () {
    test('stores salted SHA-256 hash (never plaintext) and verifies PIN',
        () async {
      final kv = InMemoryPinKeyValueStore();
      final service = PinStorageService(store: kv);

      expect(await service.hasPin(), isFalse);
      await service.setPin('123456');
      expect(await service.hasPin(), isTrue);

      final rawStored = await kv.read('wsb_app_pin_hash');
      expect(rawStored, isNotNull);
      expect(rawStored!.contains('123456'), isFalse);

      final ok = await service.verifyPin('123456');
      expect(ok.verified, isTrue);
      expect(ok.lockedOut, isFalse);
    });

    test('locks out and clears PIN after 5 consecutive wrong attempts',
        () async {
      final kv = InMemoryPinKeyValueStore();
      final service = PinStorageService(store: kv, maxAttempts: 5);
      await service.setPin('654321');

      for (var i = 1; i <= 4; i++) {
        final res = await service.verifyPin('000000');
        expect(res.verified, isFalse);
        expect(res.lockedOut, isFalse);
        expect(res.remainingAttempts, 5 - i);
      }

      final fifth = await service.verifyPin('000000');
      expect(fifth.verified, isFalse);
      expect(fifth.lockedOut, isTrue);
      expect(fifth.remainingAttempts, 0);
      expect(await service.hasPin(), isFalse);
    });

    test('verifyPin clears corrupted storage and returns lockedOut on read error',
        () async {
      final throwingStore = _ThrowingPinKeyValueStore();
      final service = PinStorageService(store: throwingStore);

      final result = await service.verifyPin('123456');

      expect(result.verified, isFalse);
      expect(result.lockedOut, isTrue);
      expect(result.remainingAttempts, 0);
      expect(throwingStore.deleteCount, greaterThanOrEqualTo(1));
    });

    test('verifyPin handles PlatformException on failed-attempt write gracefully',
        () async {
      final store = _ThrowingWritePinKeyValueStore()..failWrite = false;
      final service = PinStorageService(store: store, maxAttempts: 5);
      await service.setPin('123456');

      store.failWrite = true;
      final result = await service.verifyPin('000000');

      expect(result.verified, isFalse);
      expect(result.lockedOut, isFalse);
      expect(result.remainingAttempts, 4);
    });
  });

  group('PinController background grace period', () {
    test('does not lock when resumed within grace period (< 30s)', () async {
      final kv = InMemoryPinKeyValueStore();
      final service = PinStorageService(store: kv);
      await service.setPin('123456');

      final container = ProviderContainer(
        overrides: [pinStorageServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final controller = container.read(pinControllerProvider.notifier);
      await controller.checkStatus();
      await controller.unlockWithPin('123456');
      expect(container.read(pinControllerProvider), PinStatus.unlocked);

      final t0 = DateTime.utc(2026, 12, 7, 10, 0, 0);
      controller.handleAppPaused(now: t0);
      final locked = controller.shouldLockOnResume(
        now: t0.add(const Duration(seconds: 29)),
      );

      expect(locked, isFalse);
      expect(container.read(pinControllerProvider), PinStatus.unlocked);
    });

    test('locks when resumed at or after grace period (>= 30s)', () async {
      final kv = InMemoryPinKeyValueStore();
      final service = PinStorageService(store: kv);
      await service.setPin('123456');

      final container = ProviderContainer(
        overrides: [pinStorageServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final controller = container.read(pinControllerProvider.notifier);
      await controller.checkStatus();
      await controller.unlockWithPin('123456');
      expect(container.read(pinControllerProvider), PinStatus.unlocked);

      final t0 = DateTime.utc(2026, 12, 7, 10, 0, 0);
      controller.handleAppPaused(now: t0);
      final locked = controller.shouldLockOnResume(
        now: t0.add(const Duration(seconds: 30)),
      );

      expect(locked, isTrue);
      expect(container.read(pinControllerProvider), PinStatus.locked);
    });
  });

  group('PIN Screens', () {
    testWidgets('PinSetupScreen sets 6-digit PIN in 2 steps and calls onCompleted',
        (tester) async {
      final kv = InMemoryPinKeyValueStore();
      final service = PinStorageService(store: kv);
      var completed = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [pinStorageServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: PinSetupScreen(onCompleted: () => completed = true),
          ),
        ),
      );

      expect(find.text('ตั้งรหัส PIN 6 หลัก'), findsOneWidget);
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      expect(find.text('ยืนยันรหัส PIN 6 หลัก'), findsOneWidget);

      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(completed, isTrue);
      expect(await service.hasPin(), isTrue);
    });

    testWidgets('PinLockScreen unlocks on correct PIN', (tester) async {
      final kv = InMemoryPinKeyValueStore();
      final service = PinStorageService(store: kv);
      await service.setPin('246810');
      var unlocked = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [pinStorageServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: PinLockScreen(
              onUnlocked: () => unlocked = true,
              onForceRelogin: (_) {},
            ),
          ),
        ),
      );

      for (final d in ['2', '4', '6', '8', '1', '0']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(unlocked, isTrue);
    });

    testWidgets(
        'PinSetupScreen catches Keystore write error and displays Thai error feedback',
        (tester) async {
      final store = _ThrowingWritePinKeyValueStore()..failWrite = true;
      final service = PinStorageService(store: store);
      var completed = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [pinStorageServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: PinSetupScreen(onCompleted: () => completed = true),
          ),
        ),
      );

      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(completed, isFalse);
      expect(find.textContaining('ไม่สามารถบันทึกรหัส PIN'), findsOneWidget);
    });
  });
}
