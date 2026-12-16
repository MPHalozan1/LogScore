//**************************************************************************
// Interactive vector UI mockups ("screenshots") of SK-Evidenca (Desktop)  *
// and ZGS-Sodnik (Android Mobile) plus an interactive Wi-Fi Burst bridge. *
// Supports clickable navigation, live stopwatch, interactive signature    *
// pad, real QR preview, and simulated Burst telemetry synchronization.    *
//**************************************************************************

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../theme/web_theme.dart';

// Available screenshot views inside the SK-Evidenca desktop mockup frame.
enum SkEvidencaView { dashboard, server, prvaPomoc, liveTv }

// Available screenshot views inside the ZGS-Sodnik mobile mockup frame.
enum ZgsSodnikView { home, scoring, signature }

// Simulated Wi-Fi Burst transfer phases shown on the Ecosystem bridge.
enum BurstSimPhase { idle, connecting, sending, confirmed, disconnected }

//**************************************************************************
// Desktop application screenshot frame representing SK-Evidenca with      *
// clickable sidebar tabs, SQLite WAL status, unified QR, /prva-pomoc web  *
// preview, and Live TV projector scoreboard.                              *
//**************************************************************************
class SkEvidencaDesktopMockup extends StatelessWidget {
  final SkEvidencaView view;
  final ValueChanged<SkEvidencaView>? onViewChanged;
  final int syncedBurstCount;
  final String? latestBurstHeadline;

