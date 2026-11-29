import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

abstract final class AppTheme {
  static ThemeData build(RefreshAiThemeMode mode) {
    final palette = RefreshAiPalette.fromMode(mode);
    final isDark = palette.brightness == Brightness.dark;

    final scheme = ColorScheme(
      brightness: palette.brightness,
      primary: palette.accent,
      onPrimary: palette.onAccent,
      primaryContainer: palette.accentTint,
      onPrimaryContainer: palette.textPrimary,
      secondary: palette.silverMetallic,
      onSecondary: palette.bgPrimary,
      secondaryContainer: palette.surfaceSecondary,
      onSecondaryContainer: palette.textPrimary,
      surface: palette.bgPrimary,
      onSurface: palette.textPrimary,
      onSurfaceVariant: palette.textSecondary,
      surfaceContainerLowest: palette.bgPrimary,
      surfaceContainerLow: palette.bgSecondary,
      surfaceContainer: palette.surfacePrimary,
      surfaceContainerHigh: palette.surfaceSecondary,
      surfaceContainerHighest: palette.surfaceElevated,
      outline: palette.borderHairline,
      outlineVariant: palette.borderStrong,
      error: palette.danger,
      onError: Colors.white,
    );

    final textTheme = TextTheme(
      headlineMedium: AppTypography.displayTitle.copyWith(color: palette.textPrimary),
      headlineSmall: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
      titleMedium: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
      bodyLarge: AppTypography.body.copyWith(color: palette.textPrimary),
      bodyMedium: AppTypography.body.copyWith(color: palette.textSecondary),
      bodySmall: AppTypography.caption.copyWith(color: palette.textSecondary),
      labelLarge: AppTypography.sectionHeading.copyWith(fontSize: 14, color: palette.textPrimary),
      labelMedium: AppTypography.label.copyWith(color: palette.textSecondary),
      labelSmall: AppTypography.caption.copyWith(color: palette.textMuted),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      fontFamily: AppTypography.bodyFontFamily,
      colorScheme: scheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      scaffoldBackgroundColor: palette.bgPrimary,
      canvasColor: palette.bgPrimary,
      cardColor: palette.surfacePrimary,
      dividerColor: palette.borderHairline,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.bgPrimary,
        foregroundColor: palette.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: palette.brightness,
          systemNavigationBarColor: palette.bgSecondary,
          systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surfacePrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          side: BorderSide(color: palette.borderHairline, width: AppSpacing.borderWidth),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.bgSecondary,
        hintStyle: AppTypography.body.copyWith(color: palette.textMuted, fontSize: 14),
        labelStyle: AppTypography.label.copyWith(color: palette.textSecondary),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
          borderSide: BorderSide(color: palette.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
          borderSide: BorderSide(color: palette.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
          borderSide: BorderSide(color: palette.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
          borderSide: BorderSide(color: palette.danger, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
          ),
          textStyle: AppTypography.sectionHeading.copyWith(fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textPrimary,
          side: BorderSide(color: palette.borderStrong),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
          ),
          textStyle: AppTypography.sectionHeading.copyWith(fontSize: 14),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? palette.onAccent : palette.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? palette.accent : palette.surfaceSecondary;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? palette.accentDeep : palette.borderStrong;
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceElevated,
        contentTextStyle: AppTypography.body.copyWith(color: palette.textPrimary, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfacePrimary,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          side: BorderSide(color: palette.borderStrong),
        ),
      ),
    );
  }
}

