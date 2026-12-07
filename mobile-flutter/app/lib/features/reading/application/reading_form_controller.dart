import 'dart:async';

import 'package:app/features/printing/application/printer_settings_controller.dart';
import 'package:app/features/reading/data/reading_repository.dart';
import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:app/features/reading/domain/reading_form_state.dart';
import 'package:app/features/reading/domain/reading_validator.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Riverpod controller managing meter reading input, live progressive billing
/// preview via `billing_core`, validation, and non-blocking transactional save.
class ReadingFormController extends Notifier<ReadingFormState> {
  ReadingFormController(this.meterId);

  final int meterId;

  static const int _maxInputLength = 10;
  static const int _maxDecimalPlaces = 2;

  bool _disposed = false;
  Future<void>? _loadFuture;

  ReadingRepository get _repository => ref.read(readingRepositoryProvider);

  @override
  ReadingFormState build() {
    _disposed = false;
    _loadFuture = null;
    ref.onDispose(() {
      _disposed = true;
    });
    Future.microtask(load);
    return const ReadingLoading();
  }

  /// Loads meter, active period, rate config/tiers, org profile, and
  /// `effectiveLastMeter` from Drift. Safe to call multiple times; deduplicates
  /// in-flight loads.
  Future<void> load() {
    if (state is ReadingEditing || state is ReadingSaved) {
      return Future.value();
    }
    final inFlight = _loadFuture;
    if (inFlight != null) return inFlight;

    final future = _performLoad();
    _loadFuture = future;
    future.whenComplete(() {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    });
    return future;
  }

  Future<void> _performLoad() async {
    try {
      final context = await _repository.loadContext(meterId);
      if (_disposed) return;
      state = _buildEditingState(context: context, inputText: '');
    } catch (e) {
      if (_disposed) return;
      state = ReadingFailed(message: e.toString());
    }
  }

  ReadingEditing? get _activeEditing => switch (state) {
        ReadingEditing e => e,
        ReadingFailed(:final previousEditing) => previousEditing,
        _ => null,
      };

  /// Appends a single keypad character (`0`–`9` or `.`) to the current input.
  /// Also recovers smoothly from [ReadingFailed] when `previousEditing` is set.
  void appendKey(String key) {
    final current = _activeEditing;
    if (current == null) return;

    final text = current.inputText;
    if (text.length >= _maxInputLength) return;

    String next;
    if (key == '.') {
      if (text.contains('.')) return;
      next = text.isEmpty ? '0.' : '$text.';
    } else if (RegExp(r'^[0-9]$').hasMatch(key)) {
      final dotIndex = text.indexOf('.');
      if (dotIndex != -1 && (text.length - dotIndex - 1) >= _maxDecimalPlaces) {
        return;
      }
      if (text == '0') {
        next = key;
      } else {
        next = '$text$key';
      }
    } else {
      return;
    }

    state = _buildEditingState(
      context: current.context,
      inputText: next,
      photoLocalPath: current.photoLocalPath,
      ocrResult: current.ocrResult,
    );
  }

  /// Removes the last character from the current input.
  /// Also recovers smoothly from [ReadingFailed] when `previousEditing` is set.
  void backspace() {
    final current = _activeEditing;
    if (current == null) return;
    if (current.inputText.isEmpty) {
      if (state is ReadingFailed) {
        state = current;
      }
      return;
    }

    final next = current.inputText.substring(0, current.inputText.length - 1);
    state = _buildEditingState(
      context: current.context,
      inputText: next,
      photoLocalPath: current.photoLocalPath,
      ocrResult: current.ocrResult,
    );
  }

  /// Replaces the input text directly (useful for OCR pre-fill or tests).
  /// Also recovers smoothly from [ReadingFailed] when `previousEditing` is set.
  void setInputText(String value) {
    final current = _activeEditing;
    if (current == null) return;

    state = _buildEditingState(
      context: current.context,
      inputText: value.trim(),
      photoLocalPath: current.photoLocalPath,
      ocrResult: current.ocrResult,
    );
  }

  /// Applies an ephemeral on-device OCR parse result (photo is already deleted).
  ///
  /// **ADR 0003 Assisted Input Constraint:** Always stays in [ReadingEditing]
  /// so field staff can review and manually edit digits before saving; NEVER
  /// auto-saves.
  void applyOcrCapture({
    String? photoLocalPath,
    OcrParseResult? ocr,
  }) {
    final current = _activeEditing;
    if (current == null) return;

    final nextInput =
        (ocr != null && ocr.hasReading) ? ocr.digits : current.inputText;

    state = _buildEditingState(
      context: current.context,
      inputText: nextInput,
      photoLocalPath: null,
      ocrResult: ocr,
    );
  }

