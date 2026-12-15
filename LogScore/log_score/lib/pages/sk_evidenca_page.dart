//**************************************************************************
// Page 3 (SK-Evidenca) dedicated standalone presentation of the Windows & *
// Linux desktop secretariat app, local HTTP/Hotspot host, Live TV, web    *
// First Aid form, and official Excel/PDF exports.                         *
//**************************************************************************

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// SkEvidencaPage showcases SK-Evidenca with an interactive desktop frame  *
// switcher, module breakdown, and desktop package downloads.              *
//**************************************************************************
class SkEvidencaPage extends StatefulWidget {
  final ValueChanged<LogScorePage> onNavigate;

  const SkEvidencaPage({super.key, required this.onNavigate});

  @override
  State<SkEvidencaPage> createState() => _SkEvidencaPageState();
}

class _SkEvidencaPageState extends State<SkEvidencaPage> {
  SkEvidencaView _view = SkEvidencaView.dashboard;

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 940;

    final tabs = [
      (SkEvidencaView.dashboard, 'Vnos & Lestvica', Icons.table_chart_outlined),
      (SkEvidencaView.server, 'Strežnik, QR & Prva pomoč', Icons.router_outlined),
      (SkEvidencaView.liveTv, 'Live TV projektor', Icons.tv_rounded),
    ];

    final features = [
      (
        Icons.storage_rounded,
        'SQLite WAL centralna baza',
        'Vzporedno branje in pisanje (WAL + busy_timeout) preprečuje zaklepanje baze ob hkratnih oddajah sodnikov in osveževanju Live TV.'
      ),
      (
        Icons.wifi_tethering_rounded,
        'Hotspot & Lokalni HTTP strežnik',
        'Z enim klikom zažene Wi-Fi dostopno točko na prenosniku, uredi pravilo požarnega zidu in pripravi enotno QR kodo za vse sodnike.'
      ),
      (
        Icons.assignment_ind_outlined,
        '3-stopenjska prijava & 20 točk žage',
        'Preverjanje identitete, soglasje zastopnika za mladoletne, digitalni podpis izjave o odgovornosti in 20-točkovni pregled motorne žage.'
      ),
      (
        Icons.medical_services_outlined,
        'Spletna forma za Prvo pomoč',
        'Lokalna odzivna stran /prva-pomoc na katerem koli brskalniku ali tablici z digitalnim podpisom in takojšnjo potrditvijo pogoja za štart.'
      ),
      (
        Icons.table_view_rounded,
        'Večzavihekni Excel (.xlsx) izvoz',
        'Ustvari do 10 zavihkov z aktivnimi formulami =SUM(...), ločeno domačo/gostujočo konkurenco, ekipnimi točkami in slovenskimi šumniki.'
      ),
      (
        Icons.picture_as_pdf_outlined,
        'PDF zapisniki & Ločeno TV okno',
        'Uradni PDF zapisniki I–VI z vdelanimi podpisi, osebni kartoni ter samostojen proces --live-tv za projektor na drugem zaslonu.'
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(top: isWide ? 48 : 28, bottom: 32),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'NAMIZNI STREŽNIK • WINDOWS & LINUX',
                  icon: Icons.desktop_windows_outlined,
                ),
                const SizedBox(height: 12),
                Text(
                  'SK-Evidenca — Centralno tajništvo tekmovanja',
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
                    'SK-Evidenca teče na prenosniku tekmovalnega tajništva. Združuje prijave tekmovalcev, lokalni HTTP API za telefone sodnikov, Live TV prikazovalnik ter takojšnje izvoze uradnih rezultatov.',
                    style: TextStyle(fontSize: 15.5, height: 1.55, color: pal.textSecondary),
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: tabs.map((t) {
                    final active = _view == t.$1;
                    return ChoiceChip(
                      avatar: Icon(t.$3, size: 17, color: active ? Colors.white : pal.primary),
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
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      onSelected: (_) => setState(() => _view = t.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                SkEvidencaDesktopMockup(view: _view),
              ],
            ),
          ),
        ),

        // Zmogljivosti SK-Evidence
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
                Text(
                  'Ključne zmogljivosti SK-Evidence',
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
                    final w = (c.maxWidth - (cols - 1) * 18) / cols;
                    return Wrap(
                      spacing: 18,
                      runSpacing: 18,
                      children: features.map((f) {
                        return SizedBox(
                          width: w,
                          child: InteractiveSurfaceCard(
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: pal.primarySoft,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(f.$1, color: pal.primary, size: 22),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  f.$2,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: pal.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  f.$3,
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
              ],
            ),
          ),
        ),

        // Prenos namizne aplikacije + prehod na ZGS-Sodnik
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 50),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const DesktopDownloadCard(),
                const SizedBox(height: 22),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => widget.onNavigate(LogScorePage.zgsSodnik),
                    icon: const Icon(Icons.smartphone_outlined, size: 18),
                    label: const Text('Nadaljuj na predstavitev ZGS-Sodnik →'),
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
