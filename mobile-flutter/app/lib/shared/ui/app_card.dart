import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

/// Flat shadcn-inspired card with 1px border, 12dp radius, and zero heavy shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onTap,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final radius = BorderRadius.circular(AppRadius.md);

    final content = onTap != null
        ? Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(padding: padding, child: child),
            ),
          )
        : Padding(padding: padding, child: child);

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? tokens.surface,
        borderRadius: radius,
        border: Border.all(color: tokens.border, width: 1),
      ),
      child: content,
    );
  }
}
