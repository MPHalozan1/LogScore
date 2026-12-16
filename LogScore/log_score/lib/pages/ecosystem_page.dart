//**************************************************************************
// Page 2 (Sistem skupaj) showcasing SK-Evidenca and ZGS-Sodnik side by   *
// side with an interactive Wi-Fi Burst Simulator, synchronized mockups,   *
// and a connected 4-step workflow overview.                               *
//**************************************************************************

import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// EcosystemPage presents both applications together, allowing users to    *
// simulate live Wi-Fi Burst telemetry synchronization between them.       *
//**************************************************************************
class EcosystemPage extends StatefulWidget {
  final ValueChanged<LogScorePage> onNavigate;

  const EcosystemPage({super.key, required this.onNavigate});

  @override
  State<EcosystemPage> createState() => _EcosystemPageState();
}

class _EcosystemPageState extends State<EcosystemPage> {
  // 0 = QR prijava, 1 = Terensko sojenje & Burst, 2 = Podpis & Live TV
  int _scenarioIndex = 0;

  BurstSimPhase _burstPhase = BurstSimPhase.idle;
  int _syncedBurstCount = 0;
  int _queuedCount = 2;
  String? _latestBurstHeadline;
  Timer? _simTimer;

  @override
  void dispose() {
    _simTimer?.cancel();
    super.dispose();
  }

  // Runs a clean 4-stage interactive Wi-Fi Burst simulation across both mockups.
  void _runBurstSimulation() {
    _simTimer?.cancel();
    setState(() {
      _scenarioIndex = 1;
      _burstPhase = BurstSimPhase.connecting;
    });

    _simTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted) return;
      setState(() => _burstPhase = BurstSimPhase.sending);

