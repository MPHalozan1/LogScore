// ============================================================================
// FILE: zgs_sodnik/lib/frontend/obracanje_letve_frontend.dart
// ROLE: Field calculator screen for Discipline I — Menjava verige in obračanje
//       letve (Chain change & bar turning, Zapisnik I, max 140 pts).
//       Hydrates prior MeritveniZapisnik, computes live scores via
//       ObracanjeLetveBackend.izracunaj, and tracks II/III-triggered point loss.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (DomovZaslon._odpriDisciplino when disc.id == 'obr_letve')
// OUTBOUND CONNECTIONS:
//   - lib/backend/obracanje_letve_backend.dart (ObracanjeLetveVhod, ObracanjeLetveRezultat,
//       ObracanjeLetveBackend.izracunaj)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.pridobiZapisnik, posodobiTehnikoTekmovalca)
//   - lib/backend/models.dart (TekmovalecModel, MeritveniZapisnik, VarnostneKazniModel, DisciplinaInfo)
//   - lib/frontend/stoparica_widget.dart (SodniskaStoparicaWidget)
//   - lib/frontend/varnostne_kazni_widget.dart (RezultatHudVrstica, VarnostneKazniWidget,
//       StevecKazniVrstica, StikaloKazniVrstica, ZakljuciSpodnjaVrstica)
//   - lib/frontend/podpis_dialog_frontend.dart (ZakljuciZapisnikZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
// CROSS-APP LINKS:
//   - Built MeritveniZapisnik -> ZakljuciZapisnikZaslon -> POST /api/rezultat (key 'obrLetve', 'casObrLetve')
//   - Receives izgubaObracanjaLetve flag propagated from Disciplines II & III via TekmovalecModel
// ============================================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../backend/models.dart';
import '../backend/obracanje_letve_backend.dart';
import '../backend/povezava_backend.dart';
import 'pdf_porocila_frontend.dart';
import 'podpis_dialog_frontend.dart';
import 'stoparica_widget.dart';
import 'varnostne_kazni_widget.dart';

// Calculator screen for Discipline I (Obracanje letve).
// Collaborates with ObracanjeLetveBackend.izracunaj, PovezavaProvider, and ZakljuciZapisnikZaslon.
class ObracanjeLetveZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;

  const ObracanjeLetveZaslon({super.key, required this.tekmovalec});

  @override
  State<ObracanjeLetveZaslon> createState() => _ObracanjeLetveZaslonState();
}

// Owns live timing state, 1/2 nut setting, Zapisnik I quality penalties, Preglednica 1
// safety state, and cross-discipline loss flag (_izgubaZaradiKasnejse).
class _ObracanjeLetveZaslonState extends State<ObracanjeLetveZaslon> {
  late int _steviloMatic;
  double _cas1 = 0.0;
  double? _cas2;
  bool _uporabljenaSredina = false;
  double _koncniCas = 0.0;

  int _padecDelovStevec = 0;
  bool _neobrnjenaLetev = false;
  bool _napacnoNapetaVeriga = false;
  bool _nastavitevPoKoncu = false;
  int _poskodbeRokStevec = 0;
  bool _izgubaZaradiKasnejse = false;
  VarnostneKazniModel _varnost = const VarnostneKazniModel();

  bool _imaObstojecZapisnik = false;
  late String _zacetniVhodJson;
  bool get _imaSpremembe =>
      jsonEncode(_sestaviVhod().toJson()) != _zacetniVhodJson;

  @override
  void initState() {
    super.initState();
    _steviloMatic = widget.tekmovalec.steviloMatic;
    _izgubaZaradiKasnejse = widget.tekmovalec.izgubaObracanjaLetve;

    // Hydrate prior saved MeritveniZapisnik & raw ObracanjeLetveVhod JSON if already judged.
    final provider = context.read<PovezavaProvider>();
    final obstojec =
        provider.pridobiZapisnik(widget.tekmovalec.id, 'obr_letve');
    if (obstojec != null) {
      _imaObstojecZapisnik = true;
      _cas1 = obstojec.cas1;
      _cas2 = obstojec.cas2;
      _uporabljenaSredina = obstojec.uporabljenaSredina;
      _koncniCas = obstojec.koncniCas;
      if (obstojec.suroveStanjeJson.isNotEmpty) {
        final vhod = ObracanjeLetveVhod.fromJson(obstojec.suroveStanjeJson);
        _steviloMatic = vhod.steviloMatic;
        _padecDelovStevec = vhod.padecDelovStevec;
        _neobrnjenaLetev = vhod.neobrnjenaLetev;
        _napacnoNapetaVeriga = vhod.napacnoNapetaVeriga;
        _nastavitevPoKoncu = vhod.nastavitevPoKoncu;
        _poskodbeRokStevec = vhod.poskodbeRokStevec;
        _izgubaZaradiKasnejse =
            vhod.izgubaZaradiKasnejseDisciplin ||
            widget.tekmovalec.izgubaObracanjaLetve;
        _varnost = vhod.varnost;
      }
    } else {
      _varnost = VarnostneKazniModel(
        osebnaPrvaPomoc: widget.tekmovalec.imaPrvoPomoc,
      );
    }
    _zacetniVhodJson = jsonEncode(_sestaviVhod().toJson());
  }

  // Serializes current UI state into ObracanjeLetveVhod for live calculation and JSON persistence.
  ObracanjeLetveVhod _sestaviVhod() {
    return ObracanjeLetveVhod(
      steviloMatic: _steviloMatic,
      casSekunde: _koncniCas,
      padecDelovStevec: _padecDelovStevec,
      neobrnjenaLetev: _neobrnjenaLetev,
      napacnoNapetaVeriga: _napacnoNapetaVeriga,
      nastavitevPoKoncu: _nastavitevPoKoncu,
      poskodbeRokStevec: _poskodbeRokStevec,
      izgubaZaradiKasnejseDisciplin: _izgubaZaradiKasnejse,
      varnost: _varnost,
    );
  }

