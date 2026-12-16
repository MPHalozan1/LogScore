// ============================================================================
// FILE: zgs_sodnik/lib/frontend/kombiniran_rez_frontend.dart
// ROLE: Field calculator screen for Discipline II — Kombinirani rez
//       (Combined bucking cut on 2 logs, Zapisnik II). Hydrates prior
//       MeritveniZapisnik.suroveStanjeJson, binds to KombiniranRezBackend.izracunaj,
//       and propagates izgubaObracanjaLetve to Discipline I on chain/nut loss.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (DomovZaslon._odpriDisciplino when disc.id == 'komb_rez')
// OUTBOUND CONNECTIONS:
//   - lib/backend/kombiniran_rez_backend.dart (KombiniranRezVhod, HlodKombiniranPodatki,
//       KombiniranRezRezultat, KombiniranRezBackend.izracunaj)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.pridobiZapisnik, posodobiTehnikoTekmovalca)
//   - lib/backend/models.dart (TekmovalecModel, MeritveniZapisnik, VarnostneKazniModel, DisciplinaInfo, parseDoubleSl)
//   - lib/frontend/stoparica_widget.dart (SodniskaStoparicaWidget)
//   - lib/frontend/varnostne_kazni_widget.dart (RezultatHudVrstica, VarnostneKazniWidget,
//       StevecKazniVrstica, StikaloKazniVrstica, ZakljuciSpodnjaVrstica)
//   - lib/frontend/podpis_dialog_frontend.dart (ZakljuciZapisnikZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
// CROSS-APP LINKS:
//   - Built MeritveniZapisnik -> ZakljuciZapisnikZaslon -> POST /api/rezultat
//     (keys 'kombRez', 'casKombRez', and optional 'izgubaObracanjaLetve' + 'obrLetve': 0)
// ============================================================================

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../backend/kombiniran_rez_backend.dart';
import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import 'pdf_porocila_frontend.dart';
import 'podpis_dialog_frontend.dart';
import 'stoparica_widget.dart';
import 'varnostne_kazni_widget.dart';

// Calculator screen for Discipline II (Kombinirani rez).
// Manages two-log quality measurements, chainsaw group I/II timing, and special Zapisnik II
// disqualifiers (kolutNiPadelNaTla, izpadlaVerigaAliMatica -> Discipline I zeroing).
class KombiniranRezZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;

  const KombiniranRezZaslon({super.key, required this.tekmovalec});

  @override
  State<KombiniranRezZaslon> createState() => _KombiniranRezZaslonState();
}

// Owns chainsaw group, stopwatch state, HlodKombiniranPodatki for logs 1 & 2,
// special Zapisnik II switches, and Preglednica 1 safety state.
class _KombiniranRezZaslonState extends State<KombiniranRezZaslon> {
  late int _skupinaZage;
  double _cas1 = 0.0;
  double? _cas2;
  bool _uporabljenaSredina = false;
  double _koncniCas = 0.0;

  HlodKombiniranPodatki _hlod1 = const HlodKombiniranPodatki();
  HlodKombiniranPodatki _hlod2 = const HlodKombiniranPodatki();
  bool _kolutNiPadelNaTla = false;
  bool _izpadlaVerigaAliMatica = false;
  VarnostneKazniModel _varnost = const VarnostneKazniModel();
  bool _imaObstojecZapisnik = false;
  late String _zacetniVhodJson;
  bool get _imaSpremembe =>
      jsonEncode(_sestaviVhod().toJson()) != _zacetniVhodJson;
  final GlobalKey<_HlodKombiniranKarticaState> _hlod1Key =
      GlobalKey<_HlodKombiniranKarticaState>();
  final GlobalKey<_HlodKombiniranKarticaState> _hlod2Key =
      GlobalKey<_HlodKombiniranKarticaState>();

