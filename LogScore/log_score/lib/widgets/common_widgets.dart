//**************************************************************************
// Shared UI primitives, editorial segmented tabs, staggered reveal wrapper*
// and scannable QR / desktop download cards for LogScore Web.             *
//**************************************************************************

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../theme/web_theme.dart';

//**************************************************************************
// Utility helpers for opening external links and copying text with a      *
// Slovenian confirmation toast.                                           *
//**************************************************************************
class ActionLinkHelper {
  ActionLinkHelper._();

  // Launches an external URL in a new browser tab or external app.
  static Future<void> openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Povezave ni bilo mogoče odpreti: $rawUrl'),
        ),
      );
    }
  }

  // Copies [value] to the system clipboard and displays a confirmation toast.
  static Future<void> copyWithToast(
    BuildContext context,
    String value,
    String toastMessage,
  ) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    final pal = LogScorePalette.of(context);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                toastMessage,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: pal.primary,
        duration: const Duration(seconds: 3),
      ),
    );
  }
}

// Centered responsive container constraining content to max 1180 px width.
class ContentContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const ContentContainer({
    super.key,
    required this.child,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPad = width < 640 ? 18.0 : (width < 1024 ? 28.0 : 36.0);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: padding ?? EdgeInsets.symmetric(horizontal: horizontalPad),
          child: child,
        ),
      ),
    );
  }
}

// Minimalist pill badge used above section headings and feature blocks.
class SectionBadge extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? color;

  const SectionBadge({
    super.key,
    required this.label,
    this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final tone = color ?? pal.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: pal.isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: tone),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.45,
                color: tone,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

//**************************************************************************
// One-shot staggered entrance reveal animation. Finishes deterministically *
// so widget tests and reduced-motion views settle cleanly.                *
//**************************************************************************
class StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int delayMs;

  const StaggeredEntrance({
    super.key,
    required this.child,
    this.delayMs = 0,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.035),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

    if (widget.delayMs == 0) {
      _ctrl.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

//**************************************************************************
// Sleek editorial segmented tab bar replacing generic Material ChoiceChips*
// across scenario, SK-Evidenca, and ZGS-Sodnik interactive showcases.     *
//**************************************************************************
class EditorialSegmentedControl<T> extends StatelessWidget {
  final List<({T value, String label, IconData icon})> items;
  final T selectedValue;
  final ValueChanged<T> onChanged;

  const EditorialSegmentedControl({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: pal.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.border),
      ),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: items.map((item) {
          final active = item.value == selectedValue;
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onChanged(item.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: active ? pal.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: active ? pal.primary.withValues(alpha: 0.45) : Colors.transparent,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: pal.isDark ? 0.28 : 0.06),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: 16.5,
                      color: active ? pal.primary : pal.textSecondary,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                          color: active ? pal.textPrimary : pal.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

//**************************************************************************
// Tactile surface card distinguishing clickable interactive cards (hover   *
// lift + accent border) from calm static information surfaces.            *
//**************************************************************************
class InteractiveSurfaceCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final double borderRadius;

  const InteractiveSurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(24),
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 18,
  });

  @override
  State<InteractiveSurfaceCard> createState() => _InteractiveSurfaceCardState();
}

class _InteractiveSurfaceCardState extends State<InteractiveSurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    final isClickable = widget.onTap != null;
    final activeHover = _hovered && isClickable;
    final baseBorder = widget.borderColor ?? pal.border;
    final hoverBorder = pal.primary.withValues(alpha: 0.65);

    return MouseRegion(
      cursor: isClickable ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, activeHover ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? pal.surface,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(
            color: activeHover ? hoverBorder : baseBorder,
            width: activeHover ? 1.3 : 1.05,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: activeHover
                    ? (pal.isDark ? 0.38 : 0.09)
                    : (pal.isDark ? 0.22 : 0.035),
              ),
              blurRadius: activeHover ? 26 : 14,
              offset: Offset(0, activeHover ? 11 : 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            hoverColor: isClickable ? pal.primary.withValues(alpha: 0.035) : Colors.transparent,
            onTap: widget.onTap,
            child: Padding(
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

//**************************************************************************
// Android ZGS-Sodnik download card displaying a crisp scannable QR code   *
// via qr_flutter alongside direct APK & Releases download actions.        *
//**************************************************************************
class ApkQrCard extends StatelessWidget {
  final bool compact;

  const ApkQrCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return InteractiveSurfaceCard(
      padding: EdgeInsets.all(compact ? 22 : 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: pal.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.android_rounded, color: pal.primary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ZGS-Sodnik (Android)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: pal.textPrimary,
                      ),
                    ),
                    Text(
                      'Mobilna aplikacija za sodnike na terenu (.apk)',
                      style: TextStyle(fontSize: 13, color: pal.textSecondary),
                    ),
                  ],
                ),
              ),
              const SectionBadge(label: 'ANDROID 10+'),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (ctx, c) {
              final stack = c.maxWidth < 430;
              final qrBox = Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: pal.borderStrong),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QrImageView(
                      data: AppConfig.androidApkDownloadUrl,
                      version: QrVersions.auto,
                      size: compact ? 132 : 148,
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
                    const SizedBox(height: 6),
                    const Text(
                      'SKENIRAJ APK',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.9,
                        color: Color(0xFF1E5B43),
                      ),
                    ),
                  ],
                ),
              );

              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Neposreden prenos s telefonom',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Usmerite kamero telefona v QR kodo za takojšen prenos namestitvenega paketa z namenskega repozitorija GitHub Releases.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: pal.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: () => ActionLinkHelper.openUrl(
                          context,
                          AppConfig.androidApkDownloadUrl,
                        ),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Prenesi APK'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => ActionLinkHelper.openUrl(
                          context,
                          AppConfig.releasesRepoUrl,
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Releases'),
                      ),
                      IconButton(
                        tooltip: 'Kopiraj povezavo do APK',
                        onPressed: () => ActionLinkHelper.copyWithToast(
                          context,
                          AppConfig.androidApkDownloadUrl,
                          'Povezava za prenos ZGS-Sodnik APK je kopirana.',
                        ),
                        icon: Icon(Icons.copy_rounded, size: 18, color: pal.textSecondary),
                      ),
                    ],
                  ),
                ],
              );

              if (stack) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: qrBox),
                    const SizedBox(height: 16),
                    details,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  qrBox,
                  const SizedBox(width: 22),
                  Expanded(child: details),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

