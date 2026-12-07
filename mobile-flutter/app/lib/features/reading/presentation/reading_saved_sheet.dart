import 'package:app/features/reading/domain/reading_form_state.dart';
import 'package:app/features/reading/domain/reading_validator.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';

/// Confirmation bottom sheet displayed immediately after a meter reading is
/// committed to Drift (never waiting on Bluetooth print or network sync).
class ReadingSavedSheet extends StatelessWidget {
  const ReadingSavedSheet({
    super.key,
    required this.saved,
    this.onNext,
    this.onViewList,
    this.onReprint,
  });

  final ReadingSaved saved;
  final VoidCallback? onNext;
  final VoidCallback? onViewList;
  final VoidCallback? onReprint;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final snapshot = saved.receiptSnapshot;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final exitHandler = onViewList ?? onNext;
        if (exitHandler != null) {
          exitHandler();
        }
      },
      child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.border,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tokens.success.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: tokens.success,
                    size: 26,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '✓ บันทึกแล้ว',
                        style: textTheme.titleLarge?.copyWith(
                          color: tokens.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'เลขที่บิล ${snapshot.invNo}',
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
                AppBadge(
                  label: saved.printJobId != null ? 'เข้าคิวพิมพ์แล้ว' : 'รอซิงค์',
                  variant: saved.printJobId != null
                      ? AppBadgeVariant.info
                      : AppBadgeVariant.warning,
                  icon: saved.printJobId != null
                      ? Icons.print_outlined
                      : Icons.cloud_upload_outlined,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            AppCard(
              backgroundColor: tokens.secondary,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'บ้านเลขที่ ${snapshot.houseNo} • ${snapshot.homeownerName}',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _SummaryLine(
                    label: 'เลขมิเตอร์',
                    value:
                        '${ReadingValidator.formatMeterNumber(snapshot.lastMeter)} → ${ReadingValidator.formatMeterNumber(snapshot.currentMeter)}',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _SummaryLine(
                    label: 'ใช้น้ำ',
                    value:
                        '${ReadingValidator.formatMeterNumber(snapshot.waterUsed)} หน่วย',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _SummaryLine(
                    label: 'ยอดรวม',
                    value: '${snapshot.totalPaid.toStringAsFixed(2)} บาท',
                    emphasize: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'ถัดไป',
              icon: Icons.arrow_forward_rounded,
              size: AppButtonSize.lg,
              fullWidth: true,
              onPressed: onNext ?? () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'ดูรายการ',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.lg,
              fullWidth: true,
              onPressed: onViewList ?? () => Navigator.of(context).pop(),
            ),
            if (onReprint != null) ...[
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                key: const ValueKey('reprint_receipt_button'),
                label: 'พิมพ์สำเนา',
                icon: Icons.print_outlined,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.lg,
                fullWidth: true,
                onPressed: onReprint,
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            color: tokens.mutedForeground,
          ),
        ),
        Text(
          value,
          style: (emphasize ? textTheme.titleMedium : textTheme.bodyMedium)
              ?.copyWith(
            fontWeight: emphasize ? FontWeight.w700 : FontWeight.w600,
            color: emphasize ? tokens.primary : tokens.foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
