// ============================================================================
// FILE: zgs_sodnik/lib/frontend/precizni_rez_frontend.dart
// ROLE: Field calculator screen for Discipline III — Precizni rez
//       (Precision bucking on 2 logs, Zapisnik III). Hydrates prior
//       MeritveniZapisnik.suroveStanjeJson, binds to PrecizniRezBackend.izracunaj,
//       and propagates izgubaObracanjaLetve to Discipline I on chain/nut loss.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (DomovZaslon._odpriDisciplino when disc.id == 'prec_rez')
// OUTBOUND CONNECTIONS:
//   - lib/backend/precizni_rez_backend.dart (PrecizniRezVhod, HlodPrecizniPodatki,
//       PrecizniRezRezultat, PrecizniRezBackend.izracunaj)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.pridobiZapisnik, posodobiTehnikoTekmovalca)
//   - lib/backend/models.dart (TekmovalecModel, MeritveniZapisnik, VarnostneKazniModel, DisciplinaInfo, parseDoubleSl)
//   - lib/frontend/stoparica_widget.dart (SodniskaStoparicaWidget)
//   - lib/frontend/varnostne_kazni_widget.dart (RezultatHudVrstica, VarnostneKazniWidget,
//       StevecKazniVrstica, StikaloKazniVrstica, ZakljuciSpodnjaVrstica)
//   - lib/frontend/podpis_dialog_frontend.dart (ZakljuciZapisnikZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
// CROSS-APP LINKS:
//   - Built MeritveniZapisnik -> ZakljuciZapisnikZaslon -> POST /api/rezultat
//     (keys 'precRez', 'casPrecRez', and optional 'izgubaObracanjaLetve' + 'obrLetve': 0)
// ============================================================================

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import '../backend/precizni_rez_backend.dart';
import 'pdf_porocila_frontend.dart';
import 'podpis_dialog_frontend.dart';
import 'stoparica_widget.dart';
import 'varnostne_kazni_widget.dart';

// Calculator screen for Discipline III (Precizni rez).
// Tracks 2-log perpendicularity, uncut wood remainder (0.1 mm), board cut (zareza v desko),
// and Zapisnik III disqualifiers (sawdust removal, support move, chain/nut drop -> Discipline I 0 pts).
class PrecizniRezZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;

  const PrecizniRezZaslon({super.key, required this.tekmovalec});

  @override
  State<PrecizniRezZaslon> createState() => _PrecizniRezZaslonState();
}

// Owns chainsaw group, stopwatch state, HlodPrecizniPodatki for logs 1 & 2,
// Zapisnik III special rule toggles, and Preglednica 1 safety state.
class _PrecizniRezZaslonState extends State<PrecizniRezZaslon> {
  late int _skupinaZage;
  double _cas1 = 0.0;
  double? _cas2;
  bool _uporabljenaSredina = false;
  double _koncniCas = 0.0;

  HlodPrecizniPodatki _hlod1 = const HlodPrecizniPodatki();
  HlodPrecizniPodatki _hlod2 = const HlodPrecizniPodatki();
  bool _odstranjevanjeZagovine = false;
  bool _odmikPodpornika = false;
  bool _izpadlaVerigaAliMatica = false;
  VarnostneKazniModel _varnost = const VarnostneKazniModel();
  bool _imaObstojecZapisnik = false;
  late String _zacetniVhodJson;
  bool get _imaSpremembe =>
      jsonEncode(_sestaviVhod().toJson()) != _zacetniVhodJson;
  final GlobalKey<_HlodPrecizniKarticaState> _hlod1Key =
      GlobalKey<_HlodPrecizniKarticaState>();
  final GlobalKey<_HlodPrecizniKarticaState> _hlod2Key =
      GlobalKey<_HlodPrecizniKarticaState>();

