//**************************************************************************
// Page 4 (ZGS-Sodnik) dedicated standalone presentation of the Android    *
// mobile field judging app, interactive stopwatch & signature preview,    *
// 6 official forestry disciplines, and APK download with scannable QR.    *
//**************************************************************************

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// ZgsSodnikPage showcases the mobile field app with an interactive phone  *
// mockup (live stopwatch, penalty toggle, signature canvas), 6 discipline *
// cards, and Android APK QR download card.                                *
//**************************************************************************
class ZgsSodnikPage extends StatefulWidget {
  final ValueChanged<LogScorePage> onNavigate;

  const ZgsSodnikPage({super.key, required this.onNavigate});

  @override
  State<ZgsSodnikPage> createState() => _ZgsSodnikPageState();
}

class _ZgsSodnikPageState extends State<ZgsSodnikPage> {
  ZgsSodnikView _view = ZgsSodnikView.home;
  int _queuedCount = 2;

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 940;

    final tabs = [
      (
        value: ZgsSodnikView.home,
        label: 'Nadzorna plošča',
        icon: Icons.grid_view_rounded,
      ),
      (
        value: ZgsSodnikView.scoring,
        label: 'Štoparica & Meritve',
        icon: Icons.timer_outlined,
      ),
      (
        value: ZgsSodnikView.signature,
        label: 'Podpis & Burst',
        icon: Icons.draw_outlined,
      ),
    ];

    final highlights = [
      (
        Icons.qr_code_scanner_rounded,
        'Enotna QR prijava sodnika',
        'Brez ročnega tipkanja IP-ja ali parjenja tekmovalcev. Eno skeniranje prenese povezavo, Wi-Fi, Ime, Priimek, OE ter podpis sodnika.',
      ),
      (
        Icons.bolt_rounded,
        'Wi-Fi Burst (Poveži -> Pošlji -> Odklopi)',
        'Med sojenjem je telefon odklopljen. Ob oddaji se poveže prek WifiNetworkSpecifier, pošlje vrsto (client_uuid) in se takoj odklopi.',
      ),
      (
        Icons.draw_outlined,
        'Samodejni podpis sodnika, svež za tekmovalca',
        'Podpis sodnika se shrani enkrat in priloži vsem zapisnikom, podpis tekmovalca pa je za vsako ocenjevanje vedno prazen.',
      ),
      (
        Icons.wb_sunny_outlined,
        'Svetli & temni način za teren',
        'Visokokontrastni svetli in temni način z velikimi gumbi za delo v rokavicah in tabelaričnimi številkami za štoparico.',
      ),
    ];

