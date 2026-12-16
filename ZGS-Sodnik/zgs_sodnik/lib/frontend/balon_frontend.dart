// ============================================================================
// FILE: zgs_sodnik/lib/frontend/balon_frontend.dart
// ROLE: Field calculator screen for Discipline VI — Podiranje droga na balon
//       (Pole felling onto balloon target, Zapisnik VI). Watches KonfiguracijaPravil
//       from PovezavaProvider for dynamic time limit & zone point values, renders
//       symmetric target strip (_VizualniCiljBalon), and binds BalonBackend.izracunaj.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (DomovZaslon._odpriDisciplino when disc.id == 'balon')
// OUTBOUND CONNECTIONS:
//   - lib/backend/balon_backend.dart (BalonVhod, BalonRezultat, BalonBackend.izracunaj, opisPolja)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.pridobiZapisnik, konfiguracija)
//   - lib/backend/models.dart (TekmovalecModel, MeritveniZapisnik, KonfiguracijaPravil,
//       VarnostneKazniModel, DisciplinaInfo)
//   - lib/frontend/stoparica_widget.dart (SodniskaStoparicaWidget with dynamic KonfiguracijaPravil thresholds)
//   - lib/frontend/varnostne_kazni_widget.dart (RezultatHudVrstica, VarnostneKazniWidget,
//       StikaloKazniVrstica, ZakljuciSpodnjaVrstica)
//   - lib/frontend/podpis_dialog_frontend.dart (ZakljuciZapisnikZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
// CROSS-APP LINKS:
//   - Built MeritveniZapisnik -> ZakljuciZapisnikZaslon -> POST /api/rezultat (key 'balon', 'casBalon')
//   - Syncs balonCasovnaMeja & balonTockePolj from SK-Evidenca KonfiguracijaPravil
// ============================================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../backend/balon_backend.dart';
import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import 'pdf_porocila_frontend.dart';
import 'podpis_dialog_frontend.dart';
import 'stoparica_widget.dart';
import 'varnostne_kazni_widget.dart';

// Calculator screen for Discipline VI (Podiranje droga na balon).
// Driven dynamically by PovezavaProvider.konfiguracija (state vs local competition rules)
// for time limit (balonCasovnaMeja) and target zone points (balonTockePolj).
class BalonZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;

  const BalonZaslon({super.key, required this.tekmovalec});

  @override
  State<BalonZaslon> createState() => _BalonZaslonState();
}

// Owns stopwatch state, hit zone index (_izbranoPoljeIndeks: 0 = balloon, 1..N = rings, -1 = miss),
// Zapisnik VI penalty toggles, and Preglednica 1 safety state.
class _BalonZaslonState extends State<BalonZaslon> {
  double _cas1 = 0.0;
  double? _cas2;
  bool _uporabljenaSredina = false;
  double _koncniCas = 0.0;

  int _izbranoPoljeIndeks = -2;
  bool _visinaPodzagovanjaNad20Cm = false;
  bool _ravninaNagnjenaNad11Stopinj = false;
  bool _nedovoljenoUsmerjanje = false;
  VarnostneKazniModel _varnost = const VarnostneKazniModel();
  bool _imaObstojecZapisnik = false;
  late String _zacetniVhodJson;
  bool get _imaSpremembe =>
      jsonEncode(_sestaviVhod().toJson()) != _zacetniVhodJson;

  @override
  void initState() {
    super.initState();
    // Hydrate prior saved MeritveniZapisnik & raw BalonVhod JSON if already judged.
    final provider = context.read<PovezavaProvider>();
    final obstojec = provider.pridobiZapisnik(widget.tekmovalec.id, 'balon');
    if (obstojec != null) {
      _imaObstojecZapisnik = true;
      _cas1 = obstojec.cas1;
      _cas2 = obstojec.cas2;
      _uporabljenaSredina = obstojec.uporabljenaSredina;
      _koncniCas = obstojec.koncniCas;
      if (obstojec.suroveStanjeJson.isNotEmpty) {
        final v = BalonVhod.fromJson(obstojec.suroveStanjeJson);
        _izbranoPoljeIndeks = v.izbranoPoljeIndeks;
        _visinaPodzagovanjaNad20Cm = v.visinaPodzagovanjaNad20Cm;
        _ravninaNagnjenaNad11Stopinj = v.ravninaNagnjenaNad11Stopinj;
        _nedovoljenoUsmerjanje = v.nedovoljenoUsmerjanje;
        _varnost = v.varnost;
      }
    } else {
      _varnost = VarnostneKazniModel(
        osebnaPrvaPomoc: widget.tekmovalec.imaPrvoPomoc,
      );
    }
    _zacetniVhodJson = jsonEncode(_sestaviVhod().toJson());
  }

