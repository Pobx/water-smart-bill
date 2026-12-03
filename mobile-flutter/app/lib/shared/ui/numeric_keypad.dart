import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

/// Outdoor-friendly numeric keypad with >= 48dp (56dp) touch targets.
class NumericKeypad extends StatelessWidget {
  const NumericKeypad({
    super.key,
    required this.onKeyPressed,
    required this.onBackspace,
    this.showDecimal = true,
    this.enabled = true,
  });

  final ValueChanged<String> onKeyPressed;
  final VoidCallback onBackspace;
  final bool showDecimal;
  final bool enabled;

  static const double _keyHeight = 56;

  @override
  Widget build(BuildContext context) {
    final rows = [
      const ['1', '2', '3'],
      const ['4', '5', '6'],
      const ['7', '8', '9'],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in rows) ...[
          Row(
            children: [
              for (var i = 0; i < row.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _KeypadKey(
                    key: ValueKey('keypad_${row[i]}'),
                    label: row[i],
                    height: _keyHeight,
                    onPressed: enabled ? () => onKeyPressed(row[i]) : null,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Row(
          children: [
            Expanded(
              child: showDecimal
                  ? _KeypadKey(
                      key: const ValueKey('keypad_.'),
                      label: '.',
                      height: _keyHeight,
                      onPressed: enabled ? () => onKeyPressed('.') : null,
                    )
                  : const SizedBox(height: _keyHeight),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _KeypadKey(
                key: const ValueKey('keypad_0'),
                label: '0',
                height: _keyHeight,
                onPressed: enabled ? () => onKeyPressed('0') : null,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _KeypadKey(
                key: const ValueKey('keypad_backspace'),
                icon: Icons.backspace_outlined,
                semanticsLabel: 'ลบตัวเลข',
                height: _keyHeight,
                isSecondary: true,
                onPressed: enabled ? onBackspace : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KeypadKey extends StatelessWidget {
  const _KeypadKey({
    super.key,
    this.label,
    this.icon,
    this.semanticsLabel,
    required this.height,
    required this.onPressed,
    this.isSecondary = false,
  });

  final String? label;
  final IconData? icon;
  final String? semanticsLabel;
  final double height;
  final VoidCallback? onPressed;
  final bool isSecondary;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final bg = isSecondary ? tokens.secondary : tokens.surface;

    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: tokens.border, width: 1),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: 48,
              minHeight: height,
            ),
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 24, color: tokens.foreground)
                  : Text(
                      label ?? '',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFontFamily,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: tokens.foreground,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
