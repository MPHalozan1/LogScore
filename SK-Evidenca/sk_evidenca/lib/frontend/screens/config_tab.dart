// ============================================================================
// FILE: lib/frontend/screens/config_tab.dart
// ROLE: Urejevalnik pravil tekmovanja in konfiguracije: preklop med zaklenjenim
//       uradnim profilom Državno (TipTekmovanja.drzavno -> uveljaviDrzavnaPravila)
//       in prilagodljivim Lokalno (TipTekmovanja.lokalno), urejanje aktivnih
//       disciplin, časov/točk, revialne ocene teže hloda, gostujočih ekip,
//       upravljanje predlog pravil (PredlogaPravil) ter vgrajene nastavitve videza.
// LAYER & APP: SK-Evidenca, Frontend (Tab Screen)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca, NavigationRail indeks 5)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovanje, KonfiguracijaTekmovanja, PredlogaPravil)
//   - lib/backend/pravilnik_presets.dart (TipTekmovanja, kDisciplineIds, kDisciplineNazivi)
//   - lib/backend/tekmovanje_provider.dart (posodobiKonfiguracijo, posodobiPodatke, shraniPredlogoPravil, izbrisiPredlogoPravil, predlogePravil, server)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge, AppearanceSettingsContent)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.tabular)
// CROSS-APP LINKS:
//   - Vsak klic provider.posodobiKonfiguracijo(...) poveča verzijaKonfiguracije;
//     ZGS-Sodnik (PovezavaProvider) preko periodičnega GET /api/tekma in
//     heartbeat preverjanja zazna novo verzijo ter samodejno posodobi pravila
//     ocenjevanja in vidne discipline na telefonih sodnikov.
// ============================================================================
//**************
// lib/frontend/screens/config_tab.dart *
// Prenovljen urejevalnik pravil tekmovanja (Državno ZGS / IALC 2022 *
// ali prilagodljivo Lokalno / Strojni krožek) s sledenjem sprememb, *
// predlogami pravil, nastavitvami videza in sinhronizacijo s sodniki *
//**************

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';
import '../widgets/tactical_widgets.dart';

// Zavihek za nastavitve pravilnika tekmovanja in videza; hrani lokalne TextEditingController-je
// in zastavico _imaNeshranjeneSpremembe, ki se ponastavi ob shranjevanju ali zamenjavi tekmovanja.
class ZavihekKonfiguracija extends StatefulWidget {
  final Tekmovanje tekma;
  final TekmovanjeProvider provider;

  const ZavihekKonfiguracija({
    super.key,
    required this.tekma,
    required this.provider,
  });

  @override
  State<ZavihekKonfiguracija> createState() => _ZavihekKonfiguracijaState();
}

class _ZavihekKonfiguracijaState extends State<ZavihekKonfiguracija> {
  late TextEditingController _nazivC;
  late TextEditingController _organizatorC;
  late TextEditingController _krajC;
  late TextEditingController _balonCasC;
  late TextEditingController _balonPoljaC;
  late TextEditingController _zasekOptC;
  late TextEditingController _zasekMaxC;
  late TextEditingController _klescKolickiC;
  late TextEditingController _klescOsnC;
  late TextEditingController _claniEkipeC;
  late TextEditingController _gostujoceEkipeC;
  late TextEditingController _tezaHlodaC;

