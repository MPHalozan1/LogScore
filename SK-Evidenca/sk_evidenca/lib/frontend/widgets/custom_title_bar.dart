// ============================================================================
// FILE: lib/frontend/widgets/custom_title_bar.dart
// ROLE: Lastna zgornja naslovna vrstica okna (CustomWindowTitleBar) prek
//       window_manager za namizni različici (glavno okno + ločeno --live-tv okno),
//       vključno s klikabilno značko stanja strežnika, gumbom za nastavitve videza
//       ter potrditvenim izhodnim dialogom potrdiIzhodIzAplikacije.
// LAYER & APP: SK-Evidenca, Frontend (Window Chrome Widget)
// INBOUND CONNECTIONS:
//   - lib/main.dart (GozdarskaAplikacijaState.onWindowClose -> potrdiIzhodIzAplikacije)
//   - lib/frontend/screens/home_screen.dart (ZacetniZaslon & NovaTekmaZaslon -> CustomWindowTitleBar)
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca -> CustomWindowTitleBar z onServerBadgeTap na zavihek 6)
//   - lib/frontend/screens/live_tv_screen.dart (LiveTvWindowApp -> CustomWindowTitleBar(isTvWindow: true); LiveTvPogled -> potrdiIzhodIzAplikacije(isTvOnlyWindow: true))
// OUTBOUND CONNECTIONS:
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider.server, aktivnoTekmovanje, hasUnsavedChanges, shraniVsePredIzhodom)
//   - lib/frontend/widgets/tactical_widgets.dart (showAppearanceSettingsDialog)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.tabular)
//   - package:window_manager/window_manager.dart (WindowListener, DragToMoveArea, minimize/maximize/unmaximize/destroy)
// CROSS-APP LINKS: V znački strežnika prikazuje IP, vrata (port), varnostni PIN
//   in število povezanih naprav/sodnikov iz ZGS-Sodnik (LocalServerManager).
// ============================================================================
//**************
// lib/frontend/widgets/custom_title_bar.dart *
// Lastna zgornja vrstica okna (Custom Window Title Bar prek window_manager) *
// z vlečenjem okna (DragToMoveArea), statusom strežnika (IP, PIN, sodniki), *
// hitrimi kontrolami teme ter varnim potrditvenim dialogom ob izhodu *
//**************

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';
import 'tactical_widgets.dart';

// Preveri, ali tečemo na namiznem sistemu (Windows/Linux/macOS izven spletnega načina).
// Uporablja se v main.dart ter pri pogojnem klicanju window_manager (DragToMoveArea, maximize, destroy).
bool get jeNamiznaPlatforma =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

//**************
// Potrditveni dialog pred zaprtjem aplikacije (gumb X, Alt+F4 preko
// GozdarskaAplikacija.onWindowClose v main.dart ali gumb Zapri TV).
// - Če je isTvOnlyWindow == true (ločeno --live-tv okno), dialog preskoči in okno takoj uniči.
// - Za glavno okno opozori na aktiven Hotspot strežnik (sodniki ZGS-Sodnik izgubijo povezavo)
//   ter na morebitne neshranjene spremembe (provider.hasUnsavedChanges).
// - Ob izbiri 'save_and_close' pokliče TekmovanjeProvider.shraniVsePredIzhodom(),
//   sicer ob aktivnem strežniku izvede provider.server.stop(), nato windowManager.destroy().
//**************
Future<void> potrdiIzhodIzAplikacije(
  BuildContext context,
  TekmovanjeProvider provider, {
  bool isTvOnlyWindow = false,
}) async {
  if (isTvOnlyWindow) {
    if (jeNamiznaPlatforma) {
      await windowManager.destroy();
    } else {
      SystemNavigator.pop();
    }
    return;
  }

  final teceStreznik = provider.server.isRunning;
  final neshranjeno = provider.hasUnsavedChanges;

  final String? akcija = await showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (c) => AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.power_settings_new_rounded, color: Colors.redAccent),
          ),
          const SizedBox(width: 12),
          const Text('Zapri SK-Evidenca?', style: TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ali res želite zapreti aplikacijo LogScore SK-Evidenca?'),
            if (teceStreznik) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_tethering, color: Colors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Lokalni Hotspot strežnik je aktiven (${provider.server.currentIp}:${provider.server.port}, povezanih naprav: ${provider.server.povezaneNaprave.length}). Ob izhodu bodo sodniki izgubili povezavo.',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (neshranjeno) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.save_as, color: Colors.redAccent),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Obstajajo nedavno spremenjeni podatki. Priporočamo »Shrani in zapri«.',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, 'cancel'),
          child: const Text('Prekliči'),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
          onPressed: () => Navigator.pop(c, 'close'),
          child: const Text('Zapri'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.save_rounded),
          label: const Text('Shrani in zapri'),
          onPressed: () => Navigator.pop(c, 'save_and_close'),
        ),
      ],
    ),
  );

  if (akcija == null || akcija == 'cancel') return;

  if (akcija == 'save_and_close') {
    await provider.shraniVsePredIzhodom();
  } else if (provider.server.isRunning || provider.server.hotspot.isActive) {
    await provider.server.stop(stopHotspot: true);
  }

  if (jeNamiznaPlatforma) {
    await windowManager.destroy();
  } else {
    SystemNavigator.pop();
  }
}

