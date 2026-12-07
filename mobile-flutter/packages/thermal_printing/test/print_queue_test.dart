import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:thermal_printing/thermal_printing.dart';

ReceiptSnapshot _sampleReceipt({
  String readingId = 'read-001',
  bool isCopy = false,
  String? liffUrl = 'https://liff.line.me/123456-abc?inv=INV-2026-001',
}) {
  return ReceiptSnapshot(
    readingId: readingId,
    orgName: 'อบต. ทดสอบ',
    orgAddress: '99 หมู่ 1 ต.ทดสอบ',
    orgPhone: '02-000-0000',
    invoiceNo: 'INV-2026-001',
    periodName: 'พฤษภาคม 2569',
    homeownerName: 'สมชาย ใจดี',
    houseNo: '12/1',
    meterNumber: 'TW-00101',
    lastMeter: 120.0,
    currentMeter: 135.0,
    waterUsed: 15.0,
    waterCharge: 90.0,
    reserveFee: 15.0,
    vatAmount: 7.35,
    totalPaid: 112.35,
    recordedAt: DateTime.utc(2026, 5, 2, 10, 30),
    recordedBy: 'จนท. ก้อง',
    liffUrl: liffUrl,
    isCopy: isCopy,
  );
}

PrinterProfile _sampleProfile({
  TransportKind transport = TransportKind.spp,
  PaperWidthMm paperWidth = PaperWidthMm.mm58,
  RendererMode rendererMode = RendererMode.text,
  int? codePage = 26,
}) {
  return PrinterProfile(
    deviceId: 'AA:BB:CC:DD:EE:01',
    name: 'XP-P300',
    transport: transport,
    paperWidth: paperWidth,
    rendererMode: rendererMode,
    codePage: codePage,
  );
}

PrinterDevice _sampleDevice({TransportKind transport = TransportKind.spp}) {
  return PrinterDevice(
    id: 'AA:BB:CC:DD:EE:01',
    name: 'XP-P300',
    transport: transport,
  );
}

bool _containsSequence(Uint8List haystack, List<int> needle) {
  if (needle.isEmpty || needle.length > haystack.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var matched = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matched = false;
        break;
      }
    }
    if (matched) return true;
  }
  return false;
}

