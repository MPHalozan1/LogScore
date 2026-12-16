// ============================================================================
// FILE: zgs_sodnik/lib/frontend/klescenje_frontend.dart
// ROLE: Field calculator screen for Discipline V — Kleščenje (Delimbig,
//       Zapisnik V). Hydrates prior MeritveniZapisnik.suroveStanjeJson, binds to
//       KlescenjeBackend.izracunaj, and tracks 200-pt task completion, 30s timing,
//       and peg/stub/nick penalties.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (DomovZaslon._odpriDisciplino when disc.id == 'klescenje')
// OUTBOUND CONNECTIONS:
//   - lib/backend/klescenje_backend.dart (KlescenjeVhod, KlescenjeRezultat, KlescenjeBackend.izracunaj)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.pridobiZapisnik)
//   - lib/backend/models.dart (TekmovalecModel, MeritveniZapisnik, VarnostneKazniModel, DisciplinaInfo)
//   - lib/frontend/stoparica_widget.dart (SodniskaStoparicaWidget)
//   - lib/frontend/varnostne_kazni_widget.dart (RezultatHudVrstica, VarnostneKazniWidget,
//       StevecKazniVrstica, StikaloKazniVrstica, ZakljuciSpodnjaVrstica)
//   - lib/frontend/podpis_dialog_frontend.dart (ZakljuciZapisnikZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
// CROSS-APP LINKS:
//   - Built MeritveniZapisnik -> ZakljuciZapisnikZaslon -> POST /api/rezultat (key 'klescenje', 'casKlescenje')
// ============================================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../backend/klescenje_backend.dart';
import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import 'pdf_porocila_frontend.dart';
import 'podpis_dialog_frontend.dart';
import 'stoparica_widget.dart';
import 'varnostne_kazni_widget.dart';

// Calculator screen for Discipline V (Kleščenje).
// Tracks task completion (+200 credit pts), stopwatch time (30.0s = 200 pts baseline),
// Zapisnik V quality counters (stubs >=5mm, missed pegs, cuts >35mm, moving foot/hand),
// and Preglednica 1 safety rules.
class KlescenjeZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;

  const KlescenjeZaslon({super.key, required this.tekmovalec});

  @override
  State<KlescenjeZaslon> createState() => _KlescenjeZaslonState();
}

// Owns stopwatch state, task-completion switch, Zapisnik V penalty counters/switches,
// and Preglednica 1 safety state.
class _KlescenjeZaslonState extends State<KlescenjeZaslon> {
  double _cas1 = 0.0;
  double? _cas2;
  bool _uporabljenaSredina = false;
  double _koncniCas = 0.0;

  bool _nalogaOpravljena = true;
  int _strceljNad5MmStevec = 0;
  int _neoklescenKolicekStevec = 0;
  int _ureznineNad35MmStevec = 0;
  int _odstranjevanjeKolickovStevec = 0;
  bool _letevAliTeloCezStartnoCrto = false;
  bool _prehiterStart = false;
  int _nedovoljenoPremikanjeNogStevec = 0;
  VarnostneKazniModel _varnost = const VarnostneKazniModel();
  bool _imaObstojecZapisnik = false;
  late String _zacetniVhodJson;
  bool get _imaSpremembe =>
      jsonEncode(_sestaviVhod().toJson()) != _zacetniVhodJson;

  @override
  void initState() {
    super.initState();
    // Hydrate prior saved MeritveniZapisnik & raw KlescenjeVhod JSON if already judged.
    final provider = context.read<PovezavaProvider>();
    final obstojec =
        provider.pridobiZapisnik(widget.tekmovalec.id, 'klescenje');
    if (obstojec != null) {
      _imaObstojecZapisnik = true;
      _cas1 = obstojec.cas1;
      _cas2 = obstojec.cas2;
      _uporabljenaSredina = obstojec.uporabljenaSredina;
      _koncniCas = obstojec.koncniCas;
      if (obstojec.suroveStanjeJson.isNotEmpty) {
        final v = KlescenjeVhod.fromJson(obstojec.suroveStanjeJson);
        _nalogaOpravljena = v.nalogaOpravljena;
        _strceljNad5MmStevec = v.strceljNad5MmStevec;
        _neoklescenKolicekStevec = v.neoklescenKolicekStevec;
        _ureznineNad35MmStevec = v.ureznineNad35MmStevec;
        _odstranjevanjeKolickovStevec = v.odstranjevanjeKolickovStevec;
        _letevAliTeloCezStartnoCrto = v.letevAliTeloCezStartnoCrto;
        _prehiterStart = v.prehiterStart;
        _nedovoljenoPremikanjeNogStevec = v.nedovoljenoPremikanjeNogStevec;
        _varnost = v.varnost;
      }
    } else {
      _varnost = VarnostneKazniModel(
        osebnaPrvaPomoc: widget.tekmovalec.imaPrvoPomoc,
      );
    }
    _zacetniVhodJson = jsonEncode(_sestaviVhod().toJson());
  }

  // Serializes current UI state into KlescenjeVhod for live calculation and persistence.
  KlescenjeVhod _sestaviVhod() {
    return KlescenjeVhod(
      nalogaOpravljena: _nalogaOpravljena,
      casSekunde: _koncniCas,
      strceljNad5MmStevec: _strceljNad5MmStevec,
      neoklescenKolicekStevec: _neoklescenKolicekStevec,
      ureznineNad35MmStevec: _ureznineNad35MmStevec,
      odstranjevanjeKolickovStevec: _odstranjevanjeKolickovStevec,
      letevAliTeloCezStartnoCrto: _letevAliTeloCezStartnoCrto,
      prehiterStart: _prehiterStart,
      nedovoljenoPremikanjeNogStevec: _nedovoljenoPremikanjeNogStevec,
      varnost: _varnost,
    );
  }

