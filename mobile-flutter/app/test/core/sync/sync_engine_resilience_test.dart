import 'dart:convert';

import 'package:app/core/db/app_database.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:workmanager/workmanager.dart';

class _MockWorkmanager extends Mock implements Workmanager {}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeScheduler implements BackgroundSyncScheduler {
  final List<Duration> scheduledDelays = <Duration>[];

  @override
  Future<void> registerPeriodicSync({
    Duration frequency = const Duration(minutes: 15),
  }) async {}

  @override
  Future<void> scheduleRetry(Duration delay) async {
    scheduledDelays.add(delay);
  }
}

Future<void> _insertPendingReading(
  AppDatabase db, {
  required String clientReadingId,
  required int meterId,
  required double currentMeter,
}) async {
  await db.into(db.readings).insert(
        ReadingsCompanion.insert(
          clientReadingId: clientReadingId,
          invNo: Value('INV-$clientReadingId'),
          meterId: meterId,
          periodId: 1,
          lastMeter: 100.0,
          currentMeter: currentMeter,
          waterUsed: currentMeter - 100.0,
          waterCharge: 50.0,
          reserveFee: 10.0,
          vatAmount: 4.2,
          totalPaid: 64.2,
          recordedAt: DateTime.utc(2026, 12, 7, 10, 0),
        ),
      );
}

void main() {
  group('SyncEngine Sprint 1 resilience (429 / 408 / Retry-After / failed_items)',
      () {
    test('parseRetryAfterHeader parses integer seconds and clamps max backoff',
        () {
      final now = DateTime.utc(2026, 12, 7, 10, 0, 0);
      expect(
        parseRetryAfterHeader(
          Headers.fromMap({
            'retry-after': ['12'],
          }),
          now,
        ),
        const Duration(seconds: 12),
      );
      expect(
        parseRetryAfterHeader(
          Headers.fromMap({
            'retry-after': ['99999'],
          }),
          now,
        ),
        kSyncMaxBackoff,
      );
    });

    test('treats HTTP 429 as retryable pending and honors Retry-After header',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _insertPendingReading(
        db,
        clientReadingId: 'r-429',
        meterId: 1,
        currentMeter: 120,
      );

      final scheduler = _FakeScheduler();
      final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
        ..httpClientAdapter = _StubAdapter(
          (_) => ResponseBody.fromString(
            jsonEncode({'title': 'Too Many Requests'}),
            429,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'retry-after': ['12'],
            },
          ),
        );

      final engine = SyncEngine(
        database: db,
        dio: dio,
        backgroundScheduler: scheduler,
        jitterProvider: () => 0.0,
      );

      final result = await engine.syncPending();
      expect(result.failedCount, 0);
      expect(result.pendingRemaining, 1);
      expect(result.nextBackoff, const Duration(seconds: 12));
      expect(scheduler.scheduledDelays, [const Duration(seconds: 12)]);

      final row = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals('r-429')))
          .getSingle();
      expect(row.syncStatus, 'pending');
      expect(row.syncAttempts, 1);
    });

    test('treats HTTP 408 Request Timeout as retryable pending (not failed)',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _insertPendingReading(
        db,
        clientReadingId: 'r-408',
        meterId: 2,
        currentMeter: 125,
      );

      final scheduler = _FakeScheduler();
      final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
        ..httpClientAdapter = _StubAdapter(
          (_) => ResponseBody.fromString(
            jsonEncode({'title': 'Request Timeout'}),
            408,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );

      final engine = SyncEngine(
        database: db,
        dio: dio,
        backgroundScheduler: scheduler,
        jitterProvider: () => 0.0,
      );

      final result = await engine.syncPending();
      expect(result.failedCount, 0);
      expect(result.pendingRemaining, 1);
      expect(result.nextBackoff, const Duration(seconds: 5));

      final row = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals('r-408')))
          .getSingle();
      expect(row.syncStatus, 'pending');
    });

    test('handles partial failed_items in 200 OK without failing valid items',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _insertPendingReading(
        db,
        clientReadingId: 'r-ok',
        meterId: 1,
        currentMeter: 130,
      );
      await _insertPendingReading(
        db,
        clientReadingId: 'r-bad',
        meterId: 999,
        currentMeter: 110,
      );

      final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
        ..httpClientAdapter = _StubAdapter(
          (_) => ResponseBody.fromString(
            jsonEncode({
              'total_received': 2,
              'synced_count': 1,
              'invoices': [
                {
                  'id': 501,
                  'client_reading_id': 'r-ok',
                  'totalpaid': 64.2,
                },
              ],
              'failed_items': [
                {
                  'client_reading_id': 'r-bad',
                  'meter_id': 999,
                  'code': 'METER_NOT_FOUND',
                  'message': 'meter not found',
                },
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );

      final engine = SyncEngine(
        database: db,
        dio: dio,
        jitterProvider: () => 0.0,
      );

      final result = await engine.syncPending();
      expect(result.syncedCount, 1);
      expect(result.failedCount, 1);
      expect(result.pendingRemaining, 0);

      final okRow = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals('r-ok')))
          .getSingle();
      final badRow = await (db.select(db.readings)
            ..where((r) => r.clientReadingId.equals('r-bad')))
          .getSingle();
      expect(okRow.syncStatus, 'synced');
      expect(badRow.syncStatus, 'failed');
    });

    for (final authStatus in [401, 403]) {
      test(
          'treats HTTP $authStatus as retryable pending (does NOT poison batch to failed)',
          () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await _insertPendingReading(
          db,
          clientReadingId: 'r-$authStatus',
          meterId: 10,
          currentMeter: 150,
        );

        final scheduler = _FakeScheduler();
        final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
          ..httpClientAdapter = _StubAdapter(
            (_) => ResponseBody.fromString(
              jsonEncode({'title': 'Unauthorized'}),
              authStatus,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            ),
          );

        final engine = SyncEngine(
          database: db,
          dio: dio,
          backgroundScheduler: scheduler,
          jitterProvider: () => 0.0,
        );

        final result = await engine.syncPending();
        expect(result.failedCount, 0);
        expect(result.pendingRemaining, 1);
        expect(result.nextBackoff, const Duration(seconds: 5));

        final row = await (db.select(db.readings)
              ..where((r) => r.clientReadingId.equals('r-$authStatus')))
            .getSingle();
        expect(row.syncStatus, 'pending');
        expect(row.syncAttempts, 1);
      });
    }

    test(
        'WorkmanagerSyncScheduler catches PlatformException in scheduleRetry and registerPeriodicSync',
        () async {
      final mockWm = _MockWorkmanager();
      when(
        () => mockWm.registerPeriodicTask(
          any(),
          any(),
          frequency: any(named: 'frequency'),
          initialDelay: any(named: 'initialDelay'),
          existingWorkPolicy: any(named: 'existingWorkPolicy'),
          constraints: any(named: 'constraints'),
        ),
      ).thenThrow(
        PlatformException(code: 'not_initialized', message: 'not initialized'),
      );
      when(
        () => mockWm.registerOneOffTask(
          any(),
          any(),
          initialDelay: any(named: 'initialDelay'),
          existingWorkPolicy: any(named: 'existingWorkPolicy'),
          constraints: any(named: 'constraints'),
        ),
      ).thenThrow(
        PlatformException(code: 'not_initialized', message: 'not initialized'),
      );

      final scheduler = WorkmanagerSyncScheduler(workmanager: mockWm);
      await expectLater(scheduler.registerPeriodicSync(), completes);
      await expectLater(
        scheduler.scheduleRetry(const Duration(seconds: 5)),
        completes,
      );
    });
  });
}
