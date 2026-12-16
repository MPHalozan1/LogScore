// ============================================================================
// FILE: lib/frontend/widgets/tactical_widgets.dart
// ROLE: Zbirka ponovno uporabnih editorialno-taktičnih gradnikov za celotni
//       frontend SK-Evidenca: kartica TacticalCard, animirani števec točk
//       AnimatedScoreCounter, značka TacticalStatusBadge, nastavitve videza
//       AppearanceSettingsContent, digitalno podpisno platno SignaturePadWidget
//       (izris 480x180 PNG base64) in nativna QR koda NativeQrCodeWidget.
// LAYER & APP: SK-Evidenca, Frontend (Shared UI Widgets)
// INBOUND CONNECTIONS:
//   - lib/frontend/widgets/custom_title_bar.dart (showAppearanceSettingsDialog)
//   - lib/frontend/dialogs/competitor_registration_dialog.dart (TacticalStatusBadge, SignaturePadWidget)
//   - lib/frontend/dialogs/zapisnik_detail_dialog.dart (TacticalCard, TacticalStatusBadge)
//   - lib/frontend/screens/home_screen.dart, dashboard_screen.dart, vnos_tab.dart, results_tabs.dart
//   - lib/frontend/screens/config_tab.dart (TacticalCard, TacticalStatusBadge, AppearanceSettingsContent)
//   - lib/frontend/screens/staff_tab.dart (TacticalCard, TacticalStatusBadge, SignaturePadWidget)
//   - lib/frontend/screens/server_tab.dart, live_tv_screen.dart (TacticalCard, AnimatedScoreCounter, TacticalStatusBadge, NativeQrCodeWidget)
// OUTBOUND CONNECTIONS:
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider.toggleTheme, spremeniBarvoTeme, spremeniGostotoTabel)
//   - lib/backend/pravilnik_presets.dart (GostotaTabel)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.barvePoudarka, TacticalTheme.nazivGostote)
//   - package:pdf/widgets.dart (pw.Barcode.qrCode() za vektoriziran izris QR brez WebView/brskalnika)
// CROSS-APP LINKS:
//   - NativeQrCodeWidget izriše server.judgeQrPayload ({"ip","port","pin"}), ki ga
//     prebere ZGS-Sodnik QrScannerScreen (lib/frontend/qr_scanner_screen.dart ->
//     PovezavaProvider.parsirajQrKodo), ali javni URL http://<ip>:<port>/live.
//   - SignaturePadWidget ustvari PNG base64 podpise, ki se prek Tekmovalec/SodnikZGS
//     izvozijo v PDF zapisnike in kartone.
// ============================================================================
//**************
// lib/frontend/widgets/tactical_widgets.dart *
// Ponovno uporabni taktični gradniki: lebdeče kartice, animirani *
// števci točk, značke stanja, digitalno platno za podpis (PNG base64) *
// in nativni izris QR kode brez brskalnika *
//**************

import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/signature_vector_codec.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';

// Mirna editorialna kartica s 1px tanko obrobo in nežnim odzivom ob prehodu miške.
// Uporablja se kot osnovni vsebnik na vseh zaslonih; ob nastavljenem onTap obarva obrobo ob hoverju.
class TacticalCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;

  const TacticalCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderColor,
    this.backgroundColor,
    this.padding,
  });

  @override
  State<TacticalCard> createState() => _TacticalCardState();
}

class _TacticalCardState extends State<TacticalCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final pal = EditorialPalette.of(context);
    final baseBorder = widget.borderColor ?? pal.border;
    final hoverBorder = widget.borderColor ?? pal.primary.withValues(alpha: 0.55);

    return MouseRegion(
      onEnter: (_) {
        if (widget.onTap != null) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? pal.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isHovered ? hoverBorder : baseBorder,
            width: 1.0,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            hoverColor: pal.primary.withValues(alpha: 0.03),
            onTap: widget.onTap,
            child: widget.padding != null ? Padding(padding: widget.padding!, child: widget.child) : widget.child,
          ),
        ),
      ),
    );
  }
}

// Animirani števec točk z enako širino števk (FontFeature.tabularFigures).
// Uporabljen v ZavihekVnos, ZavihekPosamezno in LiveTvPogled za gladko animacijo ob spremembi seštevka.
class AnimatedScoreCounter extends StatelessWidget {
  final int value;
  final TextStyle? style;
  final String suffix;