  @override
  void initState() {
    super.initState();
    _skupinaZage = widget.tekmovalec.skupinaZage;

    final provider = context.read<PovezavaProvider>();
    final obstojec =
        provider.pridobiZapisnik(widget.tekmovalec.id, 'prec_rez');
    if (obstojec != null) {
      _imaObstojecZapisnik = true;
      _cas1 = obstojec.cas1;
      _cas2 = obstojec.cas2;
      _uporabljenaSredina = obstojec.uporabljenaSredina;
      _koncniCas = obstojec.koncniCas;
      if (obstojec.suroveStanjeJson.isNotEmpty) {
        final vhod = PrecizniRezVhod.fromJson(obstojec.suroveStanjeJson);
        _skupinaZage = vhod.skupinaZage;
        _hlod1 = vhod.hlod1;
        _hlod2 = vhod.hlod2;
        _odstranjevanjeZagovine = vhod.odstranjevanjeZagovine;
        _odmikPodpornika = vhod.odmikPodpornika;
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

  // Serializes current UI state into PrecizniRezVhod for backend calculation and persistence.
  PrecizniRezVhod _sestaviVhod() {
    return PrecizniRezVhod(
      skupinaZage: _skupinaZage,
      casSekunde: _koncniCas,
      hlod1: _hlod1,
      hlod2: _hlod2,
      odstranjevanjeZagovine: _odstranjevanjeZagovine,
      odmikPodpornika: _odmikPodpornika,
      izpadlaVerigaAliMatica: _izpadlaVerigaAliMatica,
      varnost: _varnost,
    );
  }

  // Builds draft MeritveniZapisnik (propagating rez.izgubaObracanjaLetve and zero-score reason)
  // and pushes ZakljuciZapisnikZaslon; pops back to DomovZaslon when signed & saved.
  void _odpriPodpis(PrecizniRezRezultat rez) {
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
    final disc = DisciplinaInfo.poId('prec_rez');

    String razlogNic = '';
    if (_odstranjevanjeZagovine) {
      razlogNic = 'Odstranjevanje žagovine -> 0 točk za celotno nalogo.';
    } else if (_odmikPodpornika) {
      razlogNic = 'Odmik podpornika -> 0 točk za celotno nalogo.';
    }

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
      razlogNicTock: razlogNic,
      ostanekOdstopanjeMm: (_hlod1.zarezaVDesko || _hlod2.zarezaVDesko)
          ? null
          : (rez.zaokrozenOstanekHlod1 + rez.zaokrozenOstanekHlod2).toDouble(),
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
    // Recompute Precizni rez scores live on every state change to drive RezultatHudVrstica.
    final vhod = _sestaviVhod();
    final rez = PrecizniRezBackend.izracunaj(vhod);

    return PopScope(
      canPop: !_imaSpremembe,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) potrdiIzhodBrezShranjevanja(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'III. Precizni rez — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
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

                  _HlodPrecizniKartica(
                    key: _hlod1Key,
                    naslov: '1. HLOD',
                    jeNovVnos: !_imaObstojecZapisnik,
                    podatki: _hlod1,
                    tockePravokotnost: rez.tockePravokotnostHlod1,
                    odstopanje: rez.odstopanjeHlod1,
                    tockeNatancnost: rez.tockeNatancnostHlod1,
                    zaokrozenMm: rez.zaokrozenOstanekHlod1,
                    onChanged: (nov) => setState(() => _hlod1 = nov),
                  ),
                  const SizedBox(height: 10),

                  _HlodPrecizniKartica(
                    key: _hlod2Key,
                    naslov: '2. HLOD',
                    jeNovVnos: !_imaObstojecZapisnik,
                    podatki: _hlod2,
                    tockePravokotnost: rez.tockePravokotnostHlod2,
                    odstopanje: rez.odstopanjeHlod2,
                    tockeNatancnost: rez.tockeNatancnostHlod2,
                    zaokrozenMm: rez.zaokrozenOstanekHlod2,
                    onChanged: (nov) => setState(() => _hlod2 = nov),
                  ),
                  const SizedBox(height: 10),

                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'POSEBNA PRAVILA (ZAPISNIK III)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.7,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov: '7. Odstranjevanje žagovine (roka, noga, žaga)',
                            odbitkiOpis: '0 točk za celotno nalogo!',
                            vrednost: _odstranjevanjeZagovine,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _odstranjevanjeZagovine = v),
                          ),
                          StikaloKazniVrstica(
                            naslov: '8. Odmik podpornika s potiskom letve ali roko',
                            odbitkiOpis: '0 točk za celotno nalogo!',
                            vrednost: _odmikPodpornika,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _odmikPodpornika = v),
                          ),
                          StikaloKazniVrstica(
                            naslov:
                                '9. Izpadla/blokirana veriga, odpadla matica ali pokrov',
                            odbitkiOpis:
                                '0 t za čas + izguba vseh točk v I. disciplini!',
                            vrednost: _izpadlaVerigaAliMatica,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _izpadlaVerigaAliMatica = v),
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
                          zacetnaDisciplinaId: 'prec_rez',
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

// Per-log input card for 1. HLOD and 2. HLOD in Precizni rez (max 100 pts per log).
// Supports board-cut toggle (zeroes log quality while keeping time), 3-angle vs direct
// perpendicularity, 0.1 mm uncut remainder, 30-80 mm thickness bounds, and step/nick counters.
class _HlodPrecizniKartica extends StatefulWidget {
  final String naslov;
  final bool jeNovVnos;
  final HlodPrecizniPodatki podatki;
  final int tockePravokotnost;
  final double odstopanje;
  final int tockeNatancnost;
  final int zaokrozenMm;
  final ValueChanged<HlodPrecizniPodatki> onChanged;

  const _HlodPrecizniKartica({
    super.key,
    required this.naslov,
    required this.jeNovVnos,
    required this.podatki,
    required this.tockePravokotnost,
    required this.odstopanje,
    required this.tockeNatancnost,
    required this.zaokrozenMm,
    required this.onChanged,
  });

  @override
  State<_HlodPrecizniKartica> createState() => _HlodPrecizniKarticaState();
}

// Owns TextEditingControllers for 3 angles, direct deviation, remainder mm, and thickness bounds.
class _HlodPrecizniKarticaState extends State<_HlodPrecizniKartica> {
  late List<TextEditingController> _kotCtrls;
  late TextEditingController _odstCtrl;
  late TextEditingController _ostanekCtrl;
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
      3,
      (i) => TextEditingController(
        text: widget.jeNovVnos ? '' : widget.podatki.koti[i].toStringAsFixed(1),
      ),
    );
    _odstCtrl = TextEditingController(
      text: widget.jeNovVnos
          ? ''
          : widget.podatki.neposrednoOdstopanje.toStringAsFixed(1),
    );
    _ostanekCtrl = TextEditingController(
      text: widget.podatki.ostanekMm == 0
          ? ''
          : widget.podatki.ostanekMm.toStringAsFixed(1),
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
    _ostanekCtrl.dispose();
    _minDebCtrl.dispose();
    _maxDebCtrl.dispose();
    super.dispose();
  }

  HlodPrecizniPodatki _kopija({
    bool? vnosPoKotih,
    List<double>? koti,
    double? neposrednoOdstopanje,
    double? ostanekMm,
    bool? zarezaVDesko,
    double? minDebelinaMm,
    bool pocistiMinDeb = false,
    double? maxDebelinaMm,
    bool pocistiMaxDeb = false,
    bool? napacnaDebelinaKoluta,
    int? prestopStevec,
    int? zarezeGlobljeOd10MmStevec,
  }) {
    final p = widget.podatki;
    return HlodPrecizniPodatki(
      vnosPoKotih: vnosPoKotih ?? p.vnosPoKotih,
      koti: koti ?? p.koti,
      neposrednoOdstopanje: neposrednoOdstopanje ?? p.neposrednoOdstopanje,
      ostanekMm: ostanekMm ?? p.ostanekMm,
      zarezaVDesko: zarezaVDesko ?? p.zarezaVDesko,
      minDebelinaMm:
          pocistiMinDeb ? null : (minDebelinaMm ?? p.minDebelinaMm),
      maxDebelinaMm:
          pocistiMaxDeb ? null : (maxDebelinaMm ?? p.maxDebelinaMm),
      napacnaDebelinaKoluta:
          napacnaDebelinaKoluta ?? p.napacnaDebelinaKoluta,
      prestopStevec: prestopStevec ?? p.prestopStevec,
      zarezeGlobljeOd10MmStevec:
          zarezeGlobljeOd10MmStevec ?? p.zarezeGlobljeOd10MmStevec,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.podatki;
    final primary = Theme.of(context).colorScheme.primary;
    final int skupajHlod = widget.tockePravokotnost + widget.tockeNatancnost;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: p.zarezaVDesko
              ? Colors.redAccent
              : primary.withValues(alpha: 0.35),
          width: p.zarezaVDesko ? 1.8 : 1.0,
        ),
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
                    color: p.zarezaVDesko
                        ? Colors.red.withValues(alpha: 0.14)
                        : Colors.green.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    p.zarezaVDesko
                        ? 'Zarez deske -> 0 t'
                        : '+$skupajHlod t (max 100)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: p.zarezaVDesko ? Colors.redAccent : Colors.green,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Zareza v podložno desko
            StikaloKazniVrstica(
              naslov: 'Zareza v podložno desko (${widget.naslov})',
              odbitkiOpis: '0 točk za kakovost tega hloda (čas se ohrani)',
              vrednost: p.zarezaVDesko,
              kriticno: true,
              onChanged: (v) => widget.onChanged(_kopija(zarezaVDesko: v)),
            ),
            const Divider(height: 12),

            // Pravokotnost (3 meritve)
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
                      label: const Text('3 koti', style: TextStyle(fontSize: 11.5)),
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
                children: List.generate(3, (i) {
                  final etikete = ['Levo', 'Desno', 'Vrh'];
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i < 2 ? 6 : 0),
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

            // Natančnost reza (neodrezan ostanek na 0,1 mm)
            Text(
              'Natančnost reza (ostanek): zaokroženo ${widget.zaokrozenMm} mm -> ${widget.tockeNatancnost} t',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _ostanekCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Neodrezan ostanek (na 0,1 mm, npr. 0.4)',
                hintText: '0.0',
                suffixText: 'mm',
                isDense: true,
              ),
              onChanged: (val) => widget.onChanged(
                _kopija(ostanekMm: max(0.0, parseDoubleSl(val, 0.0))),
              ),
            ),
            const SizedBox(height: 12),

            // Debelina koluta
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
            StevecKazniVrstica(
              naslov: 'Prestop hloda ali podpornika',
              odbitkiNaEnoto: 50,
              stevec: p.prestopStevec,
              onChanged: (v) => widget.onChanged(_kopija(prestopStevec: v)),
            ),
            StevecKazniVrstica(
              naslov: 'Zareza v hlod globlja od 10 mm',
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
