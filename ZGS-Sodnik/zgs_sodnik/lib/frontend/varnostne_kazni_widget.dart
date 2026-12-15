// ============================================================================
// FILE: zgs_sodnik/lib/frontend/varnostne_kazni_widget.dart
// ROLE: Shared ZGS safety & penalty UI components: live score HUD bar
//       (Čas / Sk+ / Sk- / Skupaj), Preglednica 1 safety rules + First Aid gate,
//       ergonomic +/- penalty counters, toggle switches, and bottom sign-off bar.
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
//   - lib/backend/models.dart (VarnostneKazniModel.izracunajKazenskeTocke, copyWith)
//   - lib/frontend/editorial_theme.dart (EditorialMobileTheme.tabular)
// CROSS-APP LINKS:
//   - VarnostneKazniModel & Sk+/Sk-/Skupaj values serialize into MeritveniZapisnik -> POST /api/rezultat
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../backend/models.dart';
import 'editorial_theme.dart';

// Live sticky header HUD displayed atop all 6 discipline calculators.
// Shows Time/Hit points (ČAS), positive credit total (Sk+), penalty total (Sk-),
// and AnimatedSwitcher net score (SKUPAJ), turning red when nicTock == true.
class RezultatHudVrstica extends StatelessWidget {
  final String prviNaslov;
  final int tockeCas;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final bool nicTock;

