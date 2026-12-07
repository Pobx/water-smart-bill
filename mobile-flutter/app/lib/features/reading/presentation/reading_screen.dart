import 'package:app/features/reading/application/reading_form_controller.dart';
import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:app/features/reading/domain/reading_form_state.dart';
import 'package:app/features/reading/domain/reading_validator.dart';
import 'package:app/features/reading/presentation/meter_camera_screen.dart';
import 'package:app/features/reading/presentation/reading_saved_sheet.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:billing_core/billing_core.dart' as billing;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Outdoor-friendly Meter Reading Entry screen with odometer-style tabular
/// display, live `billing_core` preview, `NumericKeypad`, and sticky save bar.
class ReadingScreen extends ConsumerStatefulWidget {
  const ReadingScreen({
    super.key,
    required this.meterId,
    this.onNextMeter,
    this.onViewList,
  });

  final int meterId;
  final VoidCallback? onNextMeter;
  final VoidCallback? onViewList;

  @override
  ConsumerState<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends ConsumerState<ReadingScreen> {
  bool _sheetOpen = false;

  void _showSavedSheet(ReadingSaved saved) {
    if (_sheetOpen || !mounted) return;
    _sheetOpen = true;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => ReadingSavedSheet(
        saved: saved,
        onNext: () {
          Navigator.of(sheetContext).pop();
          if (widget.onNextMeter != null) {
            widget.onNextMeter!();
          } else if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
        onViewList: () {
          Navigator.of(sheetContext).pop();
          if (widget.onViewList != null) {
            widget.onViewList!();
          } else if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
        onReprint: () {
          ref
              .read(readingFormControllerProvider(widget.meterId).notifier)
              .reprint();
        },
      ),
    ).whenComplete(() {
      _sheetOpen = false;
    });
  }

  Future<void> _openOcrCamera(
    ReadingFormController controller,
    double lastMeter,
  ) async {
    final result = await Navigator.of(context).push<MeterCameraCaptureResult>(
      MaterialPageRoute<MeterCameraCaptureResult>(
        builder: (_) => MeterCameraScreen(lastMeter: lastMeter),
      ),
    );
    if (!mounted || result == null) return;
    controller.applyOcrCapture(ocr: result.ocrResult);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ReadingFormState>(
      readingFormControllerProvider(widget.meterId),
      (previous, next) {
        if (next is ReadingSaved && previous is! ReadingSaved) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showSavedSheet(next);
          });
        }
      },
    );

    final state = ref.watch(readingFormControllerProvider(widget.meterId));
    final controller =
        ref.read(readingFormControllerProvider(widget.meterId).notifier);

    final ReadingEditing? editing = switch (state) {
      ReadingEditing e => e,
      ReadingSaving s => s.editing,
      ReadingFailed f => f.previousEditing,
      _ => null,
    };

    final isSaving = state is ReadingSaving;
    final headerMeter = editing?.context.meter ??
        (state is ReadingSaved ? state.context.meter : null);
    final headerPeriod = editing?.context.period ??
        (state is ReadingSaved ? state.context.period : null);