  // Builds draft MeritveniZapisnik (with suroveStanjeJson for later re-editing) and pushes
  // ZakljuciZapisnikZaslon; pops back to DomovZaslon if sign-off completes (shranjeno == true).
  void _odpriPodpis(ObracanjeLetveRezultat rez) {
    final provider = context.read<PovezavaProvider>();
    const disc = DisciplinaInfo(
      id: 'obr_letve',
      rimskaStevilka: 'I',
      zapisnikNaziv: 'Zapisnik I',
      naziv: 'Menjava verige in obračanje letve',
      kratkiNaziv: 'Menjava verige',
      kljucTocke: 'obrLetve',
      kljucCas: 'casObrLetve',
      maxTock: 140,
      ikona: Icons.sync,
    );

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
          'Število matic: $_steviloMatic ${_steviloMatic == 1 ? 'matica' : 'matici'}',
      postavkeMeritev: rez.postavke,
      varnostneKazni: _varnost,
      suroveStanjeJson: _sestaviVhod().toJson(),
      tockeCas: rez.tockeCas,
      tockeKakovost: 0,
      skPlus: rez.skPlus,
      skMinus: rez.skMinus,
      skupajTock: rez.skupajTock,
      nicTockZaNalogo: !_varnost.osebnaPrvaPomoc || _izgubaZaradiKasnejse,
      razlogNicTock: _izgubaZaradiKasnejse
          ? 'Izguba vseh točk v I. disciplini zaradi izpada verige/matice v II. ali III. disciplini.'
          : '',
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
    // Recompute live score on every state change to drive RezultatHudVrstica immediately.
    final vhod = _sestaviVhod();
    final rez = ObracanjeLetveBackend.izracunaj(vhod);

    return PopScope(
      canPop: !_imaSpremembe,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) potrdiIzhodBrezShranjevanja(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'I. Menjava verige — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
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
            nicTock: !_varnost.osebnaPrvaPomoc || _izgubaZaradiKasnejse,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_izgubaZaradiKasnejse) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent, width: 1.5),
                      ),
                      child: const Text(
                        'OPOZORILO: Tekmovalcu je pri II. ali III. disciplini izpadla veriga/matica — izguba vseh točk v I. disciplini (0 t).',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],

                  VarnostneKazniWidget(
                    vrednost: _varnost,
                    jePrvaDisciplina: true,
                    onChanged: (v) => setState(() => _varnost = v),
                  ),
                  const SizedBox(height: 10),

                  // Nastavitev žage (1 matica / 2 matici)
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Število matic na pokrovu sklopke',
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
                                label: Text('1 matica (4,6 s = 140 t)'),
                              ),
                              ButtonSegment<int>(
                                value: 2,
                                label: Text('2 matici (8,1 s = 140 t)'),
                              ),
                            ],
                            selected: <int>{_steviloMatic},
                            onSelectionChanged: (s) {
                              setState(() => _steviloMatic = s.first);
                              // Persist 1/2 nut choice back to TekmovalecModel in PovezavaProvider.
                              context
                                  .read<PovezavaProvider>()
                                  .posodobiTehnikoTekmovalca(
                                    widget.tekmovalec,
                                    steviloMatic: s.first,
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
                    opozoriloOpis: _steviloMatic == 1
                        ? '1 matica (korak 0,4 s)'
                        : '2 matici (korak 0,5 / 1,0 s)',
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

                  // Specifične kazni za I. disciplino
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'KAZENSKE TOČKE ZA KAKOVOST (ZAPISNIK I)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 6),
                          StevecKazniVrstica(
                            naslov: '2. Padec verige, matice, pokrova ali ključa na tla',
                            odbitkiNaEnoto: 20,
                            stevec: _padecDelovStevec,
                            onChanged: (v) =>
                                setState(() => _padecDelovStevec = v),
                          ),
                          const Divider(height: 8),
                          StikaloKazniVrstica(
                            naslov: '3. Neobrnjena letev',
                            odbitkiOpis: '-50 točk',
                            vrednost: _neobrnjenaLetev,
                            onChanged: (v) =>
                                setState(() => _neobrnjenaLetev = v),
                          ),
                          StikaloKazniVrstica(
                            naslov:
                                '4. Napačno napeta veriga (vidna svetloba / ne nalega)',
                            odbitkiOpis: '-50 točk',
                            vrednost: _napacnoNapetaVeriga,
                            onChanged: (v) =>
                                setState(() => _napacnoNapetaVeriga = v),
                          ),
                          StikaloKazniVrstica(
                            naslov:
                                '5. Nastavitev / popravljanje delov po končani disciplini',
                            odbitkiOpis: '-50 točk',
                            vrednost: _nastavitevPoKoncu,
                            onChanged: (v) =>
                                setState(() => _nastavitevPoKoncu = v),
                          ),
                          const Divider(height: 8),
                          StevecKazniVrstica(
                            naslov: '6. Poškodbe rok pri menjavi in obračanju',
                            odbitkiNaEnoto: 20,
                            stevec: _poskodbeRokStevec,
                            onChanged: (v) =>
                                setState(() => _poskodbeRokStevec = v),
                          ),
                          const Divider(height: 8),
                          StikaloKazniVrstica(
                            naslov:
                                'Izguba točk zaradi izpada verige/matice v II./III. disciplini',
                            odbitkiOpis: '0 točk za celotno I. disciplino',
                            vrednost: _izgubaZaradiKasnejse,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _izgubaZaradiKasnejse = v),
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
                          zacetnaDisciplinaId: 'obr_letve',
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
