import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

enum AppBadgeVariant { neutral, success, warning, destructive, info }

/// Semantic status badge that always renders an icon alongside its text label.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.variant = AppBadgeVariant.neutral,
    this.icon,
  });

  final String label;
  final AppBadgeVariant variant;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);

    final (Color accent, IconData defaultIcon) = switch (variant) {
      AppBadgeVariant.neutral => (tokens.mutedForeground, Icons.circle_outlined),
      AppBadgeVariant.success => (tokens.success, Icons.check_circle_outline),
      AppBadgeVariant.warning => (tokens.warning, Icons.schedule),
      AppBadgeVariant.destructive => (
          tokens.destructive,
          Icons.error_outline,
        ),
      AppBadgeVariant.info => (tokens.info, Icons.info_outline),
    };

    final effectiveIcon = icon ?? defaultIcon;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(effectiveIcon, size: 14, color: accent),
          const SizedBox(width: AppSpacing.xs),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.bodyFontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
