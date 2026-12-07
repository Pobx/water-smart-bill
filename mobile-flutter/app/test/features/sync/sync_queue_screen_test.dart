import 'dart:convert';

import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/features/bootstrap/application/bootstrap_controller.dart';
import 'package:app/features/sync/application/sync_controller.dart';
import 'package:app/features/sync/presentation/sync_queue_screen.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      _handler(options);

  @override
  void close({bool force = false}) {}
}

class _NoopScheduler implements BackgroundSyncScheduler {
  @override
  Future<void> registerPeriodicSync({
    Duration frequency = const Duration(minutes: 15),
  }) async {}

  @override
  Future<void> scheduleRetry(Duration delay) async {}
}

Future<void> _insertReading(
  AppDatabase db, {
  required String clientReadingId,
  required int meterId,
  required String syncStatus,
  String? lastError,
}) async {
  await db.into(db.readings).insert(
        ReadingsCompanion.insert(
          clientReadingId: clientReadingId,
          invNo: Value('INV-$clientReadingId'),
          meterId: meterId,
          periodId: 1,
          lastMeter: 100.0,
          currentMeter: 120.0,
          waterUsed: 20.0,
          waterCharge: 100.0,
          reserveFee: 10.0,
          vatAmount: 7.7,
          totalPaid: 117.7,
          recordedAt: DateTime.utc(2026, 12, 7, 10, 0),
          syncStatus: Value(syncStatus),
          lastError: Value(lastError),
        ),
      );
}

void main() {
  group('SyncController & SyncQueueScreen', () {
    test('syncNow requeues failed items and syncs them alongside pending items',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await _insertReading(
        db,
        clientReadingId: 'r-failed',
        meterId: 1,
        syncStatus: 'failed',
        lastError: 'HTTP 400: temporary validation error',
      );
      await _insertReading(
        db,
        clientReadingId: 'r-pending',
        meterId: 2,
        syncStatus: 'pending',
      );

      final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
        ..httpClientAdapter = _StubAdapter(
          (_) => ResponseBody.fromString(
            jsonEncode({
              'total_received': 2,
              'synced_count': 2,
              'invoices': [
                {'id': 101, 'client_reading_id': 'r-failed', 'totalpaid': 117.7},
                {'id': 102, 'client_reading_id': 'r-pending', 'totalpaid': 117.7},
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(dio),
          backgroundSyncSchedulerProvider.overrideWithValue(_NoopScheduler()),
        ],
      );
      addTearDown(container.dispose);

      final result =
          await container.read(syncControllerProvider.notifier).syncNow();

      expect(result.syncedCount, 2);
      expect(result.failedCount, 0);
      expect(result.pendingRemaining, 0);

      final rows = await db.select(db.readings).get();
      expect(rows.every((r) => r.syncStatus == 'synced'), isTrue);
    });

    testWidgets(
        'SyncQueueScreen displays syncState.errorMessage and cooldown timer automatically re-enables button',
        (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await _insertReading(
        db,
        clientReadingId: 'r-503',
        meterId: 1,
        syncStatus: 'pending',
      );

      final dio = Dio(BaseOptions(baseUrl: 'https://staging.api.wsbill.tech'))
        ..httpClientAdapter = _StubAdapter(
          (_) => ResponseBody.fromString(
            jsonEncode({'title': 'Service Unavailable'}),
            503,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );

      var fakeNow = DateTime.utc(2026, 12, 7, 10, 0, 0);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            apiDioProvider.overrideWithValue(dio),
            backgroundSyncSchedulerProvider.overrideWithValue(_NoopScheduler()),
            syncClockProvider.overrideWithValue(() => fakeNow),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SyncQueueScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap "ซิงค์ตอนนี้" -> 503 sets errorMessage and 15s cooldown.
      await tester.tap(find.text('ซิงค์ตอนนี้'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      // errorMessage must be rendered in SyncQueueScreen.
      expect(
        find.textContaining('HTTP 503'),
        findsOneWidget,
      );
      // Button shows cooldown label.
      expect(find.textContaining('รอซิงค์อีกครั้ง'), findsOneWidget);

      // Advance fake clock & timer past 15s cooldown -> button must re-enable automatically.
      fakeNow = fakeNow.add(const Duration(seconds: 16));
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      expect(find.text('ซิงค์ตอนนี้'), findsOneWidget);

      // Unmount widget tree so Drift StreamQueryStore closes its 0ms timer cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });
}
