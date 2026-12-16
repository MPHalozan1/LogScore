//**************************************************************************
// Entry point and top-level navigation shell for the LogScore Web       *
// presentation & download site. Features a frosted-glass sticky nav bar   *
// with scroll progress indicator, smooth page transitions, drawer, and    *
// structured multi-column footer.                                         *
//**************************************************************************

import 'dart:ui';

import 'package:flutter/material.dart';

import 'config/app_config.dart';
import 'pages/ecosystem_page.dart';
import 'pages/page_routes.dart';
import 'pages/sk_evidenca_page.dart';
import 'pages/welcome_page.dart';
import 'pages/zgs_sodnik_page.dart';
import 'theme/web_theme.dart';
import 'widgets/common_widgets.dart';

void main() {
  runApp(const LogScoreWebApp());
}

//**************************************************************************
// Root MaterialApp managing ThemeMode (Light/Dark), scroll telemetry, and  *
// the active page route.                                                  *
//**************************************************************************
class LogScoreWebApp extends StatefulWidget {
  const LogScoreWebApp({super.key});

  @override
  State<LogScoreWebApp> createState() => _LogScoreWebAppState();
}

class _LogScoreWebAppState extends State<LogScoreWebApp> {
  ThemeMode _themeMode = ThemeMode.light;
  LogScorePage _activePage = LogScorePage.welcome;

  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey _downloadsKey = GlobalKey();
  final GlobalKey _contactKey = GlobalKey();

