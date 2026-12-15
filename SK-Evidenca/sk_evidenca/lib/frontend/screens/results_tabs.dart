// ============================================================================
// FILE: lib/frontend/screens/results_tabs.dart
// ROLE: Zavihka za pregled uradnih posameznih rezultatov (ZavihekPosamezno:
//       skupno, po posamezni od 6 disciplin ter po revialni oceni teže hloda,
//       vključno s filtrom 'Samo domači') in ekipnih rezultatov (ZavihekEkipno:
//       seštevek najboljših N članov na ekipo).
// LAYER & APP: SK-Evidenca, Frontend (Tab Screens)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca: indeks 1 ZavihekPosamezno, indeks 2 ZavihekEkipno)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovanje, Tekmovalec, KonfiguracijaTekmovanja)
//   - lib/backend/pravilnik_presets.dart (primerjajTekmovalcaSkupno, primerjajTekmovalcaPoDisciplini, primerjajCasNarascajoce, jeTekmovalecGost, kategorijaNaziv)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge, AnimatedScoreCounter)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.tabular)
// CROSS-APP LINKS: Uporablja enaka uradna pravila razvrščanja in tie-breakerje
//   (skupajTocke -> zasek -> klescenje -> skupajCas -> startnaSt) kot
//   excel_exporter.dart, pdf_exporter.dart in LiveTvPogled.
// ============================================================================
//**************
// lib/frontend/screens/results_tabs.dart *
// Zavihka za pregled posameznih in ekipnih rezultatov s podporo *
// za razvrščanje po vseh disciplinah, ločevanje gostujoče konkurence *
// in revialno disciplino Ocena teže hloda *
//**************

import 'package:flutter/material.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../theme.dart';
import '../widgets/tactical_widgets.dart';

// Zavihek posameznih rezultatov z levim izbirnikom discipline ('skupno', 6 disciplin ali 'ocena_teze')
// ter opcijskim stikalom '_samoDomaci', ki preko jeTekmovalecGost izloči gostujoče tekmovalce.
class ZavihekPosamezno extends StatefulWidget {
  final Tekmovanje tekma;

  const ZavihekPosamezno({super.key, required this.tekma});

  @override
  State<ZavihekPosamezno> createState() => _ZavihekPosameznoState();
}

class _ZavihekPosameznoState extends State<ZavihekPosamezno> {
  String _izbranaDisciplina = 'skupno';
  bool _samoDomaci = false;