  /// Clears the input field back to empty.
  void clearInput() {
    setInputText('');
  }

  /// Commits the reading (and optional queued print job) inside a single Drift
  /// transaction and transitions immediately to [ReadingSaved] without waiting
  /// for Bluetooth printing or network sync.
  /// Also allows retrying directly from [ReadingFailed] when `previousEditing` is set.
  Future<ReadingSaved?> save({
    required bool enqueuePrint,
    String recordedBy = '',
  }) async {
    final current = _activeEditing;
    if (current == null) return null;
    if (!current.canSave) return null;

    final currentMeter = current.parsedCurrentMeter!;
    final breakdown = current.breakdown!;

    state = ReadingSaving(editing: current, enqueuePrint: enqueuePrint);

    try {
      final savedResult = await _repository.saveReading(
        context: current.context,
        currentMeter: currentMeter,
        breakdown: breakdown,
        enqueuePrint: enqueuePrint,
        recordedBy: recordedBy,
        photoLocalPath: null,
        ocrText: current.ocrResult?.digits,
        ocrConfidence: current.ocrResult?.confidence,
      );
      if (_disposed) return null;

      final savedState = ReadingSaved(
        clientReadingId: savedResult.clientReadingId,
        invNo: savedResult.invNo,
        context: current.context,
        currentMeter: currentMeter,
        breakdown: breakdown,
        receiptSnapshot: savedResult.receiptSnapshot,
        printJobId: savedResult.printJobId,
      );
      state = savedState;

      if (enqueuePrint && savedResult.printJobId != null) {
        final printerController =
            ref.read(printerSettingsControllerProvider.notifier);
        unawaited(
          printerController.enqueueReceiptPrint(
            dbPrintJobId: savedResult.printJobId!,
            readingId: savedResult.clientReadingId,
            snapshot: savedResult.receiptSnapshot.toThermalSnapshot(
              readingId: savedResult.clientReadingId,
            ),
          ),
        );
      }

      return savedState;
    } catch (e) {
      if (_disposed) return null;
      state = ReadingFailed(
        message: 'บันทึกข้อมูลไม่สำเร็จ: $e',
        previousEditing: current,
      );
      return null;
    }
  }

  /// Enqueues a duplicate (`isCopy: true`) thermal print job for the currently
  /// saved reading, persisting a new `print_jobs` row and forwarding to
  /// [PrintQueueService].
  Future<String?> reprint() async {
    final current = state;
    if (current is! ReadingSaved) return null;

    final printJobId = await _repository.createReprintJob(
      readingId: current.clientReadingId,
      snapshot: current.receiptSnapshot,
    );
    if (_disposed) return null;

    final printerController =
        ref.read(printerSettingsControllerProvider.notifier);
    await printerController.enqueueReceiptPrint(
      dbPrintJobId: printJobId,
      readingId: current.clientReadingId,
      snapshot: current.receiptSnapshot.toThermalSnapshot(
        readingId: current.clientReadingId,
      ),
      isCopy: true,
    );
    return printJobId;
  }

  /// Restores editing state after a save error so the user can retry.
  void recoverFromError() {
    final current = state;
    if (current is ReadingFailed && current.previousEditing != null) {
      state = current.previousEditing!;
    } else if (current is ReadingFailed) {
      state = const ReadingLoading();
      unawaited(load());
    }
  }

  ReadingEditing _buildEditingState({
    required ReadingFormContext context,
    required String inputText,
    String? photoLocalPath,
    OcrParseResult? ocrResult,
  }) {
    final validation = ReadingValidator.validate(
      inputText: inputText,
      lastMeter: context.effectiveLastMeter,
      meter: context.meter,
    );

    billing.WaterBillBreakdown? breakdown;
    final parsed = validation.parsedCurrentMeter;
    if (parsed != null && parsed >= context.effectiveLastMeter) {
      final unitsUsed = parsed - context.effectiveLastMeter;
      breakdown = billing.calculateProgressiveWaterBill(
        unitsUsed: unitsUsed,
        tiers: context.rateTiers,
        reserveFee: context.reserveFee,
        vatPercent: context.vatPercent,
      );
    }

    return ReadingEditing(
      context: context,
      inputText: inputText,
      parsedCurrentMeter: parsed,
      breakdown: breakdown,
      issues: validation.issues,
      photoLocalPath: photoLocalPath,
      ocrResult: ocrResult,
    );
  }
}

final readingFormControllerProvider = NotifierProvider.autoDispose
    .family<ReadingFormController, ReadingFormState, int>(
  ReadingFormController.new,
);