void main() {
  group('Cp874TextRenderer', () {
    test('encodes Thai Unicode to TIS-620/CP874 and emits ESC @, ESC t, QR, and partial cut',
        () async {
      final renderer = Cp874TextRenderer();
      final bytes = await renderer.render(_sampleReceipt(), _sampleProfile());

      // ESC @ (0x1B 0x40)
      expect(_containsSequence(bytes, [0x1B, 0x40]), isTrue);
      // ESC t 26 (0x1B 0x74 0x1A)
      expect(_containsSequence(bytes, [0x1B, 0x74, 26]), isTrue);
      // Thai text "สมชาย" encoded in CP874: ส=0xCA, ม=0xC1, ช=0xAA, า=0xD2, ย=0xC2
      final encodedName = Cp874TextRenderer.encodeCp874('สมชาย');
      expect(encodedName, equals([0xCA, 0xC1, 0xAA, 0xD2, 0xC2]));
      expect(_containsSequence(bytes, encodedName), isTrue);
      // Native ESC/POS QR (GS ( k)
      expect(_containsSequence(bytes, [0x1D, 0x28, 0x6B]), isTrue);
      // Partial cut (0x1D 0x56 0x42 0x00)
      expect(_containsSequence(bytes, [0x1D, 0x56, 0x42, 0x00]), isTrue);
      // Normal receipt does NOT contain "*** สำเนา ***"
      final copyMarker = Cp874TextRenderer.encodeCp874('*** สำเนา ***');
      expect(_containsSequence(bytes, copyMarker), isFalse);
    });

    test('includes "*** สำเนา ***" when isCopy is true', () async {
      final renderer = Cp874TextRenderer();
      final bytes = await renderer.render(
        _sampleReceipt(isCopy: true),
        _sampleProfile(),
      );

      final copyMarker = Cp874TextRenderer.encodeCp874('*** สำเนา ***');
      expect(_containsSequence(bytes, copyMarker), isTrue);
    });
  });

  group('RasterReceiptRenderer & AutoReceiptRenderer', () {
    test('emits ESC @, GS v 0 banded raster header, and partial cut', () async {
      final renderer = RasterReceiptRenderer();
      final bytes = await renderer.render(
        _sampleReceipt(),
        _sampleProfile(
          paperWidth: PaperWidthMm.mm58,
          rendererMode: RendererMode.raster,
        ),
      );

      expect(_containsSequence(bytes, [0x1B, 0x40]), isTrue);
      // GS v 0 0x00 xL xH (384 dots / 8 = 48 bytes => 0x30, 0x00)
      expect(
        _containsSequence(bytes, [0x1D, 0x76, 0x30, 0x00, 48, 0x00]),
        isTrue,
      );
      expect(_containsSequence(bytes, [0x1D, 0x56, 0x42, 0x00]), isTrue);
    });

    test('AutoReceiptRenderer delegates based on RendererMode', () async {
      final auto = AutoReceiptRenderer();

      final textBytes = await auto.render(
        _sampleReceipt(),
        _sampleProfile(rendererMode: RendererMode.text, codePage: 26),
      );
      expect(_containsSequence(textBytes, [0x1B, 0x74, 26]), isTrue);
      expect(_containsSequence(textBytes, [0x1D, 0x76, 0x30]), isFalse);

      final rasterBytes = await auto.render(
        _sampleReceipt(),
        _sampleProfile(rendererMode: RendererMode.raster),
      );
      expect(_containsSequence(rasterBytes, [0x1D, 0x76, 0x30]), isTrue);

      // Auto with null codePage falls back to raster
      final autoFallbackBytes = await auto.render(
        _sampleReceipt(),
        _sampleProfile(rendererMode: RendererMode.auto, codePage: null),
      );
      expect(_containsSequence(autoFallbackBytes, [0x1D, 0x76, 0x30]), isTrue);
    });
  });

  group('ChunkedBleTransportHelper & Transports', () {
    test('chunks BLE payload by max(20, mtu - 3)', () {
      final payload = Uint8List.fromList(List.generate(55, (i) => i));

      // mtu=23 -> chunk size 20 -> 20, 20, 15
      final chunksSmall = ChunkedBleTransportHelper.chunk(payload, mtu: 23);
      expect(chunksSmall.map((c) => c.length).toList(), equals([20, 20, 15]));

      // mtu=10 -> floor at 20 -> 20, 20, 15
      final chunksFloor = ChunkedBleTransportHelper.chunk(payload, mtu: 10);
      expect(chunksFloor.map((c) => c.length).toList(), equals([20, 20, 15]));

      // mtu=53 -> chunk size 50 -> 50, 5
      final chunksLarge = ChunkedBleTransportHelper.chunk(payload, mtu: 53);
      expect(chunksLarge.map((c) => c.length).toList(), equals([50, 5]));
    });

    test('BlePrinterTransport writes chunked payloads through callback', () async {
      final received = <Uint8List>[];
      final ble = BlePrinterTransport(
        mtu: 23,
        chunkDelay: Duration.zero,
        onConnect: (_) async {},
        onWriteChunk: (chunk) async => received.add(chunk),
        onDisconnect: () async {},
      );

      await ble.connect(_sampleDevice(transport: TransportKind.ble));
      await ble.write(Uint8List.fromList(List.generate(45, (i) => i)));

      expect(ble.kind, TransportKind.ble);
      expect(ble.currentState, PrinterConnectionState.ready);
      expect(received.map((c) => c.length).toList(), equals([20, 20, 5]));

      await ble.disconnect();
      expect(ble.currentState, PrinterConnectionState.disconnected);
      await ble.dispose();
    });

    test('SppPrinterTransport connects, writes, and disconnects', () async {
      final sent = <Uint8List>[];
      final spp = SppPrinterTransport(
        onConnect: (_) async {},
        onWrite: (data) async => sent.add(data),
        onDisconnect: () async {},
      );

      await spp.connect(_sampleDevice(transport: TransportKind.spp));
      await spp.write(Uint8List.fromList([0x1B, 0x40]));

      expect(spp.kind, TransportKind.spp);
      expect(spp.currentState, PrinterConnectionState.ready);
      expect(sent.length, 1);
      expect(sent.first, equals([0x1B, 0x40]));

      await spp.disconnect();
      expect(spp.currentState, PrinterConnectionState.disconnected);
      await spp.dispose();
    });
  });

  group('PrintQueueService', () {
    test('processes job through queued -> rendering -> sending -> done',
        () async {
      final transport = FakePrinterTransport();
      await transport.connect(_sampleDevice());

      final queue = PrintQueueService(
        transport: transport,
        renderer: AutoReceiptRenderer(),
        profileProvider: _sampleProfile,
        deviceProvider: _sampleDevice,
      );

      final observedStatuses = <PrintJobStatus>[];
      final sub = queue.watchJobs().listen((jobs) {
        if (jobs.isNotEmpty) {
          observedStatuses.add(jobs.first.status);
        }
      });

      final created = await queue.enqueue(_sampleReceipt());
      await queue.waitUntilIdle();

      expect(created.status, PrintJobStatus.queued);
      expect(queue.jobs.single.status, PrintJobStatus.done);
      expect(queue.jobs.single.attempts, 1);
      expect(
        observedStatuses,
        containsAllInOrder([
          PrintJobStatus.queued,
          PrintJobStatus.rendering,
          PrintJobStatus.sending,
          PrintJobStatus.done,
        ]),
      );
      expect(transport.writtenPayloads.length, 1);

      await sub.cancel();
      await queue.dispose();
      await transport.dispose();
    });

    test('auto-retries up to 2 times with reconnect and succeeds on 3rd attempt',
        () async {
      final transport = FakePrinterTransport(
        failNextWrites: 2,
        disconnectOnWriteFailure: true,
      );
      await transport.connect(_sampleDevice());

      final queue = PrintQueueService(
        transport: transport,
        renderer: AutoReceiptRenderer(),
        profileProvider: _sampleProfile,
        deviceProvider: _sampleDevice,
        maxAutoRetries: 2,
      );

      await queue.enqueue(_sampleReceipt());
      await queue.waitUntilIdle();

      final job = queue.jobs.single;
      expect(job.status, PrintJobStatus.done);
      expect(job.attempts, 3);
      // Initial connect + 2 reconnect attempts
      expect(transport.connectCount, 3);
      expect(transport.writtenPayloads.length, 1);

      await queue.dispose();
      await transport.dispose();
    });

    test(
        'transitions to needsAttention after exceeding maxAutoRetries and recovers via manual retry',
        () async {
      final transport = FakePrinterTransport(
        failNextWrites: 3,
        disconnectOnWriteFailure: true,
      );
      await transport.connect(_sampleDevice());

      final queue = PrintQueueService(
        transport: transport,
        renderer: AutoReceiptRenderer(),
        profileProvider: _sampleProfile,
        deviceProvider: _sampleDevice,
        maxAutoRetries: 2,
      );

      final job = await queue.enqueue(_sampleReceipt());
      await queue.waitUntilIdle();

      expect(queue.jobs.single.status, PrintJobStatus.needsAttention);
      expect(queue.jobs.single.attempts, 3);
      expect(queue.jobs.single.lastError, isNotNull);

      // Manual retry now succeeds since failNextWrites is exhausted
      await queue.retry(job.id);
      await queue.waitUntilIdle();

      expect(queue.jobs.single.status, PrintJobStatus.done);
      expect(transport.writtenPayloads.length, 1);

      await queue.dispose();
      await transport.dispose();
    });

    test('reprint marks receipt snapshot with isCopy=true and prints "สำเนา"',
        () async {
      final transport = FakePrinterTransport();
      await transport.connect(_sampleDevice());

      final queue = PrintQueueService(
        transport: transport,
        renderer: AutoReceiptRenderer(),
        profileProvider: _sampleProfile,
        deviceProvider: _sampleDevice,
      );

      final job = await queue.reprint(_sampleReceipt(isCopy: false));
      await queue.waitUntilIdle();

      expect(job.receipt.isCopy, isTrue);
      expect(queue.jobs.single.status, PrintJobStatus.done);
      final copyMarker = Cp874TextRenderer.encodeCp874('*** สำเนา ***');
      expect(_containsSequence(transport.writtenBytes, copyMarker), isTrue);

      await queue.dispose();
      await transport.dispose();
    });

    test(
        'marks job failed on renderer exception and continues processing remaining jobs',
        () async {
      final transport = FakePrinterTransport();
      await transport.connect(_sampleDevice());

      final renderer = _FailingOnceRenderer(failReadingId: 'bad-render');
      final queue = PrintQueueService(
        transport: transport,
        renderer: renderer,
        profileProvider: _sampleProfile,
        deviceProvider: _sampleDevice,
      );

      final badJob = await queue.enqueue(_sampleReceipt(readingId: 'bad-render'));
      final goodJob = await queue.enqueue(_sampleReceipt(readingId: 'good-render'));
      await queue.waitUntilIdle();

      final finishedBad = queue.jobs.firstWhere((j) => j.id == badJob.id);
      final finishedGood = queue.jobs.firstWhere((j) => j.id == goodJob.id);

      expect(finishedBad.status, PrintJobStatus.failed);
      expect(finishedBad.lastError, contains('Simulated render crash'));
      expect(finishedGood.status, PrintJobStatus.done);
      expect(transport.writtenPayloads.length, 1);

      await queue.dispose();
      await transport.dispose();
    });
  });

  group('ReceiptSnapshot serialization and copyWith', () {
    test('copyWith preserves orgDeptName, logo, customerCode, dueDate, arrears, qrPayload',
        () {
      final logo = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      final due = DateTime.utc(2026, 5, 15);
      final original = ReceiptSnapshot(
        readingId: 'read-100',
        orgName: 'อบต. ทดสอบ',
        orgDeptName: 'กองการประปา',
        orgAddress: '99 หมู่ 1',
        orgPhone: '02-111-2222',
        orgLogoBytes: logo,
        invoiceNo: 'INV-100',
        periodName: 'พฤษภาคม 2569',
        homeownerName: 'สมชาย ใจดี',
        customerCode: 'CUST-0042',
        houseNo: '12/1',
        meterNumber: 'M-100',
        lastMeter: 100,
        currentMeter: 120,
        waterUsed: 20,
        waterCharge: 120,
        reserveFee: 10,
        vatAmount: 9.1,
        totalPaid: 139.1,
        recordedAt: DateTime.utc(2026, 5, 2, 10, 30),
        dueDate: due,
        arrears: const [
          ReceiptArrearLine(periodLabel: 'เม.ย. 69', amount: 85.5),
        ],
        qrPayload: '|099400012345601\rCUST0042\rINV100\r22460',
        recordedBy: 'จนท. ก้อง',
      );

      final copy = original.copyWith(isCopy: true);

      expect(copy.isCopy, isTrue);
      expect(copy.orgDeptName, 'กองการประปา');
      expect(copy.orgAddress, '99 หมู่ 1');
      expect(copy.orgPhone, '02-111-2222');
      expect(copy.orgLogoBytes, equals(logo));
      expect(copy.customerCode, 'CUST-0042');
      expect(copy.dueDate, due);
      expect(copy.arrears.length, 1);
      expect(copy.arrears.first.periodLabel, 'เม.ย. 69');
      expect(copy.arrears.first.amount, 85.5);
      expect(copy.grandTotal, closeTo(224.6, 0.001));
      expect(copy.qrPayload, '|099400012345601\rCUST0042\rINV100\r22460');
    });

    test('toJson/fromJson round-trips all fields including arrears, qrPayload, logo, dueDate',
        () {
      final logo = Uint8List.fromList([1, 2, 3, 4, 255]);
      final due = DateTime.utc(2026, 6, 15);
      final original = ReceiptSnapshot(
        readingId: 'read-200',
        orgName: 'อบต. ทดสอบ',
        orgDeptName: 'กองคลัง',
        orgAddress: '10 หมู่ 2',
        orgPhone: '02-999-8888',
        orgLogoBytes: logo,
        invoiceNo: 'INV-200',
        periodName: 'มิถุนายน 2569',
        homeownerName: 'สมหญิง มั่นคง',
        customerCode: 'CUST-0099',
        houseNo: '99/9',
        meterNumber: 'M-200',
        lastMeter: 50,
        currentMeter: 65,
        waterUsed: 15,
        waterCharge: 85,
        reserveFee: 10,
        vatAmount: 6.65,
        totalPaid: 101.65,
        recordedAt: DateTime.utc(2026, 6, 1, 9, 0),
        dueDate: due,
        arrears: const [
          ReceiptArrearLine(periodLabel: 'พ.ค. 69', amount: 110.0),
          ReceiptArrearLine(periodLabel: 'เม.ย. 69', amount: 95.25),
        ],
        qrPayload: '000201010212...',
        recordedBy: 'จนท. เอ',
        isCopy: true,
      );

      final decoded = ReceiptSnapshot.fromJson(original.toJson());

      expect(decoded.readingId, original.readingId);
      expect(decoded.orgName, original.orgName);
      expect(decoded.orgDeptName, 'กองคลัง');
      expect(decoded.orgAddress, '10 หมู่ 2');
      expect(decoded.orgPhone, '02-999-8888');
      expect(decoded.orgLogoBytes, equals(logo));
      expect(decoded.customerCode, 'CUST-0099');
      expect(decoded.dueDate, due);
      expect(decoded.arrears.length, 2);
      expect(decoded.arrears[0].periodLabel, 'พ.ค. 69');
      expect(decoded.arrears[0].amount, 110.0);
      expect(decoded.arrears[1].periodLabel, 'เม.ย. 69');
      expect(decoded.arrears[1].amount, 95.25);
      expect(decoded.qrPayload, '000201010212...');
      expect(decoded.isCopy, isTrue);
    });
  });

  group('Android Bluetooth permissions', () {
    test('returns ACCESS_FINE_LOCATION for Android 10-11 (API 29-30)', () {
      expect(
        requiredBluetoothPermissionsForAndroidSdk(29),
        equals(['ACCESS_FINE_LOCATION']),
      );
      expect(
        requiredBluetoothPermissionsForAndroidSdk(30),
        equals(['ACCESS_FINE_LOCATION']),
      );
    });

    test('returns BLUETOOTH_SCAN and BLUETOOTH_CONNECT for Android 12+ (API 31+)',
        () {
      expect(
        requiredBluetoothPermissionsForAndroidSdk(31),
        equals(['BLUETOOTH_SCAN', 'BLUETOOTH_CONNECT']),
      );
      expect(
        requiredBluetoothPermissionsForAndroidSdk(34),
        equals(['BLUETOOTH_SCAN', 'BLUETOOTH_CONNECT']),
      );
    });
  });
}

class _FailingOnceRenderer implements ReceiptRenderer {
  _FailingOnceRenderer({required this.failReadingId});

  final String failReadingId;
  final ReceiptRenderer _delegate = AutoReceiptRenderer();

  @override
  Future<Uint8List> render(
    ReceiptSnapshot snapshot,
    PrinterProfile profile,
  ) async {
    if (snapshot.readingId == failReadingId) {
      throw StateError('Simulated render crash');
    }
    return _delegate.render(snapshot, profile);
  }
}
