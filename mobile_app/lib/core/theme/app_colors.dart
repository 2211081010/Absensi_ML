import 'package:flutter/material.dart';

/// Palet neutral Zinc selaras dengan Web Admin (Flux / Tailwind Zinc).
class AppPalette {
  const AppPalette._();

  static const Color zinc50 = Color(0xFFFAFAFA);
  static const Color zinc100 = Color(0xFFF4F4F5);
  static const Color zinc200 = Color(0xFFE4E4E7);
  static const Color zinc300 = Color(0xFFD4D4D8);
  static const Color zinc400 = Color(0xFFA1A1AA);
  static const Color zinc500 = Color(0xFF71717A);
  static const Color zinc600 = Color(0xFF52525B);
  static const Color zinc700 = Color(0xFF3F3F46);
  static const Color zinc800 = Color(0xFF27272A);
  static const Color zinc900 = Color(0xFF18181B);
  static const Color zinc950 = Color(0xFF09090B);

  static const Color white = Color(0xFFFFFFFF);
}

@immutable
class ToneColors {
  const ToneColors({
    required this.bg,
    required this.border,
    required this.fg,
    required this.solid,
  });

  final Color bg;
  final Color border;
  final Color fg;
  final Color solid;

  static ToneColors lerp(ToneColors a, ToneColors b, double t) {
    return ToneColors(
      bg: Color.lerp(a.bg, b.bg, t)!,
      border: Color.lerp(a.border, b.border, t)!,
      fg: Color.lerp(a.fg, b.fg, t)!,
      solid: Color.lerp(a.solid, b.solid, t)!,
    );
  }
}

/// Token warna semantik & permukaan halus yang mendukung Light dan Dark Mode.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.neutral,
    required this.skeletonBase,
    required this.skeletonHighlight,
  });

  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final ToneColors success;
  final ToneColors warning;
  final ToneColors error;
  final ToneColors info;
  final ToneColors neutral;
  final Color skeletonBase;
  final Color skeletonHighlight;

  static const AppSemanticColors light = AppSemanticColors(
    surface: AppPalette.white,
    surfaceSubtle: AppPalette.zinc100,
    border: AppPalette.zinc200,
    borderStrong: AppPalette.zinc300,
    textPrimary: AppPalette.zinc900,
    textSecondary: AppPalette.zinc600,
    textMuted: AppPalette.zinc500,
    success: ToneColors(
      bg: Color(0xFFECFDF5),
      border: Color(0xFFA7F3D0),
      fg: Color(0xFF065F46),
      solid: Color(0xFF16A34A),
    ),
    warning: ToneColors(
      bg: Color(0xFFFFFBEB),
      border: Color(0xFFFDE68A),
      fg: Color(0xFF92400E),
      solid: Color(0xFFD97706),
    ),
    error: ToneColors(
      bg: Color(0xFFFEF2F2),
      border: Color(0xFFFECACA),
      fg: Color(0xFF991B1B),
      solid: Color(0xFFDC2626),
    ),
    info: ToneColors(
      bg: Color(0xFFEFF6FF),
      border: Color(0xFFBFDBFE),
      fg: Color(0xFF1E40AF),
      solid: Color(0xFF2563EB),
    ),
    neutral: ToneColors(
      bg: AppPalette.zinc100,
      border: AppPalette.zinc200,
      fg: AppPalette.zinc700,
      solid: AppPalette.zinc600,
    ),
    skeletonBase: Color(0xFFE4E4E7),
    skeletonHighlight: Color(0xFFF4F4F5),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    surface: AppPalette.zinc900,
    surfaceSubtle: AppPalette.zinc800,
    border: AppPalette.zinc800,
    borderStrong: AppPalette.zinc700,
    textPrimary: AppPalette.zinc50,
    textSecondary: AppPalette.zinc300,
    textMuted: AppPalette.zinc400,
    success: ToneColors(
      bg: Color(0xFF052E16),
      border: Color(0xFF14532D),
      fg: Color(0xFF86EFAC),
      solid: Color(0xFF22C55E),
    ),
    warning: ToneColors(
      bg: Color(0xFF451A03),
      border: Color(0xFF78350F),
      fg: Color(0xFFFCD34D),
      solid: Color(0xFFF59E0B),
    ),
    error: ToneColors(
      bg: Color(0xFF450A0A),
      border: Color(0xFF7F1D1D),
      fg: Color(0xFFFCA5A5),
      solid: Color(0xFFEF4444),
    ),
    info: ToneColors(
      bg: Color(0xFF172554),
      border: Color(0xFF1E3A8A),
      fg: Color(0xFF93C5FD),
      solid: Color(0xFF3B82F6),
    ),
    neutral: ToneColors(
      bg: AppPalette.zinc800,
      border: AppPalette.zinc700,
      fg: AppPalette.zinc300,
      solid: AppPalette.zinc400,
    ),
    skeletonBase: Color(0xFF27272A),
    skeletonHighlight: Color(0xFF3F3F46),
  );

  @override
  AppSemanticColors copyWith({
    Color? surface,
    Color? surfaceSubtle,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    ToneColors? success,
    ToneColors? warning,
    ToneColors? error,
    ToneColors? info,
    ToneColors? neutral,
    Color? skeletonBase,
    Color? skeletonHighlight,
  }) {
    return AppSemanticColors(
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      info: info ?? this.info,
      neutral: neutral ?? this.neutral,
      skeletonBase: skeletonBase ?? this.skeletonBase,
      skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      success: ToneColors.lerp(success, other.success, t),
      warning: ToneColors.lerp(warning, other.warning, t),
      error: ToneColors.lerp(error, other.error, t),
      info: ToneColors.lerp(info, other.info, t),
      neutral: ToneColors.lerp(neutral, other.neutral, t),
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight:
          Color.lerp(skeletonHighlight, other.skeletonHighlight, t)!,
    );
  }
}

extension AppSemanticColorsX on BuildContext {
  AppSemanticColors get semantic =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppSemanticColors.light;
}
