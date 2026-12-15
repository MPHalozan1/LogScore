//**************************************************************************
// Page 2 (Sistem skupaj) showcasing SK-Evidenca and ZGS-Sodnik side by   *
// side with synchronized interactive scenario switchers and step-by-step  *
// explanation of the offline QR -> judging -> Wi-Fi Burst -> Live TV flow.*
//**************************************************************************

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// EcosystemPage presents both applications together, showing side-by-side *
// screenshots and synchronized workflow states.                           *
//**************************************************************************
class EcosystemPage extends StatefulWidget {
  final ValueChanged<LogScorePage> onNavigate;

  const EcosystemPage({super.key, required this.onNavigate});

  @override
  State<EcosystemPage> createState() => _EcosystemPageState();
}

class _EcosystemPageState extends State<EcosystemPage> {
  // 0 = QR prijava, 1 = Terensko sojenje & Burst, 2 = Rezultati v živo
  int _scenarioIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 980;

    final (skView, zgsView, scenarioCaption) = switch (_scenarioIndex) {
      0 => (
          SkEvidencaView.server,
          ZgsSodnikView.home,
          '1. SK-Evidenca zažene lokalni Hotspot in prikaže enotno QR kodo. Sodnik jo enkrat skenira — telefon prejme IP, PIN, Wi-Fi podatke, seznam tekmovalcev in profil sodnika.'
        ),
      1 => (
          SkEvidencaView.dashboard,
          ZgsSodnikView.scoring,
          '2. Med tekmovanjem sodnik meri čase in kakovost povsem offline. Ob potrditvi se zapisnik z unikatnim client_uuid prek Wi-Fi Burst takoj prenese v bazo SK-Evidenca.'
        ),
      _ => (
          SkEvidencaView.liveTv,
          ZgsSodnikView.signature,
          '3. Po digitalnem podpisu tekmovalca in sodnika se rezultati v istem trenutku prikažejo na Live TV projektorju ter v uradnih Excel (.xlsx) in PDF izvozih.'
        ),
    };

    final scenarios = [
      ('1. Enotna QR prijava', Icons.qr_code_scanner_rounded),
      ('2. Ocenjevanje & Wi-Fi Burst', Icons.wifi_tethering_rounded),
      ('3. Podpis & Live TV', Icons.live_tv_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Glava strani
        Padding(
          padding: EdgeInsets.only(top: isWide ? 48 : 28, bottom: 28),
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
                    fontSize: isWide ? 36 : 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Text(
                    'Oglejte si vzporeden prikaz namiznega strežnika SK-Evidenca in mobilne aplikacije ZGS-Sodnik. Izberite korak spodaj in spremljajte, kako se podatki usklajujejo na tekmovanju brez interneta.',
                    style: TextStyle(fontSize: 15.5, height: 1.55, color: pal.textSecondary),
                  ),
                ),
                const SizedBox(height: 20),

                // Sinhronizirani preklopnik scenarijev
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: scenarios.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final active = _scenarioIndex == idx;
                    return ChoiceChip(
                      avatar: Icon(
                        entry.value.$2,
                        size: 17,
                        color: active ? Colors.white : pal.primary,
                      ),
                      label: Text(
                        entry.value.$1,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : pal.textPrimary,
                        ),
                      ),
                      selected: active,
                      selectedColor: pal.primary,
                      backgroundColor: pal.surface,
                      side: BorderSide(color: active ? pal.primary : pal.border),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      onSelected: (_) => setState(() => _scenarioIndex = idx),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: pal.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: pal.primary.withValues(alpha: 0.25)),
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

        // Vzporedni prikaz ("Side-by-side screenshots")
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
                          SkEvidencaDesktopMockup(view: skView),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14),
                      child: SyncBridgeConnector(horizontal: true),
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
                          ZgsSodnikMobileMockup(view: zgsView),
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
                    SkEvidencaDesktopMockup(view: skView),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: SyncBridgeConnector(horizontal: false)),
                    ),
                    _MockupLabel(
                      title: 'ZGS-Sodnik (Android)',
                      subtitle: 'Sodnik na delovišču',
                      pal: pal,
                    ),
                    const SizedBox(height: 10),
                    ZgsSodnikMobileMockup(view: zgsView),
                  ],
                ),
        ),

        const SizedBox(height: 52),

        // 4-koračni potek dela na terenu
        Container(
          padding: const EdgeInsets.symmetric(vertical: 50),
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
                    fontWeight: FontWeight.w800,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 22),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
                    final w = (c.maxWidth - (cols - 1) * 16) / cols;
                    final steps = [
                      (
                        '01',
                        'Priprava v SK-Evidenci',
                        'Tajništvo vnese tekmovalce, opravi 20-točkovni pregled žag in na spletni formi /prva-pomoc potrdi prvo pomoč.'
                      ),
                      (
                        '02',
                        'Enotna QR prijava',
                        'Sodnik v aplikaciji ZGS-Sodnik enkrat skenira QR kodo ter takoj naloži tekmovalce, pravila in svoj podpis.'
                      ),
                      (
                        '03',
                        'Wi-Fi Burst prenos',
                        'Telefon sodi povsem offline. Ob pošiljanju se za hip poveže, varno odda zapisnik (client_uuid) in se takoj odklopi.'
                      ),
                      (
                        '04',
                        'Live TV & Izvozi',
                        'Občinstvo spremlja lestvico na Live TV projektorju, tajništvo pa z enim klikom izvozi uradni Excel (.xlsx) in PDF.'
                      ),
                    ];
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: pal.textPrimary,
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
        ),
      ],
    );
  }
}
