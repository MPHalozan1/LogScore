//**************************************************************************
// Page 1 (Domov / Welcome Page) for the LogScore Web presentation site.   *
// Features a layered dual-device Hero stage over topographic contours, an *
// equalized Bento architecture section, 3-page navigation hub, QR/Desktop *
// downloads, and author contact cards for Miha Plajnšek (@MPHalozan1).    *
//**************************************************************************

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../theme/web_theme.dart';
import '../widgets/app_mockups.dart';
import '../widgets/common_widgets.dart';
import 'page_routes.dart';

//**************************************************************************
// WelcomePage renders the introductory landing view with smooth anchor    *
// scrolling to the Downloads and Author/Contact sections.                 *
//**************************************************************************
class WelcomePage extends StatelessWidget {
  final ValueChanged<LogScorePage> onNavigate;
  final GlobalKey downloadsSectionKey;
  final GlobalKey contactSectionKey;

  const WelcomePage({
    super.key,
    required this.onNavigate,
    required this.downloadsSectionKey,
    required this.contactSectionKey,
  });

  // Smoothly scrolls the parent viewport to the target section key.
  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      alignment: 0.08,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 980;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Layered Hero Stage over alpine contour backdrop
        TopographicBackdrop(
          dense: true,
          child: Padding(
            padding: EdgeInsets.only(
              top: isWide ? 54 : 28,
              bottom: isWide ? 68 : 42,
            ),
            child: ContentContainer(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 6,
                          child: StaggeredEntrance(
                            child: _HeroCopy(
                              onExploreEcosystem: () =>
                                  onNavigate(LogScorePage.ecosystem),
                              onScrollToDownloads: () =>
                                  _scrollTo(downloadsSectionKey),
                            ),
                          ),
                        ),
                        const SizedBox(width: 40),
                        Expanded(
                          flex: 6,
                          child: StaggeredEntrance(
                            delayMs: 90,
                            child: _HeroDualDeviceStage(
                              onOpenEcosystem: () =>
                                  onNavigate(LogScorePage.ecosystem),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeroCopy(
                          onExploreEcosystem: () =>
                              onNavigate(LogScorePage.ecosystem),
                          onScrollToDownloads: () =>
                              _scrollTo(downloadsSectionKey),
                        ),
                        const SizedBox(height: 30),
                        _HeroDualDeviceStage(
                          onOpenEcosystem: () =>
                              onNavigate(LogScorePage.ecosystem),
                        ),
                      ],
                    ),
            ),
          ),
        ),

        // 2. Navigation Hub: Explore both apps side-by-side or individually
        Container(
          padding: const EdgeInsets.symmetric(vertical: 54),
          decoration: BoxDecoration(
            color: pal.surfaceSubtle,
            border: Border.symmetric(
              horizontal: BorderSide(color: pal.border),
            ),
          ),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'RAZIŠČITE SISTEM LOGSCORE',
                  icon: Icons.explore_outlined,
                ),
                const SizedBox(height: 12),
                Text(
                  'En ekosistem, dve specializirani aplikaciji',
                  style: TextStyle(
                    fontSize: isWide ? 32 : 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Oglejte si interaktiven vzporedni prikaz obeh aplikacij ali spoznajte SK-Evidenco in ZGS-Sodnik vsako posebej.',
                  style: TextStyle(fontSize: 15.5, color: pal.textSecondary),
                ),
                const SizedBox(height: 26),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 600 ? 2 : 1);
                    final cardWidth = (c.maxWidth - (cols - 1) * 18) / cols;
                    final items = [
                      (
                        icon: Icons.hub_outlined,
                        badge: 'SIMULATOR + VZPOREDNO',
                        title: 'SK-Evidenca + ZGS-Sodnik skupaj',
                        desc: 'Preizkusite Wi-Fi Burst prenos v živo med namiznim strežnikom in telefonom ter spoznajte 4-koračni potek.',
                        cta: 'Odpri vzporedni prikaz',
                        page: LogScorePage.ecosystem,
                      ),
                      (
                        icon: Icons.desktop_windows_outlined,
                        badge: 'NAMIZNI STREŽNIK',
                        title: 'SK-Evidenca (Windows / Linux)',
                        desc: 'Centralna SQLite WAL baza, vgrajen HTTP strežnik, spletna forma /prva-pomoc, Live TV in Excel/PDF izvozi.',
                        cta: 'Spoznaj SK-Evidenco',
                        page: LogScorePage.skEvidenca,
                      ),
                      (
                        icon: Icons.smartphone_outlined,
                        badge: 'TERENSKA APLIKACIJA',
                        title: 'ZGS-Sodnik (Android)',
                        desc: 'Enotna QR prijava, kalkulatorji za 6 disciplin, interaktivna štoparica, sveži podpisi in Wi-Fi Burst vrsta.',
                        cta: 'Spoznaj ZGS-Sodnik',
                        page: LogScorePage.zgsSodnik,
                      ),
                    ];

