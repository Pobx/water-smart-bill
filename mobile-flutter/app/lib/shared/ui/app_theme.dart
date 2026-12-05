import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

/// Material 3 theme builder wired with [AppColorTokens].
abstract final class AppTheme {
  static ThemeData light() => _build(
        brightness: Brightness.light,
        tokens: AppColorTokens.light,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        tokens: AppColorTokens.dark,
      );

  static ThemeData _build({
    required Brightness brightness,
    required AppColorTokens tokens,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.primary,
      onPrimary: tokens.primaryForeground,
      secondary: tokens.secondary,
      onSecondary: tokens.secondaryForeground,
      error: tokens.destructive,
      onError: tokens.destructiveForeground,
      surface: tokens.surface,
      onSurface: tokens.foreground,
      outline: tokens.border,
      surfaceContainerHighest: tokens.muted,
      onSurfaceVariant: tokens.mutedForeground,
    );

    final baseTextTheme = brightness == Brightness.light
        ? Typography.material2021().black
        : Typography.material2021().white;

    final textTheme = baseTextTheme
        .apply(
          fontFamily: AppTypography.bodyFontFamily,
          bodyColor: tokens.foreground,
          displayColor: tokens.foreground,
        )
        .copyWith(
          headlineLarge: baseTextTheme.headlineLarge?.copyWith(
            fontFamily: AppTypography.displayFontFamily,
            fontWeight: FontWeight.w600,
          ),
          headlineMedium: baseTextTheme.headlineMedium?.copyWith(
            fontFamily: AppTypography.displayFontFamily,
            fontWeight: FontWeight.w600,
          ),
          titleLarge: baseTextTheme.titleLarge?.copyWith(
            fontFamily: AppTypography.displayFontFamily,
            fontWeight: FontWeight.w600,
          ),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppTypography.bodyFontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.background,
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.surface,
        foregroundColor: tokens.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        shape: Border(
          bottom: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: tokens.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: tokens.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: tokens.primary, width: 2),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[tokens],
    );
  }
}