  // Serializes current UI state into BalonVhod for live scoring and persistence.
  BalonVhod _sestaviVhod() {
    return BalonVhod(
      casSekunde: _koncniCas,
      izbranoPoljeIndeks: _izbranoPoljeIndeks,
      visinaPodzagovanjaNad20Cm: _visinaPodzagovanjaNad20Cm,
      ravninaNagnjenaNad11Stopinj: _ravninaNagnjenaNad11Stopinj,
      nedovoljenoUsmerjanje: _nedovoljenoUsmerjanje,
      varnost: _varnost,
    );
  }

  // Builds draft MeritveniZapisnik (with KonfiguracijaPravil profile & zero-score reason
  // if time limit exceeded or illegal pole guiding) and pushes ZakljuciZapisnikZaslon.
  void _odpriPodpis(
    BalonRezultat rez,
    KonfiguracijaPravil konf,
  ) {
    if (_varnost.startDovoljen && _izbranoPoljeIndeks <= -2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Najprej izberite zadeto polje cilja (ali »Izven (0 t)«).'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    final provider = context.read<PovezavaProvider>();
    final disc = DisciplinaInfo.poId('balon');

    String razlogNic = '';
    if (rez.prekoracenCas) {
      razlogNic =
          'Prekoračen dovoljeni čas (${konf.balonCasovnaMeja.toStringAsFixed(1)} s) -> 0 točk za nalogo.';
    } else if (_nedovoljenoUsmerjanje) {
      razlogNic = 'Nedovoljeno usmerjanje droga -> 0 točk za nalogo.';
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
          'Profil: ${konf.opisProfila} (meja ${konf.balonCasovnaMeja.toStringAsFixed(1)} s)',
      postavkeMeritev: rez.postavke,
      varnostneKazni: _varnost,
      suroveStanjeJson: _sestaviVhod().toJson(),
      tockeCas: 0,
      tockeKakovost: rez.tockeZadetka,
      skPlus: rez.skPlus,
      skMinus: rez.skMinus,
      skupajTock: rez.skupajTock,
      nicTockZaNalogo: rez.nicTockZaNalogo,
      razlogNicTock: razlogNic,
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
    // Watch KonfiguracijaPravil so server rule updates reflect immediately in target & time limit.
    final konf = context.watch<PovezavaProvider>().konfiguracija;
    final vhod = _sestaviVhod();
    final rez = BalonBackend.izracunaj(vhod, konf);
    final polja = konf.balonTockePolj;
    final primary = Theme.of(context).colorScheme.primary;

    return PopScope(
      canPop: !_imaSpremembe,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) potrdiIzhodBrezShranjevanja(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'VI. Podiranje na balon — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        body: Column(
            children: [
              RezultatHudVrstica(
                prviNaslov: 'ZADETEK',
                tockeCas: rez.tockeZadetka,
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

                      SodniskaStoparicaWidget(
                        cas1: _cas1,
                        cas2: _cas2,
                        uporabljenaSredina: _uporabljenaSredina,
                        startDovoljen: _varnost.startDovoljen,
                        rumeniPragSek: (konf.balonCasovnaMeja - 8.0).clamp(5.0, 290.0),
                        kriticniPragSek: konf.balonCasovnaMeja,
                        kriticniPragStrog: true,
                        opozoriloOpis:
                            'Meja: ${konf.balonCasovnaMeja.toStringAsFixed(1)} s (${konf.opisProfila})',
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

                  // Interaktivni vizualni izbor polja cilja
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                '2. Točnost zadetka cilja',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                BalonBackend.opisPolja(
                                  _izbranoPoljeIndeks,
                                  polja,
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: primary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Simetrična grafična tarča polj (levo-sredina/balon-desno)
                          _VizualniCiljBalon(
                            polja: polja,
                            izbraniIndeks: _izbranoPoljeIndeks,
                            onIzberi: (idx) {
                              HapticFeedback.mediumImpact();
                              setState(() => _izbranoPoljeIndeks = idx);
                            },
                          ),
                          const SizedBox(height: 10),

                          // Veliki gumbi za hiter enoročni izbor polja
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (int i = 0; i < polja.length; i++)
                                ChoiceChip(
                                  label: Text(
                                    i == 0
                                        ? 'Balon (${polja[i]} t)'
                                        : '${i + 1}. polje (${polja[i]} t)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: _izbranoPoljeIndeks == i
                                          ? Colors.white
                                          : null,
                                    ),
                                  ),
                                  selectedColor:
                                      i == 0 ? Colors.green.shade700 : primary,
                                  selected: _izbranoPoljeIndeks == i,
                                  onSelected: (_) {
                                    HapticFeedback.mediumImpact();
                                    setState(() => _izbranoPoljeIndeks = i);
                                  },
                                ),
                              ChoiceChip(
                                label: Text(
                                  'Izven (0 t)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: _izbranoPoljeIndeks == -1
                                        ? Colors.white
                                        : null,
                                  ),
                                ),
                                selectedColor: Colors.red.shade700,
                                selected: _izbranoPoljeIndeks == -1,
                                onSelected: (_) {
                                  HapticFeedback.mediumImpact();
                                  setState(() => _izbranoPoljeIndeks = -1);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Kazenske točke in usmerjanje
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'KAZENSKE TOČKE IN USMERJANJE (ZAPISNIK VI)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.7,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov: '3. Višina podžagovanja > 20 cm od tal',
                            odbitkiOpis: '-10 točk',
                            vrednost: _visinaPodzagovanjaNad20Cm,
                            onChanged: (v) =>
                                setState(() => _visinaPodzagovanjaNad20Cm = v),
                          ),
                          StikaloKazniVrstica(
                            naslov: '4. Ravnina podžagovanja nagnjena > 11°',
                            odbitkiOpis: '-10 točk',
                            vrednost: _ravninaNagnjenaNad11Stopinj,
                            onChanged: (v) => setState(
                              () => _ravninaNagnjenaNad11Stopinj = v,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov:
                                '5. Nedovoljeno usmerjanje (z rokami/telesom ali po izvleku)',
                            odbitkiOpis: '0 točk za celotno nalogo!',
                            vrednost: _nedovoljenoUsmerjanje,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _nedovoljenoUsmerjanje = v),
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
            onZakljuci: () => _odpriPodpis(rez, konf),
            onOdpriPdf: _imaObstojecZapisnik
                ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PdfPorocilaZaslon(
                          tekmovalec: widget.tekmovalec,
                          zacetnaDisciplinaId: 'balon',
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

// Interactive symmetric horizontal target strip mirroring physical ZGS balloon target layout.
// Dynamically builds [N-1..1, 0 (BALON), 1..N-1] from KonfiguracijaPravil.balonTockePolj
// (e.g. 9 zones for Državno [45,30,20,10,5] or 11 zones for Lokalno [45,30,20,15,10,5]).
class _VizualniCiljBalon extends StatelessWidget {
  final List<int> polja;
  final int izbraniIndeks;
  final ValueChanged<int> onIzberi;

  const _VizualniCiljBalon({
    required this.polja,
    required this.izbraniIndeks,
    required this.onIzberi,
  });

  @override
  Widget build(BuildContext context) {
    // Zgradi simetrični niz indeksov: npr. [4, 3, 2, 1, 0, 1, 2, 3, 4]
    final List<int> trakIndeksi = <int>[
      for (int i = polja.length - 1; i >= 1; i--) i,
      0,
      for (int i = 1; i < polja.length; i++) i,
    ];

    return Container(
      height: 76,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: trakIndeksi.map((idx) {
          final bool jeBalon = idx == 0;
          final bool jeIzbran = izbraniIndeks == idx;
          final int tocke = polja[idx];

          Color barva;
          if (jeIzbran) {
            barva = jeBalon ? Colors.green.shade700 : Colors.orange.shade700;
          } else if (jeBalon) {
            barva = Colors.green.withValues(alpha: 0.25);
          } else {
            barva = idx.isEven
                ? Colors.grey.withValues(alpha: 0.12)
                : Colors.grey.withValues(alpha: 0.22);
          }

          return Expanded(
            flex: jeBalon ? 14 : 10,
            child: InkWell(
              onTap: () => onIzberi(idx),
              child: Container(
                decoration: BoxDecoration(
                  color: barva,
                  border: Border(
                    right: BorderSide(
                      color: Theme.of(context)
                          .dividerColor
                          .withValues(alpha: 0.3),
                    ),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (jeBalon)
                      Icon(
                        Icons.brightness_1,
                        size: 16,
                        color: jeIzbran ? Colors.white : Colors.redAccent,
                      ),
                    Text(
                      '$tocke',
                      style: TextStyle(
                        fontSize: jeBalon ? 14 : 12,
                        fontWeight: FontWeight.w900,
                        color: jeIzbran ? Colors.white : null,
                      ),
                    ),
                    Text(
                      jeBalon ? 'BALON' : '${idx + 1}.',
                      style: TextStyle(
                        fontSize: 8.5,
                        color: jeIzbran ? Colors.white70 : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
