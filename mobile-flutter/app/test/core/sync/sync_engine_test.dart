import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/app/app.dart';
import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/features/auth/auth.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/sync/sync.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// Recorded HTTP request captured by [_MockHttpClientAdapter].
class _CapturedRequest {
  _CapturedRequest({
    required this.method,
    required this.path,
    required this.contentType,
    required this.bodyBytes,
  });

  final String method;
  final String path;
  final String? contentType;
  final Uint8List bodyBytes;

  Map<String, dynamic> get jsonBody =>
      jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
}

typedef _AdapterHandler = Future<ResponseBody> Function(
  RequestOptions options,
  _CapturedRequest captured,
);

/// Minimal Dio [HttpClientAdapter] for deterministic offline/sync tests.
class _MockHttpClientAdapter implements HttpClientAdapter {
  _MockHttpClientAdapter(this._handler);

  final _AdapterHandler _handler;
  final List<_CapturedRequest> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final builder = BytesBuilder(copy: false);
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        builder.add(chunk);
      }
    }
    final captured = _CapturedRequest(
      method: options.method,
      path: options.path,
      contentType: options.contentType,
      bodyBytes: builder.toBytes(),
    );
    requests.add(captured);
    return _handler(options, captured);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(
  Map<String, dynamic> payload, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Dio _createTestDio(_MockHttpClientAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'));
  dio.httpClientAdapter = adapter;
  return dio;
}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockTokenStore extends Mock implements TokenStore {}

class _RecordingBackgroundScheduler implements BackgroundSyncScheduler {
  final List<Duration> periodicFrequencies = [];
  final List<Duration> scheduledRetries = [];

  @override
  Future<void> registerPeriodicSync({
    Duration frequency = const Duration(minutes: 15),
  }) async {
    periodicFrequencies.add(frequency);
  }

  @override
  Future<void> scheduleRetry(Duration delay) async {
    scheduledRetries.add(delay);
  }
}

Future<void> _insertPendingReading(
  AppDatabase db, {
  required String clientReadingId,
  int meterId = 101,
  int periodId = 11,
  String invNo = 'INV-256905-TW00101',
  double lastMeter = 100.0,
  double currentMeter = 110.0,
  double waterUsed = 10.0,
  double waterCharge = 50.0,
  double reserveFee = 15.0,
  double vatAmount = 4.55,
  double totalPaid = 69.55,
  String? photoLocalPath,
  String photoStatus = 'none',
  String? ocrText,
  double? ocrConfidence,
  String syncStatus = 'pending',
  int syncAttempts = 0,
  String? lastError,
  double? serverTotal,
  int? serverInvoiceId,
  DateTime? recordedAt,
}) async {
  await db.into(db.readings).insert(
        ReadingsCompanion.insert(
          clientReadingId: clientReadingId,
          meterId: meterId,
          periodId: periodId,
          invNo: Value(invNo),
          lastMeter: lastMeter,
          currentMeter: currentMeter,
          waterUsed: waterUsed,
          waterCharge: waterCharge,
          reserveFee: reserveFee,
          vatAmount: vatAmount,
          totalPaid: totalPaid,
          photoLocalPath: Value(photoLocalPath),
          photoStatus: Value(photoStatus),
          ocrText: Value(ocrText),
          ocrConfidence: Value(ocrConfidence),
          recordedAt: recordedAt ?? DateTime.utc(2026, 5, 2, 10, 0),
          syncStatus: Value(syncStatus),
          syncAttempts: Value(syncAttempts),
          lastError: Value(lastError),
          serverTotal: Value(serverTotal),
          serverInvoiceId: Value(serverInvoiceId),
        ),
      );
}

Future<void> _unmountAndDrain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('computeSyncBackoff', () {
    test('scales 5s -> 10s -> 20s -> ... capped at 900s (15 min)', () {
      expect(computeSyncBackoff(1), const Duration(seconds: 5));
      expect(computeSyncBackoff(2), const Duration(seconds: 10));
      expect(computeSyncBackoff(3), const Duration(seconds: 20));
      expect(computeSyncBackoff(4), const Duration(seconds: 40));
      expect(computeSyncBackoff(5), const Duration(seconds: 80));
      expect(computeSyncBackoff(6), const Duration(seconds: 160));
      expect(computeSyncBackoff(7), const Duration(seconds: 320));
      expect(computeSyncBackoff(8), const Duration(seconds: 640));
      expect(computeSyncBackoff(9), const Duration(seconds: 900));
      expect(computeSyncBackoff(20), const Duration(seconds: 900));
    });

    test('applies optional jitterFactor without exceeding 900s cap', () {
      expect(
        computeSyncBackoff(1, jitterFactor: 0.2),
        const Duration(seconds: 6),
      );
      expect(
        computeSyncBackoff(10, jitterFactor: 0.5),
        const Duration(seconds: 900),
      );
    });
  });

  group('SyncEngine', () {
    test(
      '1. uploads pending photo before batch sync and sends returned photo_url',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-photo-1',
          photoLocalPath: '/tmp/meter_101.jpg',
          photoStatus: 'pending',
          ocrText: '00110',
          ocrConfidence: 0.94,
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          if (options.path == '/api/v1/tabwater/readings/photo') {
            return _jsonResponse(
              {
                'photo_url': '/uploads/meters/abc-123.jpg',
                'mime_type': 'image/jpeg',
                'size_bytes': 4,
              },
              statusCode: 201,
            );
          }
          if (options.path == '/api/v1/tabwater/readings/sync') {
            return _jsonResponse({
              'total_received': 1,
              'synced_count': 1,
              'invoices': [
                {
                  'id': 5001,
                  'client_reading_id': 'read-photo-1',
                  'totalpaid': 69.55,
                },
              ],
            });
          }
          throw StateError('Unexpected path: ${options.path}');
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
          photoFileReader: (_) async => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          now: () => DateTime.utc(2026, 5, 2, 12, 0),
        );

        final result = await engine.syncPending();

        expect(result.photosUploaded, 1);
        expect(result.syncedCount, 1);
        expect(result.failedCount, 0);
        expect(result.nextBackoff, isNull);

        // Verify order: photo upload MUST run before batch sync.
        expect(adapter.requests, hasLength(2));
        expect(adapter.requests[0].path, '/api/v1/tabwater/readings/photo');
        expect(
          adapter.requests[0].contentType,
          contains('multipart/form-data'),
        );
        expect(adapter.requests[1].path, '/api/v1/tabwater/readings/sync');

        final syncPayload = adapter.requests[1].jsonBody;
        final readingsList = syncPayload['readings'] as List<dynamic>;
        expect(readingsList, hasLength(1));
        final sent = readingsList.first as Map<String, dynamic>;
        expect(sent['client_reading_id'], 'read-photo-1');
        expect(sent['reading_photo_url'], '/uploads/meters/abc-123.jpg');
        expect(sent['ocr_text'], '00110');
        expect(sent['ocr_confidence'], 0.94);

        final updated = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-photo-1')))
            .getSingle();
        expect(updated.photoStatus, 'uploaded');
        expect(updated.photoRemoteUrl, '/uploads/meters/abc-123.jpg');
        expect(updated.syncStatus, 'synced');
        expect(updated.serverInvoiceId, 5001);
        expect(updated.serverTotal, 69.55);
      },
    );

    test(
      '2. idempotent batch sync marks synced, stores serverInvoiceId/serverTotal, and updates last_sync_at',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-1',
          meterId: 101,
          invNo: 'INV-001',
          totalPaid: 69.55,
          recordedAt: DateTime.utc(2026, 5, 2, 9, 0),
        );
        await _insertPendingReading(
          db,
          clientReadingId: 'read-2',
          meterId: 102,
          invNo: 'INV-002',
          totalPaid: 120.00,
          recordedAt: DateTime.utc(2026, 5, 2, 9, 5),
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          expect(options.path, '/api/v1/tabwater/readings/sync');
          return _jsonResponse({
            'total_received': 2,
            'synced_count': 2,
            'invoices': [
              {'id': 701, 'client_reading_id': 'read-1', 'totalpaid': 69.55},
              {'id': 702, 'client_reading_id': 'read-2', 'totalpaid': 120.00},
            ],
          });
        });

        final syncTime = DateTime.utc(2026, 5, 2, 12, 30);
        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
          now: () => syncTime,
        );

        final result = await engine.syncPending();

        expect(result.syncedCount, 2);
        expect(result.syncedWithDiffCount, 0);
        expect(result.pendingRemaining, 0);

        // Verify recordedAt ASC order in payload.
        final sentReadings =
            adapter.requests.single.jsonBody['readings'] as List<dynamic>;
        expect(
          (sentReadings[0] as Map<String, dynamic>)['client_reading_id'],
          'read-1',
        );
        expect(
          (sentReadings[1] as Map<String, dynamic>)['client_reading_id'],
          'read-2',
        );

        final r1 = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-1')))
            .getSingle();
        expect(r1.syncStatus, 'synced');
        expect(r1.serverInvoiceId, 701);
        expect(r1.serverTotal, 69.55);

        final lastSyncAt = await db.getSyncState(SyncStateKeys.lastSyncAt);
        expect(lastSyncAt, syncTime.toIso8601String());
      },
    );

    test(
      '3. server total mismatch (> 0.01) marks synced_with_diff and persists serverTotal',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-diff-1',
          totalPaid: 69.55,
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse({
            'total_received': 1,
            'synced_count': 1,
            'invoices': [
              {
                'id': 801,
                'client_reading_id': 'read-diff-1',
                'totalpaid': 74.90,
              },
            ],
          });
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
        );

        final result = await engine.syncPending();

        expect(result.syncedCount, 0);
        expect(result.syncedWithDiffCount, 1);

        final row = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-diff-1')))
            .getSingle();
        expect(row.syncStatus, 'synced_with_diff');
        expect(row.serverInvoiceId, 801);
        expect(row.serverTotal, 74.90);
      },
    );

    test(
      '4. 5xx error reverts batch to pending, increments syncAttempts, and returns backoff',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-503',
          syncAttempts: 0,
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse(
            {'title': 'Service Unavailable'},
            statusCode: 503,
          );
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
        );

        final first = await engine.syncPending();
        expect(first.nextBackoff, const Duration(seconds: 5));
        expect(first.pendingRemaining, 1);

        var row = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-503')))
            .getSingle();
        expect(row.syncStatus, 'pending');
        expect(row.syncAttempts, 1);
        expect(row.lastError, isNotNull);

        // Second consecutive 503 doubles backoff to 10s
        final second = await engine.syncPending();
        expect(second.nextBackoff, const Duration(seconds: 10));

        row = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-503')))
            .getSingle();
        expect(row.syncStatus, 'pending');
        expect(row.syncAttempts, 2);
      },
    );

    test(
      '5. 4xx error marks batch items failed with sanitized lastError and increments syncAttempts',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-400',
          syncAttempts: 0,
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse(
            {'detail': 'invalid meter reading'},
            statusCode: 400,
          );
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
        );

        final result = await engine.syncPending();
        expect(result.failedCount, 1);
        expect(result.nextBackoff, isNull);

        final row = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-400')))
            .getSingle();
        expect(row.syncStatus, 'failed');
        expect(row.syncAttempts, 1);
        expect(row.lastError, isNotNull);
        expect(row.lastError, contains('400'));
      },
    );

    test(
      'chunks > 50 readings into <= 50 batches and enforces single-flight concurrency',
      () async {
        for (var i = 0; i < 55; i++) {
          await _insertPendingReading(
            db,
            clientReadingId: 'batch-$i',
            meterId: 1000 + i,
            invNo: 'INV-$i',
            recordedAt: DateTime.utc(2026, 5, 2, 8, 0).add(Duration(seconds: i)),
          );
        }

        final batchSizes = <int>[];
        final adapter = _MockHttpClientAdapter((options, captured) async {
          final list = captured.jsonBody['readings'] as List<dynamic>;
          batchSizes.add(list.length);
          return _jsonResponse({
            'total_received': list.length,
            'synced_count': list.length,
            'invoices': [
              for (var idx = 0; idx < list.length; idx++)
                {
                  'id': 9000 + idx,
                  'client_reading_id':
                      (list[idx] as Map<String, dynamic>)['client_reading_id'],
                  'totalpaid': 69.55,
                },
            ],
          });
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
        );

        // Concurrent calls share the same single-flight run.
        final results = await Future.wait([
          engine.syncPending(),
          engine.syncPending(),
        ]);

        expect(results[0].syncedCount, 55);
        expect(results[1].syncedCount, 55);
        expect(batchSizes, [50, 5]);
      },
    );

    test(
      'blocks AuthController logout while pending readings exist and allows logout after sync',
      () async {
        await _insertPendingReading(db, clientReadingId: 'read-block-logout');

        final mockAuthRepo = _MockAuthRepository();
        final mockTokenStore = _MockTokenStore();
        when(() => mockTokenStore.readSession()).thenAnswer((_) async => null);
        when(() => mockTokenStore.clearSession()).thenAnswer((_) async {});
        when(() => mockAuthRepo.logoutRemote(idToken: any(named: 'idToken')))
            .thenAnswer((_) async {});

        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockAuthRepo),
            tokenStoreProvider.overrideWithValue(mockTokenStore),
          ],
        );
        addTearDown(container.dispose);

        await expectLater(
          container
              .read(authControllerProvider.notifier)
              .logout(hasPendingSync: db.hasPendingSyncReadings),
          throwsA(isA<PendingSyncLogoutBlockedFailure>()),
        );

        // Sync pending reading -> logout now succeeds.
        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse({
            'total_received': 1,
            'synced_count': 1,
            'invoices': [
              {
                'id': 901,
                'client_reading_id': 'read-block-logout',
                'totalpaid': 69.55,
              },
            ],
          });
        });

        final engine = SyncEngine(database: db, dio: _createTestDio(adapter));
        await engine.syncPending();

        await container
            .read(authControllerProvider.notifier)
            .logout(hasPendingSync: db.hasPendingSyncReadings);

        verify(() => mockTokenStore.clearSession()).called(1);
      },
    );

    test(
      'stops after 1 HTTP POST and returns backoff when 200 response omits an invoice',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-omitted',
          syncAttempts: 0,
        );

        final scheduler = _RecordingBackgroundScheduler();
        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse({
            'total_received': 1,
            'synced_count': 0,
            'invoices': <dynamic>[],
          });
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
          backgroundScheduler: scheduler,
        );

        final result = await engine.syncPending();

        // Must stop after 1 POST instead of looping forever.
        expect(adapter.requests, hasLength(1));
        expect(result.nextBackoff, const Duration(seconds: 5));
        expect(result.pendingRemaining, 1);
        expect(scheduler.scheduledRetries, [const Duration(seconds: 5)]);

        final row = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-omitted')))
            .getSingle();
        expect(row.syncStatus, 'pending');
        expect(row.syncAttempts, 1);
        expect(row.lastError, isNotNull);
      },
    );

    test(
      'self-heals stale syncing rows at run start and reverts syncing on non-DioException errors',
      () async {
        // Seed a crash-interrupted row stuck in 'syncing'.
        await _insertPendingReading(
          db,
          clientReadingId: 'read-stale-syncing',
          syncStatus: 'syncing',
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse({
            'total_received': 1,
            'synced_count': 1,
            'invoices': [
              {
                'id': 910,
                'client_reading_id': 'read-stale-syncing',
                'totalpaid': 69.55,
              },
            ],
          });
        });

        final engine = SyncEngine(
          database: db,
          dio: _createTestDio(adapter),
        );

        final healedResult = await engine.syncPending();
        expect(healedResult.syncedCount, 1);

        final healedRow = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-stale-syncing')))
            .getSingle();
        expect(healedRow.syncStatus, 'synced');

        // Now verify a non-DioException (FormatException) reverts 'syncing' -> 'pending'.
        await _insertPendingReading(
          db,
          clientReadingId: 'read-format-error',
          meterId: 109,
          syncStatus: 'pending',
        );

        final scheduler = _RecordingBackgroundScheduler();
        final throwingAdapter = _MockHttpClientAdapter((options, captured) async {
          throw const FormatException('malformed response');
        });

        final failingEngine = SyncEngine(
          database: db,
          dio: _createTestDio(throwingAdapter),
          backgroundScheduler: scheduler,
        );

        final errResult = await failingEngine.syncPending();
        expect(errResult.nextBackoff, const Duration(seconds: 5));
        expect(scheduler.scheduledRetries, [const Duration(seconds: 5)]);

        final revertedRow = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('read-format-error')))
            .getSingle();
        expect(revertedRow.syncStatus, 'pending');
        expect(revertedRow.syncAttempts, 1);
        expect(revertedRow.lastError, isNotNull);
      },
    );

    test(
      'syncEngineProvider wires backgroundSyncSchedulerProvider and invokes scheduleRetry on 5xx',
      () async {
        await _insertPendingReading(
          db,
          clientReadingId: 'read-scheduler-5xx',
        );

        final scheduler = _RecordingBackgroundScheduler();
        final adapter = _MockHttpClientAdapter((options, captured) async {
          return _jsonResponse({'title': 'Server Error'}, statusCode: 500);
        });

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            apiDioProvider.overrideWithValue(_createTestDio(adapter)),
            backgroundSyncSchedulerProvider.overrideWithValue(scheduler),
          ],
        );
        addTearDown(container.dispose);

        final result = await container.read(syncEngineProvider).syncPending();
        expect(result.nextBackoff, const Duration(seconds: 5));
        expect(scheduler.scheduledRetries, [const Duration(seconds: 5)]);
      },
    );
  });

  group('SyncQueueScreen', () {
    testWidgets(
      '6a. renders empty state "ไม่มีรายการรอซิงค์" when queue is empty',
      (tester) async {
        final adapter = _MockHttpClientAdapter(
          (options, captured) async => _jsonResponse({
            'total_received': 0,
            'synced_count': 0,
            'invoices': <dynamic>[],
          }),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              apiDioProvider.overrideWithValue(_createTestDio(adapter)),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SyncQueueScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ซิงค์ตอนนี้'), findsOneWidget);
        expect(find.text('รอซิงค์ (0)'), findsOneWidget);
        expect(find.text('ส่งไม่สำเร็จ (0)'), findsOneWidget);
        expect(find.text('ยอดต่าง (0)'), findsOneWidget);
        expect(find.text('ไม่มีรายการรอซิงค์'), findsOneWidget);

        await _unmountAndDrain(tester);
      },
    );

    testWidgets(
      '6b. displays pending, failed (with error & ลองใหม่), and diff (local -> server) items',
      (tester) async {
        await _insertPendingReading(
          db,
          clientReadingId: 'ui-pending',
          meterId: 101,
          invNo: 'INV-PENDING-101',
          totalPaid: 69.55,
          syncStatus: 'pending',
        );
        await _insertPendingReading(
          db,
          clientReadingId: 'ui-failed',
          meterId: 102,
          invNo: 'INV-FAILED-102',
          totalPaid: 80.25,
          syncStatus: 'failed',
          syncAttempts: 2,
          lastError: 'HTTP 400: ข้อมูลไม่ถูกต้อง',
        );
        await _insertPendingReading(
          db,
          clientReadingId: 'ui-diff',
          meterId: 103,
          invNo: 'INV-DIFF-103',
          totalPaid: 100.00,
          serverTotal: 107.00,
          serverInvoiceId: 777,
          syncStatus: 'synced_with_diff',
        );

        final adapter = _MockHttpClientAdapter((options, captured) async {
          final list = captured.jsonBody['readings'] as List<dynamic>;
          return _jsonResponse({
            'total_received': list.length,
            'synced_count': list.length,
            'invoices': [
              for (final item in list)
                {
                  'id': 999,
                  'client_reading_id':
                      (item as Map<String, dynamic>)['client_reading_id'],
                  'totalpaid': 80.25,
                },
            ],
          });
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              apiDioProvider.overrideWithValue(_createTestDio(adapter)),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SyncQueueScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Filter counts
        expect(find.text('รอซิงค์ (1)'), findsOneWidget);
        expect(find.text('ส่งไม่สำเร็จ (1)'), findsOneWidget);
        expect(find.text('ยอดต่าง (1)'), findsOneWidget);

        // Default filter: pending
        expect(find.text('INV-PENDING-101'), findsOneWidget);
        expect(find.text('INV-FAILED-102'), findsNothing);

        // Switch to failed filter
        await tester.tap(find.text('ส่งไม่สำเร็จ (1)'));
        await tester.pumpAndSettle();
        expect(find.text('INV-FAILED-102'), findsOneWidget);
        expect(find.text('HTTP 400: ข้อมูลไม่ถูกต้อง'), findsOneWidget);
        expect(find.text('ลองใหม่'), findsOneWidget);

        // Switch to diff filter
        await tester.tap(find.text('ยอดต่าง (1)'));
        await tester.pumpAndSettle();
        expect(find.text('INV-DIFF-103'), findsOneWidget);
        expect(find.textContaining('100.00 -> 107.00'), findsOneWidget);

        // Switch back to failed filter and tap ลองใหม่ -> retries and syncs
        await tester.tap(find.text('ส่งไม่สำเร็จ (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ลองใหม่'));
        await tester.pumpAndSettle();

        expect(find.text('ส่งไม่สำเร็จ (0)'), findsOneWidget);
        expect(find.text('รอซิงค์ (0)'), findsOneWidget);
        expect(find.text('ไม่มีรายการรอซิงค์'), findsOneWidget);

        await _unmountAndDrain(tester);
      },
    );

    testWidgets('GoRouter exposes /sync rendering SyncQueueScreen', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const WaterSmartBillApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      container.read(appRouterProvider).go('/sync');
      await tester.pumpAndSettle();

      expect(find.byType(SyncQueueScreen), findsOneWidget);

      await _unmountAndDrain(tester);
    });
  });
}
