//**************************************************************************
// Forest Editorial design tokens and Material 3 Light/Dark themes for the *
// LogScore Web presentation site. Uses high-contrast surfaces, hairline   *
// borders, and tabular numeric figures for scorecards and timestamps.     *
//**************************************************************************

import 'package:flutter/material.dart';

// Semantic color token bundle resolved from the active Theme brightness.
class LogScorePalette {
  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color primary;
  final Color primarySoft;
  final Color accent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color mockupChrome;
  final bool isDark;

  const LogScorePalette({
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.primary,
    required this.primarySoft,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.mockupChrome,
    required this.isDark,
  });

  // Resolves the palette corresponding to Theme.of(context).brightness.
  static LogScorePalette of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const LogScorePalette(
        canvas: Color(0xFF0F1412),
        surface: Color(0xFF161D1A),
        surfaceSubtle: Color(0xFF1D2622),
        border: Color(0xFF2B3832),
        textPrimary: Color(0xFFF2F6F4),
        textSecondary: Color(0xFFA7B8AF),
        primary: Color(0xFF52B788),
        primarySoft: Color(0xFF1B3328),
        accent: Color(0xFF74C69D),
        success: Color(0xFF52B788),
        warning: Color(0xFFE09F3E),
        danger: Color(0xFFE56B6F),
        mockupChrome: Color(0xFF0B0F0D),
        isDark: true,
      );
    }
    return const LogScorePalette(
      canvas: Color(0xFFFAF9F5),
      surface: Color(0xFFFFFFFF),
      surfaceSubtle: Color(0xFFF4F3EE),
      border: Color(0xFFE4E6E1),
      textPrimary: Color(0xFF1A1D1B),
      textSecondary: Color(0xFF5F6B64),
      primary: Color(0xFF2D6A4F),
      primarySoft: Color(0xFFE9F3EE),
      accent: Color(0xFF40916C),
      success: Color(0xFF2D6A4F),
      warning: Color(0xFFB45309),
      danger: Color(0xFFC0392B),
      mockupChrome: Color(0xFF1A221E),
      isDark: false,
    );
  }
}

//**************************************************************************
// Material 3 ThemeData factory and typography helpers for LogScore Web.   *
// Enforces consistent border geometry, button targets, and tabular digits.*
//**************************************************************************
class LogScoreWebTheme {
  LogScoreWebTheme._();

  // Applies tabular lining figures so live scoreboard numbers never jitter.
  static TextStyle tabular(TextStyle base) {
    return base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  }

  // Light Editorial Theme (#FAF9F5 canvas, crisp white cards, #2D6A4F accent).
  static ThemeData lightTheme() {
    const canvas = Color(0xFFFAF9F5);
    const surface = Color(0xFFFFFFFF);
    const surfaceSubtle = Color(0xFFF4F3EE);
    const border = Color(0xFFE4E6E1);
    const ink = Color(0xFF1A1D1B);
    const primary = Color(0xFF2D6A4F);

    final cs = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      secondary: const Color(0xFF40916C),
      surface: surface,
      surfaceContainerLow: surfaceSubtle,
      surfaceContainerHigh: const Color(0xFFECEBE4),
      onSurface: ink,
      outline: border,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: canvas,
      cardColor: surface,
      dividerColor: border,
      dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          side: const BorderSide(color: border, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // Dark Studio Theme (#0F1412 canvas, #161D1A cards, #52B788 primary).
  static ThemeData darkTheme() {
    const canvas = Color(0xFF0F1412);
    const surface = Color(0xFF161D1A);
    const surfaceSubtle = Color(0xFF1D2622);
    const border = Color(0xFF2B3832);
    const ink = Color(0xFFF2F6F4);
    const primary = Color(0xFF52B788);

    final cs = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: const Color(0xFF091A11),
      secondary: const Color(0xFF74C69D),
      surface: surface,
      surfaceContainerLow: surfaceSubtle,
      surfaceContainerHigh: const Color(0xFF232E29),
      onSurface: ink,
      outline: border,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: canvas,
      cardColor: surface,
      dividerColor: border,
      dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: primary,
          foregroundColor: const Color(0xFF091A11),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          side: const BorderSide(color: border, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