    return AppLoadingOverlay(
      isLoading: isSaving,
      message: state is ReadingSaving && state.enqueuePrint
          ? 'กำลังบันทึกและเตรียมพิมพ์ใบแจ้งหนี้...'
          : 'กำลังบันทึกเลขมิเตอร์...',
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          headerMeter != null
              ? 'จดมิเตอร์ • บ้าน ${headerMeter.houseNo}'
              : 'จดมิเตอร์น้ำ',
        ),
        actions: [
          if (headerPeriod != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              child: AppBadge(
                label: 'รอบ ${headerPeriod.periodName}',
                variant: AppBadgeVariant.info,
                icon: Icons.calendar_today_outlined,
              ),
            ),
        ],
      ),
      body: switch (state) {
        ReadingLoading() => const AppFormSkeleton(),
        ReadingFailed(:final message, :final previousEditing)
            when previousEditing == null =>
          AppErrorRetryView(
            message: message,
            onRetry: controller.recoverFromError,
          ),
        ReadingSaved saved => _ReadingBody(
            contextData: saved.context,
            inputText: ReadingValidator.formatMeterNumber(saved.currentMeter),
            breakdown: saved.breakdown,
            issues: const [],
            errorBanner: null,
            keypadEnabled: false,
            onKeyPressed: (_) {},
            onBackspace: () {},
          ),
        _ when editing != null => _ReadingBody(
            contextData: editing.context,
            inputText: editing.inputText,
            breakdown: editing.breakdown,
            issues: editing.issues,
            errorBanner: state is ReadingFailed ? state.message : null,
            keypadEnabled: !isSaving,
            photoLocalPath: editing.photoLocalPath,
            ocrResult: editing.ocrResult,
            onOpenOcrCamera: isSaving
                ? null
                : () => _openOcrCamera(
                      controller,
                      editing.context.effectiveLastMeter,
                    ),
            onKeyPressed: controller.appendKey,
            onBackspace: controller.backspace,
          ),
        _ => const SizedBox.shrink(),
      },
      bottomNavigationBar: editing == null
          ? null
          : _StickyActionBar(
              canSave: editing.canSave && !isSaving,
              isSavingOnly:
                  state is ReadingSaving && !state.enqueuePrint,
              isSavingAndPrinting:
                  state is ReadingSaving && state.enqueuePrint,
              onSaveOnly: () => _confirmAndSave(
                context,
                editing,
                controller,
                enqueuePrint: false,
              ),
              onSaveAndPrint: () => _confirmAndSave(
                context,
                editing,
                controller,
                enqueuePrint: true,
              ),
            ),
      ),
    );
  }

  Future<void> _confirmAndSave(
    BuildContext context,
    ReadingEditing editing,
    ReadingFormController controller, {
    required bool enqueuePrint,
  }) async {
    final meter = editing.context.meter;
    final lastStr = ReadingValidator.formatMeterNumber(
      editing.context.effectiveLastMeter,
    );
    final breakdown = editing.breakdown;
    final unitsText = breakdown != null
        ? '${ReadingValidator.formatMeterNumber(breakdown.unitsUsed)} หน่วย'
        : '-';
    final totalText = breakdown != null
        ? '${breakdown.totalPayable.toStringAsFixed(2)} บาท'
        : '-';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          enqueuePrint
              ? 'ยืนยันการบันทึกและพิมพ์ใบแจ้งหนี้'
              : 'ยืนยันการบันทึกเลขมิเตอร์',
        ),
        content: Text(
          'บ้านเลขที่ ${meter.houseNo} (${meter.homeownerName})\n'
          'มิเตอร์: $lastStr → ${editing.inputText}\n'
          'ปริมาณใช้น้ำ: $unitsText\n'
          'ยอดรวม: $totalText',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('ยืนยันบันทึก'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await controller.save(enqueuePrint: enqueuePrint);
    }
  }
}

class _ReadingBody extends StatelessWidget {
  const _ReadingBody({
    required this.contextData,
    required this.inputText,
    required this.breakdown,
    required this.issues,
    required this.errorBanner,
    required this.keypadEnabled,
    required this.onKeyPressed,
    required this.onBackspace,
    this.photoLocalPath,
    this.ocrResult,
    this.onOpenOcrCamera,
  });

  final ReadingFormContext contextData;
  final String inputText;
  final billing.WaterBillBreakdown? breakdown;
  final List<ReadingValidationIssue> issues;
  final String? errorBanner;
  final bool keypadEnabled;
  final ValueChanged<String> onKeyPressed;
  final VoidCallback onBackspace;
  final String? photoLocalPath;
  final OcrParseResult? ocrResult;
  final VoidCallback? onOpenOcrCamera;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final meter = contextData.meter;
    final isDisconnected =
        meter.cutmeter == '1' || meter.status == 'disconnected';