                    if (cols == 3) {
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: items.asMap().entries.map((entry) {
                            final item = entry.value;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: entry.key < 2 ? 18 : 0,
                                ),
                                child: _ExploreHubCard(
                                  pal: pal,
                                  icon: item.icon,
                                  badge: item.badge,
                                  title: item.title,
                                  desc: item.desc,
                                  cta: item.cta,
                                  onTap: () => onNavigate(item.page),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    }

                    return Wrap(
                      spacing: 18,
                      runSpacing: 18,
                      children: items.map((item) {
                        return SizedBox(
                          width: cardWidth,
                          child: _ExploreHubCard(
                            pal: pal,
                            icon: item.icon,
                            badge: item.badge,
                            title: item.title,
                            desc: item.desc,
                            cta: item.cta,
                            onTap: () => onNavigate(item.page),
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

        // 3. Asymmetric Bento Architecture Highlights
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 56),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'ZAKAJ LOGSCORE',
                  icon: Icons.forest_outlined,
                ),
                const SizedBox(height: 12),
                Text(
                  'Zasnovano za realne pogoje v gozdu',
                  style: TextStyle(
                    fontSize: isWide ? 30 : 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: Text(
                    'Na gozdarskih tekmovanjih ni stabilnega mobilnega signala, zato mora celoten sistem delovati zanesljivo na lokalnem omrežju.',
                    style: TextStyle(fontSize: 15.5, height: 1.55, color: pal.textSecondary),
                  ),
                ),
                const SizedBox(height: 26),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final wideBento = c.maxWidth >= 820;
                    final highlightCards = [
                      (
                        Icons.bolt_rounded,
                        'Wi-Fi Burst (> 8 naprav)',
                        'Telefon je med sojenjem odklopljen. Ob oddaji se poveže le za hip, varno pošlje JSON (client_uuid) in takoj sprosti mesto na Hotspotu.',
                      ),
                      (
                        Icons.qr_code_scanner_rounded,
                        'Enotna QR prijava sodnika',
                        'Eno skeniranje prenese IP, PIN, Wi-Fi geslo ter ime, priimek, enoto (OE) in podpis sodnika — brez parjenja posameznih tekmovalcev.',
                      ),
                      (
                        Icons.medical_services_outlined,
                        'Spletna forma /prva-pomoc',
                        'Strežnik gosti odzivno stran brez interneta za pregled Prve pomoči z digitalnim podpisom na kateri koli tablici ali telefonu.',
                      ),
                      (
                        Icons.table_view_rounded,
                        'Live TV, Excel (.xlsx) & PDF',
                        'SQLite WAL z 5-sekundnim busy_timeout preprečuje zaklepanje baze, Live TV in formule Excel pa so takoj ažurne.',
                      ),
                    ];

                    if (!wideBento) {
                      return Column(
                        children: [
                          _BentoAnchorCard(pal: pal),
                          const SizedBox(height: 16),
                          ...highlightCards.map(
                            (p) => Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: _PillarMiniCard(
                                pal: pal,
                                icon: p.$1,
                                title: p.$2,
                                body: p.$3,
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 5,
                            child: _BentoAnchorCard(pal: pal),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            flex: 7,
                            child: Column(
                              children: [
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _PillarMiniCard(
                                          pal: pal,
                                          icon: highlightCards[0].$1,
                                          title: highlightCards[0].$2,
                                          body: highlightCards[0].$3,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: _PillarMiniCard(
                                          pal: pal,
                                          icon: highlightCards[1].$1,
                                          title: highlightCards[1].$2,
                                          body: highlightCards[1].$3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _PillarMiniCard(
                                          pal: pal,
                                          icon: highlightCards[2].$1,
                                          title: highlightCards[2].$2,
                                          body: highlightCards[2].$3,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: _PillarMiniCard(
                                          pal: pal,
                                          icon: highlightCards[3].$1,
                                          title: highlightCards[3].$2,
                                          body: highlightCards[3].$3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // 4. Downloads (QR APK + Desktop)
        Container(
          key: downloadsSectionKey,
          padding: const EdgeInsets.symmetric(vertical: 56),
          decoration: BoxDecoration(
            color: pal.surfaceSubtle,
            border: Border.symmetric(
              horizontal: BorderSide(color: pal.border),
            ),
          ),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'PRENOSI APLIKACIJ',
                  icon: Icons.download_for_offline_outlined,
                ),
                const SizedBox(height: 12),
                Text(
                  'Namestite LogScore za vaše naslednje tekmovanje',
                  style: TextStyle(
                    fontSize: isWide ? 30 : 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Vse namestitvene datoteke so na voljo prek namenskega repozitorija GitHub Releases.',
                  style: TextStyle(fontSize: 15, color: pal.textSecondary),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (ctx, c) {
                    if (c.maxWidth < 900) {
                      return const Column(
                        children: [
                          ApkQrCard(compact: true),
                          SizedBox(height: 18),
                          DesktopDownloadCard(compact: true),
                        ],
                      );
                    }
                    return const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: ApkQrCard(compact: true)),
                        SizedBox(width: 20),
                        Expanded(child: DesktopDownloadCard(compact: true)),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // 5. Author & Contact
        Padding(
          key: contactSectionKey,
          padding: const EdgeInsets.symmetric(vertical: 56),
          child: ContentContainer(
            child: InteractiveSurfaceCard(
              padding: EdgeInsets.all(isWide ? 32 : 22),
              child: LayoutBuilder(
                builder: (ctx, c) {
                  final wideCard = c.maxWidth >= 760;
                  final info = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionBadge(
                        label: 'AVTOR IN KONTAKT',
                        icon: Icons.badge_outlined,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        AppConfig.authorName,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          color: pal.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Avtor sistema LogScore (SK-Evidenca & ZGS-Sodnik). Za vprašanja glede uporabe na gozdarskih tekmovanjih, prilagoditve pravilnika ali tehnično podporo sem dosegljiv prek e-pošte in GitHuba.',
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.6,
                          color: pal.textSecondary,
                        ),
                      ),
                    ],
                  );

                  final actions = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ContactTile(
                        icon: Icons.code_rounded,
                        label: 'GitHub profil',
                        value: '@${AppConfig.githubHandle}',
                        primaryActionLabel: 'Odpri GitHub',
                        onPrimaryTap: () => ActionLinkHelper.openUrl(
                          context,
                          AppConfig.githubUrl,
                        ),
                        onCopyTap: () => ActionLinkHelper.copyWithToast(
                          context,
                          AppConfig.githubUrl,
                          'GitHub povezava je kopirana v odložišče.',
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ContactTile(
                        icon: Icons.mail_outline_rounded,
                        label: 'Elektronska pošta (Gmail)',
                        value: AppConfig.contactEmail,
                        primaryActionLabel: 'Pošlji e-pošto',
                        onPrimaryTap: () => ActionLinkHelper.openUrl(
                          context,
                          'mailto:${AppConfig.contactEmail}?subject=LogScore%20povpraševanje',
                        ),
                        onCopyTap: () => ActionLinkHelper.copyWithToast(
                          context,
                          AppConfig.contactEmail,
                          'E-naslov ${AppConfig.contactEmail} je kopiran.',
                        ),
                      ),
                    ],
                  );

                  if (!wideCard) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        info,
                        const SizedBox(height: 22),
                        actions,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 5, child: info),
                      const SizedBox(width: 28),
                      Expanded(flex: 6, child: actions),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroCopy extends StatelessWidget {
  final VoidCallback onExploreEcosystem;
  final VoidCallback onScrollToDownloads;

  const _HeroCopy({
    required this.onExploreEcosystem,
    required this.onScrollToDownloads,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final headlineSize = width >= 1080 ? 44.0 : (width >= 640 ? 34.0 : 28.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionBadge(
          label: 'EKOSISTEM ZA GOZDARSKA TEKMOVANJA',
          icon: Icons.verified_rounded,
        ),
        const SizedBox(height: 18),
        Text(
          'LogScore — Sodoben offline sistem za vodenje gozdarskih tekmovanj',
          style: TextStyle(
            fontSize: headlineSize,
            fontWeight: FontWeight.w900,
            height: 1.09,
            letterSpacing: -1.1,
            color: pal.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Namizno tajništvo SK-Evidenca in terenska aplikacija ZGS-Sodnik v enem offline omrežju. Z Wi-Fi Burst sinhronizacijo, spletno formo za Prvo pomoč, Live TV zaslonom ter uradnimi Excel in PDF izvozi.',
          style: TextStyle(
            fontSize: 16,
            height: 1.6,
            color: pal.textSecondary,
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: onExploreEcosystem,
              icon: const Icon(Icons.hub_outlined, size: 19),
              label: const Text('Kako deluje sistem'),
            ),
            OutlinedButton.icon(
              onPressed: onScrollToDownloads,
              icon: const Icon(Icons.download_rounded, size: 19),
              label: const Text('Prenesi aplikacijo'),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 18,
          runSpacing: 10,
          children: [
            _HeroStat(icon: Icons.wifi_off_rounded, text: '100 % brez interneta', pal: pal),
            _HeroStat(icon: Icons.bolt_rounded, text: 'Wi-Fi Burst (> 8 naprav)', pal: pal),
            _HeroStat(icon: Icons.person_outline, text: AppConfig.authorName, pal: pal),
          ],
        ),
      ],
    );
  }
}

class _HeroStat extends StatelessWidget {
  final IconData icon;
  final String text;
  final LogScorePalette pal;

  const _HeroStat({
    required this.icon,
    required this.text,
    required this.pal,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: pal.primary),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: pal.textSecondary,
          ),
        ),
      ],
    );
  }
}

//**************************************************************************
// Layered dual-device Hero Stage overlapping desktop SK-Evidenca Live TV  *
// with mobile ZGS-Sodnik mockup and telemetry badge.                      *
//**************************************************************************
class _HeroDualDeviceStage extends StatelessWidget {
  final VoidCallback onOpenEcosystem;

  const _HeroDualDeviceStage({required this.onOpenEcosystem});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return LayoutBuilder(
      builder: (ctx, c) {
        final compact = c.maxWidth < 460;
        if (compact) {
          return InteractiveSurfaceCard(
            onTap: onOpenEcosystem,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    const SectionBadge(
                      label: 'PREDGLED V ŽIVO',
                      icon: Icons.sensors_rounded,
                    ),
                    Text(
                      'Odpri simulator →',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: pal.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const ZgsSodnikMobileMockup(view: ZgsSodnikView.home),
              ],
            ),
          );
        }

        return SizedBox(
          height: 495,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Background Desktop SK-Evidenca preview
              Positioned(
                top: 0,
                left: 60,
                right: 0,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topRight,
                  child: SizedBox(
                    width: 620,
                    child: IgnorePointer(
                      child: SkEvidencaDesktopMockup(
                        view: SkEvidencaView.liveTv,
                      ),
                    ),
                  ),
                ),
              ),

              // Foreground Mobile ZGS-Sodnik overlapping lower-left
              Positioned(
                left: 0,
                bottom: 0,
                child: Transform.scale(
                  scale: 0.78,
                  alignment: Alignment.bottomLeft,
                  child: const ZgsSodnikMobileMockup(view: ZgsSodnikView.home),
                ),
              ),

              // Floating interactive telemetry CTA pill
              Positioned(
                right: 12,
                bottom: 18,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (c.maxWidth - 24).clamp(180.0, 340.0),
                  ),
                  child: InteractiveSurfaceCard(
                    onTap: onOpenEcosystem,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    borderColor: pal.primary.withValues(alpha: 0.45),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: pal.signal,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Preizkusi Wi-Fi Burst simulator',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: pal.textPrimary,
                                ),
                              ),
                              Text(
                                'SK-Evidenca + ZGS-Sodnik v živo →',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: pal.primary,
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
            ],
          ),
        );
      },
    );
  }
}

class _ExploreHubCard extends StatelessWidget {
  final LogScorePalette pal;
  final IconData icon;
  final String badge;
  final String title;
  final String desc;
  final String cta;
  final VoidCallback onTap;

  const _ExploreHubCard({
    required this.pal,
    required this.icon,
    required this.badge,
    required this.title,
    required this.desc,
    required this.cta,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InteractiveSurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: pal.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: pal.primary, size: 22),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: SectionBadge(label: badge)),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: pal.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: pal.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Flexible(
                child: Text(
                  cta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: pal.primary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward_rounded, size: 16, color: pal.primary),
            ],
          ),
        ],
      ),
    );
  }
}

class _BentoAnchorCard extends StatelessWidget {
  final LogScorePalette pal;

  const _BentoAnchorCard({required this.pal});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pal.isDark
              ? [const Color(0xFF152B22), const Color(0xFF0E1814)]
              : [const Color(0xFF1E5B43), const Color(0xFF14402F)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: pal.primary.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  '100 % OFFLINE ARHITEKTURA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Brez mobilnih podatkov, brez oblaka in brez zamud.',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  height: 1.18,
                  letterSpacing: -0.5,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Celotno tekmovanje teče na prenosniku tajništva in lokalnem HotSpotu. Sodniki oddajajo v varnih kratkih intervalih, podatki pa ostanejo zaščiteni v SQLite WAL bazi.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Wrap(
              spacing: 18,
              runSpacing: 12,
              alignment: WrapAlignment.spaceAround,
              children: [
                _metric('6', 'Disciplin'),
                _metric('0 B', 'Interneta'),
                _metric('WAL', 'SQLite motor'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(String val, String label) => Column(
        children: [
          Text(
            val,
            style: LogScoreWebTheme.tabular(
              const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
        ],
      );
}

class _PillarMiniCard extends StatelessWidget {
  final LogScorePalette pal;
  final IconData icon;
  final String title;
  final String body;

  const _PillarMiniCard({
    required this.pal,
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return InteractiveSurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: pal.primarySoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: pal.primary, size: 21),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: pal.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String primaryActionLabel;
  final VoidCallback onPrimaryTap;
  final VoidCallback onCopyTap;

  const _ContactTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.primaryActionLabel,
    required this.onPrimaryTap,
    required this.onCopyTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pal.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.border),
      ),
      child: LayoutBuilder(
        builder: (ctx, c) {
          final narrow = c.maxWidth < 430;
          final identity = Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: pal.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: pal.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: pal.textSecondary,
                      ),
                    ),
                    SelectableText(
                      value,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: pal.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final buttons = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Kopiraj v odložišče',
                onPressed: onCopyTap,
                icon: Icon(Icons.copy_rounded, size: 18, color: pal.textSecondary),
              ),
              const SizedBox(width: 4),
              FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                ),
                onPressed: onPrimaryTap,
                child: Text(primaryActionLabel, style: const TextStyle(fontSize: 13)),
              ),
            ],
          );

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identity,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: buttons),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: identity),
              const SizedBox(width: 8),
              buttons,
            ],
          );
        },
      ),
    );
  }
}
