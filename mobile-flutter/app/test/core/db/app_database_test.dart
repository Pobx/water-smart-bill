import 'dart:io';

import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockDio extends Mock implements Dio {}

Map<String, dynamic> _sampleBundleJson({
  double meter101LastReading = 120.0,
  double meter102LastReading = 50.0,
  String meter101HomeownerName = 'สมชาย ใจดี',
}) {
  return {
    'organization': {
      'id': 1,
      'org_code': 'OBT-01',
      'org_name': 'อบต. ทดสอบ',
      'org_address': '99 หมู่ 1 ต.ทดสอบ',
      'org_phone': '02-000-0000',
      'vat': 7.0,
      'meternumbercode': 'TW',
    },
    'periods': [
      {
        'id': 10,
        'org_id': 1,
        'period_name': 'เมษายน 2569',
        'start_date': '2026-04-01',
        'end_date': '2026-04-30',
        'status': 'closed',
      },
      {
        'id': 11,
        'org_id': 1,
        'period_name': 'พฤษภาคม 2569',
        'start_date': '2026-05-01',
        'end_date': '2026-05-31',
        'status': 'active',
      },
    ],
    'rate_config': {
      'id': 5,
      'org_id': 1,
      'meter_type_id': 1,
      'meter_type_name': 'มิเตอร์บ้านพักอาศัย 1/2 นิ้ว',
      'pricing_type': 'progressive',
      'reserve_fee': 15.0,
      'vat': 7.0,
      'tiers': [
        {
          'tier_order': 1,
          'min_units': 0,
          'max_units': 10,
          'rate_per_unit': 5.0,
        },
        {
          'tier_order': 2,
          'min_units': 11,
          'max_units': 20,
          'rate_per_unit': 8.0,
        },
        {
          'tier_order': 3,
          'min_units': 21,
          'max_units': null,
          'rate_per_unit': 10.0,
        },
      ],
    },
    'zones': [
      {
        'id': 1,
        'org_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'moo_no': 1,
        'status': 'active',
      },
    ],
    'meters': [
      {
        'meter_id': 101,
        'org_id': 1,
        'user_id': 1001,
        'homeowner_name': meter101HomeownerName,
        'homeowner_avatar_url': '/api/v1/avatars/default?name=Somchai',
        'house_no': '12/1',
        'meternumber': 'TW-00101',
        'undertake_zone_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'undertake_subzone_id': 1,
        'subzone_name': 'ซอย 1',
        'metertype_id': 1,
        'meter_type_name': '1/2 นิ้ว',
        'status': 'active',
        'cutmeter': '0',
        'last_meter_recording': meter101LastReading,
        'route_id': 7,
      },
      {
        'meter_id': 102,
        'org_id': 1,
        'user_id': 1002,
        'homeowner_name': 'สมหญิง รักน้ำ',
        'homeowner_avatar_url': '',
        'house_no': '12/2',
        'meternumber': 'TW-00102',
        'undertake_zone_id': 1,
        'zone_name': 'หมู่ 1 บ้านเหนือ',
        'undertake_subzone_id': 1,
        'subzone_name': 'ซอย 2',
        'metertype_id': 1,
        'meter_type_name': '1/2 นิ้ว',
        'status': 'active',
        'cutmeter': '0',
        'last_meter_recording': meter102LastReading,
        'route_id': 8,
      },
    ],
  };
}

