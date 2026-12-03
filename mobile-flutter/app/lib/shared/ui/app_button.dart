import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

enum AppButtonVariant { primary, secondary, outline, ghost, destructive }

enum AppButtonSize { md, lg }

/// Outdoor-friendly shadcn-inspired button with >= 48dp / >= 56dp touch targets.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.md,
    this.isLoading = false,
    this.icon,
    this.fullWidth = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final bool isLoading;
  final IconData? icon;
  final bool fullWidth;

  double get _minHeight => switch (size) {
        AppButtonSize.md => 48,
        AppButtonSize.lg => 56,
      };

  EdgeInsets get _padding => switch (size) {
        AppButtonSize.md => const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
        AppButtonSize.lg => const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.lg,
          ),
      };

  double get _fontSize => switch (size) {
        AppButtonSize.md => 15,
        AppButtonSize.lg => 16,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final effectiveOnPressed = isLoading ? null : onPressed;

    final (Color bg, Color fg, BorderSide border) = switch (variant) {
      AppButtonVariant.primary => (
          tokens.primary,
          tokens.primaryForeground,
          BorderSide.none,
        ),
      AppButtonVariant.secondary => (
          tokens.secondary,
          tokens.secondaryForeground,
          BorderSide(color: tokens.border, width: 1),
        ),
      AppButtonVariant.outline => (
          tokens.surface,
          tokens.foreground,
          BorderSide(color: tokens.border, width: 1),
        ),
      AppButtonVariant.ghost => (
          Colors.transparent,
          tokens.foreground,
          BorderSide.none,
        ),
      AppButtonVariant.destructive => (
          tokens.destructive,
          tokens.destructiveForeground,
          BorderSide.none,
        ),
    };

    final style = ButtonStyle(
      elevation: const WidgetStatePropertyAll<double>(0),
      shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return bg == Colors.transparent
              ? Colors.transparent
              : bg.withValues(alpha: 0.55);
        }
        return bg;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return fg.withValues(alpha: 0.7);
        }
        return fg;
      }),
      minimumSize: WidgetStatePropertyAll<Size>(
        Size(fullWidth ? double.infinity : 0, _minHeight),
      ),
      padding: WidgetStatePropertyAll<EdgeInsets>(_padding),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: border,
        ),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle>(
        TextStyle(
          fontFamily: AppTypography.bodyFontFamily,
          fontSize: _fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final content = Row(
      mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ] else if (icon != null) ...[
          Icon(icon, size: 20),
          const SizedBox(width: AppSpacing.sm),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ],
    );

    return SizedBox(
      width: fullWidth ? double.infinity : null,
      child: TextButton(
        onPressed: effectiveOnPressed,
        style: style,
        child: content,
      ),
    );
  }
}
