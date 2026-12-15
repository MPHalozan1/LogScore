// ============================================================================
// FILE: lib/main.dart
// ROLE: Vstopna točka aplikacije SK-Evidenca (sistem LogScore) za Windows in
//       Linux. Inicializira namizno okno brez sistemske naslovne vrstice
//       (window_manager), prestreže zaprtje okna z varnostnim dialogom ter
//       glede na zagonski argument --live-tv zažene bodisi glavno okno
//       (GozdarskaAplikacija -> ZacetniZaslon) bodisi ločeno TV okno
//       (LiveTvWindowApp).
// LAYER & APP: SK-Evidenca, Entry (Application Bootstrap & Root Widget)
// INBOUND CONNECTIONS:
//   - windows/runner/main.cpp (posreduje CLI argumente, vključno z --live-tv,
//     prek project.set_dart_entrypoint_arguments)
//   - lib/frontend/screens/dashboard_screen.dart (_NadzornaPloscaState prek
//     Process.start(Platform.resolvedExecutable, ['--live-tv']))
//   - lib/frontend/screens/live_tv_screen.dart (_LiveTvPogledState prek
//     Process.start(Platform.resolvedExecutable, ['--live-tv']))
//   - test/widget_test.dart (uvaža GozdarskaAplikacija)
// OUTBOUND CONNECTIONS:
//   - lib/backend.dart (re-export TekmovanjeProvider)
//   - lib/frontend.dart (re-export LiveTvWindowApp, TacticalTheme,
//     ZacetniZaslon, jeNamiznaPlatforma, potrdiIzhodIzAplikacije)
//   - lib/backend/pravilnik_presets.dart (GostotaTabel prek backend.dart)
//   - package:window_manager/window_manager.dart (WindowOptions, WindowListener)
//   - package:provider/provider.dart (MultiProvider, ChangeNotifierProvider)
// CROSS-APP LINKS: Posredno prek TekmovanjeProvider zažene LocalServerManager
//   (HTTP API na vratih 8080 za ZGS-Sodnik), razen v načinu --live-tv, kjer
//   strežnik ni aktiven in se podatki berejo iz sk_evidenca_live_sync.json.
// ============================================================================
//**************
// lib/main.dart *
// Vstopna točka aplikacije SK-Evidenca (sistem LogScore) za Windows in Linux. *
// Podpira lastno zgornjo vrstico (window_manager), prestrezanje zaprtja okna *
// ter zagon ločenega nativnega TV okna z argumentom --live-tv. *
//**************

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'backend.dart';
import 'frontend.dart';

// Glavna zagonska funkcija aplikacije SK-Evidenca.
// KAJ: Inicializira Flutter binding, preveri zagonski argument '--live-tv',
//      konfigurira namizno okno prek window_manager in zažene MultiProvider.
// ZAKAJ: Glavno okno in ločeno okno za projektor/TV tečeta kot ločena procesa
//        z istim izvršljivim programom; --live-tv (ki ga posreduje
//        windows/runner/main.cpp) preklopi v lažji TV način brez HTTP strežnika.
// STRANSKI UČINKI: Na namiznih sistemih skrije sistemski titleBar
//                  (uporabi se CustomWindowTitleBar), za glavno okno nastavi
//                  setPreventClose(true) in okno maksimizira; na mobilnih
//                  sistemih vklopi immersiveSticky. Ustvari TekmovanjeProvider.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Zastavico --live-tv pošlje NadzornaPlosca ali LiveTvPogled ob odpiranju
  // drugega okna prek Process.start(Platform.resolvedExecutable, ['--live-tv']).
  final bool isLiveTvWindow = args.contains('--live-tv');

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
    final windowOptions = WindowOptions(
      size: isLiveTvWindow ? const Size(1280, 760) : const Size(1440, 900),
      minimumSize: const Size(800, 500),
      center: true,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      title: isLiveTvWindow ? 'SK-Evidenca Live TV' : 'SK-Evidenca (LogScore)',
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      if (!isLiveTvWindow) {
        // Prepreči takojšnje zaprtje glavnega okna (X / Alt+F4), da lahko
        // GozdarskaAplikacija.onWindowClose opozori na aktiven strežnik in
        // shrani podatke prek potrdiIzhodIzAplikacije.
        await windowManager.setPreventClose(true);
      }
      await windowManager.setResizable(false);
      await windowManager.setFullScreen(true);
      await windowManager.show();
      await windowManager.focus();
    });
  } else {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          // V isStandaloneTvMode == true TekmovanjeProvider ne nalaga polne
          // zgodovine in ne zaganjanja strežnika, ampak bere le live sync JSON.
          create: (_) => TekmovanjeProvider(isStandaloneTvMode: isLiveTvWindow),
        ),
      ],
      // Ločena korenska gradnika: LiveTvWindowApp (live_tv_screen.dart) za
      // projektor/TV ali GozdarskaAplikacija -> ZacetniZaslon (home_screen.dart).
      child: isLiveTvWindow ? const LiveTvWindowApp() : const GozdarskaAplikacija(),
    ),
  );
}