    // Hide empty_input error while user hasn't started typing yet so screen is
    // clean on first open; save buttons remain disabled via `canSave`.
    final visibleIssues = issues
        .where(
          (i) =>
              !(i.code == ReadingValidationCodes.emptyInput &&
                  inputText.isEmpty),
        )
        .toList(growable: false);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Meter Info Header Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        meter.homeownerName,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isDisconnected)
                      const AppBadge(
                        label: 'มิเตอร์ถูกตัด',
                        variant: AppBadgeVariant.warning,
                        icon: Icons.warning_amber_rounded,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'บ้านเลขที่ ${meter.houseNo} • มิเตอร์ ${meter.meternumber}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: tokens.mutedForeground,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      meter.zoneName,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.mutedForeground,
                      ),
                    ),
                    Text(
                      'เลขครั้งก่อน: ${ReadingValidator.formatMeterNumber(contextData.effectiveLastMeter)}',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2. Camera Assisted OCR Card
          if (onOpenOcrCamera != null) ...[
            AppCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ถ่ายรูปมิเตอร์ (OCR)',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ocrResult != null && ocrResult!.hasReading
                              ? 'อ่านเลขจาก OCR แล้ว (ลบรูปอัตโนมัติ)'
                              : 'สแกนเลขหน้าปัดด้วย OCR (ลบรูปทันทีหลังอ่าน)',
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    key: const ValueKey('open_ocr_camera_button'),
                    label: ocrResult != null ? 'สแกนใหม่' : 'เปิดกล้อง',
                    icon: Icons.camera_alt_outlined,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.md,
                    onPressed: onOpenOcrCamera,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          // 3. Odometer-style Tabular Display
          AppCard(
            backgroundColor: tokens.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'เลขมิเตอร์ปัจจุบัน',
                        style: textTheme.labelLarge?.copyWith(
                          color: tokens.mutedForeground,
                        ),
                      ),
                    ),
                    if (ocrResult != null && ocrResult!.hasReading)
                      AppBadge(
                        key: const ValueKey('ocr_assisted_badge'),
                        label:
                            'อ่านจาก OCR · ${ocrResult!.confidencePercent}% (แก้ไขได้)',
                        variant: AppBadgeVariant.info,
                        icon: Icons.auto_awesome_outlined,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.secondary,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: visibleIssues.any((i) => i.isError)
                          ? tokens.destructive
                          : tokens.border,
                      width: visibleIssues.any((i) => i.isError) ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    inputText.isEmpty ? '0' : inputText,
                    key: const ValueKey('odometer_display'),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: AppTypography.displayFontFamily,
                      fontSize: 40,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      color: inputText.isEmpty
                          ? tokens.mutedForeground
                          : tokens.foreground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (errorBanner != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _IssueBanner(
                    message: errorBanner!,
                    isError: true,
                  ),
                ],
                for (final issue in visibleIssues) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _IssueBanner(
                    message: issue.message,
                    isError: issue.isError,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 3. Live Bill Summary Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BillRow(
                  label: 'ใช้น้ำ',
                  value: breakdown != null
                      ? '${ReadingValidator.formatMeterNumber(breakdown!.unitsUsed)} หน่วย'
                      : '- หน่วย',
                ),
                const SizedBox(height: AppSpacing.xs),
                _BillRow(
                  label: 'ค่าน้ำ',
                  value: breakdown != null
                      ? '${breakdown!.waterCharge.toStringAsFixed(2)} บาท'
                      : '0.00 บาท',
                ),
                const SizedBox(height: AppSpacing.xs),
                _BillRow(
                  label: 'ค่ารักษามิเตอร์',
                  value: breakdown != null
                      ? '${breakdown!.reserveFee.toStringAsFixed(2)} บาท'
                      : '${contextData.reserveFee.toStringAsFixed(2)} บาท',
                ),
                const SizedBox(height: AppSpacing.xs),
                _BillRow(
                  label:
                      'VAT (${ReadingValidator.formatMeterNumber(contextData.vatPercent)}%)',
                  value: breakdown != null
                      ? '${breakdown!.vatAmount.toStringAsFixed(2)} บาท'
                      : '0.00 บาท',
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Divider(color: tokens.border, height: 1),
                ),
                _BillRow(
                  label: 'ยอดรวม',
                  value: breakdown != null
                      ? '${breakdown!.totalPayable.toStringAsFixed(2)} บาท'
                      : '0.00 บาท',
                  isTotal: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 4. Outdoor-friendly Numeric Keypad
          NumericKeypad(
            onKeyPressed: onKeyPressed,
            onBackspace: onBackspace,
            enabled: keypadEnabled,
          ),
        ],
      ),
    );
  }
}

class _IssueBanner extends StatelessWidget {
  const _IssueBanner({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final accent = isError ? tokens.destructive : tokens.warning;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.warning_amber_rounded,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.label,
    required this.value,
    this.isTotal = false,
  });

  final String label;
  final String value;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: (isTotal ? textTheme.titleMedium : textTheme.bodyMedium)
              ?.copyWith(
            fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            color: isTotal ? tokens.foreground : tokens.mutedForeground,
          ),
        ),
        Text(
          value,
          style: (isTotal ? textTheme.titleLarge : textTheme.bodyMedium)
              ?.copyWith(
            fontWeight: isTotal ? FontWeight.w700 : FontWeight.w600,
            color: isTotal ? tokens.primary : tokens.foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _StickyActionBar extends StatelessWidget {
  const _StickyActionBar({
    required this.canSave,
    required this.isSavingOnly,
    required this.isSavingAndPrinting,
    required this.onSaveOnly,
    required this.onSaveAndPrint,
  });

  final bool canSave;
  final bool isSavingOnly;
  final bool isSavingAndPrinting;
  final VoidCallback onSaveOnly;
  final VoidCallback onSaveAndPrint;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);

    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(top: BorderSide(color: tokens.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: AppButton(
                  label: 'บันทึก',
                  variant: AppButtonVariant.outline,
                  size: AppButtonSize.lg,
                  fullWidth: true,
                  isLoading: isSavingOnly,
                  onPressed: canSave ? onSaveOnly : null,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                flex: 3,
                child: AppButton(
                  label: 'บันทึก & พิมพ์',
                  icon: Icons.print_outlined,
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.lg,
                  fullWidth: true,
                  isLoading: isSavingAndPrinting,
                  onPressed: canSave ? onSaveAndPrint : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