  const AnimatedScoreCounter({
    super.key,
    required this.value,
    this.style,
    this.suffix = '',
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, animVal, _) {
        return Text(
          '${animVal.round()}$suffix',
          style: (style ?? const TextStyle(fontWeight: FontWeight.bold)).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
    );
  }
}

// Umirjena značka stanja (npr. Izjava DA/NE, Prva pomoč, Skupina žage, Zapisniki, Gost/Domači).
// Podpira opcijski onTap (npr. odprtje ZapisnikDetailDialog ali preklop na zavihek Strežnik).
class TacticalStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool filled;
  final VoidCallback? onTap;

  const TacticalStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.filled = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = filled ? color : color.withValues(alpha: isDark ? 0.16 : 0.10);
    final fg = filled ? Colors.white : color;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: filled ? 0.9 : 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
                letterSpacing: 0.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return badge;
    return InkWell(borderRadius: BorderRadius.circular(7), onTap: onTap, child: badge);
  }
}

//**************
// Gradnik in pogovorno okno za nastavitve videza aplikacije
// (svetli/temni način, barvni poudarek in gostota tabel).
// Neposredno kliče TekmovanjeProvider.toggleTheme(), spremeniBarvoTeme()
// in spremeniGostotoTabel(), kar sproži shranjevanje v SharedPreferences
// ter osveži GozdarskaAplikacija (lib/main.dart).
// Vgrajen neposredno v ZavihekKonfiguracija (config_tab.dart) in v dialog
// showAppearanceSettingsDialog, ki ga odpira CustomWindowTitleBar.
//**************
class AppearanceSettingsContent extends StatelessWidget {
  const AppearanceSettingsContent({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TekmovanjeProvider>();
    final pal = EditorialPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Barvni način vmesnika',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.textSecondary),
        ),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment<bool>(
              value: false,
              icon: Icon(Icons.light_mode_outlined, size: 18),
              label: Text('Svetli (Editorial)'),
            ),
            ButtonSegment<bool>(
              value: true,
              icon: Icon(Icons.dark_mode_outlined, size: 18),
              label: Text('Temni (Studio)'),
            ),
          ],
          selected: <bool>{provider.isDarkMode},
          onSelectionChanged: (sel) {
            if (sel.first != provider.isDarkMode) {
              provider.toggleTheme();
            }
          },
        ),
        const SizedBox(height: 18),
        Text(
          'Poudarna barva',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.textSecondary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: TacticalTheme.barvePoudarka.map((item) {
            final name = item.$1;
            final c = item.$2;
            final isSel = provider.seedColor.toARGB32() == c.toARGB32();
            return ChoiceChip(
              avatar: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              ),
              label: Text(name),
              selected: isSel,
              onSelected: (_) => provider.spremeniBarvoTeme(c),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        Text(
          'Gostota tabel in vrstic',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.textSecondary),
        ),
        const SizedBox(height: 8),
        SegmentedButton<GostotaTabel>(
          segments: GostotaTabel.values
              .map(
                (g) => ButtonSegment<GostotaTabel>(
                  value: g,
                  label: Text(TacticalTheme.nazivGostote(g)),
                ),
              )
              .toList(),
          selected: <GostotaTabel>{provider.gostotaTabel},
          onSelectionChanged: (sel) => provider.spremeniGostotoTabel(sel.first),
        ),
      ],
    );
  }
}

// Odpre modalni dialog z nastavitvami videza (klicano iz CustomWindowTitleBar).
Future<void> showAppearanceSettingsDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.palette_outlined, size: 22),
          SizedBox(width: 10),
          Text('Nastavitve videza', style: TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
      content: const SizedBox(
        width: 480,
        child: SingleChildScrollView(child: AppearanceSettingsContent()),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Zapri'),
        ),
      ],
    ),
  );
}

