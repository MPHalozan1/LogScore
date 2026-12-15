// ============================================================================
// FILE: lib/frontend.dart
// ROLE: Javna izvozna (barrel) datoteka celotnega uporabniškega vmesnika
//       aplikacije SK-Evidenca (zasloni, zavihki, dialogi, tema in gradniki).
// LAYER & APP: SK-Evidenca, Barrel (Frontend Public Exports)
// INBOUND CONNECTIONS:
//   - lib/main.dart (import 'frontend.dart' -> LiveTvWindowApp, TacticalTheme,
//     ZacetniZaslon, jeNamiznaPlatforma, potrdiIzhodIzAplikacije)
//   - test/widget_test.dart (package:gozdarska_evidenca/frontend.dart)
// OUTBOUND CONNECTIONS (re-exports):
//   - lib/frontend/dialogs/competitor_registration_dialog.dart (CompetitorRegistrationDialog)
//   - lib/frontend/dialogs/zapisnik_detail_dialog.dart (ZapisnikDetailDialog)
//   - lib/frontend/screens/config_tab.dart (ZavihekKonfiguracija)
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca)
//   - lib/frontend/screens/home_screen.dart (ZacetniZaslon, NovaTekmaZaslon)
//   - lib/frontend/screens/live_tv_screen.dart (LiveTvPogled, LiveTvWindowApp)
//   - lib/frontend/screens/results_tabs.dart (ZavihekPosamezno, ZavihekEkipno)
//   - lib/frontend/screens/server_tab.dart (ZavihekServer)
//   - lib/frontend/screens/staff_tab.dart (ZavihekOsebje)
//   - lib/frontend/screens/vnos_tab.dart (ZavihekVnos, VnosDisciplinePolje)
//   - lib/frontend/theme.dart (EditorialPalette, TacticalTheme)
//   - lib/frontend/widgets/custom_title_bar.dart (jeNamiznaPlatforma,
//     potrdiIzhodIzAplikacije, CustomWindowTitleBar)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard,
//     AnimatedScoreCounter, TacticalStatusBadge, AppearanceSettingsContent,
//     SignaturePadWidget, NativeQrCodeWidget)
// CROSS-APP LINKS: Izvozi ZavihekServer (prikaz QR kode za ZGS-Sodnik) in
//   ZapisnikDetailDialog (pregled zapisnikov, poslanih iz ZGS-Sodnik).
// ============================================================================
//**************
// lib/frontend.dart *
// Izvozna datoteka uporabniškega vmesnika aplikacije SK-Evidenca *
//**************

export 'frontend/dialogs/competitor_registration_dialog.dart';
export 'frontend/dialogs/zapisnik_detail_dialog.dart';
export 'frontend/screens/config_tab.dart';
export 'frontend/screens/dashboard_screen.dart';
export 'frontend/screens/home_screen.dart';
export 'frontend/screens/live_tv_screen.dart';
export 'frontend/screens/results_tabs.dart';
export 'frontend/screens/server_tab.dart';
export 'frontend/screens/staff_tab.dart';
export 'frontend/screens/vnos_tab.dart';
export 'frontend/theme.dart';
export 'frontend/widgets/custom_title_bar.dart';
export 'frontend/widgets/tactical_widgets.dart';