  @override
  Widget build(BuildContext context) {
    final pal = EditorialPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final konfig = widget.tekma.konfiguracija;

    final seznamFiltrov = <(String, String)>[
      ('skupno', 'SKUPNO'),
      if (konfig.jeDisciplinaAktivna('obr_letve')) ('obr_letve', 'OBRAČANJE LETVE'),
      if (konfig.jeDisciplinaAktivna('komb_rez')) ('komb_rez', 'KOMBINIRAN REZ'),
      if (konfig.jeDisciplinaAktivna('prec_rez')) ('prec_rez', 'PRECIZNI REZ'),
      if (konfig.jeDisciplinaAktivna('zasek')) ('zasek', 'ZASEK'),
      if (konfig.jeDisciplinaAktivna('klescenje')) ('klescenje', 'KLEŠČENJE'),
      if (konfig.jeDisciplinaAktivna('balon')) ('balon', 'BALON'),
      if (konfig.vklopiOcenoTezeHloda) ('ocena_teze', 'OCENA TEŽE HLODA'),
    ];

    List<Tekmovalec> sortirani = List<Tekmovalec>.from(widget.tekma.tekmovalci);
    if (_samoDomaci) {
      sortirani = sortirani.where((t) => !jeTekmovalecGost(t, konfig)).toList();
    }

    if (_izbranaDisciplina == 'skupno') {
      sortirani.sort(primerjajTekmovalcaSkupno);
    } else if (_izbranaDisciplina == 'ocena_teze') {
      final dejanska = konfig.dejanskaTezaHlodaKg;
      sortirani = sortirani.where((t) => t.ocenaTezeHlodaKg != null).toList()
        ..sort((a, b) => primerjajOcenoTezeHloda(a, b, dejanska));
    } else {
      sortirani.sort((a, b) => primerjajTekmovalcaPoDisciplini(a, b, _izbranaDisciplina));
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: pal.surfaceSubtle,
          child: Container(
            width: 220,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: pal.border)),
            ),
            child: Column(
            children: [
              if (konfig.locenaGostujocaKonkurenca)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Samo domači', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    value: _samoDomaci,
                    onChanged: (v) => setState(() => _samoDomaci = v),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: seznamFiltrov.length,
                  itemBuilder: (ctx, i) {
                    final item = seznamFiltrov[i];
                    final isSel = _izbranaDisciplina == item.$1;
                    return ListTile(
                      selected: isSel,
                      selectedTileColor: cs.primary.withValues(alpha: 0.14),
                      title: Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          color: isSel ? cs.primary : null,
                        ),
                      ),
                      onTap: () => setState(() => _izbranaDisciplina = item.$1),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: TacticalCard(
              padding: const EdgeInsets.all(14),
              child: LayoutBuilder(
                builder: (ctx, c) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: c.maxWidth - 28),
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(cs.primary.withValues(alpha: 0.1)),
                  columns: [
                    const DataColumn(label: Text('Mesto', style: TextStyle(fontWeight: FontWeight.bold))),
                    const DataColumn(label: Text('Št.', style: TextStyle(fontWeight: FontWeight.bold))),
                    const DataColumn(label: Text('Tekmovalec', style: TextStyle(fontWeight: FontWeight.bold))),
                    const DataColumn(label: Text('Kategorija', style: TextStyle(fontWeight: FontWeight.bold))),
                    if (_izbranaDisciplina == 'ocena_teze') ...[
                      const DataColumn(label: Text('Ocena (kg)', style: TextStyle(fontWeight: FontWeight.bold))),
                      const DataColumn(label: Text('Odstopanje (kg)', style: TextStyle(fontWeight: FontWeight.bold))),
                    ] else ...[
                      DataColumn(
                        label: Text(
                          _izbranaDisciplina == 'skupno' ? 'Skupaj Točk' : 'Točke',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      DataColumn(
                        label: Text(
                          _izbranaDisciplina == 'skupno' ? 'Skupni Čas' : 'Čas (s)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (_izbranaDisciplina == 'skupno' || _izbranaDisciplina == 'balon')
                        const DataColumn(label: Text('Podrt Balon', style: TextStyle(fontWeight: FontWeight.bold))),
                      const DataColumn(label: Text('Izjava', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                  ],
                  rows: List.generate(sortirani.length, (i) {
                    final t = sortirani[i];
                    final maxBalon = konfig.balonMaxTocke;
                    final jeGost = jeTekmovalecGost(t, konfig);
                    return DataRow(
                      color: i < 3 ? WidgetStateProperty.all(Colors.amber.withValues(alpha: 0.12 - (i * 0.03))) : null,
                      cells: [
                        DataCell(Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.bold))),
                        DataCell(CircleAvatar(radius: 13, child: Text('${t.startnaSt}', style: const TextStyle(fontSize: 11)))),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${t.ime} ${t.priimek} (${t.ekipa.isEmpty ? '-' : t.ekipa})', style: const TextStyle(fontWeight: FontWeight.w600)),
                              if (jeGost) ...[
                                const SizedBox(width: 6),
                                const TacticalStatusBadge(label: 'GOST', color: Colors.blueAccent),
                              ],
                            ],
                          ),
                        ),
                        DataCell(Text(kategorijaNaziv(t.kategorija))),
                        if (_izbranaDisciplina == 'ocena_teze') ...[
                          DataCell(Text((t.ocenaTezeHlodaKg ?? 0).toStringAsFixed(2))),
                          DataCell(
                            Text(
                              ((t.ocenaTezeHlodaKg ?? 0) - konfig.dejanskaTezaHlodaKg).abs().toStringAsFixed(2),
                              style: TextStyle(fontWeight: FontWeight.bold, color: cs.primary),
                            ),
                          ),
                        ] else ...[
                          DataCell(
                            AnimatedScoreCounter(
                              value: _izbranaDisciplina == 'skupno' ? t.skupajTocke : t.tockeZaDisciplino(_izbranaDisciplina),
                              style: TextStyle(color: cs.primary, fontWeight: FontWeight.w900, fontSize: 16),
                            ),
                          ),
                          DataCell(
                            Text(
                              '${(_izbranaDisciplina == 'skupno' ? t.skupajCas : t.casZaDisciplino(_izbranaDisciplina)).toStringAsFixed(2)} s',
                              style: TacticalTheme.tabular(TextStyle(color: pal.textPrimary)),
                            ),
                          ),
                          if (_izbranaDisciplina == 'skupno' || _izbranaDisciplina == 'balon')
                            DataCell(
                              TacticalStatusBadge(
                                label: t.balon == maxBalon ? 'DA' : 'NE',
                                color: t.balon == maxBalon ? Colors.green : Colors.redAccent,
                              ),
                            ),
                          DataCell(
                            TacticalStatusBadge(
                              label: t.izjavaPodpisana ? 'DA' : 'NE',
                              color: t.izjavaPodpisana ? Colors.green : Colors.redAccent,
                            ),
                          ),
                        ],
                      ],
                    );
                  }),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Zavihek ekipnih rezultatov: združi tekmovalce po ekipi preko skupne funkcije izracunajEkipnoLestvico.
class ZavihekEkipno extends StatefulWidget {
  final Tekmovanje tekma;

  const ZavihekEkipno({super.key, required this.tekma});

  @override
  State<ZavihekEkipno> createState() => _ZavihekEkipnoState();
}

class _ZavihekEkipnoState extends State<ZavihekEkipno> {
  bool _samoDomaci = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final konfig = widget.tekma.konfiguracija;

    final ekipnoList = izracunajEkipnoLestvico(
      widget.tekma.tekmovalci,
      konfig,
      samoDomaci: _samoDomaci,
    );

    if (ekipnoList.isEmpty) {
      return const Center(
        child: Text('Noben tekmovalec še ni dodeljen ekipi.', style: TextStyle(fontSize: 16, fontStyle: FontStyle.italic)),
      );
    }

    final maxTocke = ekipnoList.first.skupajTocke > 0 ? ekipnoList.first.skupajTocke : 1;

    return Column(
      children: [
        if (konfig.locenaGostujocaKonkurenca)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Prikaži samo domače ekipe'),
                  selected: _samoDomaci,
                  onSelected: (v) => setState(() => _samoDomaci = v),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(18),
            itemCount: ekipnoList.length,
            itemBuilder: (context, index) {
              final ek = ekipnoList[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TacticalCard(
                  borderColor: index == 0 ? Colors.amber : null,
                  backgroundColor: index == 0 ? Colors.amber.withValues(alpha: 0.08) : null,
                  child: ExpansionTile(
                    leading: CircleAvatar(
                      backgroundColor: index == 0 ? Colors.amber : cs.primary,
                      foregroundColor: index == 0 ? Colors.black : Colors.white,
                      child: Text('${index + 1}.', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    title: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(ek.ekipa, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                        if (ek.jeGost && konfig.locenaGostujocaKonkurenca)
                          const TacticalStatusBadge(label: 'GOSTUJOČA EKIPA', color: Colors.blueAccent),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: (ek.skupajTocke / maxTocke).clamp(0.0, 1.0),
                            minHeight: 5,
                            valueColor: AlwaysStoppedAnimation<Color>(index == 0 ? Colors.amber : cs.primary),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Upoštevani najboljši ${ek.upostevaniClani.length} člani • Skupaj: ${ek.skupajTocke} točk',
                          style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    children: ek.vsiClani
                        .map(
                          (t) => ListTile(
                            leading: CircleAvatar(radius: 13, child: Text('${t.startnaSt}', style: const TextStyle(fontSize: 11))),
                            title: Text('${t.ime} ${t.priimek}'),
                            subtitle: Text('Skupni čas: ${t.skupajCas.toStringAsFixed(2)} s'),
                            trailing: Text('${t.skupajTocke} t', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          ),
                        )
                        .toList(),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