//**************
// Koren aplikacije posluša SAMO temo, barvo in gostoto tabel, *
// zato vpisovanje rezultatov nikoli ne zruši fokusa vnosnih polj *
//**************
// Korenski gradnik glavnega namiznega okna aplikacije SK-Evidenca.
// Stanje in življenjski cikel:
//   - Lastni _navKey za pridobitev veljavnega BuildContext znotraj Navigatorja
//     ob prestreženem zaprtju okna (onWindowClose).
//   - Mešanica WindowListener v initState/dispose registrira poslušalca pri
//     windowManager (kadar je jeNamiznaPlatforma == true iz custom_title_bar.dart).
// Sodelavci: TekmovanjeProvider, TacticalTheme, ZacetniZaslon,
//            potrdiIzhodIzAplikacije (custom_title_bar.dart).
class GozdarskaAplikacija extends StatefulWidget {
  const GozdarskaAplikacija({super.key});

  @override
  State<GozdarskaAplikacija> createState() => _GozdarskaAplikacijaState();
}

class _GozdarskaAplikacijaState extends State<GozdarskaAplikacija> with WindowListener {
  // GlobalKey za dostop do konteksta Navigatorja zunaj gradnika MaterialApp
  // (potreben za prikaz dialoga v potrdiIzhodIzAplikacije ob onWindowClose).
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // Registracija WindowListener-ja na namiznih platformah (Windows/Linux/macOS),
    // da windowManager posreduje dogodek onWindowClose ob kliku X ali Alt+F4.
    if (jeNamiznaPlatforma) {
      windowManager.addListener(this);
    }
  }

  @override
  void dispose() {
    // Odstranitev poslušalca iz windowManager ob uničenju korenskega stanja.
    if (jeNamiznaPlatforma) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  // Prestreže zahtevo za zaprtje okna (ker je v main() nastavljeno setPreventClose(true)).
  // Pokliče potrdiIzhodIzAplikacije (lib/frontend/widgets/custom_title_bar.dart),
  // ki opozori na morebiten zagnan strežnik in neshranjene spremembe ter po
  // potrditvi izvede TekmovanjeProvider.shraniVsePredIzhodom() in windowManager.destroy().
  @override
  void onWindowClose() {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final provider = ctx.read<TekmovanjeProvider>();
    potrdiIzhodIzAplikacije(ctx, provider);
  }

  @override
  Widget build(BuildContext context) {
    // Izbirno poslušanje (context.select) SAMO za vizualne nastavitve teme:
    // spremembe rezultatov tekmovalcev ali dnevnika strežnika NE sprožijo
    // ponovnega builda MaterialApp, s čimer se ohrani fokus vnosnih polj
    // (VnosDisciplinePolje v lib/frontend/screens/vnos_tab.dart).
    final isDarkMode = context.select<TekmovanjeProvider, bool>((p) => p.isDarkMode);
    final izbranaBarva = context.select<TekmovanjeProvider, Color>((p) => p.seedColor);
    final gostota = context.select<TekmovanjeProvider, GostotaTabel>((p) => p.gostotaTabel);

    return MaterialApp(
      navigatorKey: _navKey,
      title: 'SK-Evidenca (LogScore)',
      debugShowCheckedModeBanner: false,
      theme: TacticalTheme.lightTheme(izbranaBarva, gostota),
      darkTheme: TacticalTheme.darkTheme(izbranaBarva, gostota),
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: const ZacetniZaslon(),
    );
  }
}
