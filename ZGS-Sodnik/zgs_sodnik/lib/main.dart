// ============================================================================
// FILE: zgs_sodnik/lib/main.dart
// ROLE: Application entry point for the ZGS-Sodnik (LogScore) mobile judge
//       calculator, configuring system UI chrome, portrait lock, Provider state,
//       light/dark editorial theme, and initial onboarding/home routing.
// LAYER & APP: ZGS-Sodnik, Entry
// INBOUND CONNECTIONS: Flutter engine runtime (main() entrypoint).
// OUTBOUND CONNECTIONS: PovezavaProvider (backend/povezava_backend.dart),
//                       EditorialMobileTheme (frontend/editorial_theme.dart),
//                       PovezavaZaslon (frontend/povezava_frontend.dart),
//                       DomovZaslon (frontend/domov_frontend.dart).
// CROSS-APP LINKS: Indirectly triggers PovezavaProvider.naloziNastavitve() on
//                  startup, restoring cached SK-Evidenca server IP/port/PIN,
//                  judge profile, rules config, competitors, and sync queue.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'backend/povezava_backend.dart';
import 'frontend/domov_frontend.dart';
import 'frontend/editorial_theme.dart';
import 'frontend/povezava_frontend.dart';

// Entry point invoked by the Flutter framework.
// SIDE EFFECTS:
// - Initializes widget bindings before async SystemChrome calls.
// - Enables immersive sticky fullscreen (SystemUiMode.immersiveSticky) so
//   Android status/navigation bars do not steal tap targets during fieldwork.
// - Locks screen orientation to portrait (portraitUp / portraitDown) for
//   consistent one-handed use in forest judging lanes.
// - Mounts MultiProvider with ChangeNotifierProvider<PovezavaProvider>, whose
//   constructor immediately triggers PovezavaProvider.naloziNastavitve().
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Vklop celozaslonskega načina brez nepotrebnih sistemskih vrstic na terenu
  // (SystemUiMode.immersiveSticky: system bars stay hidden and auto-rehide after edge swipe)
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Zaklep v pokončni način za optimalno enoročno uporabo
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(
    MultiProvider(
      providers: [
        // Instantiates the singleton PovezavaProvider for the entire widget tree
        // (with default avtoSync: true, initAsync: true).
        ChangeNotifierProvider(create: (_) => PovezavaProvider()),
      ],
      child: const SodniskiKalkulatorApp(),
    ),
  );
}

// Root MaterialApp widget of ZGS-Sodnik.
// Subscribes selectively via context.select<PovezavaProvider, ...> to:
// - PovezavaProvider.isDarkMode -> switches between light and dark themeMode
// - PovezavaProvider.seedColor -> rebuilds EditorialMobileTheme palettes
// Sets _ZacetniUsmerjevalnik as the initial home route.
class SodniskiKalkulatorApp extends StatelessWidget {
  const SodniskiKalkulatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isDarkMode =
        context.select<PovezavaProvider, bool>((p) => p.isDarkMode);
    final seedColor =
        context.select<PovezavaProvider, Color>((p) => p.seedColor);

    return MaterialApp(
      title: 'ZGS-Sodnik • LogScore',
      debugShowCheckedModeBanner: false,
      theme: EditorialMobileTheme.lightTheme(seedColor),
      darkTheme: EditorialMobileTheme.darkTheme(seedColor),
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: const _ZacetniUsmerjevalnik(),
    );
  }
}

// Startup router widget watching PovezavaProvider state:
// 1) While !provider.jeNalozeno (SharedPreferences + local JSON still loading),
//    shows a centered CircularProgressIndicator.
// 2) If judge profile is incomplete (!provider.sodnik.jeVeljaven: missing ime,
//    priimek, or enota) AND the user has not skipped onboarding
//    (!provider.preskocenaPrijava), routes to PovezavaZaslon(jePrviZagon: true).
// 3) Otherwise routes directly to the main field hub DomovZaslon.
class _ZacetniUsmerjevalnik extends StatelessWidget {
  const _ZacetniUsmerjevalnik();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PovezavaProvider>();
    if (!provider.jeNalozeno) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!provider.sodnik.jeVeljaven && !provider.preskocenaPrijava) {
      return const PovezavaZaslon(jePrviZagon: true);
    }
    return const DomovZaslon();
  }
}
