//**************************************************************************
// Page 3 (SK-Evidenca) dedicated standalone presentation of the Windows & *
// Linux desktop secretariat app, SQLite WAL server, /prva-pomoc web form, *
// Live TV projector, and official Excel/PDF exports.                      *
//**************************************************************************

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// SkEvidencaPage showcases SK-Evidenca with a synchronized segmented tab  *
// bar, clickable sidebar inside the desktop mockup, and downloads.        *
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
      (
        value: SkEvidencaView.dashboard,
        label: 'Vnos & Lestvica',
        icon: Icons.table_chart_outlined,
      ),
      (
        value: SkEvidencaView.server,
        label: 'Strežnik & Enotna QR',
        icon: Icons.router_outlined,
      ),
      (
        value: SkEvidencaView.prvaPomoc,
        label: 'Forma /prva-pomoc',
        icon: Icons.medical_services_outlined,
      ),
      (
        value: SkEvidencaView.liveTv,
        label: 'Live TV projektor',
        icon: Icons.tv_rounded,
      ),
    ];

    final features = [
      (
        Icons.storage_rounded,
        'SQLite WAL centralna baza',
        'PRAGMA journal_mode = WAL in busy_timeout = 5000 zagotavljata sočasno pisanje Burst oddaj in branje Live TV brez zaklepanja baze.',
      ),
      (
        Icons.qr_code_2_rounded,
        'Enotna QR koda & Idempotenca',
        'Ena QR koda vsebuje URL, PIN, Wi-Fi dostop ter profil sodnika (Ime, Priimek, OE, podpis). Podvojeni client_uuid varno vrne 200 OK.',
      ),
      (
        Icons.medical_services_outlined,
        'Offline spletna forma /prva-pomoc',
        'Strežnik gosti odzivno HTML/JS formo za postajo Prve pomoči z digitalnim podpisom na zaslonu na kateri koli tablici ali telefonu.',
      ),
      (
        Icons.assignment_ind_outlined,
        '3-stopenjska prijava & 20 točk žage',
        'Preverjanje identitete, soglasje zastopnika za mladoletne, podpis izjave o odgovornosti ter tehnični pregled motorne žage.',
      ),
      (
        Icons.table_view_rounded,
        'Večzavihekni Excel (.xlsx) izvoz',
        'Ustvari do 10 zavihkov z aktivnimi formulami =SUM(...), ločeno domačo/gostujočo lestvico, ekipnim seštevkom in zavihek Prva pomoč.',
      ),
      (
        Icons.picture_as_pdf_outlined,
        'PDF zapisniki & Ločeno TV okno',
        'Uradni PDF zapisniki I–VI z vdelanimi vektorskimi podpisi, osebni kartoni ter ločeno okno --live-tv za projektor.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TopographicBackdrop(
          child: Padding(
            padding: EdgeInsets.only(top: isWide ? 46 : 26, bottom: 34),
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
                      'Namizni strežnik na prenosniku tekmovalnega tajništva. Kliknite zavihke spodaj ali stransko vrstico znotraj zaslona za predogled posameznih modulov.',
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.6,
                        color: pal.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  EditorialSegmentedControl<SkEvidencaView>(
                    items: tabs,
                    selectedValue: _view,
                    onChanged: (v) => setState(() => _view = v),
                  ),
                  const SizedBox(height: 18),
                  SkEvidencaDesktopMockup(
                    view: _view,
                    onViewChanged: (v) => setState(() => _view = v),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Zmogljivosti SK-Evidence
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
                Text(
                  'Ključne zmogljivosti SK-Evidence',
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
          padding: const EdgeInsets.symmetric(vertical: 54),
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