//**************
// Interaktivno digitalno platno za zajem podpisa tekmovalca,
// zakonitega zastopnika ali sodnika (shramba kot PNG base64).
// Uporablja se v CompetitorRegistrationDialog (korak 1 zastopnik, korak 2 izjava)
// in v ZavihekOsebje (_pokaziDialogSodnik).
// Slike izriše na belo podlago v fiksni ločljivosti 480x180 px, da so primerne
// za neposredno vdelavo v PDF kartone in uradne zapisnike (pdf_exporter.dart).
//**************
class SignaturePadWidget extends StatefulWidget {
  final String initialBase64;
  final String naslov;
  final ValueChanged<String> onSignatureChanged;
  final double height;
  final bool exportVectorJson;

  const SignaturePadWidget({
    super.key,
    required this.initialBase64,
    required this.naslov,
    required this.onSignatureChanged,
    this.height = 145,
    this.exportVectorJson = false,
  });

  @override
  State<SignaturePadWidget> createState() => _SignaturePadWidgetState();
}

class _SignaturePadWidgetState extends State<SignaturePadWidget> {
  final List<List<Offset>> _strokes = [];
  List<Offset> _activeStroke = [];
  late String _savedBase64;
  Size _canvasSize = const Size(440, 145);

  @override
  void initState() {
    super.initState();
    _savedBase64 = widget.initialBase64;
  }

  @override
  void didUpdateWidget(covariant SignaturePadWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialBase64 != oldWidget.initialBase64 && _strokes.isEmpty) {
      _savedBase64 = widget.initialBase64;
    }
  }

  // Skalira vse zajete poteze (_strokes) v kompakten vektorski JSON ali
  // 480x180 PNG base64 in vrne niz klicatelju preko onSignatureChanged.
  Future<void> _izvoziPng() async {
    if (_strokes.isEmpty) {
      _savedBase64 = '';
      widget.onSignatureChanged('');
      return;
    }

    if (widget.exportVectorJson) {
      final vecJson = SignatureVectorCodec.encodeStrokes(_strokes, _canvasSize);
      _savedBase64 = vecJson;
      widget.onSignatureChanged(vecJson);
      return;
    }

    const int targetW = 480;
    const int targetH = 180;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final sx = targetW / (_canvasSize.width <= 0 ? 440 : _canvasSize.width);
    final sy = targetH / (_canvasSize.height <= 0 ? 145 : _canvasSize.height);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
      Paint()..color = Colors.white,
    );

    final paint = Paint()
      ..color = const Color(0xFF0E1B12)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in _strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(Offset(stroke.first.dx * sx, stroke.first.dy * sy), 1.8, paint);
      } else {
        final path = Path()..moveTo(stroke.first.dx * sx, stroke.first.dy * sy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx * sx, stroke[i].dy * sy);
        }
        canvas.drawPath(path, paint);
      }
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(targetW, targetH);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      final b64 = base64Encode(byteData.buffer.asUint8List());
      _savedBase64 = b64;
      widget.onSignatureChanged(b64);
    }
  }

  // Počisti platno in sporoči prazen niz ('') klicatelju za ponastavitev podpisa.
  void _pocisti() {
    setState(() {
      _strokes.clear();
      _activeStroke = [];
      _savedBase64 = '';
    });
    widget.onSignatureChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final existingVector = _strokes.isEmpty ? SignatureVectorCodec.decode(_savedBase64) : null;
    final existingBytes = (_strokes.isEmpty && existingVector == null)
        ? dekodirajBase64Sliko(_savedBase64)
        : null;
    final hasSignature = _strokes.isNotEmpty || existingVector != null || existingBytes != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.naslov, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            Row(
              children: [
                if (hasSignature)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: TacticalStatusBadge(
                      label: 'Podpis zajet',
                      color: Colors.green,
                      icon: Icons.verified,
                    ),
                  ),
                TextButton.icon(
                  onPressed: hasSignature ? _pocisti : null,
                  icon: const Icon(Icons.cleaning_services, size: 16),
                  label: const Text('Počisti'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: widget.height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasSignature ? Colors.green : Theme.of(context).dividerColor,
              width: hasSignature ? 1.8 : 1.2,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
                return GestureDetector(
                  onPanStart: (details) {
                    setState(() {
                      _savedBase64 = '';
                      _activeStroke = [details.localPosition];
                      _strokes.add(_activeStroke);
                    });
                  },
                  onPanUpdate: (details) {
                    setState(() {
                      _activeStroke.add(details.localPosition);
                    });
                  },
                  onPanEnd: (_) => _izvoziPng(),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (existingVector != null)
                        CustomPaint(
                          painter: _VectorSignaturePainter(existingVector),
                        )
                      else if (existingBytes != null)
                        Image.memory(existingBytes, fit: BoxFit.contain)
                      else if (_strokes.isEmpty)
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.draw_outlined, color: Colors.grey.shade400, size: 28),
                              const SizedBox(height: 4),
                              Text(
                                'Podpišite z miško ali pisalom tukaj',
                                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      // Vodilna črta podpisa
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 24,
                        child: Container(height: 1, color: Colors.grey.shade300),
                      ),
                      CustomPaint(painter: _SignaturePainter(_strokes)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// CustomPainter za izris vektorskega podpisa iz SignatureVectorCodec.
class _VectorSignaturePainter extends CustomPainter {
  final VectorSignatureData data;

  const _VectorSignaturePainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    if (data.strokes.isEmpty || data.width <= 0 || data.height <= 0) return;
    final sx = size.width / data.width;
    final sy = size.height / data.height;
    final scale = sx < sy ? sx : sy;
    final dx = (size.width - data.width * scale) / 2;
    final dy = (size.height - data.height * scale) / 2;

    final paint = Paint()
      ..color = const Color(0xFF0E1B12)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in data.strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(
          Offset(dx + stroke.first.dx * scale, dy + stroke.first.dy * scale),
          1.4,
          paint,
        );
      } else {
        final path = Path()
          ..moveTo(dx + stroke.first.dx * scale, dy + stroke.first.dy * scale);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(dx + stroke[i].dx * scale, dy + stroke[i].dy * scale);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VectorSignaturePainter oldDelegate) =>
      oldDelegate.data != data;
}

//**************************************************************************
// Unified read-only signature renderer accepting either compact vector     *
// JSON or legacy PNG base64 without throwing on malformed input.          *
//**************************************************************************
class SignatureDisplayWidget extends StatelessWidget {
  final String rawSignature;

  const SignatureDisplayWidget({super.key, required this.rawSignature});

  static bool hasValidSignature(String raw) {
    if (raw.trim().isEmpty) return false;
    return SignatureVectorCodec.decode(raw) != null ||
        dekodirajBase64Sliko(raw) != null;
  }

  @override
  Widget build(BuildContext context) {
    final vec = SignatureVectorCodec.decode(rawSignature);
    if (vec != null) {
      return CustomPaint(painter: _VectorSignaturePainter(vec));
    }
    final bytes = dekodirajBase64Sliko(rawSignature);
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.contain);
    }
    return const SizedBox.shrink();
  }
}

// CustomPainter za sprotno risanje potez s prstom/miško na platnu SignaturePadWidget.
class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0E1B12)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.5, paint);
      } else {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}

