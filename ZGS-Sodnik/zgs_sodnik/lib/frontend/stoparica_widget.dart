// ============================================================================
// FILE: zgs_sodnik/lib/frontend/stoparica_widget.dart
// ROLE: Reusable ergonomic field stopwatch widget with 33ms live display, First Aid
//       start safety gate, manual time entry, dual-stopwatch average (sredina),
//       and color-coded discipline time-limit warnings.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - Embedded in all 6 discipline screens:
//     * lib/frontend/obracanje_letve_frontend.dart
//     * lib/frontend/kombiniran_rez_frontend.dart
//     * lib/frontend/precizni_rez_frontend.dart
//     * lib/frontend/zasek_frontend.dart
//     * lib/frontend/klescenje_frontend.dart
//     * lib/frontend/balon_frontend.dart
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (parseDoubleSl for Slovenian comma/dot decimal parsing)
//   - lib/frontend/editorial_theme.dart (EditorialMobileTheme.tabular)
// CROSS-APP LINKS:
//   - Feeds cas1, cas2, uporabljenaSredina, koncniCas into MeritveniZapisnik -> POST /api/rezultat
// ============================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../backend/models.dart';
import 'editorial_theme.dart';

//**************
// Ponovno uporabna štoparica v sekundah in stotinkah (00.00 s) *
//**************
// Reusable competition stopwatch (00.00 s) shared across all 6 disciplines.
// Enforces the ZGS First Aid safety gate (startDovoljen), supports assistant second
// stopwatch averaging (izracunajSredino), and displays yellow/red/critical threshold badges.
class SodniskaStoparicaWidget extends StatefulWidget {
  final double cas1;
  final double? cas2;
  final bool uporabljenaSredina;
  // Mirrors VarnostneKazniModel.startDovoljen; blocks starting stopwatch if false.
  final bool startDovoljen;
  // Optional time thresholds in seconds (e.g. 80/90/120s in Zasek, (meja-8)/meja in Balon).
  final double? rumeniPragSek;
  final double? rdeciPragSek;
  final double? kriticniPragSek;
  final bool kriticniPragStrog;
  final String? opozoriloOpis;
  // Callback invoked whenever final time, cas1, cas2, or averaging flag changes.
  final void Function(
    double koncniCas,
    double cas1,
    double? cas2,
    bool uporabljenaSredina,
  ) onCasChanged;

  const SodniskaStoparicaWidget({
    super.key,
    required this.cas1,
    this.cas2,
    this.uporabljenaSredina = false,
    required this.startDovoljen,
    this.rumeniPragSek,
    this.rdeciPragSek,
    this.kriticniPragSek,
    this.kriticniPragStrog = false,
    this.opozoriloOpis,
    required this.onCasChanged,
  });

  // Computes arithmetic mean of two judge stopwatches rounded to 2 decimal places (stotinke),
  // per ZGS/IALC 2022 timing rules when an assistant time is also recorded.
  static double izracunajSredino(double c1, double c2) {
    return double.parse(((c1 + c2) / 2.0).toStringAsFixed(2));
  }

  @override
  State<SodniskaStoparicaWidget> createState() =>
      _SodniskaStoparicaWidgetState();
}

// Manages Dart Stopwatch, 33ms (~30fps) UI refresh Timer, primary/assistant times,
// and expandable second stopwatch input controller (_drugaCtrl).
class _SodniskaStoparicaWidgetState extends State<SodniskaStoparicaWidget> {
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  late double _trenutniCas1;
  double? _trenutniCas2;
  bool _razsirjenaDruga = false;
  late TextEditingController _drugaCtrl;

  @override
  void initState() {
    super.initState();
    _trenutniCas1 = widget.cas1;
    _trenutniCas2 = widget.cas2;
    _razsirjenaDruga = widget.uporabljenaSredina && widget.cas2 != null;
    _drugaCtrl = TextEditingController(
      text: widget.cas2 != null && widget.cas2! > 0
          ? widget.cas2!.toStringAsFixed(2)
          : '',
    );
  }