//**************
// Lastna zgornja vrstica okna (Custom Window Title Bar).
// Uporabljajo jo ZacetniZaslon, NovaTekmaZaslon, NadzornaPlosca in LiveTvWindowApp.
// - title: naslov okna na levi.
// - isTvWindow: skrije značko strežnika in nastavitve videza ter ob zaprtju preskoči potrditveni dialog.
// - onServerBadgeTap: v NadzornaPlosca preklopi NavigationRail na zavihek 6 ('Strežnik / PIN').
// - showAppearanceControls: prikaže gumb za odprtje showAppearanceSettingsDialog.
//**************
// Lastna zgornja vrstica celozaslonskega okna (Custom Window Title Bar).
// Prikazuje le logotip, status Hotspota/strežnika, nastavitve videza ter
// izključno gumba Pomanjšaj (Minimize) in Izhod (Close) brez premikanja ali
// spreminjanja velikosti okna.
class CustomWindowTitleBar extends StatelessWidget {
  final String title;
  final bool isTvWindow;
  final VoidCallback? onServerBadgeTap;
  final bool showAppearanceControls;

  const CustomWindowTitleBar({
    super.key,
    this.title = 'SK-EVIDENCA • LOGSCORE',
    this.isTvWindow = false,
    this.onServerBadgeTap,
    this.showAppearanceControls = true,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TekmovanjeProvider>();
    final pal = EditorialPalette.of(context);
    final barBg = pal.surfaceSubtle;
    final borderCol = pal.border;

    final server = provider.server;
    final aktivniSodniki = provider.aktivnoTekmovanje?.sodnikiZgs
            .where((s) => s.jeAktivnoPovezan)
            .length ??
        0;
    final stPovezanih = server.povezaneNaprave.length > aktivniSodniki
        ? server.povezaneNaprave.length
        : aktivniSodniki;
    final hotspotLabel = server.hotspot.isActive
        ? 'Wi-Fi "${server.hotspot.ssid}" • '
        : '';

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: barBg,
        border: Border(bottom: BorderSide(color: borderCol, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: pal.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.forest_rounded, color: Colors.white, size: 15),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    flex: 3,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        letterSpacing: 0.4,
                        color: pal.textPrimary,
                      ),
                    ),
                  ),
                  if (!isTvWindow) ...[
                    const SizedBox(width: 14),
                    Flexible(
                      flex: 5,
                      child: InkWell(
                        onTap: onServerBadgeTap,
                        borderRadius: BorderRadius.circular(20),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: server.isRunning
                                ? pal.success.withValues(alpha: 0.12)
                                : pal.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: server.isRunning
                                  ? pal.success.withValues(alpha: 0.45)
                                  : borderCol,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: server.isRunning
                                      ? pal.success
                                      : pal.textSecondary.withValues(alpha: 0.6),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  server.isRunning
                                      ? '$hotspotLabel${server.currentIp}:${server.port} • PIN ${server.securityPin} • Sodniki: $stPovezanih'
                                      : 'Strežnik in Hotspot izklopljena',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TacticalTheme.tabular(
                                    TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: server.isRunning ? pal.success : pal.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (showAppearanceControls && !isTvWindow) ...[
            Tooltip(
              message: 'Nastavitve videza (tema, barva, gostota)',
              child: IconButton(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.settings_outlined, color: pal.textSecondary),
                onPressed: () => showAppearanceSettingsDialog(context),
              ),
            ),
            const SizedBox(width: 4),
          ],

          // Sistemska gumba na desni: izključno Pomanjšaj in Izhod (brez Fullscreen/Maximize)
          _WindowActionBtn(
            tooltip: 'Pomanjšaj v opravilno vrstico',
            icon: Icons.minimize_rounded,
            onTap: () async {
              if (jeNamiznaPlatforma) await windowManager.minimize();
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 8),
            child: Tooltip(
              message: 'Izhod iz aplikacije',
              child: Material(
                color: pal.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(7),
                child: InkWell(
                  borderRadius: BorderRadius.circular(7),
                  hoverColor: pal.danger,
                  onTap: () => potrdiIzhodIzAplikacije(
                    context,
                    provider,
                    isTvOnlyWindow: isTvWindow,
                  ),
                  child: SizedBox(
                    width: 34,
                    height: 28,
                    child: Icon(Icons.close_rounded, color: pal.danger, size: 17),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Pomožni gumb za sistemske akcije okna (Minimize) v CustomWindowTitleBar.
class _WindowActionBtn extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  const _WindowActionBtn({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 36,
          height: 32,
          child: Icon(icon, size: 17),
        ),
      ),
    );
  }
}