  // Builds draft MeritveniZapisnik and pushes ZakljuciZapisnikZaslon;
  // pops back to DomovZaslon upon confirmed sign-off.
  void _odpriPodpis(KlescenjeRezultat rez) {
    final provider = context.read<PovezavaProvider>();
    final disc = DisciplinaInfo.poId('klescenje');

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
      skupinaZageAliMaticOpis: 'Osnovne točke: ${rez.osnovneTocke} t',
      postavkeMeritev: rez.postavke,
      varnostneKazni: _varnost,
      suroveStanjeJson: _sestaviVhod().toJson(),
      tockeCas: rez.tockeCas,
      tockeKakovost: rez.osnovneTocke,
      skPlus: rez.skPlus,
      skMinus: rez.skMinus,
      skupajTock: rez.skupajTock,
      nicTockZaNalogo: !_nalogaOpravljena || !_varnost.osebnaPrvaPomoc,
      razlogNicTock: !_nalogaOpravljena ? 'Naloga kleščenja ni opravljena.' : '',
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
    final konf = context.watch<PovezavaProvider>().konfiguracija;
    final vhod = _sestaviVhod();
    final rez = KlescenjeBackend.izracunaj(vhod, konfiguracija: konf);

    return PopScope(
      canPop: !_imaSpremembe,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) potrdiIzhodBrezShranjevanja(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'V. Kleščenje — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
          ),
        ),
        body: Column(
            children: [
          RezultatHudVrstica(
            tockeCas: rez.tockeCas,
            skPlus: rez.skPlus,
            skMinus: rez.skMinus,
            skupajTock: rez.skupajTock,
            nicTock: !_nalogaOpravljena || !_varnost.osebnaPrvaPomoc,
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
                    child: SwitchListTile(
                      dense: true,
                      title: Text(
                        '1. Naloga kleščenja opravljena (${konf.klescenjeOsnovneTocke} osn. točk • ${konf.klescenjeSteviloKolickov} količkov)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        _nalogaOpravljena
                            ? '+${konf.klescenjeOsnovneTocke} kreditnih točk'
                            : '0 točk za nalogo',
                      ),
                      value: _nalogaOpravljena,
                      onChanged: (v) => setState(() => _nalogaOpravljena = v),
                    ),
                  ),
                  const SizedBox(height: 10),

                  SodniskaStoparicaWidget(
                    cas1: _cas1,
                    cas2: _cas2,
                    uporabljenaSredina: _uporabljenaSredina,
                    startDovoljen: _varnost.startDovoljen,
                    opozoriloOpis: '30,0 s = 200 t (±2 t / 0,5 s)',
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

                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'KAZENSKE TOČKE ZA KAKOVOST (ZAPISNIK V)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 6),
                          StevecKazniVrstica(
                            naslov: '3. Štrcelj ≥ 5 mm',
                            odbitkiNaEnoto: 20,
                            stevec: _strceljNad5MmStevec,
                            onChanged: (v) =>
                                setState(() => _strceljNad5MmStevec = v),
                          ),
                          const Divider(height: 8),
                          StevecKazniVrstica(
                            naslov: '4. Neokleščen ali delno zarezan količek',
                            odbitkiNaEnoto: 30,
                            stevec: _neoklescenKolicekStevec,
                            onChanged: (v) =>
                                setState(() => _neoklescenKolicekStevec = v),
                          ),
                          const Divider(height: 8),
                          StevecKazniVrstica(
                            naslov: '5. Ureznine v deblo, daljše od 35 mm',
                            odbitkiNaEnoto: 40,
                            stevec: _ureznineNad35MmStevec,
                            onChanged: (v) =>
                                setState(() => _ureznineNad35MmStevec = v),
                          ),
                          const Divider(height: 8),
                          StevecKazniVrstica(
                            naslov:
                                '6. Odstranjevanje količkov z rokami pri vrteči verigi',
                            odbitkiNaEnoto: 20,
                            stevec: _odstranjevanjeKolickovStevec,
                            onChanged: (v) => setState(
                              () => _odstranjevanjeKolickovStevec = v,
                            ),
                          ),
                          const Divider(height: 8),
                          StikaloKazniVrstica(
                            naslov:
                                '7. Letev ali del telesa čez štartno črto pred znakom',
                            odbitkiOpis: '-20 točk',
                            vrednost: _letevAliTeloCezStartnoCrto,
                            onChanged: (v) => setState(
                              () => _letevAliTeloCezStartnoCrto = v,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov: '8. Prehiter štart',
                            odbitkiOpis: '-20 točk',
                            vrednost: _prehiterStart,
                            onChanged: (v) =>
                                setState(() => _prehiterStart = v),
                          ),
                          const Divider(height: 8),
                          StevecKazniVrstica(
                            naslov:
                                '9. Nedovoljeno premikanje nog pri vrteči verigi',
                            odbitkiNaEnoto: 20,
                            stevec: _nedovoljenoPremikanjeNogStevec,
                            onChanged: (v) => setState(
                              () => _nedovoljenoPremikanjeNogStevec = v,
                            ),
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
                          zacetnaDisciplinaId: 'klescenje',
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
