import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/db/app_database.dart';
import 'package:app/features/bootstrap/application/bootstrap_controller.dart';
import 'package:app/features/bootstrap/data/bootstrap_repository.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
      'BootstrapRepository stores ETag on 200, sends If-None-Match, and skips upsert on 304',
      () async {
    var bundleCalls = 0;
    var routeCalls = 0;
    String? sentIfNoneMatch;

    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
    dio.httpClientAdapter = _StubAdapter((options) {
      if (options.path == BootstrapRepository.offlineBundlePath) {
        bundleCalls++;
        sentIfNoneMatch = options.headers['If-None-Match'] as String?;
        if (bundleCalls == 1) {
          final body = jsonEncode({
            'organization': {'id': 1, 'org_name': 'อบต.ทดสอบ'},
            'periods': [
              {
                'id': 10,
                'org_id': 1,
                'period_name': '2569-12',
                'start_date': '2026-12-01',
                'end_date': '2026-12-31',
                'status': 'open',
              },
            ],
            'rate_config': {
              'id': 1,
              'meter_type_id': 1,
              'reserve_fee': 10,
              'vat_percent': 7,
              'tiers': [],
            },
            'meters': [
              {
                'meter_id': 101,
                'org_id': 1,
                'homeowner_name': 'นายสมชาย',
                'house_no': '10/1',
                'meternumber': 'HSG-0001',
                'zone_id': 1,
                'zone_name': 'หมู่ 1',
                'metertype_id': 1,
                'status': 'active',
                'last_meter_recording': 120.0,
              },
            ],
          });
          return ResponseBody.fromString(
            body,
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
              'etag': ['"abc123etag"'],
            },
          );
        }
        // Second call: return 304 Not Modified
        return ResponseBody.fromString(
          '',
          304,
          headers: {
            'etag': ['"abc123etag"'],
          },
        );
      }
      if (options.path == BootstrapRepository.meterRoutesPath) {
        routeCalls++;
        return ResponseBody.fromString(
          jsonEncode({'items': []}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString('Not Found', 404);
    });

    final repo = BootstrapRepository(dio: dio, database: db);

    // 1st pull -> 200 OK, stores ETag
    final first = await repo.fetchAndIngestBundle();
    expect(first.notModified, isFalse);
    expect(first.meterCount, 1);
    expect(sentIfNoneMatch, isNull);
    expect(routeCalls, 1);
    expect(await db.getBundleEtag(), '"abc123etag"');

    // 2nd pull -> sends If-None-Match, gets 304, skips meter-routes & upsert
    final second = await repo.fetchAndIngestBundle();
    expect(second.notModified, isTrue);
    expect(sentIfNoneMatch, '"abc123etag"');
    expect(routeCalls, 1); // Not called again on 304!
  });

  test('formatBootstrapDioError maps 401/500/offline to concise Thai text', () {
    final req = RequestOptions(path: '/api/v1/mobile/bootstrap');
    final err401 = DioException.badResponse(
      statusCode: 401,
      requestOptions: req,
      response: Response(requestOptions: req, statusCode: 401),
    );
    final msg401 = formatBootstrapDioError(err401);
    expect(msg401, contains('เข้าสู่ระบบใหม่'));
    expect(msg401, isNot(contains('validateStatus')));

    final err500 = DioException.badResponse(
      statusCode: 500,
      requestOptions: req,
      response: Response(requestOptions: req, statusCode: 500),
    );
    expect(formatBootstrapDioError(err500), contains('HTTP 500'));

    final errNet = DioException.connectionError(
      requestOptions: req,
      reason: 'SocketException',
    );
    expect(formatBootstrapDioError(errNet), contains('อินเทอร์เน็ต'));
  });
}