  String _zadnjiTekmaId = '';
  bool _imaNeshranjeneSpremembe = false;
  bool _programmaticSync = false;
  String? _napakaVnosa;

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  @override
  void didUpdateWidget(covariant ZavihekKonfiguracija oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tekma.id != _zadnjiTekmaId) {
      _disposeControllers();
      _initControllers();
      _imaNeshranjeneSpremembe = false;
    }
  }

  void _oznacenoSpremenjeno() {
    if (_programmaticSync || _imaNeshranjeneSpremembe) return;
    if (mounted) {
      setState(() => _imaNeshranjeneSpremembe = true);
    }
  }

  void _initControllers() {
    _zadnjiTekmaId = widget.tekma.id;
    final k = widget.tekma.konfiguracija;
    _nazivC = TextEditingController(text: k.nazivTekmovanja);
    _organizatorC = TextEditingController(text: k.organizator);
    _krajC = TextEditingController(text: k.kraj);
    _balonCasC = TextEditingController(text: k.balonMaxCasSek.toString());
    _balonPoljaC = TextEditingController(text: k.balonPoljaTocke.join(', '));
    _zasekOptC = TextEditingController(text: k.zasekOptimalniCasSek.toString());
    _zasekMaxC = TextEditingController(text: k.zasekMaxCasSek.toString());
    _klescKolickiC = TextEditingController(text: k.klescenjeSteviloKolickov.toString());
    _klescOsnC = TextEditingController(text: k.klescenjeOsnovneTocke.toString());
    _claniEkipeC = TextEditingController(text: k.steviloClanovEkipe.toString());
    _gostujoceEkipeC = TextEditingController(text: k.gostujoceEkipe.join(', '));
    _tezaHlodaC = TextEditingController(text: k.dejanskaTezaHlodaKg.toStringAsFixed(1));

    for (final c in [
      _nazivC,
      _organizatorC,
      _krajC,
      _balonCasC,
      _balonPoljaC,
      _zasekOptC,
      _zasekMaxC,
      _klescKolickiC,
      _klescOsnC,
      _claniEkipeC,
      _gostujoceEkipeC,
      _tezaHlodaC,
    ]) {
      c.addListener(_oznacenoSpremenjeno);
    }
  }

  void _disposeControllers() {
    _nazivC.dispose();
    _organizatorC.dispose();
    _krajC.dispose();
    _balonCasC.dispose();
    _balonPoljaC.dispose();
    _zasekOptC.dispose();
    _zasekMaxC.dispose();
    _klescKolickiC.dispose();
    _klescOsnC.dispose();
    _claniEkipeC.dispose();
    _gostujoceEkipeC.dispose();
    _tezaHlodaC.dispose();
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  // Posodobi vsa tekstovna polja iz widget.tekma.konfiguracija brez proženja _imaNeshranjeneSpremembe.
  void _sinhronizirajTekstovneKontrolerje() {
    _programmaticSync = true;
    final k = widget.tekma.konfiguracija;
    _nazivC.text = k.nazivTekmovanja;
    _organizatorC.text = k.organizator;
    _krajC.text = k.kraj;
    _balonCasC.text = k.balonMaxCasSek.toString();
    _balonPoljaC.text = k.balonPoljaTocke.join(', ');
    _zasekOptC.text = k.zasekOptimalniCasSek.toString();
    _zasekMaxC.text = k.zasekMaxCasSek.toString();
    _klescKolickiC.text = k.klescenjeSteviloKolickov.toString();
    _klescOsnC.text = k.klescenjeOsnovneTocke.toString();
    _claniEkipeC.text = k.steviloClanovEkipe.toString();
    _gostujoceEkipeC.text = k.gostujoceEkipe.join(', ');
    _tezaHlodaC.text = k.dejanskaTezaHlodaKg.toStringAsFixed(1);
    _programmaticSync = false;
  }

  // Preklopi profil med Državno (uveljaviDrzavnaPravila zaklene vse parametre na ZGS/IALC 2022)
  // in Lokalno, nato takoj posodobi konfiguracijo (dvigne verzijaKonfiguracije za ZGS-Sodnik).
  void _preklopiProfil(TipTekmovanja novTip) {
    final k = widget.tekma.konfiguracija.copyWith(
      tip: novTip,
      nazivTekmovanja: _nazivC.text.trim().isEmpty ? null : _nazivC.text.trim(),
      organizator: _organizatorC.text.trim().isEmpty ? null : _organizatorC.text.trim(),
      kraj: _krajC.text.trim().isEmpty ? null : _krajC.text.trim(),
    );
    if (novTip == TipTekmovanja.drzavno) {
      k.uveljaviDrzavnaPravila();
    }
    widget.provider.posodobiKonfiguracijo(k);
    setState(() {
      _sinhronizirajTekstovneKontrolerje();
      _imaNeshranjeneSpremembe = false;
    });
  }

  // Razčleni in omeji (clamp) vse vnosne parametre, sestavi novo KonfiguracijaTekmovanja
  // in pokliče provider.posodobiKonfiguracijo(...) za zapis ter dvig verzijaKonfiguracije.
  void _shraniSpremembe({bool prikaziObvestilo = true}) {
    final star = widget.tekma.konfiguracija;
    final surovaPolja = _balonPoljaC.text
        .split(RegExp(r'[,;\s]+'))
        .where((e) => e.trim().isNotEmpty)
        .toList();
    final parsedPolja = surovaPolja
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
    final ociscenaPolja = KonfiguracijaTekmovanja.ocistiBalonPolja(parsedPolja);
    if (surovaPolja.length != parsedPolja.length || ociscenaPolja.isEmpty) {
      setState(() {
        _napakaVnosa = 'Balon polja točk morajo vsebovati pozitivna cela števila (npr. 45, 30, 20, 10, 5).';
      });
      return;
    }

    final optZasek = (int.tryParse(_zasekOptC.text.trim()) ?? star.zasekOptimalniCasSek).clamp(30, 600);
    final maxZasek = (int.tryParse(_zasekMaxC.text.trim()) ?? star.zasekMaxCasSek).clamp(optZasek, 600);
    final gostje = _gostujoceEkipeC.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final posodobljena = star.copyWith(
      nazivTekmovanja: _nazivC.text.trim().isEmpty ? star.nazivTekmovanja : _nazivC.text.trim(),
      organizator: _organizatorC.text.trim().isEmpty ? star.organizator : _organizatorC.text.trim(),
      kraj: _krajC.text.trim(),
      balonMaxCasSek: (int.tryParse(_balonCasC.text.trim()) ?? star.balonMaxCasSek).clamp(10, 300),
      balonPoljaTocke: ociscenaPolja,
      zasekOptimalniCasSek: optZasek,
      zasekMaxCasSek: maxZasek,
      klescenjeSteviloKolickov: (int.tryParse(_klescKolickiC.text.trim()) ?? star.klescenjeSteviloKolickov).clamp(5, 100),
      klescenjeOsnovneTocke: (int.tryParse(_klescOsnC.text.trim()) ?? star.klescenjeOsnovneTocke).clamp(0, 1000),
      steviloClanovEkipe: (int.tryParse(_claniEkipeC.text.trim()) ?? star.steviloClanovEkipe).clamp(1, 20),
      gostujoceEkipe: gostje,
      dejanskaTezaHlodaKg: double.tryParse(_tezaHlodaC.text.replaceAll(',', '.')) ?? star.dejanskaTezaHlodaKg,
    );
    _napakaVnosa = null;
    widget.provider.posodobiKonfiguracijo(posodobljena);
    setState(() {
      _sinhronizirajTekstovneKontrolerje();
      _imaNeshranjeneSpremembe = false;
    });
    if (prikaziObvestilo && mounted) {
      final pal = EditorialPalette.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pravila shranjena (verzija ${widget.tekma.konfiguracija.verzijaKonfiguracije}) in pripravljena za sinhronizacijo s telefoni ZGS-Sodnik.',
          ),
          backgroundColor: pal.success,
        ),
      );
    }
  }

  // Pomožnik za +/- gumbke v _StepperNumberField z omejitvijo [minV, maxV].
  void _prilagodiStevilo(TextEditingController ctrl, int delta, int minV, int maxV) {
    final trenutna = int.tryParse(ctrl.text.trim()) ?? minV;
    final nova = (trenutna + delta).clamp(minV, maxV);
    ctrl.text = nova.toString();
  }

  // Odpre dialog za poimenovanje in shranjevanje trenutne konfiguracije kot PredlogaPravil
  // preko provider.shraniPredlogoPravil (shranjeno v SharedPreferences pod 'pravilnik_predloge').
  Future<void> _pokaziDialogShraniPredlogo() async {
    final imeC = TextEditingController();
    final ime = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Shrani predlogo pravil'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: imeC,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Ime predloge (npr. SK Žetalanec - Pokal)',
              prefixIcon: Icon(Icons.bookmark_add_outlined),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Prekliči')),
          FilledButton(
            onPressed: () {
              if (imeC.text.trim().isNotEmpty) {
                Navigator.pop(c, imeC.text.trim());
              }
            },
            child: const Text('Shrani predlogo'),
          ),
        ],
      ),
    );
    imeC.dispose();
    if (ime != null) {
      _shraniSpremembe(prikaziObvestilo: false);
      widget.provider.shraniPredlogoPravil(ime, widget.tekma.konfiguracija);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Predloga »$ime« je shranjena.'),
            backgroundColor: EditorialPalette.of(context).success,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.tekma.konfiguracija;
    final jeDrzavno = k.tip == TipTekmovanja.drzavno;
    final pal = EditorialPalette.of(context);
    final d = widget.tekma.datum;
    final stPovezanih = widget.provider.server.povezaneNaprave.length;

    return Column(
      children: [
        // Zgornja lepljiva akcijska vrstica s statusom sinhronizacije
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: BoxDecoration(
            color: pal.surface,
            border: Border(bottom: BorderSide(color: pal.border)),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: LayoutBuilder(
                builder: (ctx, c) {
                  final statusWidgets = Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        _imaNeshranjeneSpremembe ? Icons.edit_note_rounded : Icons.cloud_done_outlined,
                        color: _imaNeshranjeneSpremembe ? pal.warning : pal.success,
                        size: 20,
                      ),
                      Text(
                        _imaNeshranjeneSpremembe
                            ? 'Neshranjene spremembe pravilnika'
                            : 'Pravilnik shranjen in pripravljen (v${k.verzijaKonfiguracije})',
                        style: TacticalTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: _imaNeshranjeneSpremembe ? pal.warning : pal.textPrimary,
                          ),
                        ),
                      ),
                      TacticalStatusBadge(
                        label: stPovezanih > 0
                            ? 'Povezanih sodnikov: $stPovezanih'
                            : 'Samodejni prenos ob prijavi sodnika',
                        color: stPovezanih > 0 ? pal.success : pal.textSecondary,
                        icon: Icons.sync_rounded,
                      ),
                    ],
                  );
                  final saveBtn = FilledButton.icon(
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Shrani in sinhroniziraj s sodniki'),
                    onPressed: () => _shraniSpremembe(),
                  );

                  if (c.maxWidth < 760) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [statusWidgets, const SizedBox(height: 10), saveBtn],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: statusWidgets),
                      const SizedBox(width: 14),
                      saveBtn,
                    ],
                  );
                },
              ),
            ),
          ),
        ),

        // Glavna vsebina nastavitev v zračnih karticah
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Preklopnik profila tekmovanja
                    Text(
                      'Profil pravilnika tekmovanja',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: pal.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Izberite zaklenjeni uradni pravilnik ZGS / IALC 2022 ali prilagodljivi profil za lokalno tekmovanje.',
                      style: TextStyle(fontSize: 13, color: pal.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final cardDrzavno = TacticalCard(
                          borderColor: jeDrzavno ? pal.warning : pal.border,
                          backgroundColor: jeDrzavno ? pal.warning.withValues(alpha: 0.06) : pal.surface,
                          padding: const EdgeInsets.all(18),
                          onTap: () => _preklopiProfil(TipTekmovanja.drzavno),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.lock_outline, size: 19, color: jeDrzavno ? pal.warning : pal.textSecondary),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Državno tekmovanje (ZGS / IALC 2022)',
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                    ),
                                  ),
                                  if (jeDrzavno)
                                    TacticalStatusBadge(
                                      label: 'Zaklenjeno po pravilniku',
                                      color: pal.warning,
                                      icon: Icons.verified_outlined,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Uradne vrednosti brez možnosti urejanja: Balon 45 s (45/30/20/10/5/0), Zasek 120 s / 90 s, Kleščenje 30 količkov (200 osn. točk), ekipa 3 člani.',
                                style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                              ),
                            ],
                          ),
                        );

                        final cardLokalno = TacticalCard(
                          borderColor: !jeDrzavno ? pal.primary : pal.border,
                          backgroundColor: !jeDrzavno ? pal.primary.withValues(alpha: 0.06) : pal.surface,
                          padding: const EdgeInsets.all(18),
                          onTap: () => _preklopiProfil(TipTekmovanja.lokalno),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.tune_rounded, size: 19, color: !jeDrzavno ? pal.primary : pal.textSecondary),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Lokalno / Strojni krožek (Prilagodljivo)',
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                    ),
                                  ),
                                  if (!jeDrzavno)
                                    TacticalStatusBadge(
                                      label: 'AKTIVEN',
                                      color: pal.primary,
                                      filled: true,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Popolna prilagoditev disciplin, časovnih omejitev, točkovnih polj pri Balonu, revialne ocene teže hloda, velikosti ekip in ločevanja gostov.',
                                style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                              ),
                            ],
                          ),
                        );

                        if (c.maxWidth < 780) {
                          return Column(children: [cardDrzavno, const SizedBox(height: 12), cardLokalno]);
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: cardDrzavno),
                            const SizedBox(width: 14),
                            Expanded(child: cardLokalno),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),

                    // 2. Osnovni podatki tekmovanja
                    TacticalCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SekcijaNaslov(
                            ikona: Icons.emoji_events_outlined,
                            naslov: '1. Osnovni podatki tekmovanja',
                            podnaslov: 'Naziv, organizator, prizorišče in datum se prikažejo na PDF kartonih, Excelu in Live TV.',
                          ),
                          const SizedBox(height: 14),
                          LayoutBuilder(
                            builder: (ctx, c) {
                              final datePicker = InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () async {
                                  final pick = await showDatePicker(
                                    context: context,
                                    initialDate: widget.tekma.datum,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2100),
                                  );
                                  if (pick != null) {
                                    setState(() => widget.tekma.datum = pick);
                                    widget.provider.posodobiPodatke();
                                  }
                                },
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Datum tekmovanja',
                                    prefixIcon: Icon(Icons.calendar_today_outlined),
                                  ),
                                  child: Text(
                                    '${d.day}.${d.month}.${d.year}',
                                    style: TacticalTheme.tabular(const TextStyle(fontSize: 14)),
                                  ),
                                ),
                              );

                              if (c.maxWidth < 760) {
                                return Column(
                                  children: [
                                    TextField(
                                      controller: _nazivC,
                                      decoration: const InputDecoration(labelText: 'Naziv tekmovanja', prefixIcon: Icon(Icons.title)),
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _organizatorC,
                                      decoration: const InputDecoration(labelText: 'Organizator (npr. Strojni krožek Žetalanec)', prefixIcon: Icon(Icons.business_outlined)),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _krajC,
                                            decoration: const InputDecoration(labelText: 'Kraj / Prizorišče', prefixIcon: Icon(Icons.location_on_outlined)),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(child: datePicker),
                                      ],
                                    ),
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: TextField(
                                      controller: _nazivC,
                                      decoration: const InputDecoration(labelText: 'Naziv tekmovanja', prefixIcon: Icon(Icons.title)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 3,
                                    child: TextField(
                                      controller: _organizatorC,
                                      decoration: const InputDecoration(labelText: 'Organizator', prefixIcon: Icon(Icons.business_outlined)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _krajC,
                                      decoration: const InputDecoration(labelText: 'Kraj', prefixIcon: Icon(Icons.location_on_outlined)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(flex: 2, child: datePicker),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 3 & 4. Aktivne discipline in Parametri točkovanja
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final cardDiscipline = TacticalCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _SekcijaNaslov(
                                      ikona: Icons.checklist_rounded,
                                      naslov: '2. Aktivne discipline',
                                      podnaslov: 'Vklopi ali izklopi posamezne discipline za to tekmovanje.',
                                    ),
                                  ),
                                  if (jeDrzavno) Icon(Icons.lock_outline, size: 18, color: pal.warning),
                                ],
                              ),
                              const Divider(height: 22),
                              ...kDisciplineIds.map((id) {
                                final aktivna = k.aktivneDiscipline[id] ?? true;
                                return SwitchListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(kDisciplineNazivi[id] ?? id, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  value: aktivna,
                                  onChanged: jeDrzavno
                                      ? null
                                      : (v) {
                                          k.aktivneDiscipline[id] = v;
                                          widget.provider.posodobiKonfiguracijo(k);
                                        },
                                );
                              }),
                              const Divider(height: 18),
                              SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Revialna: Ocena teže hloda', style: TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: const Text('Doda zavihek v Excel in vnosno polje pri tekmovalcih'),
                                value: k.vklopiOcenoTezeHloda,
                                onChanged: jeDrzavno
                                    ? null
                                    : (v) {
                                        k.vklopiOcenoTezeHloda = v;
                                        widget.provider.posodobiKonfiguracijo(k);
                                      },
                              ),
                              if (k.vklopiOcenoTezeHloda) ...[
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _tezaHlodaC,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Izmerjena dejanska teža hloda (kg)',
                                    prefixIcon: Icon(Icons.scale_outlined),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );

                        final cardParametri = TacticalCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: _SekcijaNaslov(
                                      ikona: Icons.tune_rounded,
                                      naslov: '3. Parametri točkovanja & ekipe',
                                      podnaslov: 'Časovne omejitve, točke polj in pravila ekipnega seštevka.',
                                    ),
                                  ),
                                  if (jeDrzavno)
                                    TacticalStatusBadge(label: 'Zaklenjeno', color: pal.warning, icon: Icons.lock_outline),
                                ],
                              ),
                              const Divider(height: 22),

                              // Balon čas + hitri gumbi
                              Row(
                                children: [
                                  Expanded(
                                    child: _StepperNumberField(
                                      controller: _balonCasC,
                                      label: 'Balon max čas (s)',
                                      enabled: !jeDrzavno,
                                      onStep: (d) => _prilagodiStevilo(_balonCasC, d, 10, 300),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  if (!jeDrzavno)
                                    Wrap(
                                      spacing: 6,
                                      children: [
                                        ActionChip(label: const Text('45 s'), onPressed: () => _balonCasC.text = '45'),
                                        ActionChip(label: const Text('60 s'), onPressed: () => _balonCasC.text = '60'),
                                      ],
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _balonPoljaC,
                                enabled: !jeDrzavno,
                                style: TacticalTheme.tabular(const TextStyle(fontSize: 14)),
                                decoration: InputDecoration(
                                  labelText: 'Balon polja točk (od središča navzven)',
                                  helperText: 'Primer ZGS 2022: 45, 30, 20, 10, 5',
                                  errorText: _napakaVnosa,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: _StepperNumberField(
                                      controller: _zasekOptC,
                                      label: 'Zasek opt. čas (60 t)',
                                      enabled: !jeDrzavno,
                                      onStep: (d) => _prilagodiStevilo(_zasekOptC, d, 30, 600),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _StepperNumberField(
                                      controller: _zasekMaxC,
                                      label: 'Zasek mejni čas (0 t)',
                                      enabled: !jeDrzavno,
                                      onStep: (d) => _prilagodiStevilo(_zasekMaxC, d, 30, 600),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: _StepperNumberField(
                                      controller: _klescKolickiC,
                                      label: 'Kleščenje količkov',
                                      enabled: !jeDrzavno,
                                      onStep: (d) => _prilagodiStevilo(_klescKolickiC, d, 5, 100),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _StepperNumberField(
                                      controller: _klescOsnC,
                                      label: 'Kleščenje osn. točke',
                                      enabled: !jeDrzavno,
                                      onStep: (d) => _prilagodiStevilo(_klescOsnC, d, 0, 1000),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _StepperNumberField(
                                      controller: _claniEkipeC,
                                      label: 'Članov ekipe',
                                      enabled: !jeDrzavno,
                                      onStep: (d) => _prilagodiStevilo(_claniEkipeC, d, 1, 20),
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 22),
                              SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Ločena gostujoča konkurenca (Excel stolpci P–Z)'),
                                subtitle: const Text('Gostujoče ekipe (npr. SIDG) izloči v vzporedno domačo lestvico'),
                                value: k.locenaGostujocaKonkurenca,
                                onChanged: (v) {
                                  widget.provider.posodobiKonfiguracijo(
                                    k.copyWith(locenaGostujocaKonkurenca: v),
                                  );
                                },
                              ),
                              if (k.locenaGostujocaKonkurenca) ...[
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _gostujoceEkipeC,
                                  decoration: const InputDecoration(
                                    labelText: 'Imena gostujočih ekip (ločena z vejico)',
                                    prefixIcon: Icon(Icons.outlined_flag),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Opozorilo brez podpisane izjave ali 1. pomoči (Pravilnik)'),
                                value: k.blokirajBrezIzjaveAliPrvePomoci,
                                onChanged: jeDrzavno
                                    ? null
                                    : (v) {
                                        widget.provider.posodobiKonfiguracijo(
                                          k.copyWith(blokirajBrezIzjaveAliPrvePomoci: v),
                                        );
                                      },
                              ),
                            ],
                          ),
                        );

                        if (c.maxWidth < 920) {
                          return Column(children: [cardDiscipline, const SizedBox(height: 16), cardParametri]);
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: cardDiscipline),
                            const SizedBox(width: 18),
                            Expanded(flex: 7, child: cardParametri),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 18),

                    // 5 & 6. Predloge pravil in Videz aplikacije
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final cardPredloge = TacticalCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: _SekcijaNaslov(
                                      ikona: Icons.bookmarks_outlined,
                                      naslov: '4. Predloge pravil (Presets)',
                                      podnaslov: 'Shranite trenutne nastavitve za ponovno uporabo.',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                                    label: const Text('Shrani kot predlogo'),
                                    onPressed: _pokaziDialogShraniPredlogo,
                                  ),
                                ],
                              ),
                              const Divider(height: 20),
                              if (widget.provider.predlogePravil.isEmpty)
                                Text(
                                  'Še nimate shranjenih predlog. Trenutna lokalna pravila lahko shranite z enim klikom.',
                                  style: TextStyle(fontStyle: FontStyle.italic, color: pal.textSecondary, fontSize: 13),
                                )
                              else
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: widget.provider.predlogePravil.map((p) {
                                  // Klik na čip naloži shranjeno PredlogaPravil v aktivno tekmo in dvigne verzijaKonfiguracije;
                                  // klik na X izbriše predlogo iz SharedPreferences.
                                  return InputChip(
                                      avatar: const Icon(Icons.rule_folder_outlined, size: 17),
                                      label: Text(
                                        '${p.imePredloge} (${p.konfiguracija.tip == TipTekmovanja.drzavno ? 'Državno' : 'Lokalno'})',
                                      ),
                                      onPressed: () {
                                        widget.provider.posodobiKonfiguracijo(p.konfiguracija.copyWith());
                                        setState(() {
                                          _sinhronizirajTekstovneKontrolerje();
                                          _imaNeshranjeneSpremembe = false;
                                        });
                                      },
                                      onDeleted: () => widget.provider.izbrisiPredlogoPravil(p.id),
                                    );
                                  }).toList(),
                                ),
                            ],
                          ),
                        );

                        // Vgrajena kartica z nastavitvami videza (AppearanceSettingsContent iz tactical_widgets.dart).
                        final cardVidez = TacticalCard(
                          padding: const EdgeInsets.all(20),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SekcijaNaslov(
                                ikona: Icons.palette_outlined,
                                naslov: '5. Videz vmesnika',
                                podnaslov: 'Svetli/temni način, poudarna barva in gostota tabel.',
                              ),
                              Divider(height: 20),
                              AppearanceSettingsContent(),
                            ],
                          ),
                        );

                        if (c.maxWidth < 920) {
                          return Column(children: [cardPredloge, const SizedBox(height: 16), cardVidez]);
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: cardPredloge),
                            const SizedBox(width: 18),
                            Expanded(flex: 6, child: cardVidez),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Pomožna glava posamezne kartice nastavitev (ikona, naslov in kratek opis).
class _SekcijaNaslov extends StatelessWidget {
  final IconData ikona;
  final String naslov;
  final String podnaslov;

  const _SekcijaNaslov({
    required this.ikona,
    required this.naslov,
    required this.podnaslov,
  });

  @override
  Widget build(BuildContext context) {
    final pal = EditorialPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(ikona, size: 20, color: pal.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(naslov, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: pal.textPrimary)),
              const SizedBox(height: 2),
              Text(podnaslov, style: TextStyle(fontSize: 12.5, color: pal.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

// Številsko vnosno polje z vgrajenima gumboma -/+ za hitro nastavljanje parametrov pravilnika.
class _StepperNumberField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<int> onStep;

  const _StepperNumberField({
    required this.controller,
    required this.label,
    required this.enabled,
    required this.onStep,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: TacticalTheme.tabular(const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: enabled
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove, size: 16),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onStep(-1),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add, size: 16),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onStep(1),
                  ),
                ],
              )
            : null,
      ),
    );
  }
}
