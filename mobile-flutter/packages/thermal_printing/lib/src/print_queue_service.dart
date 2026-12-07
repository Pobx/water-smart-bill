import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'models.dart';
import 'printer_transport.dart';
import 'receipt_renderer.dart';

/// Asynchronous FIFO thermal print queue with automatic reconnect & retry.
///
/// Each enqueued [ReceiptSnapshot] transitions through:
/// `queued` -> `rendering` -> `sending` -> `done`.
///
/// On transient transport errors, the worker retries up to [maxAutoRetries]
/// times (attempting a reconnect when disconnected) before marking the job as
/// [PrintJobStatus.needsAttention].
class PrintQueueService {
  PrintQueueService({
    required PrinterTransport transport,
    required ReceiptRenderer renderer,
    required PrinterProfile Function() profileProvider,
    PrinterDevice? Function()? deviceProvider,
    this.maxAutoRetries = 2,
    this.retryDelay = Duration.zero,
    String Function()? idGenerator,
    DateTime Function()? clock,
  })  : _transport = transport,
        _renderer = renderer,
        _profileProvider = profileProvider,
        _deviceProvider = deviceProvider,
        _idGenerator = idGenerator ?? _defaultIdGenerator,
        _clock = clock ?? (() => DateTime.now().toUtc());

  static int _idCounter = 0;
  static String _defaultIdGenerator() {
    _idCounter++;
    return 'print-job-$_idCounter';
  }

  final PrinterTransport _transport;
  final ReceiptRenderer _renderer;
  final PrinterProfile Function() _profileProvider;
  final PrinterDevice? Function()? _deviceProvider;
  final int maxAutoRetries;
  final Duration retryDelay;
  final String Function() _idGenerator;
  final DateTime Function() _clock;

  final List<PrintJobRecord> _jobs = [];
  final Queue<String> _pendingIds = Queue<String>();
  final _jobsController =
      StreamController<List<PrintJobRecord>>.broadcast(sync: true);

  bool _isProcessing = false;
  bool _disposed = false;
  Completer<void>? _idleCompleter;

  List<PrintJobRecord> get jobs => List.unmodifiable(_jobs);

  Stream<List<PrintJobRecord>> watchJobs() => _jobsController.stream;

  /// Enqueues [receipt] for background printing without blocking the caller.
  Future<PrintJobRecord> enqueue(
    ReceiptSnapshot receipt, {
    String? jobId,
  }) async {
    _ensureNotDisposed();
    final now = _clock();
    final record = PrintJobRecord(
      id: jobId ?? _idGenerator(),
      receipt: receipt,
      status: PrintJobStatus.queued,
      attempts: 0,
      createdAt: now,
      updatedAt: now,
    );
    _jobs.add(record);
    _pendingIds.addLast(record.id);
    _emit();
    _scheduleWorker();
    return record;
  }

  /// Enqueues a duplicate copy of [receipt] with `isCopy: true`.
  Future<PrintJobRecord> reprint(
    ReceiptSnapshot receipt, {
    String? jobId,
  }) {
    return enqueue(receipt.copyWith(isCopy: true), jobId: jobId);
  }

  /// Manually retries a job in [PrintJobStatus.needsAttention] or
  /// [PrintJobStatus.failed].
  Future<void> retry(String jobId) async {
    _ensureNotDisposed();
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index < 0) return;

    _jobs[index] = _jobs[index].copyWith(
      status: PrintJobStatus.queued,
      clearLastError: true,
      updatedAt: _clock(),
    );
    _pendingIds.addLast(jobId);
    _emit();
    _scheduleWorker();
  }

  /// Resolves once all currently queued and in-flight jobs finish processing.
  Future<void> waitUntilIdle() async {
    if (!_isProcessing && _pendingIds.isEmpty) return;
    _idleCompleter ??= Completer<void>();
    await _idleCompleter!.future;
  }

  Future<void> dispose() async {
    _disposed = true;
    _pendingIds.clear();
    if (_idleCompleter != null && !_idleCompleter!.isCompleted) {
      _idleCompleter!.complete();
    }
    await _jobsController.close();
  }

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError('PrintQueueService has been disposed');
    }
  }

  void _emit() {
    if (!_jobsController.isClosed) {
      _jobsController.add(List.unmodifiable(_jobs));
    }
  }

  void _scheduleWorker() {
    if (_isProcessing || _disposed) return;
    _isProcessing = true;
    _idleCompleter ??= Completer<void>();
    unawaited(_processLoop());
  }

  Future<void> _processLoop() async {
    try {
      while (!_disposed && _pendingIds.isNotEmpty) {
        final jobId = _pendingIds.removeFirst();
        try {
          await _processJob(jobId);
        } catch (err) {
          _updateJob(
            jobId,
            status: PrintJobStatus.failed,
            lastError: err.toString(),
          );
        }
      }
    } finally {
      _isProcessing = false;
      final completer = _idleCompleter;
      _idleCompleter = null;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _processJob(String jobId) async {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index < 0) return;

    final profile = _profileProvider();
    final device = _deviceProvider?.call() ??
        PrinterDevice(
          id: profile.deviceId,
          name: profile.name,
          transport: profile.transport,
        );

    // 1. Rendering phase
    _updateJob(jobId, status: PrintJobStatus.rendering, clearLastError: true);
    final Uint8List payload;
    try {
      payload = await _renderer.render(_jobs[index].receipt, profile);
    } catch (err) {
      _updateJob(
        jobId,
        status: PrintJobStatus.failed,
        lastError: err.toString(),
      );
      return;
    }

    // 2. Sending phase with auto-retry + reconnect
    var sendFailures = 0;
    while (!_disposed) {
      final current = _findJob(jobId);
      if (current == null) return;

      final nextAttempt = current.attempts + 1;
      _updateJob(
        jobId,
        status: PrintJobStatus.sending,
        attempts: nextAttempt,
        clearLastError: true,
      );

      try {
        if (_transport.currentState != PrinterConnectionState.ready) {
          await _transport.connect(device);
        }
        await _transport.write(payload);
        _updateJob(jobId, status: PrintJobStatus.done, clearLastError: true);
        return;
      } catch (err) {
        sendFailures++;
        if (sendFailures <= maxAutoRetries) {
          if (retryDelay > Duration.zero) {
            await Future<void>.delayed(retryDelay);
          }
          continue;
        }
        _updateJob(
          jobId,
          status: PrintJobStatus.needsAttention,
          lastError: err.toString(),
        );
        return;
      }
    }
  }

  PrintJobRecord? _findJob(String jobId) {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    return index < 0 ? null : _jobs[index];
  }

  void _updateJob(
    String jobId, {
    PrintJobStatus? status,
    int? attempts,
    String? lastError,
    bool clearLastError = false,
  }) {
    final index = _jobs.indexWhere((j) => j.id == jobId);
    if (index < 0) return;
    _jobs[index] = _jobs[index].copyWith(
      status: status,
      attempts: attempts,
      lastError: lastError,
      clearLastError: clearLastError,
      updatedAt: _clock(),
    );
    _emit();
  }
}