  @override
  void initState() {
    super.initState();
    _skupinaZage = widget.tekmovalec.skupinaZage;

    final provider = context.read<PovezavaProvider>();
    final obstojec =
        provider.pridobiZapisnik(widget.tekmovalec.id, 'komb_rez');
    if (obstojec != null) {
      _imaObstojecZapisnik = true;
      _cas1 = obstojec.cas1;
      _cas2 = obstojec.cas2;
      _uporabljenaSredina = obstojec.uporabljenaSredina;
      _koncniCas = obstojec.koncniCas;
      if (obstojec.suroveStanjeJson.isNotEmpty) {
        final vhod = KombiniranRezVhod.fromJson(obstojec.suroveStanjeJson);
        _skupinaZage = vhod.skupinaZage;
        _hlod1 = vhod.hlod1;
        _hlod2 = vhod.hlod2;
        _kolutNiPadelNaTla = vhod.kolutNiPadelNaTla;
        _izpadlaVerigaAliMatica = vhod.izpadlaVerigaAliMatica;
        _varnost = vhod.varnost;
      }
    } else {
      _varnost = VarnostneKazniModel(
        osebnaPrvaPomoc: widget.tekmovalec.imaPrvoPomoc,
      );
    }
    _zacetniVhodJson = jsonEncode(_sestaviVhod().toJson());
  }

  // Serializes current UI fields into KombiniranRezVhod for live scoring and persistence.
  KombiniranRezVhod _sestaviVhod() {
    return KombiniranRezVhod(
      skupinaZage: _skupinaZage,
      casSekunde: _koncniCas,
      hlod1: _hlod1,
      hlod2: _hlod2,
      kolutNiPadelNaTla: _kolutNiPadelNaTla,
      izpadlaVerigaAliMatica: _izpadlaVerigaAliMatica,
      varnost: _varnost,
    );
  }

