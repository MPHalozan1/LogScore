//**************************************************************************
// Entry point and top-level navigation shell for the LogScore Web       *
// presentation & download site. Hosts the sticky navigation bar, Light /  *
// Dark mode switcher, smooth page transitions across all four pages,      *
// mobile drawer, and persistent footer.                                   *
//**************************************************************************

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
// Root MaterialApp managing ThemeMode (Light/Dark) and the active route.  *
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
  final GlobalKey _downloadsKey = GlobalKey();
  final GlobalKey _contactKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    });
  }

  void _navigateTo(LogScorePage page) {
    if (_activePage != page) {
      setState(() => _activePage = page);
    }
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  // Navigates to Home and scrolls directly to the Downloads or Contact anchor.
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
      alignment: 0.06,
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
            body: Column(
              children: [
                // Sticky top navigation bar
                _TopNavBar(
                  activePage: _activePage,
                  isDark: isDark,
                  isDesktopNav: isDesktopNav,
                  onNavigate: _navigateTo,
                  onToggleTheme: _toggleTheme,
                  onOpenDownloads: () => _jumpToHomeSection(_downloadsKey),
                  onOpenMobileMenu: () => _scaffoldKey.currentState?.openEndDrawer(),
                ),

                // Scrollable active page + footer
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) {
                            return FadeTransition(
                              opacity: anim,
                              child: child,
                            );
                          },
                          child: pageContent,
                        ),
                        _WebFooter(
                          activePage: _activePage,
                          onNavigate: _navigateTo,
                          onOpenContact: () => _jumpToHomeSection(_contactKey),
                        ),
                      ],
                    ),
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
  final ValueChanged<LogScorePage> onNavigate;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenMobileMenu;

  const _TopNavBar({
    required this.activePage,
    required this.isDark,
    required this.isDesktopNav,
    required this.onNavigate,
    required this.onToggleTheme,
    required this.onOpenDownloads,
    required this.onOpenMobileMenu,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final brandEmblem = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onNavigate(LogScorePage.welcome),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: pal.primary,
                borderRadius: BorderRadius.circular(10),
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
                      letterSpacing: -0.2,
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

    return Container(
      height: 68,
      decoration: BoxDecoration(
        color: pal.surface.withValues(alpha: 0.96),
        border: Border(bottom: BorderSide(color: pal.border)),
      ),
      child: ContentContainer(
        child: Row(
          children: [
            // Brand emblem (Flexible on narrow viewports so mobile never overflows)
            if (isDesktopNav) brandEmblem else Flexible(child: brandEmblem),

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
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  selected ? pal.primary : pal.textSecondary,
                              backgroundColor: selected
                                  ? pal.primarySoft
                                  : Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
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
                            horizontal: 11,
                            vertical: 9,
                          ),
                        ),
                        onPressed: onOpenDownloads,
                        icon: const Icon(Icons.download_rounded, size: 15),
                        label: const Text('Prenosi', style: TextStyle(fontSize: 12.5)),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'GitHub (@${AppConfig.githubHandle})',
                        onPressed: () => ActionLinkHelper.openUrl(
                          context,
                          AppConfig.sourceRepoUrl,
                        ),
                        icon: Icon(Icons.code_rounded, color: pal.textSecondary),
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
                tooltip: isDark ? 'Preklopi na svetli način' : 'Preklopi na temni način',
                onPressed: onToggleTheme,
                icon: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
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
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: pal.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.forest_rounded, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    AppConfig.appName,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: pal.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 12),
              ...LogScorePage.values.map((page) {
                final selected = page == activePage;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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
                    onTap: () => onSelectPage(page),
                  ),
                );
              }),
              const SizedBox(height: 8),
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
                onTap: () => ActionLinkHelper.openUrl(context, AppConfig.githubUrl),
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
  final VoidCallback onOpenContact;

  const _WebFooter({
    required this.activePage,
    required this.onNavigate,
    required this.onOpenContact,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30),
      decoration: BoxDecoration(
        color: pal.surface,
        border: Border(top: BorderSide(color: pal.border)),
      ),
      child: ContentContainer(
        child: LayoutBuilder(
          builder: (ctx, c) {
            final narrow = c.maxWidth < 740;
            final brand = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '© 2026 ${AppConfig.authorName} (${AppConfig.githubHandle}) • ${AppConfig.appName} ${AppConfig.appVersion}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: pal.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Kontakt: ${AppConfig.contactEmail} • 100 % offline sistem za gozdarska tekmovanja',
                  style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                ),
              ],
            );

            final links = Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                ...LogScorePage.values.map((page) {
                  return TextButton(
                    onPressed: () => onNavigate(page),
                    child: Text(
                      page.navTitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: page == activePage
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: page == activePage
                            ? pal.primary
                            : pal.textSecondary,
                      ),
                    ),
                  );
                }),
                TextButton(
                  onPressed: onOpenContact,
                  child: Text(
                    'Kontakt',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => ActionLinkHelper.openUrl(
                    context,
                    AppConfig.sourceRepoUrl,
                  ),
                  child: Text(
                    'GitHub',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: pal.textSecondary,
                    ),
                  ),
                ),
              ],
            );

            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  brand,
                  const SizedBox(height: 14),
                  links,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: brand),
                const SizedBox(width: 16),
                links,
              ],
            );
          },
        ),
      ),
    );
  }
}