Map<String, dynamic> _sampleRoutesJson() {
  return {
    'items': [
      {'id': 7, 'org_id': 1, 'name': 'สายจด A (หมู่ 1 เหนือ)', 'staff_id': 42},
      {'id': 8, 'org_id': 1, 'name': 'สายจด B (หมู่ 1 ใต้)', 'staff_id': null},
    ],
  };
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase — bundle upsert & reactive queries', () {
    test('upserts org, periods, rate config + tiers, routes, meters and sync_state', () async {
      final bundle = OfflineBundlePayload.fromJson(_sampleBundleJson());
      final routes = parseMeterRoutesResponse(_sampleRoutesJson());
      final syncedAt = DateTime.utc(2026, 5, 2, 10, 30);

      await db.upsertBundle(bundle, routes, syncedAt: syncedAt);

      final activePeriod = await db.watchActivePeriod().first;
      expect(activePeriod, isNotNull);
      expect(activePeriod!.id, 11);
      expect(activePeriod.periodName, 'พฤษภาคม 2569');

      final storedRoutes = await db.watchRoutes().first;
      expect(storedRoutes, hasLength(2));
      expect(storedRoutes.first.name, 'สายจด A (หมู่ 1 เหนือ)');

      final allMeters = await db.watchMeters().first;
      expect(allMeters, hasLength(2));

      final route7Meters = await db.watchMeters(routeId: 7).first;
      expect(route7Meters, hasLength(1));
      expect(route7Meters.single.meterId, 101);

      final searchMeters = await db.watchMeters(query: 'สมหญิง').first;
      expect(searchMeters, hasLength(1));
      expect(searchMeters.single.meterId, 102);

      final lastBundleAt = await db.getSyncState('last_bundle_at');
      expect(lastBundleAt, syncedAt.toIso8601String());
    });

    test('protects lastMeterRecording of meters with pending or syncing readings on re-pull', () async {
      final initialBundle = OfflineBundlePayload.fromJson(
        _sampleBundleJson(meter101LastReading: 120.0, meter102LastReading: 50.0),
      );
      final routes = parseMeterRoutesResponse(_sampleRoutesJson());
      await db.upsertBundle(initialBundle, routes);

      // Insert a pending local reading for meter 101
      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'read-uuid-101',
              meterId: 101,
              periodId: 11,
              lastMeter: 120.0,
              currentMeter: 135.0,
              waterUsed: 15.0,
              waterCharge: 90.0,
              reserveFee: 15.0,
              vatAmount: 7.35,
              totalPaid: 112.35,
              recordedAt: DateTime.utc(2026, 5, 2, 11, 0),
              syncStatus: const Value('pending'),
            ),
          );

      // Re-pull bundle with updated server values for both meters
      final updatedBundle = OfflineBundlePayload.fromJson(
        _sampleBundleJson(
          meter101LastReading: 125.0,
          meter102LastReading: 65.0,
          meter101HomeownerName: 'สมชาย ใจดี (อัปเดต)',
        ),
      );
      await db.upsertBundle(updatedBundle, routes);

      final meters = await db.watchMeters().first;
      final m101 = meters.firstWhere((m) => m.meterId == 101);
      final m102 = meters.firstWhere((m) => m.meterId == 102);

      // Meter 101 has a pending reading -> lastMeterRecording MUST NOT be overwritten,
      // while non-dirty metadata (homeownerName) is updated.
      expect(m101.lastMeterRecording, 120.0);
      expect(m101.homeownerName, 'สมชาย ใจดี (อัปเดต)');

      // Meter 102 has no unsynced reading -> lastMeterRecording updates normally.
      expect(m102.lastMeterRecording, 65.0);
    });

    test('effectiveLastMeter returns max of meter.lastMeterRecording and unsynced local readings', () async {
      final bundle = OfflineBundlePayload.fromJson(
        _sampleBundleJson(meter101LastReading: 120.0),
      );
      await db.upsertBundle(bundle, parseMeterRoutesResponse(_sampleRoutesJson()));

      expect(await db.effectiveLastMeter(101), 120.0);

      // Add a pending reading with currentMeter = 135.0
      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'read-uuid-1',
              meterId: 101,
              periodId: 11,
              lastMeter: 120.0,
              currentMeter: 135.0,
              waterUsed: 15.0,
              waterCharge: 90.0,
              reserveFee: 15.0,
              vatAmount: 7.35,
              totalPaid: 112.35,
              recordedAt: DateTime.utc(2026, 5, 2, 11, 0),
              syncStatus: const Value('pending'),
            ),
          );

      expect(await db.effectiveLastMeter(101), 135.0);

      // Add a second unsynced reading (syncing) for a newer period with currentMeter = 152.0
      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'read-uuid-2',
              meterId: 101,
              periodId: 12,
              lastMeter: 135.0,
              currentMeter: 152.0,
              waterUsed: 17.0,
              waterCharge: 106.0,
              reserveFee: 15.0,
              vatAmount: 8.47,
              totalPaid: 129.47,
              recordedAt: DateTime.utc(2026, 6, 2, 11, 0),
              syncStatus: const Value('syncing'),
            ),
          );

      expect(await db.effectiveLastMeter(101), 152.0);
    });

    test('hasPendingSyncReadings and watchPendingSyncCount reflect unsynced readings accurately', () async {
      expect(await db.hasPendingSyncReadings(), isFalse);
      expect(await db.watchPendingSyncCount().first, 0);

      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'read-pending-1',
              meterId: 101,
              periodId: 11,
              lastMeter: 120.0,
              currentMeter: 130.0,
              waterUsed: 10.0,
              waterCharge: 50.0,
              reserveFee: 15.0,
              vatAmount: 4.55,
              totalPaid: 69.55,
              recordedAt: DateTime.utc(2026, 5, 2, 12, 0),
              syncStatus: const Value('pending'),
            ),
          );

      expect(await db.hasPendingSyncReadings(), isTrue);
      expect(await db.watchPendingSyncCount().first, 1);

      final period11Readings = await db.watchReadingsForPeriod(11).first;
      expect(period11Readings, hasLength(1));
      expect(period11Readings.single.clientReadingId, 'read-pending-1');

      // Mark as synced -> no longer pending
      await (db.update(db.readings)
            ..where((r) => r.clientReadingId.equals('read-pending-1')))
          .write(const ReadingsCompanion(syncStatus: Value('synced')));

      expect(await db.hasPendingSyncReadings(), isFalse);
      expect(await db.watchPendingSyncCount().first, 0);
    });

    test('beforeOpen enables foreign_keys, busy_timeout=5000, and WAL on file DB',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('wsb_db_wal_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final fileDb = AppDatabase(
        NativeDatabase(File('${tempDir.path}/test.sqlite')),
      );
      addTearDown(fileDb.close);

      final fk = await fileDb.customSelect('PRAGMA foreign_keys;').getSingle();
      final busy =
          await fileDb.customSelect('PRAGMA busy_timeout;').getSingle();
      final mode =
          await fileDb.customSelect('PRAGMA journal_mode;').getSingle();

      expect(fk.data.values.first, 1);
      expect(busy.data.values.first, 5000);
      expect(mode.data.values.first.toString().toLowerCase(), 'wal');
    });

    test(
        'upsertBundle prunes stale/other-org orgProfiles, rateConfigs, and meters without deleting dirty unsynced readings',
        () async {
      // Seed Org 1 bundle (meters 101 & 102, rateConfig 5)
      final org1Bundle = OfflineBundlePayload.fromJson(_sampleBundleJson());
      await db.upsertBundle(org1Bundle, parseMeterRoutesResponse(_sampleRoutesJson()));

      // Add a pending unsynced reading for meter 101 (Org 1)
      await db.into(db.readings).insert(
            ReadingsCompanion.insert(
              clientReadingId: 'dirty-org1-101',
              meterId: 101,
              periodId: 11,
              lastMeter: 120.0,
              currentMeter: 140.0,
              waterUsed: 20.0,
              waterCharge: 130.0,
              reserveFee: 15.0,
              vatAmount: 10.15,
              totalPaid: 155.15,
              recordedAt: DateTime.utc(2026, 5, 2, 12, 0),
              syncStatus: const Value('pending'),
            ),
          );

      // Now pull a new bundle for Org 2 (orgId=2, rateConfig=99, only meter 201)
      final org2Json = {
        'organization': {
          'id': 2,
          'org_code': 'OBT-02',
          'org_name': 'อบต. อื่น',
          'org_address': '1 หมู่ 2',
          'org_phone': '02-111-1111',
          'vat': 7.0,
          'meternumbercode': 'TW2',
        },
        'periods': [
          {
            'id': 20,
            'org_id': 2,
            'period_name': 'มิถุนายน 2569',
            'start_date': '2026-06-01',
            'end_date': '2026-06-30',
            'status': 'active',
          },
        ],
        'rate_config': {
          'id': 99,
          'org_id': 2,
          'meter_type_id': 1,
          'meter_type_name': 'มิเตอร์ 1/2 นิ้ว',
          'pricing_type': 'progressive',
          'reserve_fee': 20.0,
          'vat': 7.0,
          'tiers': [
            {
              'tier_order': 1,
              'min_units': 0,
              'max_units': null,
              'rate_per_unit': 6.0,
            },
          ],
        },
        'zones': const <Map<String, dynamic>>[],
        'meters': [
          {
            'meter_id': 201,
            'org_id': 2,
            'user_id': 2001,
            'homeowner_name': 'ผู้ใช้ อบต. 2',
            'homeowner_avatar_url': '',
            'house_no': '99/1',
            'meternumber': 'TW2-00201',
            'undertake_zone_id': 2,
            'zone_name': 'หมู่ 2',
            'undertake_subzone_id': 2,
            'subzone_name': '',
            'metertype_id': 1,
            'meter_type_name': '1/2 นิ้ว',
            'status': 'active',
            'cutmeter': '0',
            'last_meter_recording': 10.0,
            'route_id': 21,
          },
        ],
      };

      await db.upsertBundle(
        OfflineBundlePayload.fromJson(org2Json),
        const [],
      );

      // orgProfiles should only contain Org 2
      final orgs = await db.select(db.orgProfiles).get();
      expect(orgs.map((o) => o.orgId).toList(), [2]);

      // rateConfigs and rateTiers should only contain rateConfig 99
      final configs = await db.select(db.rateConfigs).get();
      expect(configs.map((c) => c.id).toList(), [99]);
      final tiers = await db.select(db.rateTiers).get();
      expect(tiers.every((t) => t.rateConfigId == 99), isTrue);

      // Clean stale meter 102 MUST be pruned; meter 201 is present;
      // dirty meter 101 (with pending reading) MUST be preserved.
      final storedMeters = await db.watchMeters().first;
      final storedMeterIds = storedMeters.map((m) => m.meterId).toSet();
      expect(storedMeterIds, contains(201));
      expect(storedMeterIds, contains(101));
      expect(storedMeterIds, isNot(contains(102)));

      // Dirty unsynced reading MUST remain intact.
      final storedReadings = await db.select(db.readings).get();
      expect(storedReadings.map((r) => r.clientReadingId).toList(), [
        'dirty-org1-101',
      ]);
    });
  });

  group('BootstrapRepository — API fetch and DB ingestion', () {
    test('fetches offline-bundle and meter-routes and persists them atomically', () async {
      final mockDio = _MockDio();

      when(
        () => mockDio.get<dynamic>(
          '/api/v1/tabwater/offline-bundle',
          queryParameters: any(named: 'queryParameters'),
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async => Response<dynamic>(
          requestOptions: RequestOptions(path: '/api/v1/tabwater/offline-bundle'),
          statusCode: 200,
          data: _sampleBundleJson(),
        ),
      );

      when(
        () => mockDio.get<Map<String, dynamic>>(
          '/api/v1/tabwater/meter-routes',
        ),
      ).thenAnswer(
        (_) async => Response<Map<String, dynamic>>(
          requestOptions: RequestOptions(path: '/api/v1/tabwater/meter-routes'),
          statusCode: 200,
          data: _sampleRoutesJson(),
        ),
      );

      final repo = BootstrapRepository(dio: mockDio, database: db);
      final result = await repo.fetchAndIngestBundle();

      expect(result.meterCount, 2);
      expect(result.routeCount, 2);
      expect(result.periodCount, 2);
      expect(await db.watchMeters().first, hasLength(2));
      expect(await db.watchRoutes().first, hasLength(2));
      expect(await db.getSyncState('last_bundle_at'), isNotNull);
    });

    test('BootstrapController transitions Idle -> Ready and handles DioException -> Error', () async {
      final mockDio = _MockDio();
      when(
        () => mockDio.get<dynamic>(
          '/api/v1/tabwater/offline-bundle',
          queryParameters: any(named: 'queryParameters'),
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async => Response<dynamic>(
          requestOptions: RequestOptions(path: '/api/v1/tabwater/offline-bundle'),
          statusCode: 200,
          data: _sampleBundleJson(),
        ),
      );
      when(
        () => mockDio.get<Map<String, dynamic>>(
          '/api/v1/tabwater/meter-routes',
        ),
      ).thenAnswer(
        (_) async => Response<Map<String, dynamic>>(
          requestOptions: RequestOptions(path: '/api/v1/tabwater/meter-routes'),
          statusCode: 200,
          data: _sampleRoutesJson(),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(mockDio),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(bootstrapControllerProvider), isA<BootstrapIdle>());

      final res = await container
          .read(bootstrapControllerProvider.notifier)
          .refreshBundle();
      expect(res, isNotNull);
      expect(container.read(bootstrapControllerProvider), isA<BootstrapReady>());

      // Simulate offline DioException
      when(
        () => mockDio.get<dynamic>(
          '/api/v1/tabwater/offline-bundle',
          queryParameters: any(named: 'queryParameters'),
          options: any(named: 'options'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/api/v1/tabwater/offline-bundle'),
          message: 'offline',
        ),
      );

      // Immediate repeat within 30s cooldown is throttled (stays BootstrapReady)
      final throttled = await container
          .read(bootstrapControllerProvider.notifier)
          .refreshBundle();
      expect(throttled, isNull);
      expect(container.read(bootstrapControllerProvider), isA<BootstrapReady>());

      // Forced refresh bypasses cooldown and transitions to BootstrapError
      final failed = await container
          .read(bootstrapControllerProvider.notifier)
          .refreshBundle(force: true);
      expect(failed, isNull);
      expect(container.read(bootstrapControllerProvider), isA<BootstrapError>());
    });
  });
}