  // Builds draft MeritveniZapisnik (propagating rez.izgubaObracanjaLetve if chain/nut dropped)
  // and pushes ZakljuciZapisnikZaslon; pops back to DomovZaslon upon confirmed save.
  void _odpriPodpis(KombiniranRezRezultat rez) {
    if (_varnost.startDovoljen &&
        (!(_hlod1Key.currentState?.soKotiVeljavni ?? true) ||
            !(_hlod2Key.currentState?.soKotiVeljavni ?? true))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vnesite vse izmerjene kote (ali odstopanja) za 1. in 2. hlod.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    final provider = context.read<PovezavaProvider>();
    final disc = DisciplinaInfo.poId('komb_rez');

    final osnutek = MeritveniZapisnik(
      idZapisnika: '${widget.tekmovalec.id}_${disc.id}',
      tekmovalecId: widget.tekmovalec.id,
      startnaSt: widget.tekmovalec.startnaSt,
      imeTekmovalca: widget.tekmovalec.ime,
      priimekTekmovalca: widget.tekmovalec.priimek,
      ekipa: widget.tekmovalec.ekipa,
      disciplinaId: disc.id,
      zapisnikOznaka: disc.zapisnikNaziv,
      disciplinaNaziv: disc.naziv,
      cas1: _cas1,
      cas2: _cas2,
      uporabljenaSredina: _uporabljenaSredina,
      koncniCas: _koncniCas,
      osebnaPrvaPomoc: _varnost.osebnaPrvaPomoc,
      skupinaZageAliMaticOpis:
          'Skupina motorne žage: ${_skupinaZage == 1 ? 'I (≤ 55 cm³)' : 'II (≥ 56 cm³)'}',
      postavkeMeritev: rez.postavke,
      varnostneKazni: _varnost,
      suroveStanjeJson: _sestaviVhod().toJson(),
      tockeCas: rez.tockeCas,
      tockeKakovost: rez.tockeKakovost,
      skPlus: rez.skPlus,
      skMinus: rez.skMinus,
      skupajTock: rez.skupajTock,
      nicTockZaNalogo: rez.nicTockZaNalogo,
      razlogNicTock: _kolutNiPadelNaTla
          ? 'Kolut ni padel na tla -> 0 točk za celotno disciplino.'
          : '',
      izgubaObracanjaLetve: rez.izgubaObracanjaLetve,
      pritozba: false,
      sodnikIme: provider.sodnik.ime,
      sodnikPriimek: provider.sodnik.priimek,
      sodnikEnota: provider.sodnik.enota,
      sodnikVloga: provider.sodnik.vloga,
      podpisSodnikaBase64: provider.sodnik.podpisSodnikaBase64,
      casovniZigIso: DateTime.now().toIso8601String(),
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ZakljuciZapisnikZaslon(osnutekZapisnika: osnutek),
      ),
    ).then((shranjeno) {
      if (shranjeno == true && mounted) {
        Navigator.pop(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Recompute Kombinirani rez totals live on every input or stopwatch update.
    final vhod = _sestaviVhod();
    final rez = KombiniranRezBackend.izracunaj(vhod);

    return PopScope(
      canPop: !_imaSpremembe,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) potrdiIzhodBrezShranjevanja(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'II. Kombinirani rez — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        body: Column(
            children: [
          RezultatHudVrstica(
            tockeCas: rez.tockeCas,
            skPlus: rez.skPlus,
            skMinus: rez.skMinus,
            skupajTock: rez.skupajTock,
            nicTock: rez.nicTockZaNalogo,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VarnostneKazniWidget(
                    vrednost: _varnost,
                    jePrvaDisciplina: false,
                    onChanged: (v) => setState(() => _varnost = v),
                  ),
                  const SizedBox(height: 10),

                  // Izbira skupine motorne žage
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Skupina motorne žage',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<int>(
                            segments: const [
                              ButtonSegment<int>(
                                value: 1,
                                label: Text('Skupina I (≤ 55 cm³ • 30 s)'),
                              ),
                              ButtonSegment<int>(
                                value: 2,
                                label: Text('Skupina II (≥ 56 cm³ • 27 s)'),
                              ),
                            ],
                            selected: <int>{_skupinaZage},
                            onSelectionChanged: (s) {
                              setState(() => _skupinaZage = s.first);
                              context
                                  .read<PovezavaProvider>()
                                  .posodobiTehnikoTekmovalca(
                                    widget.tekmovalec,
                                    skupinaZage: s.first,
                                  );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  SodniskaStoparicaWidget(
                    cas1: _cas1,
                    cas2: _cas2,
                    uporabljenaSredina: _uporabljenaSredina,
                    startDovoljen: _varnost.startDovoljen,
                    opozoriloOpis: _skupinaZage == 1
                        ? 'Optimum 30 s = 50 t'
                        : 'Optimum 27 s = 50 t',
                    onCasChanged: (koncni, c1, c2, sredina) {
                      setState(() {
                        _koncniCas = koncni;
                        _cas1 = c1;
                        _cas2 = c2;
                        _uporabljenaSredina = sredina;
                      });
                    },
                  ),
                  const SizedBox(height: 10),

                  // 1. HLOD
                  _HlodKombiniranKartica(
                    key: _hlod1Key,
                    naslov: '1. HLOD',
                    jeNovVnos: !_imaObstojecZapisnik,
                    podatki: _hlod1,
                    tockePravokotnost: rez.tockePravokotnostHlod1,
                    odstopanje: rez.odstopanjeHlod1,
                    tockeZob: rez.tockeZobHlod1,
                    zobMm: rez.zobMmHlod1,
                    onChanged: (nov) => setState(() => _hlod1 = nov),
                  ),
                  const SizedBox(height: 10),

                  // 2. HLOD
                  _HlodKombiniranKartica(
                    key: _hlod2Key,
                    naslov: '2. HLOD',
                    jeNovVnos: !_imaObstojecZapisnik,
                    podatki: _hlod2,
                    tockePravokotnost: rez.tockePravokotnostHlod2,
                    odstopanje: rez.odstopanjeHlod2,
                    tockeZob: rez.tockeZobHlod2,
                    zobMm: rez.zobMmHlod2,
                    onChanged: (nov) => setState(() => _hlod2 = nov),
                  ),
                  const SizedBox(height: 10),

                  // Posebna pravila
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'POSEBNA PRAVILA (ZAPISNIK II)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.7,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov: '8. Izpadla/blokirana veriga, odpadla matica ali pokrov',
                            odbitkiOpis:
                                '0 t za čas + izguba vseh točk v I. disciplini!',
                            vrednost: _izpadlaVerigaAliMatica,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _izpadlaVerigaAliMatica = v),
                          ),
                          StikaloKazniVrstica(
                            naslov: 'Kolut ni padel na tla',
                            odbitkiOpis: '0 točk za celotno disciplino!',
                            vrednost: _kolutNiPadelNaTla,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _kolutNiPadelNaTla = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          ZakljuciSpodnjaVrstica(
            startDovoljen: _varnost.startDovoljen,
            onZakljuci: () => _odpriPodpis(rez),
            onOdpriPdf: _imaObstojecZapisnik
                ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PdfPorocilaZaslon(
                          tekmovalec: widget.tekmovalec,
                          zacetnaDisciplinaId: 'komb_rez',
                        ),
                      ),
                    )
                : null,
          ),
        ],
      ),
      ),
    );
  }
}

// Per-log input card for 1. HLOD and 2. HLOD in Kombinirani rez (max 75 pts per log).
// Supports 4-angle vs direct deviation input for perpendicularity, mismatch step ("zob")
// on log & disc, 30-80 mm disc thickness bounds, and zone/nick counters.
class _HlodKombiniranKartica extends StatefulWidget {
  final String naslov;
  final bool jeNovVnos;
  final HlodKombiniranPodatki podatki;
  final int tockePravokotnost;
  final double odstopanje;
  final int tockeZob;
  final int zobMm;
  final ValueChanged<HlodKombiniranPodatki> onChanged;

