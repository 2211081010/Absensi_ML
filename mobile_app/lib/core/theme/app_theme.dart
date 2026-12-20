import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_spacing.dart';

/// Tema Material 3 selaras dengan bahasa visual Web Admin (Zinc + semantik tegas)
/// menggunakan font bawaan sistem agar ringan dan offline-ready.
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final semantic = isDark ? AppSemanticColors.dark : AppSemanticColors.light;

    final colorScheme = isDark
        ? const ColorScheme.dark(
            primary: AppPalette.zinc50,
            onPrimary: AppPalette.zinc900,
            primaryContainer: AppPalette.zinc800,
            onPrimaryContainer: AppPalette.zinc50,
            secondary: AppPalette.zinc300,
            onSecondary: AppPalette.zinc900,
            secondaryContainer: AppPalette.zinc800,
            onSecondaryContainer: AppPalette.zinc100,
            surface: AppPalette.zinc900,
            onSurface: AppPalette.zinc50,
            onSurfaceVariant: AppPalette.zinc400,
            outline: AppPalette.zinc700,
            outlineVariant: AppPalette.zinc800,
            error: Color(0xFFEF4444),
            onError: AppPalette.white,
          )
        : const ColorScheme.light(
            primary: AppPalette.zinc900,
            onPrimary: AppPalette.white,
            primaryContainer: AppPalette.zinc100,
            onPrimaryContainer: AppPalette.zinc900,
            secondary: AppPalette.zinc700,
            onSecondary: AppPalette.white,
            secondaryContainer: AppPalette.zinc100,
            onSecondaryContainer: AppPalette.zinc900,
            surface: AppPalette.white,
            onSurface: AppPalette.zinc900,
            onSurfaceVariant: AppPalette.zinc500,
            outline: AppPalette.zinc300,
            outlineVariant: AppPalette.zinc200,
            error: Color(0xFFDC2626),
            onError: AppPalette.white,
          );

    final scaffoldBg = isDark ? AppPalette.zinc950 : AppPalette.zinc50;

    final baseTextTheme = ThemeData(brightness: brightness).textTheme;
    final textTheme = baseTextTheme.copyWith(
      displaySmall: baseTextTheme.displaySmall?.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        color: semantic.textPrimary,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: semantic.textPrimary,
      ),
      titleLarge: baseTextTheme.titleLarge?.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: semantic.textPrimary,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: semantic.textPrimary,
      ),
      titleSmall: baseTextTheme.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: semantic.textPrimary,
      ),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(
        fontSize: 15,
        height: 1.45,
        color: semantic.textPrimary,
      ),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.4,
        color: semantic.textPrimary,
      ),
      bodySmall: baseTextTheme.bodySmall?.copyWith(
        fontSize: 12.5,
        height: 1.35,
        color: semantic.textMuted,
      ),
      labelLarge: baseTextTheme.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      labelMedium: baseTextTheme.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      labelSmall: baseTextTheme.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );

    final controlBorder = OutlineInputBorder(
      borderRadius: AppRadius.control,
      borderSide: BorderSide(color: semantic.border),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      textTheme: textTheme,
      extensions: [semantic],
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: semantic.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        shape: Border(
          bottom: BorderSide(color: semantic.border.withValues(alpha: 0.7)),
        ),
      ),
      cardTheme: CardThemeData(
        color: semantic.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.card,
          side: BorderSide(color: semantic.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppPalette.zinc900 : AppPalette.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: semantic.textMuted, fontSize: 14),
        labelStyle: TextStyle(color: semantic.textSecondary, fontSize: 14),
        prefixIconColor: semantic.textMuted,
        suffixIconColor: semantic.textMuted,
        border: controlBorder,
        enabledBorder: controlBorder,
        disabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.control,
          borderSide: BorderSide(color: semantic.border.withValues(alpha: 0.6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.control,
          borderSide: BorderSide(
            color: isDark ? AppPalette.zinc300 : AppPalette.zinc900,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.control,
          borderSide: BorderSide(color: semantic.error.solid),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.control,
          borderSide: BorderSide(color: semantic.error.solid, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.control),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          foregroundColor: semantic.textPrimary,
          side: BorderSide(color: semantic.borderStrong),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.control),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: semantic.textPrimary,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.control),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: semantic.surfaceSubtle,
        selectedColor: isDark ? AppPalette.zinc50 : AppPalette.zinc900,
        side: BorderSide(color: semantic.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: semantic.textPrimary,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: isDark ? AppPalette.zinc900 : AppPalette.white,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: semantic.surface,
        elevation: 0,
        height: 68,
        indicatorColor: isDark ? AppPalette.zinc800 : AppPalette.zinc100,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? semantic.textPrimary : semantic.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? semantic.textPrimary : semantic.textMuted,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: semantic.borderStrong,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.card,
          side: BorderSide(color: semantic.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppPalette.zinc100 : AppPalette.zinc900,
        contentTextStyle: TextStyle(
          color: isDark ? AppPalette.zinc900 : AppPalette.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.control),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: isDark ? AppPalette.zinc100 : AppPalette.zinc900,
        linearTrackColor: semantic.surfaceSubtle,
      ),
    );
  }
}