      _simTimer = Timer(const Duration(milliseconds: 620), () {
        if (!mounted) return;
        final nextCount = _syncedBurstCount + 1;
        setState(() {
          _burstPhase = BurstSimPhase.confirmed;
          _syncedBurstCount = nextCount;
          _queuedCount = 0;
          _latestBurstHeadline =
              'Burst #$nextCount (200 OK): #7 Luka Kovač • Komb. rez 184 t • SQLite WAL';
        });

        _simTimer = Timer(const Duration(milliseconds: 1100), () {
          if (!mounted) return;
          setState(() => _burstPhase = BurstSimPhase.disconnected);
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 980;
    final isBusy = _burstPhase == BurstSimPhase.connecting ||
        _burstPhase == BurstSimPhase.sending;

    final (skView, zgsView, scenarioCaption) = switch (_scenarioIndex) {
      0 => (
          SkEvidencaView.server,
          ZgsSodnikView.home,
          '1. SK-Evidenca zažene lokalni Hotspot in prikaže enotno QR kodo. Sodnik jo enkrat skenira — telefon prejme URL strežnika, PIN, Wi-Fi geslo, seznam tekmovalcev in profil sodnika.'
        ),
      1 => (
          SkEvidencaView.dashboard,
          ZgsSodnikView.scoring,
          '2. Med ocenjevanjem je telefon povsem offline. Ob oddaji Wi-Fi Burst vzpostavi povezavo le za hip, prenese zapisnik z unikatnim client_uuid (200 OK) in takoj sprosti mesto na Hotspotu.'
        ),
      _ => (
          SkEvidencaView.liveTv,
          ZgsSodnikView.signature,
          '3. Po svežem podpisu tekmovalca in samodejno priloženem podpisu sodnika se rezultat takoj prikaže na Live TV projektorju ter v Excel/PDF izvozih.'
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Topographic showcase header + Scenario switcher + Burst Simulator CTA
        TopographicBackdrop(
          child: Padding(
            padding: EdgeInsets.only(top: isWide ? 46 : 26, bottom: 26),
            child: ContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionBadge(
                    label: 'KAKO DELUJETA SKUPAJ',
                    icon: Icons.hub_outlined,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'SK-Evidenca in ZGS-Sodnik z roko v roki',
                    style: TextStyle(
                      fontSize: isWide ? 38 : 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Text(
                      'Preklapljajte med fazami tekmovanja ali kliknite Pošlji zdaj (Wi-Fi Burst) ter v živo opazujte prenos zapisnika z mobilnega telefona v SQLite WAL bazo namiznega strežnika.',
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.6,
                        color: pal.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      EditorialSegmentedControl<int>(
                        selectedValue: _scenarioIndex,
                        onChanged: (idx) => setState(() => _scenarioIndex = idx),
                        items: const [
                          (
                            value: 0,
                            label: '1. Enotna QR prijava',
                            icon: Icons.qr_code_scanner_rounded,
                          ),
                          (
                            value: 1,
                            label: '2. Ocenjevanje & Burst',
                            icon: Icons.wifi_tethering_rounded,
                          ),
                          (
                            value: 2,
                            label: '3. Podpis & Live TV',
                            icon: Icons.live_tv_rounded,
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: isBusy ? null : _runBurstSimulation,
                        icon: Icon(
                          isBusy ? Icons.sync_rounded : Icons.bolt_rounded,
                          size: 18,
                        ),
                        label: Text(
                          isBusy
                              ? 'Wi-Fi Burst poteka …'
                              : 'Simuliraj Wi-Fi Burst',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: pal.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: pal.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: pal.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            scenarioCaption,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: pal.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Side-by-side interactive desktop + bridge + mobile showcase
        ContentContainer(
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _MockupLabel(
                            title: 'SK-Evidenca (Namizni strežnik)',
                            subtitle: 'Windows / Linux • Tajništvo',
                            pal: pal,
                          ),
                          const SizedBox(height: 10),
                          SkEvidencaDesktopMockup(
                            view: skView,
                            syncedBurstCount: _syncedBurstCount,
                            latestBurstHeadline: _latestBurstHeadline,
                            onViewChanged: (v) {
                              setState(() {
                                _scenarioIndex = switch (v) {
                                  SkEvidencaView.server => 0,
                                  SkEvidencaView.dashboard ||
                                  SkEvidencaView.prvaPomoc =>
                                    1,
                                  SkEvidencaView.liveTv => 2,
                                };
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: SyncBridgeConnector(
                        horizontal: true,
                        phase: _burstPhase,
                        qrMode: _scenarioIndex == 0 && _burstPhase == BurstSimPhase.idle,
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _MockupLabel(
                            title: 'ZGS-Sodnik (Android)',
                            subtitle: 'Sodnik na delovišču',
                            pal: pal,
                          ),
                          const SizedBox(height: 10),
                          ZgsSodnikMobileMockup(
                            view: zgsView,
                            queuedCount: _queuedCount,
                            burstBusy: isBusy,
                            onTriggerBurst: _runBurstSimulation,
                            onViewChanged: (v) {
                              setState(() {
                                _scenarioIndex = switch (v) {
                                  ZgsSodnikView.home => 0,
                                  ZgsSodnikView.scoring => 1,
                                  ZgsSodnikView.signature => 2,
                                };
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _MockupLabel(
                      title: 'SK-Evidenca (Namizni strežnik)',
                      subtitle: 'Windows / Linux • Tajništvo',
                      pal: pal,
                    ),
                    const SizedBox(height: 10),
                    SkEvidencaDesktopMockup(
                      view: skView,
                      syncedBurstCount: _syncedBurstCount,
                      latestBurstHeadline: _latestBurstHeadline,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: SyncBridgeConnector(
                          horizontal: false,
                          phase: _burstPhase,
                          qrMode: _scenarioIndex == 0 && _burstPhase == BurstSimPhase.idle,
                        ),
                      ),
                    ),
                    _MockupLabel(
                      title: 'ZGS-Sodnik (Android)',
                      subtitle: 'Sodnik na delovišču',
                      pal: pal,
                    ),
                    const SizedBox(height: 10),
                    ZgsSodnikMobileMockup(
                      view: zgsView,
                      queuedCount: _queuedCount,
                      burstBusy: isBusy,
                      onTriggerBurst: _runBurstSimulation,
                    ),
                  ],
                ),
        ),

        const SizedBox(height: 54),

        // 4-step workflow timeline
        Container(
          padding: const EdgeInsets.symmetric(vertical: 52),
          decoration: BoxDecoration(
            color: pal.surfaceSubtle,
            border: Border.symmetric(horizontal: BorderSide(color: pal.border)),
          ),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'POTEK TEKMOVANJA V 4 KORAKIH',
                  icon: Icons.timeline_rounded,
                ),
                const SizedBox(height: 12),
                Text(
                  'Od prijave tekmovalcev do uradnih rezultatov',
                  style: TextStyle(
                    fontSize: isWide ? 28 : 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
                    final w = (c.maxWidth - (cols - 1) * 16) / cols;
                    final steps = [
                      (
                        '01',
                        'Priprava & Prva pomoč',
                        'Tajništvo vnese tekmovalce in na lokalni spletni formi /prva-pomoc z digitalnim podpisom potrdi prvo pomoč.',
                      ),
                      (
                        '02',
                        'Enotna QR prijava',
                        'Sodnik v ZGS-Sodnik enkrat skenira QR kodo ter takoj shrani Wi-Fi, PIN, ime, enoto (OE) in svoj podpis.',
                      ),
                      (
                        '03',
                        'Wi-Fi Burst prenos',
                        'Med sojenjem je telefon offline. Ob pošiljanju se poveže za hip, varno odda client_uuid (200 OK) in se odklopi.',
                      ),
                      (
                        '04',
                        'Live TV & Izvozi',
                        'Občinstvo spremlja lestvico na Live TV projektorju, tajništvo pa izvozi uradni Excel (.xlsx) in PDF.',
                      ),
                    ];

                    if (cols == 4) {
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: steps.asMap().entries.map((e) {
                            final s = e.value;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: e.key < 3 ? 16 : 0),
                                child: InteractiveSurfaceCard(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.$1,
                                        style: LogScoreWebTheme.tabular(
                                          TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w900,
                                            color: pal.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        s.$2,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        s.$3,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.5,
                                          color: pal.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    }

                    return Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: steps.map((s) {
                        return SizedBox(
                          width: w,
                          child: InteractiveSurfaceCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.$1,
                                  style: LogScoreWebTheme.tabular(
                                    TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w900,
                                      color: pal.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  s.$2,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: pal.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  s.$3,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.5,
                                    color: pal.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed: () => widget.onNavigate(LogScorePage.skEvidenca),
                      icon: const Icon(Icons.desktop_windows_outlined, size: 18),
                      label: const Text('Podrobneje: SK-Evidenca'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => widget.onNavigate(LogScorePage.zgsSodnik),
                      icon: const Icon(Icons.smartphone_outlined, size: 18),
                      label: const Text('Podrobneje: ZGS-Sodnik'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MockupLabel extends StatelessWidget {
  final String title;
  final String subtitle;
  final LogScorePalette pal;

  const _MockupLabel({
    required this.title,
    required this.subtitle,
    required this.pal,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: pal.primary, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '$title  •  $subtitle',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: pal.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