  @override
  void didUpdateWidget(covariant SodniskaStoparicaWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync external time updates only while stopwatch is stopped to avoid clobbering live ticks.
    if (!_stopwatch.isRunning &&
        (oldWidget.cas1 != widget.cas1 ||
            oldWidget.cas2 != widget.cas2 ||
            oldWidget.uporabljenaSredina != widget.uporabljenaSredina)) {
      _trenutniCas1 = widget.cas1;
      _trenutniCas2 = widget.cas2;
      _razsirjenaDruga = widget.uporabljenaSredina && widget.cas2 != null;
      _drugaCtrl.text = widget.cas2 != null && widget.cas2! > 0
          ? widget.cas2!.toStringAsFixed(2)
          : '';
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _stopwatch.stop();
    _drugaCtrl.dispose();
    super.dispose();
  }

  // Live elapsed time shown in the main display: accumulated _trenutniCas1 + running Stopwatch.
  double get _aktivniPrikazniCas {
    if (_stopwatch.isRunning) {
      return _trenutniCas1 + _stopwatch.elapsedMilliseconds / 1000.0;
    }
    return _trenutniCas1;
  }

  // Final time used for scoring: arithmetic mean if 2nd stopwatch is active and > 0, else cas1.
  double get _koncniCasZaOddajo {
    final c1 = double.parse(_trenutniCas1.toStringAsFixed(2));
    if (_razsirjenaDruga && _trenutniCas2 != null && _trenutniCas2! > 0) {
      return SodniskaStoparicaWidget.izracunajSredino(c1, _trenutniCas2!);
    }
    return c1;
  }

  // Emits rounded cas1, optional cas2, sredina flag, and final koncniCas to parent discipline screen.
  void _obvestiStarsa() {
    final c1 = double.parse(_trenutniCas1.toStringAsFixed(2));
    final bool uporabiSredino =
        _razsirjenaDruga && _trenutniCas2 != null && _trenutniCas2! > 0;
    final double koncni = uporabiSredino
        ? SodniskaStoparicaWidget.izracunajSredino(c1, _trenutniCas2!)
        : c1;
    widget.onCasChanged(
      koncni,
      c1,
      uporabiSredino ? _trenutniCas2 : null,
      uporabiSredino,
    );
  }

  // Starts or stops timing. Enforces !widget.startDovoljen safety block (missing First Aid)
  // before starting, runs a 33ms Timer.periodic while active, and commits rounded seconds
  // to parent via _obvestiStarsa() on stop.
  void _toggleStartStop() {
    if (!widget.startDovoljen && !_stopwatch.isRunning) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ŠTART NI DOVOLJEN — Tekmovalec nima prve pomoči!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    if (_stopwatch.isRunning) {
      _trenutniCas1 = double.parse(
        (_trenutniCas1 + _stopwatch.elapsedMilliseconds / 1000.0)
            .toStringAsFixed(2),
      );
      _stopwatch.stop();
      _stopwatch.reset();
      _ticker?.cancel();
      _ticker = null;
      setState(() {});
      _obvestiStarsa();
    } else {
      _stopwatch.reset();
      _stopwatch.start();
      _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) {
        if (mounted) setState(() {});
      });
      setState(() {});
    }
  }

  // Confirmation-guarded reset that zeroes BOTH stopwatches and notifies parent screen.
  Future<void> _ponastavi() async {
    if (_trenutniCas1 <= 0 &&
        (_trenutniCas2 == null || _trenutniCas2! <= 0) &&
        !_stopwatch.isRunning) {
      return;
    }

    final bool potrdi = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Ponastavi štoparico?'),
            content: Text(
              'Trenutni izmerjeni čas (${_aktivniPrikazniCas.toStringAsFixed(2)} s) bo izbrisan.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Prekliči'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ponastavi'),
              ),
            ],
          ),
        ) ??
        false;

    if (!potrdi) return;
    HapticFeedback.mediumImpact();
    _ticker?.cancel();
    _ticker = null;
    _stopwatch.stop();
    _stopwatch.reset();
    _drugaCtrl.clear();
    setState(() {
      _trenutniCas1 = 0.0;
      _trenutniCas2 = null;
    });
    _obvestiStarsa();
  }

  // Modal dialog for manual stopwatch entry (e.g. from external mechanical stopwatch);
  // respects First Aid start gate and accepts comma or dot decimals via parseDoubleSl.
  Future<void> _odpriRocniVnos() async {
    if (!widget.startDovoljen) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ŠTART NI DOVOLJEN — Tekmovalec nima prve pomoči!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (_stopwatch.isRunning) return;
    final ctrl = TextEditingController(
      text: _trenutniCas1 > 0 ? _trenutniCas1.toStringAsFixed(2) : '',
    );

    final double? novCas = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ročni vnos časa (s)'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: const InputDecoration(
            labelText: 'Čas v sekundah (npr. 28.45)',
            suffixText: 's',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            onPressed: () {
              final v = parseDoubleSl(ctrl.text, -1.0);
              Navigator.pop(ctx, v < 0 ? null : v);
            },
            child: const Text('Potrdi'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (novCas != null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _trenutniCas1 = double.parse(novCas.toStringAsFixed(2));
      });
      _obvestiStarsa();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool tece = _stopwatch.isRunning;
    final double cas = _aktivniPrikazniCas;

    Color stanjeBarva = theme.colorScheme.primary;
    String? opozoriloText;
    // Evaluate threshold escalation in descending severity: critical -> red -> yellow.
    final bool presegelKriticni = widget.kriticniPragSek != null &&
        (widget.kriticniPragStrog
            ? cas > widget.kriticniPragSek!
            : cas >= widget.kriticniPragSek!);
    if (presegelKriticni) {
      stanjeBarva = Colors.red;
      opozoriloText =
          'PRESEŽENA MEJA (${widget.kriticniPragSek!.toStringAsFixed(2)} s)!';
    } else if (widget.rdeciPragSek != null && cas >= widget.rdeciPragSek!) {
      stanjeBarva = Colors.redAccent;
      opozoriloText =
          'Čas nad ${widget.rdeciPragSek!.toStringAsFixed(0)} s!';
    } else if (widget.rumeniPragSek != null && cas >= widget.rumeniPragSek!) {
      stanjeBarva = Colors.amber.shade700;
      opozoriloText =
          'Opozorilo: blizu meje (${widget.rumeniPragSek!.toStringAsFixed(0)} s)';
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: tece || opozoriloText != null
              ? stanjeBarva
              : theme.dividerColor.withValues(alpha: 0.3),
          width: tece || opozoriloText != null ? 2.0 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, size: 18, color: stanjeBarva),
                    const SizedBox(width: 6),
                    const Text(
                      'ŠTOPARICA',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: opozoriloText != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: stanjeBarva.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: stanjeBarva),
                            ),
                            child: Text(
                              opozoriloText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EditorialMobileTheme.tabular(
                                TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: stanjeBarva,
                                ),
                              ),
                            ),
                          )
                        : (widget.opozoriloOpis != null
                            ? Text(
                                widget.opozoriloOpis!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: EditorialMobileTheme.tabular(
                                  TextStyle(
                                    fontSize: 11,
                                    color: theme.textTheme.bodySmall?.color
                                        ?.withValues(alpha: 0.75),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Velik monospace prikaz časa v sekundah in stotinkah
            Center(
              child: Text(
                '${cas.toStringAsFixed(2)} s',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: opozoriloText != null
                      ? stanjeBarva
                      : theme.textTheme.headlineLarge?.color,
                ),
              ),
            ),

            // Prikaz povprečja, kadar je vklopljena 2. štoparica
            if (_razsirjenaDruga &&
                _trenutniCas2 != null &&
                _trenutniCas2! > 0) ...[
              const SizedBox(height: 4),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Sredina 2 štoparic: ${_koncniCasZaOddajo.toStringAsFixed(2)} s  '
                    '(${_trenutniCas1.toStringAsFixed(2)} + ${_trenutniCas2!.toStringAsFixed(2)})',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),

            // Velik ergonomski gumb ŠTART / STOP
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: !widget.startDovoljen && !tece
                      ? Colors.grey
                      : (tece ? Colors.red.shade700 : Colors.green.shade700),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(tece ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    size: 28),
                label: Text(
                  tece ? 'STOP' : 'ŠTART',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),
                onPressed: _toggleStartStop,
              ),
            ),
            const SizedBox(height: 8),

            // Sekundarna gumba za ponastavitev in ročni vnos
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (_trenutniCas1 > 0 || tece) ? _ponastavi : null,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Ponastavi'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: tece ? null : _odpriRocniVnos,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Ročni vnos'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Razširljivo polje za 2. štoparico pomočnika (aritmetična sredina)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: tece
                    ? null
                    : () {
                        setState(() {
                          _razsirjenaDruga = !_razsirjenaDruga;
                          if (!_razsirjenaDruga) {
                            _trenutniCas2 = null;
                            _drugaCtrl.clear();
                          }
                        });
                        _obvestiStarsa();
                      },
                icon: Icon(
                  _razsirjenaDruga
                      ? Icons.expand_less
                      : Icons.add_circle_outline,
                  size: 18,
                ),
                label: const Text(
                  '+ 2. štoparica (sredina)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),

            if (_razsirjenaDruga) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _drugaCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Čas 2. štoparice pomočnika (s)',
                        hintText: 'npr. 28.50',
                        isDense: true,
                        suffixText: 's',
                      ),
                      onChanged: (val) {
                        final parsed = parseDoubleSl(val, -1.0);
                        setState(() {
                          _trenutniCas2 = parsed > 0
                              ? double.parse(parsed.toStringAsFixed(2))
                              : null;
                        });
                        _obvestiStarsa();
                      },
                    ),
                  ),
                  if (_trenutniCas2 != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Odstrani 2. štoparico',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        setState(() {
                          _trenutniCas2 = null;
                          _drugaCtrl.clear();
                          _razsirjenaDruga = false;
                        });
                        _obvestiStarsa();
                      },
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