//**************
// Nativni izris QR kode brez brskalnika ali zunanjih QR paketov:
// uporablja pw.Barcode.qrCode() iz package:pdf in riše module neposredno na Flutter Canvas.
// Uporaba:
//   - ZavihekServer (server_tab.dart): izriše server.judgeQrPayload za ZGS-Sodnik QrScannerScreen
//     ali URL http://<ip>:<port>/live za gledalce.
//   - LiveTvPogled (live_tv_screen.dart): prikaže /live QR kodo v pogovornem oknu za gledalce.
//**************
class NativeQrCodeWidget extends StatelessWidget {
  final String data;
  final double size;

  const NativeQrCodeWidget({
    super.key,
    required this.data,
    this.size = 180,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 24,
      height: size + 24,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: CustomPaint(
        size: Size(size, size),
        painter: _QrPainter(data: data, size: size),
      ),
    );
  }
}

// Izvede matrični izračun QR kode preko pw.Barcode.qrCode().make(...) in nariše črne kvadrate.
class _QrPainter extends CustomPainter {
  final String data;
  final double size;

  _QrPainter({required this.data, required this.size});

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final qr = pw.Barcode.qrCode();
    final elements = qr.make(data, width: canvasSize.width, height: canvasSize.height);
    final blackPaint = Paint()..color = Colors.black;
    for (final elem in elements) {
      if (elem is pw.BarcodeBar && elem.black) {
        canvas.drawRect(Rect.fromLTWH(elem.left, elem.top, elem.width, elem.height), blackPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) => oldDelegate.data != data;
}
