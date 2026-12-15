//**************************************************************************
// Page 1 (Domov / Welcome Page) for the LogScore Web presentation site.   *
// Presents the LogScore ecosystem overview, quick links to the other      *
// three pages, APK/Desktop downloads with QR code, and author contact.    *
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
      alignment: 0.06,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 940;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Hero sekcija
        Padding(
          padding: EdgeInsets.only(top: isWide ? 56 : 32, bottom: isWide ? 60 : 40),
          child: ContentContainer(
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 6,
                        child: _HeroCopy(
                          onExploreEcosystem: () => onNavigate(LogScorePage.ecosystem),
                          onScrollToDownloads: () => _scrollTo(downloadsSectionKey),
                        ),
                      ),
                      const SizedBox(width: 42),
                      Expanded(
                        flex: 5,
                        child: _HeroEcosystemPreview(
                          onOpenEcosystem: () => onNavigate(LogScorePage.ecosystem),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HeroCopy(
                        onExploreEcosystem: () => onNavigate(LogScorePage.ecosystem),
                        onScrollToDownloads: () => _scrollTo(downloadsSectionKey),
                      ),
                      const SizedBox(height: 30),
                      _HeroEcosystemPreview(
                        onOpenEcosystem: () => onNavigate(LogScorePage.ecosystem),
                      ),
                    ],
                  ),
          ),
        ),

        // 2. Hitra navigacija na predstavitvene strani sistema
        Container(
          padding: const EdgeInsets.symmetric(vertical: 48),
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
                    fontSize: isWide ? 30 : 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Oglejte si, kako SK-Evidenca in ZGS-Sodnik sodelujeta na terenu ali spoznajte vsako aplikacijo posebej.',
                  style: TextStyle(fontSize: 15, color: pal.textSecondary),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 600 ? 2 : 1);
                    final cardWidth = (c.maxWidth - (cols - 1) * 18) / cols;
                    final items = [
                      (
                        icon: Icons.hub_outlined,
                        badge: 'VZPOREDNI PRIKAZ',
                        title: 'SK-Evidenca + ZGS-Sodnik skupaj',
                        desc: 'Vzporedni zasloni obeh aplikacij in pojasnilo celotnega poteka od QR prijave do Live TV lestvice.',
                        cta: 'Oglej si delovanje skupaj',
                        page: LogScorePage.ecosystem,
                      ),
                      (
                        icon: Icons.desktop_windows_outlined,
                        badge: 'NAMIZNI STREŽNIK',
                        title: 'SK-Evidenca (Windows / Linux)',
                        desc: 'Centralna baza tekmovanja, vgrajeni lokalni HTTP strežnik, spletna forma Prva pomoč in izvozi Excel/PDF.',
                        cta: 'Spoznaj SK-Evidenco',
                        page: LogScorePage.skEvidenca,
                      ),
                      (
                        icon: Icons.smartphone_outlined,
                        badge: 'TERENSKA APLIKACIJA',
                        title: 'ZGS-Sodnik (Android)',
                        desc: 'Sodniški kalkulator za vseh 6 gozdarskih disciplin, dvojna štoparica, digitalni podpisi in Wi-Fi Burst sinhronizacija.',
                        cta: 'Spoznaj ZGS-Sodnik',
                        page: LogScorePage.zgsSodnik,
                      ),
                    ];

                    return Wrap(
                      spacing: 18,
                      runSpacing: 18,
                      children: items.map((item) {
                        return SizedBox(
                          width: cardWidth,
                          child: InteractiveSurfaceCard(
                            onTap: () => onNavigate(item.page),
                            child: Column(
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
                                      child: Icon(item.icon, color: pal.primary, size: 22),
                                    ),
                                    SectionBadge(label: item.badge),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  item.title,
                                  style: TextStyle(
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w800,
                                    color: pal.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  item.desc,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.5,
                                    color: pal.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item.cta,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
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

        // 3. O rešitvi LogScore
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 54),
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionBadge(
                  label: 'O REŠITVI LOGSCORE',
                  icon: Icons.forest_outlined,
                ),
                const SizedBox(height: 12),
                Text(
                  'Zanesljivo sojenje v gozdu — popolnoma brez interneta',
                  style: TextStyle(
                    fontSize: isWide ? 30 : 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: Text(
                    'Gozdarska tekmovanja potekajo na oddaljenih lokacijah brez zanesljivega mobilnega signala. LogScore zato nadomešča papirnate zapisnike in ročno prepisovanje z lokalnim sistemom, ki deluje neposredno prek lastne Wi-Fi dostopne točke prenosnika.',
                    style: TextStyle(fontSize: 15, height: 1.6, color: pal.textSecondary),
                  ),
                ),
                const SizedBox(height: 26),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 820 ? 3 : 1;
                    final w = (c.maxWidth - (cols - 1) * 18) / cols;
                    final pillars = [
                      (
                        Icons.wifi_off_rounded,
                        '100 % Offline delovanje',
                        'Brez zunanjih strežnikov, naročnin ali mobilnih podatkov. Vsi zapisi se najprej shranijo lokalno na napravi.'
                      ),
                      (
                        Icons.bolt_rounded,
                        'Wi-Fi Burst sinhronizacija',
                        'Sodniki se povežejo le za trenutek pošiljanja (Poveži -> Pošlji -> Odklopi), zato lahko tekmuje neomejeno število naprav.'
                      ),
                      (
                        Icons.verified_outlined,
                        'Pravilnik ZGS / IALC 2022',
                        'Vgrajeni izračuni za vseh 6 disciplin (Državni in Lokalni profil), varnostne kazni Preglednice 1 ter uradni Excel/PDF izvozi.'
                      ),
                    ];
                    return Wrap(
                      spacing: 18,
                      runSpacing: 18,
                      children: pillars.map((p) {
                        return SizedBox(
                          width: w,
                          child: InteractiveSurfaceCard(
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(p.$1, color: pal.primary, size: 26),
                                const SizedBox(height: 12),
                                Text(
                                  p.$2,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    color: pal.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  p.$3,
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

        // 4. Prenosi aplikacij
        Container(
          key: downloadsSectionKey,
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
                  label: 'PRENOSI',
                  icon: Icons.download_rounded,
                ),
                const SizedBox(height: 12),
                Text(
                  'Namestite LogScore na računalnik in telefone',
                  style: TextStyle(
                    fontSize: isWide ? 30 : 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Skenirajte QR kodo s telefonom za neposreden prenos aplikacije ZGS-Sodnik ali prenesite namizni strežnik SK-Evidenca.',
                  style: TextStyle(fontSize: 15, color: pal.textSecondary),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (ctx, c) {
                    if (c.maxWidth < 860) {
                      return const Column(
                        children: [
                          ApkQrCard(),
                          SizedBox(height: 18),
                          DesktopDownloadCard(),
                        ],
                      );
                    }
                    return const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: ApkQrCard()),
                        SizedBox(width: 18),
                        Expanded(child: DesktopDownloadCard()),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // 5. Avtor in kontakt
        Padding(
          key: contactSectionKey,
          padding: const EdgeInsets.symmetric(vertical: 58),
          child: ContentContainer(
            child: InteractiveSurfaceCard(
              padding: EdgeInsets.all(isWide ? 34 : 22),
              child: LayoutBuilder(
                builder: (ctx, c) {
                  final wideCard = c.maxWidth >= 740;
                  final infoBlock = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionBadge(
                        label: 'AVTOR IN KONTAKT',
                        icon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        AppConfig.authorName,
                        style: TextStyle(
                          fontSize: isWide ? 28 : 23,
                          fontWeight: FontWeight.w900,
                          color: pal.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Avtor in razvijalec sistema LogScore (SK-Evidenca & ZGS-Sodnik). Za vprašanja, predloge ali podporo na tekmovanjih me kontaktirajte preko e-pošte ali GitHuba.',
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.55,
                          color: pal.textSecondary,
                        ),
                      ),
                    ],
                  );

                  final contactActions = Column(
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
                          'Povezava GitHub (${AppConfig.githubUrl}) skopirana.',
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ContactTile(
                        icon: Icons.mail_outline_rounded,
                        label: 'Gmail kontakt',
                        value: AppConfig.contactEmail,
                        primaryActionLabel: 'Piši na Gmail',
                        onPrimaryTap: () => ActionLinkHelper.openUrl(
                          context,
                          'mailto:${AppConfig.contactEmail}?subject=LogScore%20-%20Vpra%C5%A1anje',
                        ),
                        onCopyTap: () => ActionLinkHelper.copyWithToast(
                          context,
                          AppConfig.contactEmail,
                          'E-naslov ${AppConfig.contactEmail} skopiran v odložišče.',
                        ),
                      ),
                    ],
                  );

                  if (!wideCard) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        infoBlock,
                        const SizedBox(height: 22),
                        contactActions,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 5, child: infoBlock),
                      const SizedBox(width: 32),
                      Expanded(flex: 6, child: contactActions),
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
    final headlineSize = width >= 1024 ? 46.0 : (width >= 640 ? 36.0 : 30.0);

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
            height: 1.12,
            letterSpacing: -0.9,
            color: pal.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Celovita rešitev, ki povezuje namizni strežnik SK-Evidenca in mobilno sodniško aplikacijo ZGS-Sodnik. Brez interneta, s takojšnjim Live TV prikazom ter uradnimi Excel in PDF izvozi.',
          style: TextStyle(
            fontSize: 16,
            height: 1.55,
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
          spacing: 16,
          runSpacing: 8,
          children: [
            _HeroStat(icon: Icons.wifi_off_rounded, text: '100 % brez interneta', pal: pal),
            _HeroStat(icon: Icons.rule_rounded, text: '6 disciplin ZGS / IALC', pal: pal),
            _HeroStat(icon: Icons.person_outline, text: 'Avtor: ${AppConfig.authorName}', pal: pal),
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
            fontWeight: FontWeight.w600,
            color: pal.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _HeroEcosystemPreview extends StatelessWidget {
  final VoidCallback onOpenEcosystem;

  const _HeroEcosystemPreview({required this.onOpenEcosystem});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return InteractiveSurfaceCard(
      onTap: onOpenEcosystem,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              const SectionBadge(label: 'ARHITEKTURA V ŽIVO', icon: Icons.sensors_rounded),
              Text(
                'Odpri vzporedni pogled →',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: pal.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const ZgsSodnikMobileMockup(view: ZgsSodnikView.home),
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
