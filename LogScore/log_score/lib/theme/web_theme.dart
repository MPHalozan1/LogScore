//**************************************************************************
// Alpine Technical Editorial design tokens, Light/Dark themes, and vector *
// topographic contour atmosphere for the LogScore Web presentation site.  *
//**************************************************************************

import 'dart:math' as math;

import 'package:flutter/material.dart';

// Semantic color token bundle resolved from the active Theme brightness.
class LogScorePalette {
  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color primary;
  final Color primarySoft;
  final Color accent;
  final Color signal;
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
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.primary,
    required this.primarySoft,
    required this.accent,
    required this.signal,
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
        canvas: Color(0xFF0B110F),
        surface: Color(0xFF121B18),
        surfaceSubtle: Color(0xFF18231F),
        border: Color(0xFF24352F),
        borderStrong: Color(0xFF344C43),
        textPrimary: Color(0xFFEEF4F1),
        textSecondary: Color(0xFF9AB0A6),
        primary: Color(0xFF4EC38E),
        primarySoft: Color(0xFF173126),
        accent: Color(0xFF74D9A8),
        signal: Color(0xFFF59E0B),
        success: Color(0xFF4EC38E),
        warning: Color(0xFFF59E0B),
        danger: Color(0xFFEB6F75),
        mockupChrome: Color(0xFF080D0B),
        isDark: true,
      );
    }
    return const LogScorePalette(
      canvas: Color(0xFFF7F5EE),
      surface: Color(0xFFFFFFFF),
      surfaceSubtle: Color(0xFFEFECE3),
      border: Color(0xFFDFDDD4),
      borderStrong: Color(0xFFC8C5B8),
      textPrimary: Color(0xFF161B18),
      textSecondary: Color(0xFF54635C),
      primary: Color(0xFF1E5B43),
      primarySoft: Color(0xFFE4F1EB),
      accent: Color(0xFF2F855A),
      signal: Color(0xFFD97706),
      success: Color(0xFF1E5B43),
      warning: Color(0xFFB45309),
      danger: Color(0xFFC0392B),
      mockupChrome: Color(0xFF141D19),
      isDark: false,
    );
  }
}

//**************************************************************************
// Material 3 ThemeData factory, typographic scale, and tabular numeral    *
// utility for LogScore Web.                                               *
//**************************************************************************
class LogScoreWebTheme {
  LogScoreWebTheme._();

  // Applies tabular lining figures so live scoreboard numbers never jitter.
  static TextStyle tabular(TextStyle base) {
    return base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  }

  // Shared editorial typography scale keyed to ink and secondary colors.
  static TextTheme _buildTextTheme(Color ink, Color secondary) {
    return TextTheme(
      displayLarge: TextStyle(
        fontSize: 48,
        fontWeight: FontWeight.w900,
        height: 1.08,
        letterSpacing: -1.4,
        color: ink,
      ),
      headlineMedium: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w900,
        height: 1.15,
        letterSpacing: -0.7,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        height: 1.25,
        letterSpacing: -0.3,
        color: ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16.5,
        fontWeight: FontWeight.w800,
        height: 1.35,
        color: ink,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.6,
        color: secondary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.55,
        color: secondary,
      ),
      labelLarge: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    );
  }

  // Light Editorial Theme (#F7F5EE birch paper, #FFFFFF cards, #1E5B43 pine).
  static ThemeData lightTheme() {
    const canvas = Color(0xFFF7F5EE);
    const surface = Color(0xFFFFFFFF);
    const surfaceSubtle = Color(0xFFEFECE3);
    const border = Color(0xFFDFDDD4);
    const ink = Color(0xFF161B18);
    const secondary = Color(0xFF54635C);
    const primary = Color(0xFF1E5B43);

    final cs = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      secondary: const Color(0xFF2F855A),
      surface: surface,
      surfaceContainerLow: surfaceSubtle,
      surfaceContainerHigh: const Color(0xFFE5E2D7),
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
      textTheme: _buildTextTheme(ink, secondary),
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
          side: const BorderSide(color: Color(0xFFC8C5B8), width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // Dark Studio Theme (#0B110F slate pine, #121B18 cards, #4EC38E emerald).
  static ThemeData darkTheme() {
    const canvas = Color(0xFF0B110F);
    const surface = Color(0xFF121B18);
    const surfaceSubtle = Color(0xFF18231F);
    const border = Color(0xFF24352F);
    const ink = Color(0xFFEEF4F1);
    const secondary = Color(0xFF9AB0A6);
    const primary = Color(0xFF4EC38E);

    final cs = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: const Color(0xFF071A11),
      secondary: const Color(0xFF74D9A8),
      surface: surface,
      surfaceContainerLow: surfaceSubtle,
      surfaceContainerHigh: const Color(0xFF202E28),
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
      textTheme: _buildTextTheme(ink, secondary),
      dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: primary,
          foregroundColor: const Color(0xFF071A11),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          side: const BorderSide(color: Color(0xFF344C43), width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

//**************************************************************************
// Topographic alpine contour line backdrop with subtle radial spotlight.  *
// Wrapped in RepaintBoundary for zero scroll-jank overhead.               *
//**************************************************************************
class TopographicBackdrop extends StatelessWidget {
  final Widget child;
  final bool dense;

  const TopographicBackdrop({
    super.key,
    required this.child,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _TopographicPainter(
                  primary: pal.primary,
                  accent: pal.accent,
                  isDark: pal.isDark,
                  dense: dense,
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _TopographicPainter extends CustomPainter {
  final Color primary;
  final Color accent;
  final bool isDark;
  final bool dense;

  const _TopographicPainter({
    required this.primary,
    required this.accent,
    required this.isDark,
    required this.dense,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Soft radial atmospheric spotlight behind hero showcase
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.65, -0.35),
        radius: 0.95,
        colors: [
          primary.withValues(alpha: isDark ? 0.14 : 0.08),
          accent.withValues(alpha: isDark ? 0.05 : 0.03),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    // Subtle elevation contour lines inspired by Slovenian forestry terrain maps
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = primary.withValues(alpha: isDark ? 0.09 : 0.065);

    final count = dense ? 9 : 6;
    for (int i = 0; i < count; i++) {
      final t = i / count;
      final baseY = size.height * (0.14 + t * 0.78);
      final amp = 18.0 + (i % 3) * 11.0;
      final path = Path()..moveTo(-20, baseY);

      const steps = 10;
      for (int s = 1; s <= steps; s++) {
        final px = (size.width + 40) * (s / steps) - 20;
        final phase = s * 0.72 + i * 0.85;
        final py = baseY + math.sin(phase) * amp - (t * 24);
        final cx = px - (size.width / steps) * 0.5;
        final cy = baseY + math.cos(phase - 0.35) * amp;
        path.quadraticBezierTo(cx, cy, px, py);
      }
      canvas.drawPath(path, linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TopographicPainter oldDelegate) {
    return oldDelegate.primary != primary ||
        oldDelegate.isDark != isDark ||
        oldDelegate.dense != dense;
  }
}
