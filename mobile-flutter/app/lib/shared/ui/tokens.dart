import 'package:flutter/material.dart';

/// Consistent spacing scale (4dp base grid).
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Consistent border radius scale.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double full = 999;
}

/// Typography font families matching the web app (Kanit for Thai/English legibility).
abstract final class AppTypography {
  static const String bodyFontFamily = 'Kanit';
  static const String displayFontFamily = 'Kanit';
}

/// shadcn-inspired zinc + water-blue semantic color tokens on Material 3.
@immutable
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  const AppColorTokens({
    required this.background,
    required this.foreground,
    required this.surface,
    required this.primary,
    required this.primaryForeground,
    required this.secondary,
    required this.secondaryForeground,
    required this.muted,
    required this.mutedForeground,
    required this.border,
    required this.success,
    required this.successForeground,
    required this.warning,
    required this.warningForeground,
    required this.destructive,
    required this.destructiveForeground,
    required this.info,
    required this.infoForeground,
  });

  final Color background;
  final Color foreground;
  final Color surface;
  final Color primary;
  final Color primaryForeground;
  final Color secondary;
  final Color secondaryForeground;
  final Color muted;
  final Color mutedForeground;
  final Color border;
  final Color success;
  final Color successForeground;
  final Color warning;
  final Color warningForeground;
  final Color destructive;
  final Color destructiveForeground;
  final Color info;
  final Color infoForeground;

  static const AppColorTokens light = AppColorTokens(
    background: Color(0xFFFAFAFA), // zinc-50
    foreground: Color(0xFF09090B), // zinc-950
    surface: Color(0xFFFFFFFF),
    primary: Color(0xFF0369A1), // sky-700 water-blue
    primaryForeground: Color(0xFFFFFFFF),
    secondary: Color(0xFFF4F4F5), // zinc-100
    secondaryForeground: Color(0xFF18181B), // zinc-900
    muted: Color(0xFFF4F4F5), // zinc-100
    mutedForeground: Color(0xFF71717A), // zinc-500
    border: Color(0xFFE4E4E7), // zinc-200
    success: Color(0xFF15803D), // green-700
    successForeground: Color(0xFFFFFFFF),
    warning: Color(0xFFB45309), // amber-700
    warningForeground: Color(0xFFFFFFFF),
    destructive: Color(0xFFDC2626), // red-600
    destructiveForeground: Color(0xFFFFFFFF),
    info: Color(0xFF0284C7), // sky-600
    infoForeground: Color(0xFFFFFFFF),
  );

  static const AppColorTokens dark = AppColorTokens(
    background: Color(0xFF09090B), // zinc-950
    foreground: Color(0xFFFAFAFA), // zinc-50
    surface: Color(0xFF18181B), // zinc-900
    primary: Color(0xFF38BDF8), // sky-400 water-blue
    primaryForeground: Color(0xFF09090B),
    secondary: Color(0xFF27272A), // zinc-800
    secondaryForeground: Color(0xFFFAFAFA),
    muted: Color(0xFF27272A), // zinc-800
    mutedForeground: Color(0xFFA1A1AA), // zinc-400
    border: Color(0xFF27272A), // zinc-800
    success: Color(0xFF4ADE80), // green-400
    successForeground: Color(0xFF052E16),
    warning: Color(0xFFFBBF24), // amber-400
    warningForeground: Color(0xFF451A03),
    destructive: Color(0xFFF87171), // red-400
    destructiveForeground: Color(0xFF450A0A),
    info: Color(0xFF38BDF8), // sky-400
    infoForeground: Color(0xFF082F49),
  );

  static AppColorTokens of(BuildContext context) {
    return Theme.of(context).extension<AppColorTokens>() ?? light;
  }

  @override
  AppColorTokens copyWith({
    Color? background,
    Color? foreground,
    Color? surface,
    Color? primary,
    Color? primaryForeground,
    Color? secondary,
    Color? secondaryForeground,
    Color? muted,
    Color? mutedForeground,
    Color? border,
    Color? success,
    Color? successForeground,
    Color? warning,
    Color? warningForeground,
    Color? destructive,
    Color? destructiveForeground,
    Color? info,
    Color? infoForeground,
  }) {
    return AppColorTokens(
      background: background ?? this.background,
      foreground: foreground ?? this.foreground,
      surface: surface ?? this.surface,
      primary: primary ?? this.primary,
      primaryForeground: primaryForeground ?? this.primaryForeground,
      secondary: secondary ?? this.secondary,
      secondaryForeground: secondaryForeground ?? this.secondaryForeground,
      muted: muted ?? this.muted,
      mutedForeground: mutedForeground ?? this.mutedForeground,
      border: border ?? this.border,
      success: success ?? this.success,
      successForeground: successForeground ?? this.successForeground,
      warning: warning ?? this.warning,
      warningForeground: warningForeground ?? this.warningForeground,
      destructive: destructive ?? this.destructive,
      destructiveForeground:
          destructiveForeground ?? this.destructiveForeground,
      info: info ?? this.info,
      infoForeground: infoForeground ?? this.infoForeground,
    );
  }

  @override
  AppColorTokens lerp(ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      background: Color.lerp(background, other.background, t)!,
      foreground: Color.lerp(foreground, other.foreground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryForeground:
          Color.lerp(primaryForeground, other.primaryForeground, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      secondaryForeground:
          Color.lerp(secondaryForeground, other.secondaryForeground, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      mutedForeground: Color.lerp(mutedForeground, other.mutedForeground, t)!,
      border: Color.lerp(border, other.border, t)!,
      success: Color.lerp(success, other.success, t)!,
      successForeground:
          Color.lerp(successForeground, other.successForeground, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningForeground:
          Color.lerp(warningForeground, other.warningForeground, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      destructiveForeground:
          Color.lerp(destructiveForeground, other.destructiveForeground, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoForeground: Color.lerp(infoForeground, other.infoForeground, t)!,
    );
  }
}
