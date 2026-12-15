//**************************************************************************
// High-craft vector UI mockups ("screenshots") of SK-Evidenca (Desktop)   *
// and ZGS-Sodnik (Android Mobile) plus an animated sync bridge connector. *
// Rendered natively in Flutter so they stay crisp at any DPI and adapt    *
// seamlessly to Light and Dark mode.                                      *
//**************************************************************************

import 'package:flutter/material.dart';

import '../theme/web_theme.dart';

// Available screenshot views inside the SK-Evidenca desktop mockup frame.
enum SkEvidencaView { dashboard, server, liveTv }

// Available screenshot views inside the ZGS-Sodnik mobile mockup frame.
enum ZgsSodnikView { home, scoring, signature }

//**************************************************************************
// Desktop application screenshot frame representing SK-Evidenca with      *
// custom window chrome, navigation rail, and three interactive views.     *
//**************************************************************************
class SkEvidencaDesktopMockup extends StatelessWidget {
  final SkEvidencaView view;

  const SkEvidencaDesktopMockup({
    super.key,
    this.view = SkEvidencaView.dashboard,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final isLiveTv = view == SkEvidencaView.liveTv;
    final bodyBg = isLiveTv ? const Color(0xFF101714) : pal.canvas;

    return Container(
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: pal.isDark ? 0.42 : 0.10),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Window title bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: pal.mockupChrome,
              child: Row(
                children: [
                  const _WindowDots(),
                  const SizedBox(width: 12),
                  Icon(Icons.forest_rounded, color: pal.accent, size: 15),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isLiveTv
                          ? 'SK-EVIDENCA • LIVE TV PROJEKTOR'
                          : 'SK-EVIDENCA • DRŽAVNO TEKMOVANJE ZGS',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF52B788).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFF52B788).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      '192.168.137.1:8080',
                      style: LogScoreWebTheme.tabular(
                        const TextStyle(
                          color: Color(0xFF74C69D),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Workspace area with NavigationRail + active view
            SizedBox(
              height: 405,
              child: Row(
                children: [
                  if (!isLiveTv) _DesktopSidebar(activeView: view),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: switch (view) {
                        SkEvidencaView.dashboard => const _SkDashboardView(
                            key: ValueKey('sk_dash'),
                          ),
                        SkEvidencaView.server => const _SkServerView(
                            key: ValueKey('sk_srv'),
                          ),
                        SkEvidencaView.liveTv => const _SkLiveTvView(
                            key: ValueKey('sk_tv'),
                          ),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WindowDots extends StatelessWidget {
  const _WindowDots();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _dot(const Color(0xFFE56B6F)),
        const SizedBox(width: 5),
        _dot(const Color(0xFFE09F3E)),
        const SizedBox(width: 5),
        _dot(const Color(0xFF52B788)),
      ],
    );
  }

  Widget _dot(Color c) => Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );
}

class _DesktopSidebar extends StatelessWidget {
  final SkEvidencaView activeView;

  const _DesktopSidebar({required this.activeView});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final items = [
      (Icons.edit_note_rounded, 'Vnos', activeView == SkEvidencaView.dashboard),
      (Icons.leaderboard_rounded, 'Lestvica', false),
      (Icons.tv_rounded, 'Live TV', false),
      (Icons.badge_outlined, 'Osebje', false),
      (Icons.router_outlined, 'Strežnik', activeView == SkEvidencaView.server),
    ];

    return Container(
      width: 68,
      decoration: BoxDecoration(
        color: pal.surfaceSubtle,
        border: Border(right: BorderSide(color: pal.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        child: Column(
          children: items.map((item) {
            final selected = item.$3;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3.5, horizontal: 6),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: selected ? pal.primary.withValues(alpha: 0.14) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Icon(
                      item.$1,
                      size: 17,
                      color: selected ? pal.primary : pal.textSecondary,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? pal.primary : pal.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _SkDashboardView extends StatelessWidget {
  const _SkDashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final rows = [
      ('1', 'Žiga Šuštarčič', 'SK Žetalanec', '140', '192', '240', '640', '410', '45', '1667'),
      ('2', 'Črtomir Pečnik', 'KLINCI', '138', '188', '235', '620', '396', '45', '1622'),
      ('3', 'Špela Kovačič', 'ZGS KE Ptuj', '136', '185', '230', '605', '388', '30', '1574'),
      ('7', 'Luka Kovač', 'SK Žetalanec', '132', '168', '224', '590', '374', '45', '1533'),
    ];

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tekmovalci & Rezultati v živo',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: pal.textPrimary,
                      ),
                    ),
                    Text(
                      'Samodejna posodobitev iz ZGS-Sodnik • SQLite WAL',
                      style: TextStyle(fontSize: 10.5, color: pal.textSecondary),
                    ),
                  ],
                ),
              ),
              _MiniChip(label: 'Excel .xlsx', icon: Icons.table_view_rounded, color: pal.primary),
              const SizedBox(width: 6),
              _MiniChip(label: 'PDF karton', icon: Icons.picture_as_pdf_outlined, color: pal.accent),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: pal.surfaceSubtle,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                          border: Border(bottom: BorderSide(color: pal.border)),
                        ),
                        child: Row(
                          children: [
                            _th('ŠT', 28, pal),
                            _th('TEKMOVALEC', 148, pal),
                            _th('OBR', 38, pal),
                            _th('KOMB', 40, pal),
                            _th('PREC', 40, pal),
                            _th('ZASEK', 44, pal),
                            _th('KLEŠČ', 44, pal),
                            _th('BALON', 42, pal),
                            _th('SKUPAJ', 52, pal),
                          ],
                        ),
                      ),
                      ...rows.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final r = entry.value;
                        final highlight = idx == 3;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: highlight
                                ? pal.primary.withValues(alpha: 0.08)
                                : Colors.transparent,
                            border: Border(bottom: BorderSide(color: pal.border.withValues(alpha: 0.6))),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 28,
                                child: Text(
                                  '#${r.$1}',
                                  style: LogScoreWebTheme.tabular(
                                    TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: pal.primary,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 148,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.$2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: pal.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '${r.$3} • 1. pomoč OK',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 9.5, color: pal.success),
                                    ),
                                  ],
                                ),
                              ),
                              _td(r.$4, 38, pal),
                              _td(r.$5, 40, pal, bold: highlight),
                              _td(r.$6, 40, pal),
                              _td(r.$7, 44, pal),
                              _td(r.$8, 44, pal),
                              _td(r.$9, 42, pal),
                              SizedBox(
                                width: 52,
                                child: Text(
                                  r.$10,
                                  textAlign: TextAlign.right,
                                  style: LogScoreWebTheme.tabular(
                                    TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: pal.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pal.primarySoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, size: 15, color: pal.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Zadnji zapisnik: #7 Luka Kovač • Kombinirani rez 168 t (podpisan)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: pal.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _th(String label, double w, LogScorePalette pal) => SizedBox(
        width: w,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: pal.textSecondary,
            letterSpacing: 0.4,
          ),
        ),
      );

  Widget _td(String val, double w, LogScorePalette pal, {bool bold = false}) =>
      SizedBox(
        width: w,
        child: Text(
          val,
          style: LogScoreWebTheme.tabular(
            TextStyle(
              fontSize: 11,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: bold ? pal.primary : pal.textPrimary,
            ),
          ),
        ),
      );
}

class _SkServerView extends StatelessWidget {
  const _SkServerView({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: pal.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: pal.primary.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.wifi_tethering_rounded, size: 16, color: pal.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Hotspot & Enotna QR koda',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'SSID: LogScore-Tekma\nIP: 192.168.137.1:8080 • PIN: 1234',
                        style: LogScoreWebTheme.tabular(
                          TextStyle(fontSize: 10.5, color: pal.textSecondary, height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: pal.border),
                            ),
                            child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF1A1D1B), size: 34),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '1 skeniranje prenese Wi-Fi, PIN, OE in podpis sodnika.',
                              style: TextStyle(fontSize: 10, color: pal.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: pal.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: pal.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.medical_services_outlined, size: 16, color: pal.accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Spletna forma /prva-pomoc',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Brez internetne povezave na kateri koli tablici ali telefonu v lokalnem omrežju.',
                        style: TextStyle(fontSize: 10.5, color: pal.textSecondary, height: 1.4),
                      ),
                      const SizedBox(height: 10),
                      _MiniChip(
                        label: 'Odpri v brskalniku',
                        icon: Icons.open_in_new_rounded,
                        color: pal.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dnevnik sinhronizacije v živo',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _logLine('10:42:18', '[Anton Černe] -> #7 Luka Kovač (Komb. rez: 168 t) • 200 OK', pal, true),
                          _logLine('10:41:52', '[Marko Horvat] -> #3 Špela Kovačič (Zasek: 605 t) • 200 OK', pal, false),
                          _logLine('10:40:09', 'SQLite WAL checkpoint uspešen • brez zaklepa baze', pal, false),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _logLine(String time, String msg, LogScorePalette pal, bool highlight) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          '[$time] $msg',
          overflow: TextOverflow.ellipsis,
          style: LogScoreWebTheme.tabular(
            TextStyle(
              fontSize: 10.5,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
              color: highlight ? pal.primary : pal.textSecondary,
            ),
          ),
        ),
      );
}

class _SkLiveTvView extends StatelessWidget {
  const _SkLiveTvView({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1B3328),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF52B788)),
            ),
            child: const Row(
              children: [
                Icon(Icons.sensors_rounded, color: Color(0xFF74C69D), size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'NOV REZULTAT: #7 Luka Kovač — Kombinirani rez: 168 t (25.40 s)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Expanded(child: _PodiumMini(place: '1.', name: 'Žiga Šuštarčič', pts: '1667 t', gold: true)),
              SizedBox(width: 8),
              Expanded(child: _PodiumMini(place: '2.', name: 'Črtomir Pečnik', pts: '1622 t', gold: false)),
              SizedBox(width: 8),
              Expanded(child: _PodiumMini(place: '3.', name: 'Špela Kovačič', pts: '1574 t', gold: false)),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF161D1A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF2B3832)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SKUPNA LESTVICA V ŽIVO (PROJEKTOR & /live)',
                    style: TextStyle(
                      color: Color(0xFF74C69D),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                  SizedBox(height: 8),
                  _TvRow('1.', '#1 Žiga Šuštarčič (SK Žetalanec)', '1667 t'),
                  _TvRow('2.', '#2 Črtomir Pečnik (KLINCI)', '1622 t'),
                  _TvRow('3.', '#3 Špela Kovačič (ZGS KE Ptuj)', '1574 t'),
                  _TvRow('4.', '#7 Luka Kovač (SK Žetalanec)', '1533 t'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PodiumMini extends StatelessWidget {
  final String place;
  final String name;
  final String pts;
  final bool gold;

  const _PodiumMini({
    required this.place,
    required this.name,
    required this.pts,
    required this.gold,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: const Color(0xFF1A221E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: gold ? const Color(0xFFE09F3E) : const Color(0xFF2B3832),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$place $name',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            pts,
            style: LogScoreWebTheme.tabular(
              const TextStyle(
                color: Color(0xFF74C69D),
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TvRow extends StatelessWidget {
  final String pos;
  final String name;
  final String pts;

  const _TvRow(this.pos, this.name, this.pts);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              pos,
              style: const TextStyle(color: Color(0xFFA7B8AF), fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            pts,
            style: LogScoreWebTheme.tabular(
              const TextStyle(color: Color(0xFF52B788), fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _MiniChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

//**************************************************************************
// Smartphone screenshot frame representing ZGS-Sodnik Android field app   *
// with realistic bezel and three interactive views (Home, Scoring, Sign). *
//**************************************************************************
class ZgsSodnikMobileMockup extends StatelessWidget {
  final ZgsSodnikView view;

  const ZgsSodnikMobileMockup({
    super.key,
    this.view = ZgsSodnikView.home,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Center(
      child: Container(
        width: 288,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: pal.mockupChrome,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: pal.border, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: pal.isDark ? 0.48 : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: Container(
            color: pal.canvas,
            height: 455,
            child: Column(
              children: [
                // Phone status bar & speaker notch
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 7, 14, 6),
                  color: pal.surface,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '10:42',
                        style: LogScoreWebTheme.tabular(
                          TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        width: 44,
                        height: 10,
                        decoration: BoxDecoration(
                          color: pal.mockupChrome,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.signal_cellular_alt_rounded, size: 12, color: pal.textSecondary),
                          const SizedBox(width: 3),
                          Icon(Icons.battery_full_rounded, size: 13, color: pal.textSecondary),
                        ],
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: switch (view) {
                      ZgsSodnikView.home => const _ZgsHomeView(
                          key: ValueKey('zgs_home'),
                        ),
                      ZgsSodnikView.scoring => const _ZgsScoringView(
                          key: ValueKey('zgs_score'),
                        ),
                      ZgsSodnikView.signature => const _ZgsSignatureView(
                          key: ValueKey('zgs_sign'),
                        ),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ZgsHomeView extends StatelessWidget {
  const _ZgsHomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final disciplines = [
      ('I', 'Menjava verige', '132 t', true),
      ('II', 'Kombinirani rez', '168 t', true),
      ('III', 'Precizni rez', 'Brez vnosa', false),
      ('IV', 'Zasek in podžag.', 'Brez vnosa', false),
      ('V', 'Kleščenje', 'Brez vnosa', false),
      ('VI', 'Na balon', 'Brez vnosa', false),
    ];

    return Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top judge header + burst button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: pal.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: pal.primary,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Icon(Icons.forest_rounded, color: Colors.white, size: 14),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Anton Černe',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
                      ),
                      Text(
                        'ZGS OE Maribor',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, color: pal.textSecondary),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: pal.warning.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: pal.warning.withValues(alpha: 0.55)),
                  ),
                  child: Text(
                    'Pošlji zdaj (3)',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: pal.warning,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // Active competitor card
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: pal.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: pal.primary,
                  foregroundColor: Colors.white,
                  child: Text(
                    '7',
                    style: LogScoreWebTheme.tabular(
                      const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Luka Kovač',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
                      ),
                      Text(
                        'SK Žetalanec • Žaga Sk. II (2 matici)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, color: pal.textSecondary),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.swap_vert_rounded, size: 17, color: pal.textSecondary),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // 2x3 discipline grid
          Expanded(
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: disciplines.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.48,
              ),
              itemBuilder: (_, i) {
                final d = disciplines[i];
                final scored = d.$4;
                return Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: pal.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: scored ? pal.primary.withValues(alpha: 0.65) : pal.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        d.$1,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: pal.primary,
                        ),
                      ),
                      Text(
                        d.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: pal.textPrimary,
                        ),
                      ),
                      Text(
                        d.$3,
                        style: LogScoreWebTheme.tabular(
                          TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: scored ? pal.success : pal.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ZgsScoringView extends StatelessWidget {
  const _ZgsScoringView({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live HUD bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: pal.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'II. KOMBINIRANI REZ',
                      style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Sk+ 188  |  Sk- 20',
                      style: LogScoreWebTheme.tabular(
                        const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                Text(
                  '168 t',
                  style: LogScoreWebTheme.tabular(
                    const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // First Aid gate
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: pal.success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.success.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.medical_services_rounded, size: 15, color: pal.success),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Osebna prva pomoč: PRISOTNA',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: pal.success),
                  ),
                ),
                Icon(Icons.check_circle, size: 15, color: pal.success),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // Stopwatch block
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: pal.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Column(
              children: [
                Text(
                  'SODNIŠKA ŠTOPARICA (SREDINA)',
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: pal.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  '25.40 s',
                  style: LogScoreWebTheme.tabular(
                    TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: pal.textPrimary),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '1. štop: 25.30 s   •   2. štop: 25.50 s',
                  style: LogScoreWebTheme.tabular(
                    TextStyle(fontSize: 10, color: pal.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // Measurement tiles
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _measureRow('Hlod 1 — Odstopanje kota', '0,5° (+30 t)', pal),
                  _measureRow('Hlod 2 — Odstopanje kota', '0,5° (+30 t)', pal),
                  _measureRow('Varnostna kazen (Pregl. 1)', '-20 t', pal, warn: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _measureRow(String k, String v, LogScorePalette pal, {bool warn = false}) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              k,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: pal.textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            v,
            style: LogScoreWebTheme.tabular(
              TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: warn ? pal.danger : pal.success,
              ),
            ),
          ),
        ],
      );
}

class _ZgsSignatureView extends StatelessWidget {
  const _ZgsSignatureView({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: pal.success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.success.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_rounded, size: 16, color: pal.success),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Podpis sodnika priložen',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.success),
                  ),
                ),
                Text(
                  'Spremeni',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: pal.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'PODPIS TEKMOVALCA (#7 Luka Kovač)',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.primary.withValues(alpha: 0.65), width: 1.5),
              ),
              child: CustomPaint(
                painter: _MockSignaturePainter(),
                child: const Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Svež podpis za vsakega tekmovalca',
                      style: TextStyle(fontSize: 9.5, color: Color(0xFF7A857E)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: pal.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.wifi_tethering_rounded, size: 16, color: Colors.white),
                SizedBox(width: 7),
                Text(
                  'PODPIŠI IN POŠLJI (BURST)',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MockSignaturePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF1A1D1B)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(size.width * 0.14, size.height * 0.60)
      ..quadraticBezierTo(size.width * 0.28, size.height * 0.22, size.width * 0.40, size.height * 0.56)
      ..quadraticBezierTo(size.width * 0.50, size.height * 0.72, size.width * 0.60, size.height * 0.36)
      ..quadraticBezierTo(size.width * 0.70, size.height * 0.20, size.width * 0.84, size.height * 0.54);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

//**************************************************************************
// Animated visual bridge connecting SK-Evidenca and ZGS-Sodnik in the     *
// side-by-side ecosystem showcase.                                        *
//**************************************************************************
class SyncBridgeConnector extends StatefulWidget {
  final bool horizontal;

  const SyncBridgeConnector({super.key, this.horizontal = true});

  @override
  State<SyncBridgeConnector> createState() => _SyncBridgeConnectorState();
}

class _SyncBridgeConnectorState extends State<SyncBridgeConnector>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final glow = 0.30 + (_ctrl.value * 0.55);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: pal.primary.withValues(alpha: glow)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: pal.success,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: pal.success.withValues(alpha: glow),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'Wi-Fi Burst HTTP/JSON',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: pal.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Icon(
                widget.horizontal
                    ? Icons.sync_alt_rounded
                    : Icons.swap_vert_rounded,
                size: 20,
                color: pal.primary,
              ),
              const SizedBox(height: 4),
              Text(
                '0 % interneta\nclient_uuid',
                textAlign: TextAlign.center,
                style: LogScoreWebTheme.tabular(
                  TextStyle(fontSize: 10.5, color: pal.textSecondary, height: 1.35),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