  const RezultatHudVrstica({
    super.key,
    this.prviNaslov = 'ČAS',
    required this.tockeCas,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    this.nicTock = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.25),
          ),
        ),
      ),
      child: Row(
        children: [
          _HudZnacka(
            oznaka: prviNaslov,
            vrednost: '$tockeCas t',
            barva: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          _HudZnacka(
            oznaka: 'Sk+',
            vrednost: '+$skPlus',
            barva: Colors.green.shade700,
          ),
          const SizedBox(width: 6),
          _HudZnacka(
            oznaka: 'Sk-',
            vrednost: '-$skMinus',
            barva: Colors.red.shade700,
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 13,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: nicTock
                    ? Colors.red.shade800
                    : theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'SKUPAJ',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Text(
                      '$skupajTock t',
                      key: ValueKey<int>(skupajTock),
                      style: EditorialMobileTheme.tabular(
                        const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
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
}

// Single metric pill inside RezultatHudVrstica with tabular figures and scale/fade animation.
class _HudZnacka extends StatelessWidget {
  final String oznaka;
  final String vrednost;
  final Color barva;

  const _HudZnacka({
    required this.oznaka,
    required this.vrednost,
    required this.barva,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: 10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: barva.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: barva.withValues(alpha: 0.5)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              oznaka,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: barva,
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                vrednost,
                key: ValueKey<String>(vrednost),
                style: EditorialMobileTheme.tabular(
                  TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: barva,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Shared ZGS Preglednica 1 safety checklist widget.
// Renders the mandatory Osebna prva pomoč (First Aid) switch — when off, displays a
// red blocking banner and disables stopwatch start & sign-off — plus an ExpansionTile
// with all 10 safety rules (5 rules when jePrvaDisciplina == true, omitting running-saw rules 3-6, 8).
class VarnostneKazniWidget extends StatelessWidget {
  final VarnostneKazniModel vrednost;
  // True only in Discipline I (Obracanje letve), where the chainsaw is not started.
  final bool jePrvaDisciplina;
  final ValueChanged<VarnostneKazniModel> onChanged;

  const VarnostneKazniWidget({
    super.key,
    required this.vrednost,
    required this.jePrvaDisciplina,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final int skupajKazni =
        vrednost.izracunajKazenskeTocke(jePrvaDisciplina: jePrvaDisciplina);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Obvezno preverjanje osebne prve pomoči
        Card(
          elevation: 0,
          color: vrednost.osebnaPrvaPomoc
              ? Colors.green.withValues(alpha: 0.12)
              : Colors.red.withValues(alpha: 0.18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: vrednost.osebnaPrvaPomoc ? Colors.green : Colors.red,
              width: vrednost.osebnaPrvaPomoc ? 1.2 : 2.2,
            ),
          ),
          child: SwitchListTile(
            dense: true,
            title: const Text(
              'Osebna prva pomoč (OBVEZNO)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              vrednost.osebnaPrvaPomoc
                  ? 'Tekmovalec je ustrezno opremljen.'
                  : 'ŠTART NI DOVOLJEN — Oprema manjka!',
              style: TextStyle(
                fontSize: 12,
                fontWeight: vrednost.osebnaPrvaPomoc
                    ? FontWeight.normal
                    : FontWeight.bold,
                color: vrednost.osebnaPrvaPomoc ? null : Colors.red,
              ),
            ),
            value: vrednost.osebnaPrvaPomoc,
            onChanged: (v) {
              HapticFeedback.mediumImpact();
              onChanged(vrednost.copyWith(osebnaPrvaPomoc: v));
            },
          ),
        ),

        if (!vrednost.osebnaPrvaPomoc) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.red.shade800,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.gpp_bad_rounded, color: Colors.white, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ŠTART NI DOVOLJEN! Tekmovalec brez osebne prve pomoči ne sme nastopiti.',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),

        // Zložljiva sekcija za Preglednico 1 (Kazenske točke za prekrške)
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: skupajKazni > 0
                  ? Colors.redAccent
                  : theme.dividerColor.withValues(alpha: 0.3),
              width: skupajKazni > 0 ? 1.5 : 1.0,
            ),
          ),
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            leading: Icon(
              Icons.shield_outlined,
              color: skupajKazni > 0 ? Colors.redAccent : theme.iconTheme.color,
            ),
            title: const Text(
              'Varnostne kazni (Preglednica 1)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: skupajKazni > 0
                    ? Colors.red.withValues(alpha: 0.16)
                    : Colors.grey.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                skupajKazni > 0 ? '-$skupajKazni t' : '0 t',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: skupajKazni > 0 ? Colors.redAccent : Colors.grey,
                ),
              ),
            ),
            childrenPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            children: [
              // Rule 1: Entering competition area without judge call (-50 pts).
              StikaloKazniVrstica(
                naslov: '1. Vstop v tekmovalni prostor brez poziva',
                odbitkiOpis: '-50 t',
                vrednost: vrednost.vstopBrezPoziva,
                onChanged: (v) =>
                    onChanged(vrednost.copyWith(vstopBrezPoziva: v)),
              ),
              // Rule 2: Missing mandatory PPE (OVO) per missing piece (-20 pts each).
              StevecKazniVrstica(
                naslov: jePrvaDisciplina
                    ? '2. Začetek dela brez čevljev/hlač z vlakni'
                    : '2. Začetek dela brez OVO (za vsak kos)',
                odbitkiNaEnoto: 20,
                stevec: vrednost.brezPredpisaneOvoStevec,
                onChanged: (v) =>
                    onChanged(vrednost.copyWith(brezPredpisaneOvoStevec: v)),
              ),
              if (!jePrvaDisciplina) ...[
                // Rules 3-6 apply only to live-saw disciplines (II-VI).
                StikaloKazniVrstica(
                  naslov: '3. Nepravilen način vžiganja motorne žage',
                  odbitkiOpis: '-30 t',
                  vrednost: vrednost.nepravilenVziganje,
                  onChanged: (v) =>
                      onChanged(vrednost.copyWith(nepravilenVziganje: v)),
                ),
                // Rules 3-6 apply only to live-saw disciplines (II-VI).
                StikaloKazniVrstica(
                  naslov: '4. Dotik verige pri vžgani žagi',
                  odbitkiOpis: '-50 t',
                  vrednost: vrednost.dotikVerige,
                  onChanged: (v) =>
                      onChanged(vrednost.copyWith(dotikVerige: v)),
                ),
                // Rules 3-6 apply only to live-saw disciplines (II-VI).
                StikaloKazniVrstica(
                  naslov: '5. Uporaba žage z eno roko pri vrteči verigi',
                  odbitkiOpis: '-50 t',
                  vrednost: vrednost.uporabaZEnoRoko,
                  onChanged: (v) =>
                      onChanged(vrednost.copyWith(uporabaZEnoRoko: v)),
                ),
                StevecKazniVrstica(
                  naslov: '6. Premikanje pri vrteči verigi',
                  odbitkiNaEnoto: 20,
                  stevec: vrednost.premikanjePriVrteciVerigiStevec,
                  onChanged: (v) => onChanged(
                    vrednost.copyWith(premikanjePriVrteciVerigiStevec: v),
                  ),
                ),
              ],
              StevecKazniVrstica(
                naslov:
                    '${jePrvaDisciplina ? '3' : '7'}. Prenašanje žage brez ščitnika verige/letve',
                odbitkiNaEnoto: 20,
                stevec: vrednost.prenasanjeBrezScitnikaStevec,
                onChanged: (v) => onChanged(
                  vrednost.copyWith(prenasanjeBrezScitnikaStevec: v),
                ),
              ),
              if (!jePrvaDisciplina)
                // Rules 3-6 apply only to live-saw disciplines (II-VI).
                StikaloKazniVrstica(
                  naslov: '8. Žaga ne vžge v 5 minutah (druga žaga)',
                  odbitkiOpis: '-30 t',
                  vrednost: vrednost.zagaNeVzgeV5Min,
                  onChanged: (v) =>
                      onChanged(vrednost.copyWith(zagaNeVzgeV5Min: v)),
                ),
              StevecKazniVrstica(
                naslov:
                    '${jePrvaDisciplina ? '4' : '9'}. Poškodba brez zdravniške oskrbe',
                odbitkiNaEnoto: 20,
                stevec: vrednost.poskodbaBrezOskrbeStevec,
                onChanged: (v) =>
                    onChanged(vrednost.copyWith(poskodbaBrezOskrbeStevec: v)),
              ),
              StikaloKazniVrstica(
                naslov:
                    '${jePrvaDisciplina ? '5' : '10'}. Poškodba z zdravniško oskrbo',
                odbitkiOpis: '-50 t',
                vrednost: vrednost.poskodbaZZdravniskoOskrbo,
                onChanged: (v) => onChanged(
                  vrednost.copyWith(poskodbaZZdravniskoOskrbo: v),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Glove-friendly 44x44 +/- counter row for repeatable safety or quality deductions.
// Triggers HapticFeedback.mediumImpact on every increment/decrement and clamps at 0.
class StevecKazniVrstica extends StatelessWidget {
  final String naslov;
  final int odbitkiNaEnoto;
  final int stevec;
  final ValueChanged<int> onChanged;

  const StevecKazniVrstica({
    super.key,
    required this.naslov,
    required this.odbitkiNaEnoto,
    required this.stevec,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final int skupniOdbitek = stevec * odbitkiNaEnoto;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  naslov,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '-$odbitkiNaEnoto t / prekršek'
                  '${skupniOdbitek > 0 ? ' (skupaj -$skupniOdbitek t)' : ''}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: skupniOdbitek > 0 ? Colors.redAccent : Colors.grey,
                    fontWeight:
                        skupniOdbitek > 0 ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.remove),
            onPressed: stevec > 0
                ? () {
                    HapticFeedback.mediumImpact();
                    onChanged(stevec - 1);
                  }
                : null,
          ),
          SizedBox(
            width: 30,
            child: Text(
              '$stevec',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: stevec > 0 ? Colors.redAccent : null,
              ),
            ),
          ),
          IconButton.filled(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            style: IconButton.styleFrom(
              backgroundColor:
                  stevec > 0 ? Colors.red.shade700 : null,
            ),
            icon: const Icon(Icons.add),
            onPressed: () {
              HapticFeedback.mediumImpact();
              onChanged(stevec + 1);
            },
          ),
        ],
      ),
    );
  }
}

// Boolean penalty toggle row with optional high-severity red styling (kriticno == true)
// for zero-score or cross-discipline disqualification rules.
class StikaloKazniVrstica extends StatelessWidget {
  final String naslov;
  final String odbitkiOpis;
  final bool vrednost;
  final ValueChanged<bool> onChanged;
  final bool kriticno;

  const StikaloKazniVrstica({
    super.key,
    required this.naslov,
    required this.odbitkiOpis,
    required this.vrednost,
    required this.onChanged,
    this.kriticno = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color aktivnaBarva = kriticno ? Colors.red.shade800 : Colors.redAccent;
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        naslov,
        style: TextStyle(
          fontSize: 13,
          fontWeight: vrednost ? FontWeight.bold : FontWeight.w500,
          color: vrednost && kriticno ? aktivnaBarva : null,
        ),
      ),
      subtitle: Text(
        odbitkiOpis,
        style: TextStyle(
          fontSize: 11.5,
          color: vrednost ? aktivnaBarva : Colors.grey,
          fontWeight: vrednost ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      value: vrednost,
      activeThumbColor: aktivnaBarva,
      onChanged: (v) {
        HapticFeedback.mediumImpact();
        onChanged(v);
      },
    );
  }
}

// Sticky bottom action bar in all 6 discipline calculators.
// Disables 'ZAKLJUČI IN V PODPIS' when !startDovoljen (missing Osebna prva pomoč),
// and optionally exposes a 'PDF' shortcut if a prior MeritveniZapisnik already exists.
class ZakljuciSpodnjaVrstica extends StatelessWidget {
  final bool startDovoljen;
  final VoidCallback onZakljuci;
  final VoidCallback? onOdpriPdf;

  const ZakljuciSpodnjaVrstica({
    super.key,
    required this.startDovoljen,
    required this.onZakljuci,
    this.onOdpriPdf,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          border: Border(
            top: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.25),
            ),
          ),
        ),
        child: Row(
          children: [
            if (onOdpriPdf != null) ...[
              SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: onOdpriPdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('PDF'),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  style: startDovoljen
                      ? null
                      : FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                        ),
                  onPressed: onZakljuci,
                  icon: Icon(
                    startDovoljen ? Icons.draw_outlined : Icons.warning_amber_rounded,
                  ),
                  label: Text(
                    startDovoljen
                        ? 'ZAKLJUČI IN V PODPIS'
                        : 'ZAPIŠI 0 TOČK (BREZ 1. POMOČI)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Skupni potrditveni dialog za PopScope na vseh 6 disciplinah pred zavrženjem neshranjenih meritev.
Future<void> potrdiIzhodBrezShranjevanja(BuildContext context) async {
  final zapri = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Zapri brez shranjevanja?'),
          content: const Text(
            'Vneseni podatki in meritve za to disciplino še niso podpisani in poslani. Ali želite vseeno zapustiti zaslon?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Ostani'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Zapusti'),
            ),
          ],
        ),
      ) ??
      false;
  if (zapri && context.mounted) {
    Navigator.pop(context);
  }
}
