// ============================================================================
// FILE: lib/frontend/theme.dart
// ROLE: Centralna definicija barvnih žetonov (EditorialPalette) ter svetle in
//       temne Material 3 teme (TacticalTheme) z izbiro poudarne barve in
//       gostote tabel za celotno namizno aplikacijo in ločeno TV okno.
// LAYER & APP: SK-Evidenca, Frontend (Theme / Design Tokens)
// INBOUND CONNECTIONS:
//   - lib/main.dart (GozdarskaAplikacija.build -> TacticalTheme.lightTheme/darkTheme)
//   - lib/frontend/screens/live_tv_screen.dart (LiveTvWindowApp.build & LiveTvPogled.build -> TacticalTheme.lightTheme/darkTheme; LiveTvPogled -> EditorialPalette.of, TacticalTheme.tabular)
//   - lib/frontend/widgets/custom_title_bar.dart (CustomWindowTitleBar -> EditorialPalette.of, TacticalTheme.tabular)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, AppearanceSettingsContent -> EditorialPalette.of, TacticalTheme.barvePoudarka, TacticalTheme.nazivGostote)
//   - lib/frontend/screens/home_screen.dart, dashboard_screen.dart, vnos_tab.dart, results_tabs.dart, config_tab.dart, staff_tab.dart, server_tab.dart (EditorialPalette.of, TacticalTheme.tabular)
// OUTBOUND CONNECTIONS:
//   - lib/backend/pravilnik_presets.dart (GostotaTabel enum)
//   - package:flutter/material.dart (ThemeData, ColorScheme, FontFeature.tabularFigures)
// CROSS-APP LINKS: Koncept editorialne palete (EditorialPalette) in poudarne
//   zelene (#2D6A4F) je vizualno usklajen z EditorialMobilePalette v ZGS-Sodnik
//   (lib/frontend/editorial_theme.dart); brez omrežnega prenosa.
// ============================================================================
//**************
// lib/frontend/theme.dart *
// Čista, moderna zelena tema po vzoru uredniškega vmesnika (Claude UI) *
// za SK-Evidenco: zračen svetli način (#FAF9F5) in umirjen temni *
// studio način (#131715) ter nastavitve poudarkov in gostote tabel *
//**************

import 'package:flutter/material.dart';
import '../backend/pravilnik_presets.dart';

// Semantični barvni žetoni za editorialno svetlo in temno paleto.
// Namen: zagotovi enotne barve ozadja (canvas/surface), obrob, besedila in
// statusnih poudarkov ne glede na izbrano poudarno barvo (seedColor).
// Odjemalci: vsi frontend zasloni in gradniki preko EditorialPalette.of(context).
class EditorialPalette {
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

