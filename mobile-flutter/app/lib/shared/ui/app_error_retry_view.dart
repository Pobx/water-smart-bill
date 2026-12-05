import 'package:app/shared/ui/app_button.dart';
import 'package:app/shared/ui/app_card.dart';
import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

/// Centered error state with a prominent "ลองใหม่อีกครั้ง" (Retry) button.
class AppErrorRetryView extends StatelessWidget {
  const AppErrorRetryView({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = 'โหลดข้อมูลไม่สำเร็จ',
    this.retryLabel = 'ลองใหม่อีกครั้ง',
    this.isRetrying = false,
  });

  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final bool isRetrying;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Center(
      key: const Key('app_error_retry_view'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: AppCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  size: 44,
                  color: tokens.destructive,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: tokens.foreground,
                      ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: tokens.mutedForeground,
                      ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  key: const Key('retry_button'),
                  label: retryLabel,
                  icon: Icons.refresh,
                  isLoading: isRetrying,
                  fullWidth: true,
                  onPressed: onRetry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
