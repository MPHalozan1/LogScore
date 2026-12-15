//**************************************************************************
// Shared UI primitives, action helpers, and QR download cards used across *
// all four pages of the LogScore Web presentation website.                *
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
        border: Border.all(color: tone.withValues(alpha: 0.30)),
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
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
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
// Tactile surface card with subtle border highlight and lift on hover.    *
// Used across feature grids, download panels, and navigation hub cards.   *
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
    final baseBorder = widget.borderColor ?? pal.border;
    final hoverBorder = pal.primary.withValues(alpha: 0.6);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0,
          (_hovered && widget.onTap != null) ? -3 : 0,
          0,
        ),
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? pal.surface,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(
            color: (_hovered && widget.onTap != null) ? hoverBorder : baseBorder,
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: _hovered ? (pal.isDark ? 0.34 : 0.08) : (pal.isDark ? 0.18 : 0.03),
              ),
              blurRadius: _hovered ? 24 : 12,
              offset: Offset(0, _hovered ? 10 : 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            hoverColor: pal.primary.withValues(alpha: 0.03),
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
// via qr_flutter alongside a direct APK download button.                  *
//**************************************************************************
class ApkQrCard extends StatelessWidget {
  final bool compact;

  const ApkQrCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final pal = LogScorePalette.of(context);
    return InteractiveSurfaceCard(
      padding: EdgeInsets.all(compact ? 20 : 26),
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
                  border: Border.all(color: pal.border),
                ),
                child: QrImageView(
                  data: AppConfig.androidApkDownloadUrl,
                  version: QrVersions.auto,
                  size: compact ? 132 : 148,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF1A1D1B),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF1A1D1B),
                  ),
                ),
              );

              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Skeniraj s telefonom za prenos APK',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: pal.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Usmerite kamero telefona v QR kodo za hiter prenos namestitvenega paketa iz namenskega repozitorija GitHub Releases.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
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
                  const SizedBox(width: 20),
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
      padding: EdgeInsets.all(compact ? 20 : 26),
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
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Namestitveni paketi vključujejo vgrajeni lokalni HTTP strežnik, Wi-Fi Hotspot nadzor, Live TV prikazovalnik za projektor ter uradne izvoze Excel (.xlsx) in PDF.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: pal.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: pal.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.inventory_2_outlined, size: 16, color: pal.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Povezave vodijo na namenski repozitorij GitHub Releases (${AppConfig.appVersion}).',
                        style: TextStyle(
                          fontSize: 12,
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