  const EditorialPalette({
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

  // Vrne ustrezno svetlo ali temno paleto glede na aktivni Theme.of(context).brightness
  // ter prevzame dinamično primarno poudarno barvo iz colorScheme.primary.
  static EditorialPalette of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    if (isDark) {
      return EditorialPalette(
        canvas: const Color(0xFF131715),
        surface: const Color(0xFF1A201D),
        surfaceSubtle: const Color(0xFF212824),
        border: const Color(0xFF2B352F),
        textPrimary: const Color(0xFFEFF2F0),
        textSecondary: const Color(0xFF9AA8A0),
        primary: primary,
        success: const Color(0xFF52B788),
        warning: const Color(0xFFE09F3E),
        danger: const Color(0xFFE56B6F),
      );
    }
    return EditorialPalette(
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

// Tovarna tem in metričnih pomožnih funkcij za SK-Evidenca.
// Ne hrani lastnega stanja; vse nastavitve prejema iz TekmovanjeProvider
// (isDarkMode / isTvDarkMode, seedColor, gostotaTabel) preko GozdarskaAplikacija in LiveTvWindowApp.
class TacticalTheme {
  // Izbor umirjenih gozdarsko-zelenih in zemeljskih poudarnih barv.
  // Prikazuje se kot ChoiceChip seznam v AppearanceSettingsContent (tactical_widgets.dart).
  static const List<(String, Color)> barvePoudarka = [
    ('Gozdarsko zelena', Color(0xFF2D6A4F)),
    ('Mahovno zelena', Color(0xFF3D7A5A)),
    ('Smrekov skrilavec', Color(0xFF2F5D62)),
    ('Topla cedra', Color(0xFF7F5539)),
    ('Oljčno lubje', Color(0xFF556B2F)),
  ];

  // Doda FontFeature.tabularFigures() za stabilno poravnavo številk v tabelah,
  // štoparicah, PIN značkah in seštevkih točk brez vodoravnega tresenja ob posodobitvah.
  static TextStyle tabular(TextStyle base) {
    return base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  }

  // Prijazni slovenski nazivi gostote tabel za SegmentedButton v AppearanceSettingsContent.
  static String nazivGostote(GostotaTabel g) {
    switch (g) {
      case GostotaTabel.kompaktna:
        return 'Kompaktna';
      case GostotaTabel.standardna:
        return 'Standardna';
      case GostotaTabel.udobna:
        return 'Udobna';
    }
  }

  // Višina vrstic DataTable glede na izbrano GostotaTabel (vpliva na DataTableThemeData).
  static double visinaVrstice(GostotaTabel g) {
    switch (g) {
      case GostotaTabel.kompaktna:
        return 40.0;
      case GostotaTabel.standardna:
        return 48.0;
      case GostotaTabel.udobna:
        return 56.0;
    }
  }

  // Vodoravni razmik med stolpci v DataTable glede na GostotaTabel.
  static double razmikStolpcev(GostotaTabel g) {
    switch (g) {
      case GostotaTabel.kompaktna:
        return 14.0;
      case GostotaTabel.standardna:
        return 22.0;
      case GostotaTabel.udobna:
        return 30.0;
    }
  }

  // Svetla editorialna tema (privzeta za visoko čitljivost na terenu/dnevni svetlobi).
  // Kličejo jo GozdarskaAplikacija (lib/main.dart) in LiveTvWindowApp / LiveTvPogled (live_tv_screen.dart).
  // Parametra seedColor in gostota prihajata iz TekmovanjeProvider in takoj posodobita ThemeData.
  static ThemeData lightTheme(Color seedColor, GostotaTabel gostota) {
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
      visualDensity: gostota == GostotaTabel.kompaktna
          ? VisualDensity.compact
          : (gostota == GostotaTabel.udobna ? VisualDensity.comfortable : VisualDensity.standard),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(color: ink, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleLarge: TextStyle(color: ink, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: TextStyle(color: ink, fontWeight: FontWeight.w600),
        bodyMedium: TextStyle(color: ink, height: 1.4),
        bodySmall: TextStyle(color: secondary, height: 1.35),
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: border, width: 1.0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceSubtle,
        selectedColor: seedColor.withValues(alpha: 0.14),
        side: const BorderSide(color: border, width: 1.0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: const TextStyle(fontSize: 12.5, color: ink),
      ),
      dataTableTheme: DataTableThemeData(
        dataRowMinHeight: visinaVrstice(gostota),
        dataRowMaxHeight: visinaVrstice(gostota) + 8,
        headingRowHeight: visinaVrstice(gostota) + 2,
        columnSpacing: razmikStolpcev(gostota),
        dividerThickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }

  // Umirjena temna tema za šotore, večerno delo, projektorje in privzeti Live TV način.
  // Kličejo jo GozdarskaAplikacija (lib/main.dart) in LiveTvWindowApp / LiveTvPogled (live_tv_screen.dart).
  // Če je izbrana privzeta gozdarsko zelena (#2D6A4F), jo za temno ozadje posvetli na #40916C za boljši kontrast.
  static ThemeData darkTheme(Color seedColor, GostotaTabel gostota) {
    const canvas = Color(0xFF131715);
    const surface = Color(0xFF1A201D);
    const surfaceHigh = Color(0xFF212824);
    const border = Color(0xFF2B352F);
    const ink = Color(0xFFEFF2F0);
    const secondary = Color(0xFF9AA8A0);
    final darkPrimary = seedColor.toARGB32() == 0xFF2D6A4F
        ? const Color(0xFF40916C)
        : seedColor;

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
      visualDensity: gostota == GostotaTabel.kompaktna
          ? VisualDensity.compact
          : (gostota == GostotaTabel.udobna ? VisualDensity.comfortable : VisualDensity.standard),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(color: ink, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleLarge: TextStyle(color: ink, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: TextStyle(color: ink, fontWeight: FontWeight.w600),
        bodyMedium: TextStyle(color: ink, height: 1.4),
        bodySmall: TextStyle(color: secondary, height: 1.35),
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: border, width: 1.0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHigh,
        selectedColor: darkPrimary.withValues(alpha: 0.22),
        side: const BorderSide(color: border, width: 1.0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: const TextStyle(fontSize: 12.5, color: ink),
      ),
      dataTableTheme: DataTableThemeData(
        dataRowMinHeight: visinaVrstice(gostota),
        dataRowMaxHeight: visinaVrstice(gostota) + 8,
        headingRowHeight: visinaVrstice(gostota) + 2,
        columnSpacing: razmikStolpcev(gostota),
        dividerThickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
