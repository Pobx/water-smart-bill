import 'dart:async';

import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/auth/auth.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockTokenStore extends Mock implements TokenStore {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _OkAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString('{"ok":true}', 200);
  }
}

void main() {
  final sampleSession = AuthSession(
    accessToken: 'test-access-token',
    refreshToken: 'test-refresh-token',
    idToken: 'test-id-token',
    expiresAt: DateTime.utc(2026, 12, 8, 12, 0, 0),
    username: 'reader01',
    roles: const ['field_reader'],
    orgId: 'org-001',
  );

  Dio createOkDio() {
    final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'));
    dio.httpClientAdapter = _OkAdapter();
    return dio;
  }

  group('Startup /splash boot route', () {
    testWidgets(
        'starts on /splash while restoring session (no /login flash), then routes to /pin/unlock when session and PIN exist',
        (tester) async {
      final tokenStore = _MockTokenStore();
      final authRepo = _MockAuthRepository();
      final sessionCompleter = Completer<AuthSession?>();
      when(() => tokenStore.readSession())
          .thenAnswer((_) => sessionCompleter.future);

      final pinKv = InMemoryPinKeyValueStore();
      final pinService = PinStorageService(store: pinKv);
      await pinService.setPin('123456');

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            requireAuthOnStartProvider.overrideWithValue(true),
            tokenStoreProvider.overrideWithValue(tokenStore),
            authRepositoryProvider.overrideWithValue(authRepo),
            pinStorageServiceProvider.overrideWithValue(pinService),
            appDatabaseProvider.overrideWithValue(db),
            apiDioProvider.overrideWithValue(createOkDio()),
          ],
          child: const WaterSmartBillApp(),
        ),
      );

      // Before restoreSession completes, /splash is shown and LoginScreen is NOT.
      expect(find.byKey(const Key('auth_splash_screen')), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      sessionCompleter.complete(sampleSession);
      await tester.pumpAndSettle();

      expect(find.byType(PinLockScreen), findsOneWidget);
    });

    testWidgets('routes to /pin/setup when session exists but PIN is not set',
        (tester) async {
      final tokenStore = _MockTokenStore();
      final authRepo = _MockAuthRepository();
      when(() => tokenStore.readSession())
          .thenAnswer((_) async => sampleSession);

      final pinKv = InMemoryPinKeyValueStore();
      final pinService = PinStorageService(store: pinKv);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            requireAuthOnStartProvider.overrideWithValue(true),
            tokenStoreProvider.overrideWithValue(tokenStore),
            authRepositoryProvider.overrideWithValue(authRepo),
            pinStorageServiceProvider.overrideWithValue(pinService),
            appDatabaseProvider.overrideWithValue(db),
            apiDioProvider.overrideWithValue(createOkDio()),
          ],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PinSetupScreen), findsOneWidget);
    });

    testWidgets('routes to /login when no session is stored', (tester) async {
      final tokenStore = _MockTokenStore();
      final authRepo = _MockAuthRepository();
      when(() => tokenStore.readSession()).thenAnswer((_) async => null);

      final pinKv = InMemoryPinKeyValueStore();
      final pinService = PinStorageService(store: pinKv);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            requireAuthOnStartProvider.overrideWithValue(true),
            tokenStoreProvider.overrideWithValue(tokenStore),
            authRepositoryProvider.overrideWithValue(authRepo),
            pinStorageServiceProvider.overrideWithValue(pinService),
            appDatabaseProvider.overrideWithValue(db),
            apiDioProvider.overrideWithValue(createOkDio()),
          ],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('Background -> Resume PIN lock', () {
    testWidgets(
        'locks on resume after grace period and returns to /reading/10 after PIN unlock',
        (tester) async {
      final tokenStore = _MockTokenStore();
      final authRepo = _MockAuthRepository();
      when(() => tokenStore.readSession())
          .thenAnswer((_) async => sampleSession);

      final pinKv = InMemoryPinKeyValueStore();
      final pinService = PinStorageService(store: pinKv);
      await pinService.setPin('246810');

      var now = DateTime.utc(2026, 12, 7, 10, 0, 0);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          requireAuthOnStartProvider.overrideWithValue(true),
          tokenStoreProvider.overrideWithValue(tokenStore),
          authRepositoryProvider.overrideWithValue(authRepo),
          pinStorageServiceProvider.overrideWithValue(pinService),
          pinClockProvider.overrideWithValue(() => now),
          pinLockGracePeriodProvider
              .overrideWithValue(const Duration(seconds: 30)),
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(createOkDio()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Cold start lands on /pin/unlock; unlock with PIN first.
      expect(find.byType(PinLockScreen), findsOneWidget);
      for (final d in ['2', '4', '6', '8', '1', '0']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Navigate to a deep screen (/reading/10).
      final router = container.read(appRouterProvider);
      router.go('/reading/10');
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/reading/10',
      );

      // Pause and resume within 10s (< 30s grace period): must NOT lock.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(PinLockScreen), findsNothing);
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/reading/10',
      );

      // Pause and resume after 35s (>= 30s grace period): MUST lock to /pin/unlock.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 35));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(PinLockScreen), findsOneWidget);

      // Enter PIN -> must return to /reading/10 (not /route).
      for (final d in ['2', '4', '6', '8', '1', '0']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/reading/10',
      );
    });

    testWidgets(
        'PIN unlock navigates immediately offline-first without blocking on /sessions/verify',
        (tester) async {
      final tokenStore = _MockTokenStore();
      final authRepo = _MockAuthRepository();
      when(() => tokenStore.readSession())
          .thenAnswer((_) async => sampleSession);

      final pinKv = InMemoryPinKeyValueStore();
      final pinService = PinStorageService(store: pinKv);
      await pinService.setPin('123456');

      final hangingVerify = Completer<ResponseBody>();
      final hangingDio =
          Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
            ..httpClientAdapter = _CallbackAdapter((options) {
              if (options.path.contains('/sessions/verify')) {
                return hangingVerify.future;
              }
              return Future.value(ResponseBody.fromString('{"ok":true}', 200));
            });

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          requireAuthOnStartProvider.overrideWithValue(true),
          tokenStoreProvider.overrideWithValue(tokenStore),
          authRepositoryProvider.overrideWithValue(authRepo),
          pinStorageServiceProvider.overrideWithValue(pinService),
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(hangingDio),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PinLockScreen), findsOneWidget);

      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.byKey(Key('pin_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Must navigate to /route immediately even though /sessions/verify has not completed.
      final router = container.read(appRouterProvider);
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/route',
      );
      hangingVerify.complete(ResponseBody.fromString('{"ok":true}', 200));
      await tester.pumpAndSettle();
    });
  });
}

class _CallbackAdapter implements HttpClientAdapter {
  _CallbackAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _onFetch(options);
}