  const SkEvidencaDesktopMockup({
    super.key,
    this.view = SkEvidencaView.dashboard,
    this.onViewChanged,
    this.syncedBurstCount = 0,
    this.latestBurstHeadline,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final isLiveTv = view == SkEvidencaView.liveTv;
    final bodyBg = isLiveTv ? const Color(0xFF0C1411) : pal.canvas;

    return Container(
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.borderStrong, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: pal.isDark ? 0.45 : 0.12),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Window chrome titlebar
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
                          : (view == SkEvidencaView.prvaPomoc
                              ? 'SK-EVIDENCA • /prva-pomoc (SPLETNA FORMA)'
                              : 'SK-EVIDENCA • DRŽAVNO TEKMOVANJE ZGS'),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  Flexible(
                    flex: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4EC38E).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFF4EC38E).withValues(alpha: 0.42),
                        ),
                      ),
                      child: Text(
                        'WAL • :8080',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LogScoreWebTheme.tabular(
                          const TextStyle(
                            color: Color(0xFF74D9A8),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Workspace area with clickable NavigationRail + active view
            SizedBox(
              height: 416,
              child: Row(
                children: [
                  if (!isLiveTv)
                    _DesktopSidebar(
                      activeView: view,
                      onSelect: onViewChanged,
                    ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: switch (view) {
                        SkEvidencaView.dashboard => _SkDashboardView(
                            key: const ValueKey('sk_dash'),
                            syncedBurstCount: syncedBurstCount,
                            latestBurstHeadline: latestBurstHeadline,
                          ),
                        SkEvidencaView.server => _SkServerView(
                            key: const ValueKey('sk_srv'),
                            syncedBurstCount: syncedBurstCount,
                            latestBurstHeadline: latestBurstHeadline,
                          ),
                        SkEvidencaView.prvaPomoc => const _SkPrvaPomocView(
                            key: ValueKey('sk_pp'),
                          ),
                        SkEvidencaView.liveTv => _SkLiveTvView(
                            key: const ValueKey('sk_tv'),
                            syncedBurstCount: syncedBurstCount,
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
        _dot(const Color(0xFFEB6F75)),
        const SizedBox(width: 5),
        _dot(const Color(0xFFF59E0B)),
        const SizedBox(width: 5),
        _dot(const Color(0xFF4EC38E)),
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
  final ValueChanged<SkEvidencaView>? onSelect;

  const _DesktopSidebar({
    required this.activeView,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final items = [
      (Icons.edit_note_rounded, 'Vnos', SkEvidencaView.dashboard),
      (Icons.router_outlined, 'Strežnik', SkEvidencaView.server),
      (Icons.medical_services_outlined, '1. pomoč', SkEvidencaView.prvaPomoc),
      (Icons.tv_rounded, 'Live TV', SkEvidencaView.liveTv),
    ];

    return Container(
      width: 72,
      decoration: BoxDecoration(
        color: pal.surfaceSubtle,
        border: Border(right: BorderSide(color: pal.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        child: Column(
          children: items.map((item) {
            final selected = item.$3 == activeView;
            final interactive = onSelect != null;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: interactive ? () => onSelect!(item.$3) : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: selected
                          ? pal.primary.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? pal.primary.withValues(alpha: 0.35)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          item.$1,
                          size: 18,
                          color: selected ? pal.primary : pal.textSecondary,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w600,
                            color: selected ? pal.primary : pal.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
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
  final int syncedBurstCount;
  final String? latestBurstHeadline;

  const _SkDashboardView({
    super.key,
    required this.syncedBurstCount,
    this.latestBurstHeadline,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final rows = [
      (
        '07',
        'Luka Kovač',
        'ZGS KE Celje',
        syncedBurstCount > 0 ? '138' : '132',
        syncedBurstCount > 0 ? '184' : '168',
        syncedBurstCount > 0 ? '1514' : '1492',
        true,
      ),
      ('03', 'Špela Kovačič', 'ZGS KE Postojna', '128', '172', '1478', false),
      ('12', 'Jan Novak', 'ZGS KE Kranj', '124', '160', '1439', false),
      ('19', 'Matej Vidmar', 'GŠ Postojna', '118', '154', '1395', false),
    ];

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Aktivna lestvica in vnos rezultatov',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: pal.textPrimary,
                    ),
                  ),
                  Text(
                    '18 tekmovalcev • 1. pomoč potrjena • SQLite WAL aktiven',
                    style: TextStyle(fontSize: 10.5, color: pal.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _MiniChip(
                    label: 'Excel (.xlsx)',
                    icon: Icons.table_view_rounded,
                    color: pal.primary,
                  ),
                  _MiniChip(
                    label: 'PDF Zapisniki',
                    icon: Icons.picture_as_pdf_outlined,
                    color: pal.accent,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Standings table
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: LayoutBuilder(
                builder: (ctx, c) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: c.maxWidth),
                    child: SizedBox(
                      width: c.maxWidth < 480 ? 480 : c.maxWidth,
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: pal.surfaceSubtle,
                                border: Border(bottom: BorderSide(color: pal.border)),
                              ),
                              child: Row(
                                children: [
                                  _th('#', 34, pal),
                                  _th('Tekmovalec', 140, pal),
                                  _th('Ekipa', 110, pal),
                                  _th('Let.', 46, pal, alignRight: true),
                                  _th('Komb.', 52, pal, alignRight: true),
                                  _th('Skupaj', 64, pal, alignRight: true),
                                ],
                              ),
                            ),
                            ...rows.map((r) {
                              final highlight = r.$7;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: highlight
                                      ? pal.primary.withValues(alpha: 0.08)
                                      : Colors.transparent,
                                  border: Border(
                                    bottom: BorderSide(
                                      color: pal.border.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    _td(r.$1, 34, pal, bold: true),
                                    _td(r.$2, 140, pal, bold: highlight),
                                    _td(r.$3, 110, pal),
                                    _td(r.$4, 46, pal, alignRight: true),
                                    _td(r.$5, 52, pal, alignRight: true),
                                    _td(
                                      r.$6,
                                      64,
                                      pal,
                                      alignRight: true,
                                      bold: true,
                                      accent: highlight,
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
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Live burst confirmation bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pal.primarySoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.primary.withValues(alpha: 0.30)),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, size: 16, color: pal.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    latestBurstHeadline ??
                        'Wi-Fi Burst (200 OK): #7 Luka Kovač • Kombinirani rez 168 t (client_uuid shranjen)',
                    overflow: TextOverflow.ellipsis,
                    style: LogScoreWebTheme.tabular(
                      TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: pal.textPrimary,
                      ),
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

  Widget _th(String t, double w, LogScorePalette pal, {bool alignRight = false}) =>
      SizedBox(
        width: w,
        child: Text(
          t,
          textAlign: alignRight ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: pal.textSecondary,
          ),
        ),
      );

  Widget _td(
    String t,
    double w,
    LogScorePalette pal, {
    bool alignRight = false,
    bool bold = false,
    bool accent = false,
  }) =>
      SizedBox(
        width: w,
        child: Text(
          t,
          overflow: TextOverflow.ellipsis,
          textAlign: alignRight ? TextAlign.right : TextAlign.left,
          style: LogScoreWebTheme.tabular(
            TextStyle(
              fontSize: 11,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: accent ? pal.primary : pal.textPrimary,
            ),
          ),
        ),
      );
}

class _SkServerView extends StatelessWidget {
  final int syncedBurstCount;
  final String? latestBurstHeadline;

  const _SkServerView({
    super.key,
    required this.syncedBurstCount,
    this.latestBurstHeadline,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    const sampleQr =
        '{"server_url":"http://192.168.137.1:8080","pin":"1234","wifi_ssid":"LogScore-Tekma","ime":"Anton","priimek":"Černe","oe":"ZGS KE Postojna"}';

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
                    border: Border.all(color: pal.border),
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
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: pal.border),
                            ),
                            child: QrImageView(
                              data: sampleQr,
                              version: QrVersions.auto,
                              size: 56,
                              padding: EdgeInsets.zero,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Color(0xFF161B18),
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Color(0xFF161B18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'SSID: LogScore-Tekma\nIP: 192.168.137.1:8080\nSodnik + OE + Podpis',
                              style: LogScoreWebTheme.tabular(
                                TextStyle(
                                  fontSize: 10.5,
                                  color: pal.textSecondary,
                                  height: 1.45,
                                ),
                              ),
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
                          Icon(Icons.shield_outlined, size: 16, color: pal.accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Idempotenca & WAL Motor',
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
                        'PRAGMA journal_mode = WAL & client_uuid nadzor za neomejeno število sodnikov prek ene Wi-Fi točke.',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: pal.textSecondary, height: 1.4),
                      ),
                      const SizedBox(height: 8),
                      _MiniChip(
                        label: syncedBurstCount > 0
                            ? 'Burst paket #$syncedBurstCount prejet'
                            : 'Brez zaklepanja baze',
                        icon: Icons.verified_rounded,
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
                          if (latestBurstHeadline != null)
                            _logLine('ZDAJ', latestBurstHeadline!, pal, true),
                          _logLine('10:42:18', '[Anton Černe] -> #7 Luka Kovač (Komb. rez: 168 t) • 200 OK', pal, latestBurstHeadline == null),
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

  Widget _logLine(String time, String msg, LogScorePalette pal, bool fresh) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(
          children: [
            Text(
              time,
              style: LogScoreWebTheme.tabular(
                TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: fresh ? pal.primary : pal.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: fresh ? FontWeight.w700 : FontWeight.w500,
                  color: pal.textPrimary,
                ),
              ),
            ),
          ],
        ),
      );
}

//**************************************************************************
// Preview of SK-Evidenca's offline browser form hosted at /prva-pomoc.    *
//**************************************************************************
class _SkPrvaPomocView extends StatelessWidget {
  const _SkPrvaPomocView({super.key});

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spletna forma /prva-pomoc (100 % offline)',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: pal.textPrimary,
                      ),
                    ),
                    Text(
                      'Odpre se na kateri koli tablici ali telefonu v lokalnem omrežju brez namestitve.',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: pal.textSecondary),
                    ),
                  ],
                ),
              ),
              _MiniChip(
                label: 'POST /api/prva-pomoc',
                icon: Icons.http_rounded,
                color: pal.primary,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              children: [
                // Form fields column
                Expanded(
                  flex: 6,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: pal.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: pal.border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tekmovalec',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: pal.textSecondary),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: pal.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: pal.border),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.person_search_rounded, size: 15, color: pal.primary),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    '#07 Luka Kovač — ZGS KE Celje',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.textPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          _checkRow('Osebna prva pomoč pri sebi', 'DA', pal, true),
                          const SizedBox(height: 6),
                          _checkRow('Opravljena postaja Prva pomoč', 'OPRAVIL (20 t)', pal, true),
                          const SizedBox(height: 10),
                          Text(
                            'Ocenjevalec: dr. Petra Kos • ZGS / RK • client_uuid zaščiten',
                            style: TextStyle(fontSize: 10, color: pal.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // HTML5 Canvas digital signatures column
                Expanded(
                  flex: 5,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: pal.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: pal.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Digitalni podpis (HTML5 Canvas)',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: pal.textPrimary),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: pal.primary.withValues(alpha: 0.5)),
                            ),
                            child: CustomPaint(
                              painter: _MockSignaturePainter(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: pal.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Shrani v SQLite WAL',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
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

  Widget _checkRow(String label, String badge, LogScorePalette pal, bool ok) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: pal.textPrimary),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: (ok ? pal.success : pal.danger).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: ok ? pal.success : pal.danger,
              ),
            ),
          ),
        ],
      );
}

class _SkLiveTvView extends StatelessWidget {
  final int syncedBurstCount;

  const _SkLiveTvView({super.key, required this.syncedBurstCount});

  @override
  Widget build(BuildContext context) {
    final top1Points = syncedBurstCount > 0 ? '1514' : '1492';
    final standings = [
      ('1.', '#07 Luka Kovač', 'ZGS KE Celje', top1Points),
      ('2.', '#03 Špela Kovačič', 'ZGS KE Postojna', '1478'),
      ('3.', '#12 Jan Novak', 'ZGS KE Kranj', '1439'),
      ('4.', '#19 Matej Vidmar', 'GŠ Postojna', '1395'),
    ];

    return Container(
      color: const Color(0xFF0B120F),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Latest result banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF14271F),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFF4EC38E).withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF4EC38E),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    syncedBurstCount > 0
                        ? 'PRAVKAR BURST SYNC: #7 Luka Kovač • Skupaj $top1Points t'
                        : 'ZADNJI VNOS: #7 Luka Kovač — Kombinirani rez: 168 t (25.40 s)',
                    overflow: TextOverflow.ellipsis,
                    style: LogScoreWebTheme.tabular(
                      const TextStyle(
                        color: Color(0xFFEEF4F1),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const Text(
                  'V ŽIVO',
                  style: TextStyle(
                    color: Color(0xFF74D9A8),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Podium 1-3 cards
          Row(
            children: [
              Expanded(child: _podiumCard('1. MESTO', 'Luka Kovač', top1Points, const Color(0xFFF4C542))),
              const SizedBox(width: 8),
              Expanded(child: _podiumCard('2. MESTO', 'Špela Kovačič', '1478', const Color(0xFFB8C4CE))),
              const SizedBox(width: 8),
              Expanded(child: _podiumCard('3. MESTO', 'Jan Novak', '1439', const Color(0xFFD68D59))),
            ],
          ),
          const SizedBox(height: 12),

          // Live TV list
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF111A16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF21312A)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: standings.map((s) {
                  return Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          s.$1,
                          style: LogScoreWebTheme.tabular(
                            const TextStyle(
                              color: Color(0xFF74D9A8),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${s.$2}  •  ${s.$3}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFE7EFEA), fontSize: 11),
                        ),
                      ),
                      Text(
                        '${s.$4} t',
                        style: LogScoreWebTheme.tabular(
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _podiumCard(String rank, String name, String pts, Color medal) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFF141E1A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: medal.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              rank,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: medal),
            ),
            const SizedBox(height: 3),
            Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$pts točk',
              style: LogScoreWebTheme.tabular(
                TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: medal),
              ),
            ),
          ],
        ),
      );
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
// Interactive smartphone screenshot frame representing ZGS-Sodnik Android   *
// field app with live mini stopwatch, safety penalty toggle, drawable     *
// signature pad, and working Wi-Fi Burst upload trigger.                  *
//**************************************************************************
class ZgsSodnikMobileMockup extends StatelessWidget {
  final ZgsSodnikView view;
  final ValueChanged<ZgsSodnikView>? onViewChanged;
  final VoidCallback? onTriggerBurst;
  final int queuedCount;
  final bool burstBusy;

  const ZgsSodnikMobileMockup({
    super.key,
    this.view = ZgsSodnikView.home,
    this.onViewChanged,
    this.onTriggerBurst,
    this.queuedCount = 2,
    this.burstBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Center(
      child: Container(
        width: 292,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: pal.mockupChrome,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: pal.borderStrong, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: pal.isDark ? 0.50 : 0.16),
              blurRadius: 30,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: Container(
            color: pal.canvas,
            height: 462,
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
                          Icon(
                            burstBusy ? Icons.wifi_tethering_rounded : Icons.wifi_off_rounded,
                            size: 12,
                            color: burstBusy ? pal.signal : pal.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.battery_full_rounded, size: 13, color: pal.textSecondary),
                        ],
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: switch (view) {
                      ZgsSodnikView.home => _ZgsHomeView(
                          key: const ValueKey('zgs_home'),
                          queuedCount: queuedCount,
                          burstBusy: burstBusy,
                          onTapDiscipline: onViewChanged != null
                              ? () => onViewChanged!(ZgsSodnikView.scoring)
                              : null,
                          onTriggerBurst: onTriggerBurst,
                        ),
                      ZgsSodnikView.scoring => _ZgsScoringView(
                          key: const ValueKey('zgs_score'),
                          onProceedSignature: onViewChanged != null
                              ? () => onViewChanged!(ZgsSodnikView.signature)
                              : null,
                        ),
                      ZgsSodnikView.signature => _ZgsSignatureView(
                          key: const ValueKey('zgs_sign'),
                          burstBusy: burstBusy,
                          onTriggerBurst: onTriggerBurst,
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
  final int queuedCount;
  final bool burstBusy;
  final VoidCallback? onTapDiscipline;
  final VoidCallback? onTriggerBurst;

  const _ZgsHomeView({
    super.key,
    required this.queuedCount,
    required this.burstBusy,
    this.onTapDiscipline,
    this.onTriggerBurst,
  });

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
          // Top judge header + clickable burst button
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
                  child: const Icon(Icons.forest_rounded, color: Colors.white, size: 15),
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
                        'ZGS KE Postojna • Vodja',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, color: pal.textSecondary),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: burstBusy ? null : onTriggerBurst,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (queuedCount > 0 ? pal.signal : pal.success).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (queuedCount > 0 ? pal.signal : pal.success).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      burstBusy
                          ? 'Pošiljam …'
                          : (queuedCount > 0 ? 'Pošlji ($queuedCount)' : 'Sinhronizirano'),
                      style: LogScoreWebTheme.tabular(
                        TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: queuedCount > 0 ? pal.signal : pal.success,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // Active competitor card (from single QR sync — no manual pairing!)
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
                  radius: 15,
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
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: pal.textPrimary),
                      ),
                      Text(
                        'ZGS KE Celje • 2 mat. • 1. pomoč OK',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, color: pal.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),

          // 2x3 discipline grid (clickable to jump to scoring)
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
              childAspectRatio: 1.50,
              physics: const NeverScrollableScrollPhysics(),
              children: disciplines.map((d) {
                final done = d.$4;
                return InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: onTapDiscipline,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: pal.surface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: done ? pal.success.withValues(alpha: 0.45) : pal.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              d.$1,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: pal.primary),
                            ),
                            if (done) Icon(Icons.check_circle_rounded, size: 12, color: pal.success),
                          ],
                        ),
                        Text(
                          d.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                        ),
                        Text(
                          d.$3,
                          style: LogScoreWebTheme.tabular(
                            TextStyle(
                              fontSize: 9.5,
                              fontWeight: done ? FontWeight.w800 : FontWeight.w500,
                              color: done ? pal.success : pal.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ZgsScoringView extends StatefulWidget {
  final VoidCallback? onProceedSignature;

  const _ZgsScoringView({super.key, this.onProceedSignature});

  @override
  State<_ZgsScoringView> createState() => _ZgsScoringViewState();
}

class _ZgsScoringViewState extends State<_ZgsScoringView> {
  double _elapsedSec = 25.4;
  bool _running = false;
  bool _safetyPenalty = true;
  Timer? _timer;

  void _toggleTimer() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
    } else {
      setState(() => _running = true);
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!mounted) return;
        setState(() => _elapsedSec += 0.1);
      });
    }
  }

  void _resetTimer() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _elapsedSec = 25.4;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final timeBonus = (140 - (_elapsedSec - 18.0) * 1.6).round().clamp(60, 140);
    final penalty = _safetyPenalty ? 20 : 0;
    final total = timeBonus + 60 - penalty;

    return Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live Score HUD
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: pal.primarySoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.primary.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'II. KOMBINIRANI REZ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: pal.primary),
                      ),
                      Text(
                        'Čas + koti ${penalty > 0 ? "-$penalty kazen" : "brez kazni"}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: pal.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$total t',
                  style: LogScoreWebTheme.tabular(
                    TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: pal.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Interactive Stopwatch card
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: pal.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Column(
              children: [
                Text(
                  'INTERAKTIVNA ŠTOPARICA (KLIKNI)',
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: pal.textSecondary),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_elapsedSec.toStringAsFixed(2)} s',
                  style: LogScoreWebTheme.tabular(
                    TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: pal.textPrimary),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: _toggleTimer,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: _running ? pal.signal : pal.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _running ? 'Ustavi' : 'Zaženi',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _resetTimer,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: pal.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: pal.border),
                        ),
                        child: Text(
                          'Ponastavi',
                          style: TextStyle(
                            color: pal.textPrimary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Measurement tiles + clickable penalty toggle
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _measureRow('Hlod 1 & 2 — Kota reza', '+60 t', pal),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _safetyPenalty = !_safetyPenalty),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Varnostna kazen (tapni)',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: pal.primary),
                            ),
                          ),
                          Text(
                            _safetyPenalty ? '-20 t (DA)' : '0 t (NE)',
                            style: LogScoreWebTheme.tabular(
                              TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: _safetyPenalty ? pal.danger : pal.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.onProceedSignature != null) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: widget.onProceedSignature,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: pal.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: pal.primary.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'Naprej na podpis →',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: pal.primary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _measureRow(String k, String v, LogScorePalette pal) => Row(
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
              TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: pal.success),
            ),
          ),
        ],
      );
}

class _ZgsSignatureView extends StatefulWidget {
  final bool burstBusy;
  final VoidCallback? onTriggerBurst;

  const _ZgsSignatureView({
    super.key,
    required this.burstBusy,
    this.onTriggerBurst,
  });

  @override
  State<_ZgsSignatureView> createState() => _ZgsSignatureViewState();
}

class _ZgsSignatureViewState extends State<_ZgsSignatureView> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _activeStroke;

  void _startStroke(Offset pos) {
    setState(() {
      _activeStroke = [pos];
      _strokes.add(_activeStroke!);
    });
  }

  void _appendStroke(Offset pos) {
    if (_activeStroke == null) return;
    setState(() => _activeStroke!.add(pos));
  }

  void _endStroke() => _activeStroke = null;

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: pal.success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.success.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_rounded, size: 15, color: pal.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Podpis sodnika samodejno priložen',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: pal.success),
                  ),
                ),
                Text(
                  'Spremeni',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: pal.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'PODPIS TEKMOVALCA (PRAZNO PLATNO)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
                ),
              ),
              if (_strokes.isNotEmpty)
                InkWell(
                  onTap: () => setState(() => _strokes.clear()),
                  child: Text(
                    'Počisti',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: pal.danger),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: GestureDetector(
              onPanStart: (d) => _startStroke(d.localPosition),
              onPanUpdate: (d) => _appendStroke(d.localPosition),
              onPanEnd: (_) => _endStroke(),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: pal.primary.withValues(alpha: 0.65), width: 1.5),
                  ),
                  child: CustomPaint(
                    painter: _InteractiveOrSampleSignaturePainter(strokes: _strokes),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _strokes.isEmpty
                              ? 'Narišite podpis z miško ali prstom'
                              : 'Svež vektorski podpis pripravljen',
                          style: const TextStyle(fontSize: 9.5, color: Color(0xFF7A857E)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.burstBusy ? null : widget.onTriggerBurst,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: widget.burstBusy ? pal.signal : pal.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.wifi_tethering_rounded, size: 16, color: Colors.white),
                  const SizedBox(width: 7),
                  Text(
                    widget.burstBusy ? 'WI-FI BURST POTEKA …' : 'POŠLJI ZDAJ (WI-FI BURST)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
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
}

class _InteractiveOrSampleSignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;

  const _InteractiveOrSampleSignaturePainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF161B18)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    if (strokes.isEmpty) {
      // Faint guide baseline when waiting for a fresh signature
      final guide = Paint()
        ..color = const Color(0xFFDDE3DE)
        ..strokeWidth = 1.2;
      canvas.drawLine(
        Offset(16, size.height * 0.68),
        Offset(size.width - 16, size.height * 0.68),
        guide,
      );
      return;
    }

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (int i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _InteractiveOrSampleSignaturePainter oldDelegate) =>
      true;
}

class _MockSignaturePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF161B18)
      ..strokeWidth = 2.5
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
// Animated telemetry bridge connecting SK-Evidenca and ZGS-Sodnik in the *
// side-by-side showcase, reflecting real-time Burst simulation phases.    *
//**************************************************************************
class SyncBridgeConnector extends StatefulWidget {
  final bool horizontal;
  final BurstSimPhase phase;
  final bool qrMode;

  const SyncBridgeConnector({
    super.key,
    this.horizontal = true,
    this.phase = BurstSimPhase.idle,
    this.qrMode = false,
  });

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
      duration: const Duration(milliseconds: 1600),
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
    final (label, sub, tone, icon) = switch (widget.phase) {
      BurstSimPhase.connecting => (
          '1. Poveži na Hotspot',
          'bindProcessToNetwork',
          pal.signal,
          Icons.wifi_find_rounded,
        ),
      BurstSimPhase.sending => (
          '2. POST /api/rezultat',
          'client_uuid -> WAL',
          pal.signal,
          Icons.upload_rounded,
        ),
      BurstSimPhase.confirmed => (
          '3. HTTP 200 OK',
          'Odklop v 0,42 s',
          pal.success,
          Icons.check_circle_rounded,
        ),
      BurstSimPhase.disconnected => (
          'Hotspot prost (8/8)',
          'Telefon spet offline',
          pal.primary,
          Icons.wifi_off_rounded,
        ),
      BurstSimPhase.idle => widget.qrMode
          ? (
              'Enotna QR koda',
              'IP + PIN + Wi-Fi + OE',
              pal.primary,
              Icons.qr_code_2_rounded,
            )
          : (
              'Wi-Fi Burst HTTP',
              '0 % interneta\nclient_uuid',
              pal.primary,
              widget.horizontal ? Icons.sync_alt_rounded : Icons.swap_vert_rounded,
            ),
    };

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final glow = 0.35 + (_ctrl.value * 0.55);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tone.withValues(alpha: glow), width: 1.3),
            boxShadow: [
              BoxShadow(
                color: tone.withValues(alpha: pal.isDark ? 0.16 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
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
                      color: tone,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: tone.withValues(alpha: glow),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: tone,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Icon(icon, size: 20, color: tone),
              const SizedBox(height: 4),
              Text(
                sub,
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