    final disciplines = [
      ('I', 'Menjava verige in obračanje letve', 'do 140+ t', '1 ali 2 matici na pokrovu sklopke.'),
      ('II', 'Kombinirani rez', 'do 200 t', 'Dva hloda, koti rezov in pravilo izgube letve.'),
      ('III', 'Precizni rez', 'do 250 t', 'Natančnost reza na desko do 0,1 mm.'),
      ('IV', 'Zasek in podžagovanje', 'do 660 t', 'Smer padca, globina, kot in ščetina.'),
      ('V', 'Kleščenje', 'do 400 t', 'Časovni razred 30 s, štrcelj in količki.'),
      ('VI', 'Podiranje droga na balon', 'do 45 t', 'Zadetek cilja znotraj časovne meje 45 s / 60 s.'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TopographicBackdrop(
          child: Padding(
            padding: EdgeInsets.only(top: isWide ? 46 : 26, bottom: 42),
            child: ContentContainer(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 7,
                          child: _ZgsLeftColumn(
                            pal: pal,
                            tabs: tabs,
                            activeView: _view,
                            onSelectView: (v) => setState(() => _view = v),
                            highlights: highlights,
                          ),
                        ),
                        const SizedBox(width: 36),
                        Expanded(
                          flex: 5,
                          child: ZgsSodnikMobileMockup(
                            view: _view,
                            queuedCount: _queuedCount,
                            onViewChanged: (v) => setState(() => _view = v),
                            onTriggerBurst: () {
                              setState(() => _queuedCount = 0);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text(
                                    'Wi-Fi Burst simuliran: čakalna vrsta varno oddana in Wi-Fi sproščen.',
                                  ),
                                  backgroundColor: pal.primary,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ZgsLeftColumn(
                          pal: pal,
                          tabs: tabs,
                          activeView: _view,
                          onSelectView: (v) => setState(() => _view = v),
                          highlights: highlights,
                        ),
                        const SizedBox(height: 28),
                        ZgsSodnikMobileMockup(
                          view: _view,
                          queuedCount: _queuedCount,
                          onViewChanged: (v) => setState(() => _view = v),
                          onTriggerBurst: () {
                            setState(() => _queuedCount = 0);
                          },
                        ),
                      ],
                    ),
            ),
          ),
        ),

        // 6 official forestry disciplines
        Container(
          padding: const EdgeInsets.symmetric(vertical: 54),
          decoration: BoxDecoration(
            color: pal.surfaceSubtle,
            border: Border.symmetric(horizontal: BorderSide(color: pal.border)),
          ),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'PRAVILNIK ZGS / IALC 2022',
                  icon: Icons.rule_rounded,
                ),
                const SizedBox(height: 12),
                Text(
                  'Vseh 6 uradnih gozdarskih disciplin v žepu',
                  style: TextStyle(
                    fontSize: isWide ? 28 : 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 22),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 580 ? 2 : 1);
                    final w = (c.maxWidth - (cols - 1) * 16) / cols;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: disciplines.map((d) {
                        return SizedBox(
                          width: w,
                          child: InteractiveSurfaceCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    SectionBadge(label: 'DISCIPLINA ${d.$1}'),
                                    Text(
                                      d.$3,
                                      style: LogScoreWebTheme.tabular(
                                        TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: pal.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  d.$2,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: pal.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  d.$4,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.45,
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
              ],
            ),
          ),
        ),

        // APK download with QR
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 54),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ApkQrCard(),
                const SizedBox(height: 22),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => widget.onNavigate(LogScorePage.ecosystem),
                    icon: const Icon(Icons.hub_outlined, size: 18),
                    label: const Text('Oglej si povezavo s SK-Evidenco →'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ZgsLeftColumn extends StatelessWidget {
  final LogScorePalette pal;
  final List<({ZgsSodnikView value, String label, IconData icon})> tabs;
  final ZgsSodnikView activeView;
  final ValueChanged<ZgsSodnikView> onSelectView;
  final List<(IconData, String, String)> highlights;

  const _ZgsLeftColumn({
    required this.pal,
    required this.tabs,
    required this.activeView,
    required this.onSelectView,
    required this.highlights,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionBadge(
          label: 'MOBILNA APLIKACIJA • ANDROID',
          icon: Icons.smartphone_outlined,
        ),
        const SizedBox(height: 12),
        Text(
          'ZGS-Sodnik — Hitro in natančno ocenjevanje na terenu',
          style: TextStyle(
            fontSize: width >= 940 ? 36 : 26,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.7,
            color: pal.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Zasnovana za sodnike ZGS na deloviščih: vgrajeni kalkulatorji, interaktivna dvojna štoparica, zaklep štarta brez prve pomoči, vektorski podpisi in Wi-Fi Burst sinhronizacija.',
          style: TextStyle(fontSize: 15.5, height: 1.6, color: pal.textSecondary),
        ),
        const SizedBox(height: 18),
        EditorialSegmentedControl<ZgsSodnikView>(
          items: tabs,
          selectedValue: activeView,
          onChanged: onSelectView,
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (ctx, c) {
            final twoCol = c.maxWidth >= 540;
            if (!twoCol) {
              return Column(
                children: highlights
                    .map(
                      (h) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ZgsHighlightCard(pal: pal, h: h),
                      ),
                    )
                    .toList(),
              );
            }
            return Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _ZgsHighlightCard(pal: pal, h: highlights[0])),
                      const SizedBox(width: 12),
                      Expanded(child: _ZgsHighlightCard(pal: pal, h: highlights[1])),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _ZgsHighlightCard(pal: pal, h: highlights[2])),
                      const SizedBox(width: 12),
                      Expanded(child: _ZgsHighlightCard(pal: pal, h: highlights[3])),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ZgsHighlightCard extends StatelessWidget {
  final LogScorePalette pal;
  final (IconData, String, String) h;

  const _ZgsHighlightCard({required this.pal, required this.h});

  @override
  Widget build(BuildContext context) {
    return InteractiveSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: pal.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(h.$1, color: pal.primary, size: 18),
          ),
          const SizedBox(height: 10),
          Text(
            h.$2,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            h.$3,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: pal.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