  double _scrollProgress = 0.0;
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScrollChanged);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScrollChanged);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final maxExtent = pos.maxScrollExtent;
    final progress =
        maxExtent > 0 ? (pos.pixels / maxExtent).clamp(0.0, 1.0) : 0.0;
    final scrolled = pos.pixels > 8;
    if ((progress - _scrollProgress).abs() > 0.008 || scrolled != _isScrolled) {
      setState(() {
        _scrollProgress = progress;
        _isScrolled = scrolled;
      });
    }
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  void _navigateTo(LogScorePage page) {
    if (_activePage == page) {
      if (_scrollCtrl.hasClients && _scrollCtrl.offset > 0) {
        _scrollCtrl.animateTo(
          0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    setState(() {
      _activePage = page;
      _scrollProgress = 0.0;
      _isScrolled = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(0);
      }
    });
  }

  void _jumpToHomeSection(GlobalKey targetKey) {
    if (_activePage != LogScorePage.welcome) {
      setState(() => _activePage = LogScorePage.welcome);
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureVisible(targetKey));
    } else {
      _ensureVisible(targetKey);
    }
  }

  void _ensureVisible(GlobalKey targetKey) {
    final ctx = targetKey.currentContext;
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
    return MaterialApp(
      title: 'LogScore — Sistem za vodenje gozdarskih tekmovanj',
      debugShowCheckedModeBanner: false,
      theme: LogScoreWebTheme.lightTheme(),
      darkTheme: LogScoreWebTheme.darkTheme(),
      themeMode: _themeMode,
      home: Builder(
        builder: (ctx) {
          final pal = LogScorePalette.of(ctx);
          final isDark = pal.isDark;
          final width = MediaQuery.sizeOf(ctx).width;
          final isDesktopNav = width >= 1080;

          final Widget pageContent = switch (_activePage) {
            LogScorePage.welcome => WelcomePage(
                key: const ValueKey('page_welcome'),
                onNavigate: _navigateTo,
                downloadsSectionKey: _downloadsKey,
                contactSectionKey: _contactKey,
              ),
            LogScorePage.ecosystem => EcosystemPage(
                key: const ValueKey('page_ecosystem'),
                onNavigate: _navigateTo,
              ),
            LogScorePage.skEvidenca => SkEvidencaPage(
                key: const ValueKey('page_sk'),
                onNavigate: _navigateTo,
              ),
            LogScorePage.zgsSodnik => ZgsSodnikPage(
                key: const ValueKey('page_zgs'),
                onNavigate: _navigateTo,
              ),
          };

          return Scaffold(
            key: _scaffoldKey,
            endDrawer: isDesktopNav
                ? null
                : _MobileNavDrawer(
                    activePage: _activePage,
                    isDark: isDark,
                    onSelectPage: (page) {
                      Navigator.pop(ctx);
                      _navigateTo(page);
                    },
                    onToggleTheme: _toggleTheme,
                    onOpenDownloads: () {
                      Navigator.pop(ctx);
                      _jumpToHomeSection(_downloadsKey);
                    },
                  ),
            body: Stack(
              children: [
                // Scrollable page body underneath frosted-glass top navigation
                Positioned.fill(
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.only(top: 70),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) =>
                              FadeTransition(opacity: anim, child: child),
                          child: pageContent,
                        ),
                        _WebFooter(
                          activePage: _activePage,
                          onNavigate: _navigateTo,
                          onOpenDownloads: () => _jumpToHomeSection(_downloadsKey),
                          onOpenContact: () => _jumpToHomeSection(_contactKey),
                        ),
                      ],
                    ),
                  ),
                ),

                // Floating glassmorphic sticky navigation bar + scroll progress
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _TopNavBar(
                    activePage: _activePage,
                    isDark: isDark,
                    isDesktopNav: isDesktopNav,
                    isScrolled: _isScrolled,
                    scrollProgress: _scrollProgress,
                    onNavigate: _navigateTo,
                    onToggleTheme: _toggleTheme,
                    onOpenDownloads: () => _jumpToHomeSection(_downloadsKey),
                    onOpenMobileMenu: () =>
                        _scaffoldKey.currentState?.openEndDrawer(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TopNavBar extends StatelessWidget {
  final LogScorePage activePage;
  final bool isDark;
  final bool isDesktopNav;
  final bool isScrolled;
  final double scrollProgress;
  final ValueChanged<LogScorePage> onNavigate;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenMobileMenu;

  const _TopNavBar({
    required this.activePage,
    required this.isDark,
    required this.isDesktopNav,
    required this.isScrolled,
    required this.scrollProgress,
    required this.onNavigate,
    required this.onToggleTheme,
    required this.onOpenDownloads,
    required this.onOpenMobileMenu,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);

    final brandEmblem = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onNavigate(LogScorePage.welcome),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [pal.primary, pal.accent],
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: pal.primary.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.forest_rounded,
                color: Colors.white,
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppConfig.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                      color: pal.textPrimary,
                    ),
                  ),
                  Text(
                    'Gozdarska tekmovanja',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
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

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 70,
          decoration: BoxDecoration(
            color: (isScrolled ? pal.surface : pal.canvas)
                .withValues(alpha: isDark ? 0.84 : 0.88),
            border: Border(
              bottom: BorderSide(
                color: isScrolled ? pal.borderStrong : pal.border,
              ),
            ),
            boxShadow: isScrolled
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Expanded(
                child: ContentContainer(
                  child: Row(
                    children: [
                      if (isDesktopNav)
                        brandEmblem
                      else
                        Flexible(child: brandEmblem),
                      const SizedBox(width: 8),
                      if (isDesktopNav) ...[
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ...LogScorePage.values.map((page) {
                                  final selected = page == activePage;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 1),
                                    child: TextButton(
                                      key: ValueKey('top_nav_${page.name}'),
                                      style: TextButton.styleFrom(
                                        foregroundColor: selected
                                            ? pal.primary
                                            : pal.textSecondary,
                                        backgroundColor: selected
                                            ? pal.primarySoft
                                            : Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 9,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () => onNavigate(page),
                                      child: Text(
                                        page.navTitle,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                const SizedBox(width: 6),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                  ),
                                  onPressed: onOpenDownloads,
                                  icon: const Icon(Icons.download_rounded, size: 15),
                                  label: const Text(
                                    'Prenosi',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: 'GitHub (@${AppConfig.githubHandle})',
                                  onPressed: () => ActionLinkHelper.openUrl(
                                    context,
                                    AppConfig.sourceRepoUrl,
                                  ),
                                  icon: Icon(
                                    Icons.code_rounded,
                                    color: pal.textSecondary,
                                  ),
                                ),
                                IconButton(
                                  tooltip: isDark
                                      ? 'Preklopi na svetli način'
                                      : 'Preklopi na temni način',
                                  onPressed: onToggleTheme,
                                  icon: Icon(
                                    isDark
                                        ? Icons.light_mode_outlined
                                        : Icons.dark_mode_outlined,
                                    color: pal.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ] else ...[
                        const Spacer(),
                        IconButton(
                          tooltip: isDark
                              ? 'Preklopi na svetli način'
                              : 'Preklopi na temni način',
                          onPressed: onToggleTheme,
                          icon: Icon(
                            isDark
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                            color: pal.textPrimary,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Odpri meni',
                          onPressed: onOpenMobileMenu,
                          icon: Icon(Icons.menu_rounded, color: pal.textPrimary),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Subtle 2px scroll-progress bar
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: scrollProgress,
                  child: Container(
                    height: 2,
                    color: pal.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileNavDrawer extends StatelessWidget {
  final LogScorePage activePage;
  final bool isDark;
  final ValueChanged<LogScorePage> onSelectPage;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenDownloads;

  const _MobileNavDrawer({
    required this.activePage,
    required this.isDark,
    required this.onSelectPage,
    required this.onToggleTheme,
    required this.onOpenDownloads,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Drawer(
      backgroundColor: pal.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [pal.primary, pal.accent],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.forest_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppConfig.appName,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: pal.textPrimary,
                          ),
                        ),
                        Text(
                          '${AppConfig.appVersion} • Offline ekosistem',
                          style: TextStyle(fontSize: 11.5, color: pal.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Zapri meni',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: pal.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              ...LogScorePage.values.map((page) {
                final selected = page == activePage;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: selected
                            ? pal.primary.withValues(alpha: 0.35)
                            : Colors.transparent,
                      ),
                    ),
                    selected: selected,
                    selectedTileColor: pal.primarySoft,
                    leading: Icon(
                      page.navIcon,
                      color: selected ? pal.primary : pal.textSecondary,
                    ),
                    title: Text(
                      page.navTitle,
                      style: TextStyle(
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected ? pal.primary : pal.textPrimary,
                      ),
                    ),
                    trailing: selected
                        ? Icon(Icons.arrow_forward_ios_rounded, size: 13, color: pal.primary)
                        : null,
                    onTap: () => onSelectPage(page),
                  ),
                );
              }),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: onOpenDownloads,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Prenosi aplikacij'),
              ),
              const Spacer(),
              const Divider(),
              ListTile(
                leading: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  color: pal.textPrimary,
                ),
                title: Text(
                  isDark ? 'Svetli način' : 'Temni način',
                  style: TextStyle(color: pal.textPrimary, fontWeight: FontWeight.w600),
                ),
                onTap: onToggleTheme,
              ),
              ListTile(
                leading: Icon(Icons.code_rounded, color: pal.textSecondary),
                title: Text(
                  'GitHub (@${AppConfig.githubHandle})',
                  style: TextStyle(color: pal.textSecondary, fontWeight: FontWeight.w600),
                ),
                onTap: () => ActionLinkHelper.openUrl(context, AppConfig.sourceRepoUrl),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Text(
                  'Avtor: ${AppConfig.authorName}',
                  style: TextStyle(fontSize: 11.5, color: pal.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebFooter extends StatelessWidget {
  final LogScorePage activePage;
  final ValueChanged<LogScorePage> onNavigate;
  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenContact;

  const _WebFooter({
    required this.activePage,
    required this.onNavigate,
    required this.onOpenDownloads,
    required this.onOpenContact,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      decoration: BoxDecoration(
        color: pal.surface,
        border: Border(top: BorderSide(color: pal.border)),
      ),
      child: ContentContainer(
        child: LayoutBuilder(
          builder: (ctx, c) {
            final narrow = c.maxWidth < 780;

            final brandCol = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: pal.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.forest_rounded, color: Colors.white, size: 15),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      '${AppConfig.appName} ${AppConfig.appVersion}',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: pal.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Text(
                    '100 % offline platforma za vodenje gozdarskih tekmovanj po pravilniku ZGS / IALC 2022. Razvito za zanesljivo delo v gozdu in tajništvu.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: pal.textSecondary),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '© 2026 ${AppConfig.authorName} (@${AppConfig.githubHandle})',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: pal.textPrimary,
                  ),
                ),
              ],
            );

            final navCol = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NAVIGACIJA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                ...LogScorePage.values.map(
                  (page) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: InkWell(
                      onTap: () => onNavigate(page),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          page.navTitle,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: page == activePage
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: page == activePage
                                ? pal.primary
                                : pal.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );

            final contactCol = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PRENOSI & KONTAKT',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: pal.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                _footerLink('Prenosi (APK & Desktop)', onOpenDownloads, pal),
                _footerLink('Avtor & kontakt', onOpenContact, pal),
                _footerLink(
                  AppConfig.contactEmail,
                  () => ActionLinkHelper.openUrl(
                    context,
                    'mailto:${AppConfig.contactEmail}?subject=LogScore',
                  ),
                  pal,
                ),
                _footerLink(
                  'GitHub (@${AppConfig.githubHandle})',
                  () => ActionLinkHelper.openUrl(context, AppConfig.sourceRepoUrl),
                  pal,
                ),
              ],
            );

            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  brandCol,
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 36,
                    runSpacing: 20,
                    children: [navCol, contactCol],
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: brandCol),
                const SizedBox(width: 24),
                Expanded(flex: 3, child: navCol),
                const SizedBox(width: 24),
                Expanded(flex: 4, child: contactCol),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _footerLink(String label, VoidCallback onTap, LogScorePalette pal) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: pal.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