//**************************************************************************
// Desktop SK-Evidenca download card linking to Windows/Linux builds on    *
// the dedicated Releases-only repository.                                 *
//**************************************************************************
class DesktopDownloadCard extends StatelessWidget {
  final bool compact;

  const DesktopDownloadCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return InteractiveSurfaceCard(
      padding: EdgeInsets.all(compact ? 22 : 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: pal.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.desktop_windows_rounded, color: pal.primary, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SK-Evidenca (Namizje)',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: pal.textPrimary,
                          ),
                        ),
                        Text(
                          'Centralni strežnik za Windows in Linux',
                          style: TextStyle(fontSize: 13, color: pal.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  SectionBadge(label: AppConfig.appVersion),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Vključuje vgrajeni lokalni HTTP strežnik s SQLite WAL bazo, Wi-Fi Hotspot nadzor, spletno formo /prva-pomoc, Live TV za projektor ter uradne izvoze Excel (.xlsx) in PDF.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: pal.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: pal.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.inventory_2_outlined, size: 17, color: pal.primary),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Prenosne različice so objavljene v namenskem repozitoriju GitHub Releases (${AppConfig.appVersion}).',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => ActionLinkHelper.openUrl(
                  context,
                  AppConfig.desktopWindowsDownloadUrl,
                ),
                icon: const Icon(Icons.window_rounded, size: 18),
                label: const Text('Prenesi za Windows'),
              ),
              OutlinedButton.icon(
                onPressed: () => ActionLinkHelper.openUrl(
                  context,
                  AppConfig.desktopLinuxDownloadUrl,
                ),
                icon: const Icon(Icons.terminal_rounded, size: 18),
                label: const Text('Linux paket'),
              ),
              TextButton.icon(
                onPressed: () => ActionLinkHelper.openUrl(
                  context,
                  AppConfig.releasesRepoUrl,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Vse izdaje'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
