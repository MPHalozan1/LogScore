// ============================================================================
// FILE: zgs_sodnik/lib/frontend/editorial_theme.dart
// ROLE: Centralized Material 3 light/dark editorial theme and color palette
//       for outdoor sunlight legibility (#FAF9F5) and low-light mode (#131715),
//       with 48x48 glove-friendly buttons and tabular figures.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/main.dart (SodniskiKalkulatorApp calls EditorialMobileTheme.lightTheme & darkTheme)
//   - lib/frontend/domov_frontend.dart (EditorialMobilePalette.of, EditorialMobileTheme.tabular)
//   - lib/frontend/povezava_frontend.dart (EditorialMobilePalette.of, EditorialMobileTheme.barvePoudarka, tabular)
//   - lib/frontend/qr_scanner_screen.dart (EditorialMobilePalette.of)
//   - lib/frontend/stoparica_widget.dart (EditorialMobileTheme.tabular)
//   - lib/frontend/varnostne_kazni_widget.dart (EditorialMobileTheme.tabular)
//   - lib/frontend/podpis_dialog_frontend.dart (EditorialMobileTheme.tabular)
// OUTBOUND CONNECTIONS:
//   - package:flutter/material.dart
// CROSS-APP LINKS: None
// ============================================================================

import 'package:flutter/material.dart';

// Semantic color token bundle resolved from the active Theme brightness and primary seed.
// Used by screens and widgets via EditorialMobilePalette.of(context) for consistent
// contrast on canvas, cards, borders, and status indicators (success/warning/danger).
class EditorialMobilePalette {
  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color primary;
  final Color success;
  final Color warning;
  final Color danger;

  const EditorialMobilePalette({
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.primary,
    required this.success,
    required this.warning,
    required this.danger,
  });

  // Resolves light or dark palette tokens from Theme.of(context), preserving the user's
  // selected primary accent color from PovezavaProvider.seedColor.
  static EditorialMobilePalette of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    if (isDark) {
      return EditorialMobilePalette(
        canvas: const Color(0xFF131715),
        surface: const Color(0xFF1A201D),
        surfaceSubtle: const Color(0xFF212824),
        border: const Color(0xFF39463F),
        textPrimary: const Color(0xFFF3F6F4),
        textSecondary: const Color(0xFFB4C2BA),
        primary: primary,
        success: const Color(0xFF52B788),
        warning: const Color(0xFFE09F3E),
        danger: const Color(0xFFE56B6F),
      );
    }
    return EditorialMobilePalette(
      canvas: const Color(0xFFFAF9F5),
      surface: const Color(0xFFFFFFFF),
      surfaceSubtle: const Color(0xFFF4F3EE),
      border: const Color(0xFFE4E6E1),
      textPrimary: const Color(0xFF1A1D1B),
      textSecondary: const Color(0xFF5F6B64),
      primary: primary,
      success: const Color(0xFF2D6A4F),
      warning: const Color(0xFFB45309),
      danger: const Color(0xFFC0392B),
    );
  }
}

// Static Material 3 ThemeData factory and typography helpers for ZGS-Sodnik.
// Collaborates with SodniskiKalkulatorApp (main.dart) and PovezavaZaslon theme picker.
class EditorialMobileTheme {
  // Curated forest-themed seed color presets selectable in PovezavaZaslon and persisted
  // via PovezavaProvider.spremeniBarvo ('ui_seed_color').
  static const List<(String, Color)> barvePoudarka = <(String, Color)>[
    ('Gozdarsko zelena', Color(0xFF2D6A4F)),
    ('Mahovno zelena', Color(0xFF3D7A5A)),
    ('Smrekov skrilavec', Color(0xFF2F5D62)),
    ('Topla cedra', Color(0xFF7F5539)),
    ('Oljčno lubje', Color(0xFF556B2F)),
  ];

  // Applies OpenType tabular lining figures ('tnum') so stopwatch times, start numbers,
  // and live scores do not jitter horizontally when updating every 33ms or on tap.
  static TextStyle tabular(TextStyle base) {
    return base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  }

  // Builds the high-contrast light editorial ThemeData (#FAF9F5 canvas, white cards,
  // 1px #E4E6E1 borders) optimized for direct outdoor sunlight in the forest.
  // Enforces minimumSize: Size(48, 48) on FilledButton and OutlinedButton for gloved use.
  static ThemeData lightTheme(Color seedColor) {
    const canvas = Color(0xFFFAF9F5);
    const surface = Color(0xFFFFFFFF);
    const surfaceSubtle = Color(0xFFF4F3EE);
    const border = Color(0xFFE4E6E1);
    const ink = Color(0xFF1A1D1B);
    const secondary = Color(0xFF5F6B64);

    final cs = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
      primary: seedColor,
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
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: border, width: 1.0),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: const TextStyle(color: secondary, fontSize: 13.5),
        hintStyle: const TextStyle(color: secondary, fontSize: 13.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: seedColor, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: seedColor,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: border, width: 1.0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // Builds the low-glare dark ThemeData (#131715 canvas, #1A201D cards, #2B352F borders)
  // for dim canopy or evening scoring; maps default forest green seed to brighter #40916C
  // for adequate contrast while preserving 48x48 glove-friendly button targets.
  static ThemeData darkTheme(Color seedColor) {
    const canvas = Color(0xFF131715);
    const surface = Color(0xFF1A201D);
    const surfaceHigh = Color(0xFF212824);
    const border = Color(0xFF39463F);
    const ink = Color(0xFFF3F6F4);
    const secondary = Color(0xFFB4C2BA);
    final hsl = HSLColor.fromColor(seedColor);
    final darkPrimary = seedColor.toARGB32() == 0xFF2D6A4F
        ? const Color(0xFF4EC38E)
        : hsl
            .withLightness(hsl.lightness.clamp(0.56, 0.72))
            .withSaturation(hsl.saturation.clamp(0.45, 0.85))
            .toColor();

    final cs = ColorScheme.fromSeed(
      seedColor: darkPrimary,
      brightness: Brightness.dark,
      primary: darkPrimary,
      onPrimary: Colors.white,
      secondary: const Color(0xFF52B788),
      surface: surface,
      surfaceContainerLow: const Color(0xFF161B18),
      surfaceContainerHigh: surfaceHigh,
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
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: border, width: 1.0),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        labelStyle: const TextStyle(color: secondary, fontSize: 13.5),
        hintStyle: const TextStyle(color: secondary, fontSize: 13.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: darkPrimary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: darkPrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: border, width: 1.0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