  const _HlodKombiniranKartica({
    super.key,
    required this.naslov,
    required this.jeNovVnos,
    required this.podatki,
    required this.tockePravokotnost,
    required this.odstopanje,
    required this.tockeZob,
    required this.zobMm,
    required this.onChanged,
  });

  @override
  State<_HlodKombiniranKartica> createState() => _HlodKombiniranKarticaState();
}

// Owns TextEditingControllers for 4 angles, direct deviation, zob mm, and min/max thickness.
class _HlodKombiniranKarticaState extends State<_HlodKombiniranKartica> {
  late List<TextEditingController> _kotCtrls;
  late TextEditingController _odstCtrl;
  late TextEditingController _zobHlodCtrl;
  late TextEditingController _zobKolutCtrl;
  late TextEditingController _minDebCtrl;
  late TextEditingController _maxDebCtrl;

  bool get soKotiVeljavni {
    if (!widget.podatki.vnosPoKotih) {
      final v = double.tryParse(_odstCtrl.text.trim().replaceAll(',', '.'));
      return v != null && v >= 0.0;
    }
    return _kotCtrls.every((c) {
      final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
      return v != null && v >= 0.0 && v <= 180.0;
    });
  }

  @override
  void initState() {
    super.initState();
    _kotCtrls = List.generate(
      4,
      (i) => TextEditingController(
        text: widget.jeNovVnos ? '' : widget.podatki.koti[i].toStringAsFixed(1),
      ),
    );
    _odstCtrl = TextEditingController(
      text: widget.jeNovVnos
          ? ''
          : widget.podatki.neposrednoOdstopanje.toStringAsFixed(1),
    );
    _zobHlodCtrl = TextEditingController(
      text: widget.podatki.zobHlodMm == 0
          ? ''
          : widget.podatki.zobHlodMm.toStringAsFixed(0),
    );
    _zobKolutCtrl = TextEditingController(
      text: widget.podatki.zobKolutMm == 0
          ? ''
          : widget.podatki.zobKolutMm.toStringAsFixed(0),
    );
    _minDebCtrl = TextEditingController(
      text: widget.podatki.minDebelinaMm?.toStringAsFixed(0) ?? '',
    );
    _maxDebCtrl = TextEditingController(
      text: widget.podatki.maxDebelinaMm?.toStringAsFixed(0) ?? '',
    );
  }

