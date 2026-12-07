import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/core/auth/device_identity.dart';
import 'package:app/core/network/auth_interceptor.dart';
import 'package:app/features/auth/auth.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockTokenStore extends Mock implements TokenStore {}

class MockOidcClient extends Mock implements OidcClient {}

class MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _onFetch(options);
  }
}

void main() {
  late MockAuthRepository mockRepo;
  late MockTokenStore mockStore;

  final initialSession = AuthSession(
    accessToken: 'access-token-initial-secret',
    refreshToken: 'refresh-token-initial-secret',
    idToken: 'id-token-initial-secret',
    expiresAt: DateTime.utc(2026, 12, 3, 10, 0, 0),
    username: 'reader01',
    roles: const ['field_reader'],
    orgId: 'org-001',
  );

  final refreshedSession = AuthSession(
    accessToken: 'access-token-refreshed-secret',
    refreshToken: 'refresh-token-refreshed-secret',
    idToken: 'id-token-refreshed-secret',
    expiresAt: DateTime.utc(2026, 12, 3, 11, 0, 0),
    username: 'reader01',
    roles: const ['field_reader'],
    orgId: 'org-001',
  );

  setUpAll(() {
    registerFallbackValue(initialSession);
    registerFallbackValue(const KeycloakConfig());
  });

  setUp(() {
    mockRepo = MockAuthRepository();
    mockStore = MockTokenStore();
  });

  ProviderContainer createContainer() {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockRepo),
        tokenStoreProvider.overrideWithValue(mockStore),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('AuthSession security (evidence-hygiene)', () {
    test('toString redacts accessToken, refreshToken, and idToken', () {
      final rendered = initialSession.toString();
      expect(rendered, isNot(contains(initialSession.accessToken)));
      expect(rendered, isNot(contains(initialSession.refreshToken)));
      expect(rendered, isNot(contains(initialSession.idToken!)));
      expect(rendered, contains('reader01'));
    });
  });

  group('AuthController', () {
    test('login() PKCE succeeds, persists session, and sets AuthAuthenticated',
        () async {
      when(() => mockRepo.loginWithPkce())
          .thenAnswer((_) async => initialSession);
      when(() => mockStore.writeSession(initialSession))
          .thenAnswer((_) async {});

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.login();

      expect(result, equals(initialSession));
      expect(
        container.read(authControllerProvider),
        isA<AuthAuthenticated>().having(
          (s) => s.session,
          'session',
          equals(initialSession),
        ),
      );
      verify(() => mockStore.writeSession(initialSession)).called(1);
    });

    test('login() cancellation sets AuthUnauthenticated with CancelledFailure',
        () async {
      when(() => mockRepo.loginWithPkce())
          .thenThrow(const CancelledFailure('User cancelled'));

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.login();

      expect(result, isNull);
      expect(
        container.read(authControllerProvider),
        isA<AuthUnauthenticated>().having(
          (s) => s.lastFailure,
          'lastFailure',
          isA<CancelledFailure>(),
        ),
      );
      verifyNever(() => mockStore.writeSession(any()));
    });

    test('restoreSession() loads persisted session from TokenStore', () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);

      await controller.restoreSession();

      expect(
        container.read(authControllerProvider),
        isA<AuthAuthenticated>().having(
          (s) => s.session,
          'session',
          equals(initialSession),
        ),
      );
    });

    test('refreshSessionSingleFlight() deduplicates concurrent refresh calls',
        () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);
      when(() => mockStore.writeSession(refreshedSession))
          .thenAnswer((_) async {});

      final completer = Completer<AuthSession>();
      when(() => mockRepo.refreshSession(initialSession.refreshToken))
          .thenAnswer((_) => completer.future);

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      final f1 = controller.refreshSessionSingleFlight();
      final f2 = controller.refreshSessionSingleFlight();
      final f3 = controller.refreshSessionSingleFlight();

      completer.complete(refreshedSession);
      final results = await Future.wait([f1, f2, f3]);

      expect(results, everyElement(equals(refreshedSession)));
      verify(() => mockRepo.refreshSession(initialSession.refreshToken))
          .called(1);
      verify(() => mockStore.writeSession(refreshedSession)).called(1);
      expect(
        container.read(authControllerProvider),
        isA<AuthAuthenticated>().having(
          (s) => s.session,
          'session',
          equals(refreshedSession),
        ),
      );
    });

    test(
        'CRITICAL offline rule: NetworkOfflineFailure during refresh MUST NOT logout user',
        () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);
      when(() => mockRepo.refreshSession(initialSession.refreshToken))
          .thenThrow(const NetworkOfflineFailure('No internet connection'));

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      final result = await controller.refreshSessionSingleFlight();

      expect(result, isNull);
      expect(
        container.read(authControllerProvider),
        isA<AuthAuthenticated>().having(
          (s) => s.session,
          'session',
          equals(initialSession),
        ),
      );
      verifyNever(() => mockStore.clearSession());
    });

    test(
        'InvalidGrantFailure during refresh clears tokens and PIN and sets AuthUnauthenticated',
        () async {
      final pinKv = InMemoryPinKeyValueStore();
      final pinService = PinStorageService(store: pinKv);
      await pinService.setPin('123456');
      expect(await pinService.hasPin(), isTrue);

      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);
      when(() => mockRepo.refreshSession(initialSession.refreshToken))
          .thenThrow(const InvalidGrantFailure('Refresh token revoked'));
      when(() => mockStore.clearSession()).thenAnswer((_) async {});

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockRepo),
          tokenStoreProvider.overrideWithValue(mockStore),
          pinStorageServiceProvider.overrideWithValue(pinService),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      final result = await controller.refreshSessionSingleFlight();

      expect(result, isNull);
      expect(
        container.read(authControllerProvider),
        isA<AuthUnauthenticated>().having(
          (s) => s.lastFailure,
          'lastFailure',
          isA<InvalidGrantFailure>(),
        ),
      );
      verify(() => mockStore.clearSession()).called(1);
      expect(await pinService.hasPin(), isFalse);
      expect(container.read(pinControllerProvider), PinStatus.notSet);
    });

    test(
        'CRITICAL offline rule: ServerFailure (502/503/429) during refresh preserves tokens offline',
        () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);
      when(() => mockRepo.refreshSession(initialSession.refreshToken))
          .thenThrow(const ServerFailure('HTTP 503'));

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      final result = await controller.refreshSessionSingleFlight();

      expect(result, isNull);
      expect(
        container.read(authControllerProvider),
        isA<AuthAuthenticated>().having(
          (s) => s.session,
          'session',
          equals(initialSession),
        ),
      );
      verifyNever(() => mockStore.clearSession());
    });

    test(
        'loginWithPassword catches unexpected Keystore PlatformException and never leaves AuthLoading stuck',
        () async {
      when(
        () => mockRepo.loginWithPassword(
          username: 'reader01',
          password: 'secret',
        ),
      ).thenAnswer((_) async => initialSession);
      when(() => mockStore.writeSession(initialSession)).thenThrow(
        PlatformException(code: 'keystore_error', message: 'Keystore locked'),
      );

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.loginWithPassword(
        username: 'reader01',
        password: 'secret',
      );

      expect(result, isNull);
      expect(
        container.read(authControllerProvider),
        isA<AuthUnauthenticated>(),
      );
    });

    test(
        'CRITICAL pending-sync guard: logout throws PendingSyncLogoutBlockedFailure and preserves tokens',
        () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      await expectLater(
        () => controller.logout(hasPendingSync: () async => true),
        throwsA(isA<PendingSyncLogoutBlockedFailure>()),
      );

      expect(
        container.read(authControllerProvider),
        isA<AuthAuthenticated>(),
      );
      verifyNever(() => mockStore.clearSession());
      verifyNever(() => mockRepo.logoutRemote(idToken: any(named: 'idToken')));
    });

    test('logout clears tokens and logs out remotely when no pending sync',
        () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);
      when(() => mockStore.clearSession()).thenAnswer((_) async {});
      when(() => mockRepo.logoutRemote(idToken: initialSession.idToken))
          .thenAnswer((_) async {});

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      await controller.logout(hasPendingSync: () async => false);

      expect(
        container.read(authControllerProvider),
        isA<AuthUnauthenticated>(),
      );
      verify(() => mockStore.clearSession()).called(1);
      verify(() => mockRepo.logoutRemote(idToken: initialSession.idToken))
          .called(1);
    });

    test(
        'logout still transitions to AuthUnauthenticated when logoutRemote throws CancelledFailure',
        () async {
      when(() => mockStore.readSession())
          .thenAnswer((_) async => initialSession);
      when(() => mockStore.clearSession()).thenAnswer((_) async {});
      when(() => mockRepo.logoutRemote(idToken: initialSession.idToken))
          .thenThrow(const CancelledFailure('Browser dismissed'));

      final container = createContainer();
      final controller = container.read(authControllerProvider.notifier);
      await controller.restoreSession();

      await controller.logout(hasPendingSync: () async => false);

      expect(
        container.read(authControllerProvider),
        isA<AuthUnauthenticated>(),
      );
      verify(() => mockStore.clearSession()).called(1);
    });
  });

  group('AuthInterceptor', () {
    test('attaches Bearer token, refreshes once on 401, and replays request',
        () async {
      var currentToken = initialSession.accessToken;
      var refreshCalls = 0;
      var requestCalls = 0;
      final seenAuthHeaders = <String?>[];

      final dio = Dio(BaseOptions(baseUrl: 'https://api.watersmartbill.go.th'));
      dio.httpClientAdapter = FakeAdapter((options) async {
        requestCalls++;
        seenAuthHeaders.add(options.headers['Authorization'] as String?);
        if (requestCalls == 1) {
          return ResponseBody.fromString('{"error":"unauthorized"}', 401);
        }
        return ResponseBody.fromString('{"ok":true}', 200);
      });

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => currentToken,
          refreshSession: () async {
            refreshCalls++;
            currentToken = refreshedSession.accessToken;
            return refreshedSession;
          },
        ),
      );

      final response = await dio.get<String>('/api/v1/routes');

      expect(response.statusCode, equals(200));
      expect(refreshCalls, equals(1));
      expect(requestCalls, equals(2));
      expect(
        seenAuthHeaders,
        equals([
          'Bearer ${initialSession.accessToken}',
          'Bearer ${refreshedSession.accessToken}',
        ]),
      );
    });

    test('prevents infinite retry loop when retried request still returns 401',
        () async {
      var refreshCalls = 0;
      var requestCalls = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://api.watersmartbill.go.th'));
      dio.httpClientAdapter = FakeAdapter((options) async {
        requestCalls++;
        return ResponseBody.fromString('{"error":"unauthorized"}', 401);
      });

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => initialSession.accessToken,
          refreshSession: () async {
            refreshCalls++;
            return refreshedSession;
          },
        ),
      );

      await expectLater(
        () => dio.get<String>('/api/v1/routes'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            equals(401),
          ),
        ),
      );

      expect(refreshCalls, equals(1));
      expect(requestCalls, equals(2));
    });

    test(
        'concurrent 401 requests trigger refreshSession only once and both replay with refreshed token',
        () async {
      var currentToken = initialSession.accessToken;
      var refreshCalls = 0;
      final firstTwoArrived = Completer<void>();
      var initialArrivals = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://api.watersmartbill.go.th'));
      dio.httpClientAdapter = FakeAdapter((options) async {
        final auth = options.headers['Authorization'] as String?;
        if (auth == 'Bearer ${initialSession.accessToken}') {
          initialArrivals++;
          if (initialArrivals == 2 && !firstTwoArrived.isCompleted) {
            firstTwoArrived.complete();
          }
          await firstTwoArrived.future;
          return ResponseBody.fromString('{"error":"unauthorized"}', 401);
        }
        if (auth == 'Bearer ${refreshedSession.accessToken}') {
          return ResponseBody.fromString('{"ok":true}', 200);
        }
        return ResponseBody.fromString('{"error":"unexpected"}', 500);
      });

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => currentToken,
          refreshSession: () async {
            refreshCalls++;
            currentToken = refreshedSession.accessToken;
            return refreshedSession;
          },
        ),
      );

      final responses = await Future.wait([
        dio.get<String>('/api/v1/routes'),
        dio.get<String>('/api/v1/households'),
      ]);

      expect(responses.map((r) => r.statusCode), everyElement(equals(200)));
      expect(refreshCalls, equals(1));
    });

    test(
        'onRequest does not deadlock when getAccessToken or getDeviceId throws',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.watersmartbill.go.th'));
      dio.httpClientAdapter = FakeAdapter(
        (_) async => ResponseBody.fromString('{"ok":true}', 200),
      );
      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => throw StateError('storage unavailable'),
          getDeviceId: () async => throw StateError('device id error'),
          refreshSession: () async => null,
        ),
      );

      final response = await dio.get<String>('/api/v1/routes');
      expect(response.statusCode, equals(200));
    });

    test(
        'onError triggers onSessionRevoked when replayed request returns 401 SESSION_REVOKED_OTHER_DEVICE',
        () async {
      var requestCalls = 0;
      String? revokedReason;

      final dio = Dio(BaseOptions(baseUrl: 'https://api.watersmartbill.go.th'));
      dio.httpClientAdapter = FakeAdapter((options) async {
        requestCalls++;
        if (requestCalls == 1) {
          return ResponseBody.fromString(
            '{"error":"token_expired"}',
            401,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        return ResponseBody.fromString(
          '{"code":"SESSION_REVOKED_OTHER_DEVICE","message":"revoked on replay"}',
          401,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => initialSession.accessToken,
          refreshSession: () async => refreshedSession,
          onSessionRevoked: (reason) async {
            revokedReason = reason;
          },
        ),
      );

      await expectLater(
        () => dio.get<String>('/api/v1/routes'),
        throwsA(isA<DioException>()),
      );
      expect(revokedReason, equals('revoked on replay'));
    });

    test('onError does not deadlock when onSessionRevoked throws', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.watersmartbill.go.th'));
      dio.httpClientAdapter = FakeAdapter(
        (_) async => ResponseBody.fromString(
          '{"code":"SESSION_REVOKED_OTHER_DEVICE","message":"revoked"}',
          401,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          getAccessToken: () async => initialSession.accessToken,
          refreshSession: () async => null,
          onSessionRevoked: (_) async => throw StateError('callback error'),
        ),
      );

      await expectLater(
        () => dio.get<String>('/api/v1/routes'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            equals(401),
          ),
        ),
      );
    });
  });

  group('BackendAuthRepository refresh error mapping', () {
    BackendAuthRepository createBackendRepo(
      Future<ResponseBody> Function(RequestOptions) onFetch,
    ) {
      final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
        ..httpClientAdapter = FakeAdapter(onFetch);
      return BackendAuthRepository(
        dio: dio,
        deviceIdentity: DeviceIdentityService(),
      );
    }

    for (final statusCode in [502, 503, 500, 429]) {
      test(
          'HTTP $statusCode during refresh throws ServerFailure (NOT InvalidGrantFailure)',
          () async {
        final repo = createBackendRepo(
          (_) async => ResponseBody.fromString(
            '{"message":"temporary outage"}',
            statusCode,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );

        await expectLater(
          () => repo.refreshSession('rt-valid'),
          throwsA(
            allOf(
              isA<ServerFailure>(),
              isNot(isA<InvalidGrantFailure>()),
            ),
          ),
        );
      });
    }

    test('HTTP 401 during refresh throws InvalidGrantFailure', () async {
      final repo = createBackendRepo(
        (_) async => ResponseBody.fromString(
          '{"message":"Session revoked"}',
          401,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );

      await expectLater(
        () => repo.refreshSession('rt-revoked'),
        throwsA(isA<InvalidGrantFailure>()),
      );
    });
  });

  group('KeycloakAuthRepository', () {
    String fakeJwt(Map<String, dynamic> payload) {
      final header = base64Url.encode(utf8.encode('{"alg":"RS256"}'));
      final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
      return '$header.$body.signature';
    }

    test('loginWithPkce uses water-mobile PKCE config and parses JWT claims',
        () async {
      final mockOidc = MockOidcClient();
      final repo = KeycloakAuthRepository(oidcClient: mockOidc);
      final jwt = fakeJwt({
        'preferred_username': 'somchai.reader',
        'org_id': 'org-abt-01',
        'realm_access': {
          'roles': ['field_reader', 'offline_access'],
        },
      });

      when(() => mockOidc.authorizeAndExchangeCode(any())).thenAnswer(
        (_) async => OidcTokenResult(
          accessToken: jwt,
          refreshToken: 'rt-123',
          idToken: 'id-123',
          accessTokenExpirationDateTime: DateTime.utc(2026, 12, 3, 12, 0),
        ),
      );

      final session = await repo.loginWithPkce();

      expect(session.username, equals('somchai.reader'));
      expect(session.orgId, equals('org-abt-01'));
      expect(session.roles, contains('field_reader'));

      final captured = verify(
        () => mockOidc.authorizeAndExchangeCode(captureAny()),
      ).captured.single as KeycloakConfig;
      expect(captured.clientId, equals('water-mobile'));
      expect(
        captured.redirectUrl,
        equals('th.go.watersmartbill://oauth/callback'),
      );
      expect(
        captured.scopes,
        equals(const ['openid', 'profile', 'offline_access']),
      );
    });

    test('refreshSession maps SocketException to NetworkOfflineFailure',
        () async {
      final mockOidc = MockOidcClient();
      final repo = KeycloakAuthRepository(oidcClient: mockOidc);

      when(
        () => mockOidc.refreshToken(
          config: any(named: 'config'),
          refreshToken: any(named: 'refreshToken'),
        ),
      ).thenThrow(const SocketException('Network unreachable'));

      await expectLater(
        () => repo.refreshSession('rt-123'),
        throwsA(isA<NetworkOfflineFailure>()),
      );
    });

    test('refreshSession maps invalid_grant PlatformException to InvalidGrantFailure',
        () async {
      final mockOidc = MockOidcClient();
      final repo = KeycloakAuthRepository(oidcClient: mockOidc);

      when(
        () => mockOidc.refreshToken(
          config: any(named: 'config'),
          refreshToken: any(named: 'refreshToken'),
        ),
      ).thenThrow(
        PlatformException(
          code: 'token_failed',
          message: 'invalid_grant: Token is not active',
        ),
      );

      await expectLater(
        () => repo.refreshSession('rt-expired'),
        throwsA(isA<InvalidGrantFailure>()),
      );
    });
  });

  group('SecureTokenStore', () {
    test('writes and reads AuthSession JSON round-trip', () async {
      final mockStorage = MockFlutterSecureStorage();
      String? storedJson;

      when(
        () => mockStorage.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((inv) async {
        storedJson = inv.namedArguments[#value] as String?;
      });
      when(() => mockStorage.read(key: any(named: 'key')))
          .thenAnswer((_) async => storedJson);

      final store = SecureTokenStore(storage: mockStorage);
      await store.writeSession(initialSession);
      final restored = await store.readSession();

      expect(restored, equals(initialSession));
    });

    test('clears storage and returns null on corrupted JSON', () async {
      final mockStorage = MockFlutterSecureStorage();
      when(() => mockStorage.read(key: any(named: 'key')))
          .thenAnswer((_) async => '{not-valid-json');
      when(() => mockStorage.delete(key: any(named: 'key')))
          .thenAnswer((_) async {});

      final store = SecureTokenStore(storage: mockStorage);
      final restored = await store.readSession();

      expect(restored, isNull);
      verify(() => mockStorage.delete(key: any(named: 'key'))).called(1);
    });

    test(
        'clears storage and returns null on PlatformException (Keystore/backup mismatch)',
        () async {
      final mockStorage = MockFlutterSecureStorage();
      when(() => mockStorage.read(key: any(named: 'key'))).thenThrow(
        PlatformException(
          code: 'read_error',
          message: 'javax.crypto.AEADBadTagException',
        ),
      );
      when(() => mockStorage.delete(key: any(named: 'key')))
          .thenAnswer((_) async {});

      final store = SecureTokenStore(storage: mockStorage);
      final restored = await store.readSession();

      expect(restored, isNull);
      verify(() => mockStorage.delete(key: any(named: 'key'))).called(1);
    });
  });

  group('LoginScreen', () {
    testWidgets(
        'renders native username/password form (56dp lg button) and triggers loginWithPassword',
        (tester) async {
      when(
        () => mockRepo.loginWithPassword(
          username: 'somchai_staff',
          password: 'water1234',
        ),
      ).thenAnswer((_) async => initialSession);
      when(() => mockStore.writeSession(initialSession))
          .thenAnswer((_) async {});

      var authenticatedCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
            tokenStoreProvider.overrideWithValue(mockStore),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: LoginScreen(
              onAuthenticated: () => authenticatedCalled = true,
            ),
          ),
        ),
      );

      expect(find.byType(AppCard), findsOneWidget);
      expect(find.byType(AppBadge), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('login_username_field')),
        'somchai_staff',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'water1234',
      );

      final buttonFinder = find.byKey(const Key('login_submit_button'));
      expect(buttonFinder, findsOneWidget);
      expect(tester.getSize(buttonFinder).height, greaterThanOrEqualTo(56));

      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(authenticatedCalled, isTrue);
      verify(
        () => mockRepo.loginWithPassword(
          username: 'somchai_staff',
          password: 'water1234',
        ),
      ).called(1);
    });
  });
}
