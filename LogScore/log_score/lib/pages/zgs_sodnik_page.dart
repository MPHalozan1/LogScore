//**************************************************************************
// Page 4 (ZGS-Sodnik) dedicated standalone presentation of the Android    *
// mobile field judging app, 6 official forestry disciplines, Wi-Fi Burst  *
// sync, signature rules, and APK download with scannable QR code.         *
//**************************************************************************

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// ZgsSodnikPage showcases the mobile field app with an interactive phone  *
// screen switcher, 6 discipline cards, and Android APK QR card.           *
//**************************************************************************
class ZgsSodnikPage extends StatefulWidget {
  final ValueChanged<LogScorePage> onNavigate;

  const ZgsSodnikPage({super.key, required this.onNavigate});

  @override
  State<ZgsSodnikPage> createState() => _ZgsSodnikPageState();
}

class _ZgsSodnikPageState extends State<ZgsSodnikPage> {
  ZgsSodnikView _view = ZgsSodnikView.home;

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 940;

    final tabs = [
      (ZgsSodnikView.home, 'Nadzorna plošča', Icons.grid_view_rounded),
      (ZgsSodnikView.scoring, 'Štoparica & Meritve', Icons.timer_outlined),
      (ZgsSodnikView.signature, 'Podpis zapisnika', Icons.draw_outlined),
    ];

    final highlights = [
      (
        Icons.qr_code_scanner_rounded,
        'Enotna QR prijava sodnika',
        'Brez ročnega tipkanja IP-ja, vrat ali parjenja posameznih tekmovalcev. Ena QR koda prenese povezavo, Wi-Fi, OE in podpis sodnika.'
      ),
      (
        Icons.bolt_rounded,
        'Wi-Fi Burst (Poveži -> Pošlji -> Odklopi)',
        'Med ocenjevanjem je telefon odklopljen od dostopne točke. Ob oddaji se poveže le za hip, odda vrsto in sprosti mesto drugim sodnikom.'
      ),
      (
        Icons.draw_outlined,
        'Pametno upravljanje podpisov',
        'Podpis sodnika se shrani enkrat in samodejno priloži vsem zapisnikom, podpis tekmovalca pa je za vsako ocenjevanje vedno svež in prazen.'
      ),
      (
        Icons.wb_sunny_outlined,
        'Berljivo na soncu in v mraku',
        'Visokokontrastni svetli in temni način z velikimi gumbi za rokavice ter tabelaričnimi številkami za zanesljivo terensko delo.'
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
        Padding(
          padding: EdgeInsets.only(top: isWide ? 48 : 28, bottom: 38),
          child: ContentContainer(
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 6,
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
                        flex: 4,
                        child: ZgsSodnikMobileMockup(view: _view),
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
                      ZgsSodnikMobileMockup(view: _view),
                    ],
                  ),
          ),
        ),

        // 6 uradnih disciplin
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
                  label: 'PRAVILNIK ZGS / IALC 2022',
                  icon: Icons.rule_rounded,
                ),
                const SizedBox(height: 12),
                Text(
                  'Vseh 6 uradnih gozdarskih disciplin v žepu',
                  style: TextStyle(
                    fontSize: isWide ? 28 : 22,
                    fontWeight: FontWeight.w800,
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

        // Prenos APK s QR kodo
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 50),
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
  final List<(ZgsSodnikView, String, IconData)> tabs;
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
            fontSize: width >= 940 ? 34 : 26,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.6,
            color: pal.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Zasnovana posebej za sodnike ZGS na deloviščih: vgrajeni kalkulatorji, dvojna štoparica, zaklep štarta brez prve pomoči, digitalni podpisi ter zanesljiva offline vrsta.',
          style: TextStyle(fontSize: 15.5, height: 1.55, color: pal.textSecondary),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: tabs.map((t) {
            final active = activeView == t.$1;
            return ChoiceChip(
              avatar: Icon(t.$3, size: 16, color: active ? Colors.white : pal.primary),
              label: Text(
                t.$2,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : pal.textPrimary,
                ),
              ),
              selected: active,
              selectedColor: pal.primary,
              backgroundColor: pal.surface,
              side: BorderSide(color: active ? pal.primary : pal.border),
              onSelected: (_) => onSelectView(t.$1),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),
        ...highlights.map((h) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InteractiveSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: pal.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(h.$1, color: pal.primary, size: 19),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          h.$2,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: pal.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          h.$3,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: pal.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