  @override
  void dispose() {
    for (final c in _kotCtrls) {
      c.dispose();
    }
    _odstCtrl.dispose();
    _zobHlodCtrl.dispose();
    _zobKolutCtrl.dispose();
    _minDebCtrl.dispose();
    _maxDebCtrl.dispose();
    super.dispose();
  }

  HlodKombiniranPodatki _kopija({
    bool? vnosPoKotih,
    List<double>? koti,
    double? neposrednoOdstopanje,
    double? zobHlodMm,
    double? zobKolutMm,
    bool? rezanjePreko10CmPasu,
    int? zacetekZunaj20CmPasuStevec,
    int? zarezeGlobljeOd10MmStevec,
    double? minDebelinaMm,
    bool pocistiMinDeb = false,
    double? maxDebelinaMm,
    bool pocistiMaxDeb = false,
    bool? napacnaDebelinaKoluta,
  }) {
    final p = widget.podatki;
    return HlodKombiniranPodatki(
      vnosPoKotih: vnosPoKotih ?? p.vnosPoKotih,
      koti: koti ?? p.koti,
      neposrednoOdstopanje: neposrednoOdstopanje ?? p.neposrednoOdstopanje,
      zobHlodMm: zobHlodMm ?? p.zobHlodMm,
      zobKolutMm: zobKolutMm ?? p.zobKolutMm,
      rezanjePreko10CmPasu: rezanjePreko10CmPasu ?? p.rezanjePreko10CmPasu,
      zacetekZunaj20CmPasuStevec:
          zacetekZunaj20CmPasuStevec ?? p.zacetekZunaj20CmPasuStevec,
      zarezeGlobljeOd10MmStevec:
          zarezeGlobljeOd10MmStevec ?? p.zarezeGlobljeOd10MmStevec,
      minDebelinaMm:
          pocistiMinDeb ? null : (minDebelinaMm ?? p.minDebelinaMm),
      maxDebelinaMm:
          pocistiMaxDeb ? null : (maxDebelinaMm ?? p.maxDebelinaMm),
      napacnaDebelinaKoluta:
          napacnaDebelinaKoluta ?? p.napacnaDebelinaKoluta,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.podatki;
    final primary = Theme.of(context).colorScheme.primary;
    final int skupajHlod = widget.tockePravokotnost + widget.tockeZob;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: primary.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.naslov,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: primary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+$skupajHlod t (max 75)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Pravokotnost rezanja
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Pravokotnost: ${widget.odstopanje.toStringAsFixed(1)}° (${widget.tockePravokotnost} t)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('4 koti', style: TextStyle(fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                      selected: p.vnosPoKotih,
                      onSelected: (_) =>
                          widget.onChanged(_kopija(vnosPoKotih: true)),
                    ),
                    ChoiceChip(
                      label: const Text('Odstop. °', style: TextStyle(fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                      selected: !p.vnosPoKotih,
                      onSelected: (_) =>
                          widget.onChanged(_kopija(vnosPoKotih: false)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (p.vnosPoKotih)
              Row(
                children: List.generate(4, (i) {
                  final etikete = ['Zgoraj', 'Spodaj', 'Levo', 'Desno'];
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
                      child: TextField(
                        controller: _kotCtrls[i],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        decoration: InputDecoration(
                          labelText: etikete[i],
                          isDense: true,
                          suffixText: '°',
                        ),
                        onChanged: (val) {
                          final novKoti = List<double>.from(p.koti);
                          novKoti[i] = parseDoubleSl(val, 90.0);
                          widget.onChanged(_kopija(koti: novKoti));
                        },
                      ),
                    ),
                  );
                }),
              )
            else
              TextField(
                controller: _odstCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Največje odstopanje od 90° (npr. 1.5)',
                  suffixText: '°',
                  isDense: true,
                ),
                onChanged: (val) => widget.onChanged(
                  _kopija(neposrednoOdstopanje: parseDoubleSl(val, 0.0)),
                ),
              ),
            const SizedBox(height: 12),

            // Razlika rezov ("zob")
            Text(
              'Razlika rezov ("zob"): ${widget.zobMm} mm -> ${widget.tockeZob} t',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _zobHlodCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Zob na hlodu (mm)',
                      hintText: '0',
                      isDense: true,
                    ),
                    onChanged: (val) => widget.onChanged(
                      _kopija(zobHlodMm: max(0.0, parseDoubleSl(val, 0.0))),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _zobKolutCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Zob na kolutu (mm)',
                      hintText: '0',
                      isDense: true,
                    ),
                    onChanged: (val) => widget.onChanged(
                      _kopija(zobKolutMm: max(0.0, parseDoubleSl(val, 0.0))),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Debelina koluta 30–80 mm
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minDebCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Min debelina (mm)',
                      hintText: '≥ 30',
                      isDense: true,
                    ),
                    onChanged: (val) {
                      if (val.trim().isEmpty) {
                        widget.onChanged(_kopija(pocistiMinDeb: true));
                      } else {
                        widget.onChanged(
                          _kopija(minDebelinaMm: parseDoubleSl(val, 35.0)),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _maxDebCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Max debelina (mm)',
                      hintText: '≤ 80',
                      isDense: true,
                    ),
                    onChanged: (val) {
                      if (val.trim().isEmpty) {
                        widget.onChanged(_kopija(pocistiMaxDeb: true));
                      } else {
                        widget.onChanged(
                          _kopija(maxDebelinaMm: parseDoubleSl(val, 50.0)),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            StikaloKazniVrstica(
              naslov: 'Debelina koluta < 30 mm ali > 80 mm (ročna označba)',
              odbitkiOpis: p.jeDebelinaNapacna && !p.napacnaDebelinaKoluta
                  ? 'Avtomatsko zaznano (<30 ali >80 mm) -> -50 točk'
                  : '-50 točk',
              vrednost: p.napacnaDebelinaKoluta,
              onChanged: (v) =>
                  widget.onChanged(_kopija(napacnaDebelinaKoluta: v)),
            ),
            StikaloKazniVrstica(
              naslov: 'Rezanje preko 10-cm stranskega pasu / neujemanje',
              odbitkiOpis: '-50 točk',
              vrednost: p.rezanjePreko10CmPasu,
              onChanged: (v) =>
                  widget.onChanged(_kopija(rezanjePreko10CmPasu: v)),
            ),
            StevecKazniVrstica(
              naslov: 'Začetek reza zunaj 20-cm zgornjega pasu',
              odbitkiNaEnoto: 50,
              stevec: p.zacetekZunaj20CmPasuStevec,
              onChanged: (v) =>
                  widget.onChanged(_kopija(zacetekZunaj20CmPasuStevec: v)),
            ),
            StevecKazniVrstica(
              naslov: 'Zareza globlja od 10 mm (spodaj ali zgoraj)',
              odbitkiNaEnoto: 20,
              stevec: p.zarezeGlobljeOd10MmStevec,
              onChanged: (v) =>
                  widget.onChanged(_kopija(zarezeGlobljeOd10MmStevec: v)),
            ),
          ],
        ),
      ),
    );
  }
}
