// ============================================================================
// FILE: zgs_sodnik/lib/frontend/zasek_frontend.dart
// ROLE: Field calculator screen for Discipline IV — Zasek in podžagovanje
//       (Felling notch & back cut, Zapisnik IV, max 660 pts). Hydrates prior
//       MeritveniZapisnik.suroveStanjeJson, binds to ZasekBackend.izracunaj,
//       and sets 80s/90s/120s stopwatch time-limit alerts.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (DomovZaslon._odpriDisciplino when disc.id == 'zasek')
// OUTBOUND CONNECTIONS:
//   - lib/backend/zasek_backend.dart (ZasekVhod, ZasekRezultat, ZasekBackend.izracunaj)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.pridobiZapisnik)
//   - lib/backend/models.dart (TekmovalecModel, MeritveniZapisnik, VarnostneKazniModel, DisciplinaInfo, parseDoubleSl)
//   - lib/frontend/stoparica_widget.dart (SodniskaStoparicaWidget with 80/90/120s thresholds)
//   - lib/frontend/varnostne_kazni_widget.dart (RezultatHudVrstica, VarnostneKazniWidget,
//       StevecKazniVrstica, StikaloKazniVrstica, ZakljuciSpodnjaVrstica)
//   - lib/frontend/podpis_dialog_frontend.dart (ZakljuciZapisnikZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
// CROSS-APP LINKS:
//   - Built MeritveniZapisnik -> ZakljuciZapisnikZaslon -> POST /api/rezultat (key 'zasek', 'casZasek')
// ============================================================================

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import '../backend/zasek_backend.dart';
import 'pdf_porocila_frontend.dart';
import 'podpis_dialog_frontend.dart';
import 'stoparica_widget.dart';
import 'varnostne_kazni_widget.dart';

// Calculator screen for Discipline IV (Zasek in podžagovanje).
// Collects felling direction deviation (15 m), notch depth & angle (single or broken M1+M2),
// left/right hinge (ščetina) width & height, negative hinge zeroing, and Zapisnik IV penalties.
class ZasekZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;

  const ZasekZaslon({super.key, required this.tekmovalec});

  @override
  State<ZasekZaslon> createState() => _ZasekZaslonState();
}

// Owns TextEditingControllers and state for all felling geometry measurements,
// stopwatch timing, and Preglednica 1 safety checks.
class _ZasekZaslonState extends State<ZasekZaslon> {
  late int _skupinaZage;
  double _cas1 = 0.0;
  double? _cas2;
  bool _uporabljenaSredina = false;
  double _koncniCas = 0.0;

  late TextEditingController _smerCtrl;
  late TextEditingController _globinaCtrl;
  late TextEditingController _kotM1Ctrl;
  late TextEditingController _kotM2Ctrl;
  late TextEditingController _sirinaLCtrl;
  late TextEditingController _sirinaDCtrl;
  late TextEditingController _visinaLCtrl;
  late TextEditingController _visinaDCtrl;
  late TextEditingController _neujemanjeCtrl;

  double _odstopanjeSmeriCm = 0.0;
  bool _visinaPosevnegaRezaCezOznako = false;
  bool _krivinaTetiveNad2Cm = false;
  double _globinaZasekaCm = 9.0;
  bool _lomljenKot = false;
  double _kotM1 = 50.0;
  double _kotM2 = 50.0;
  double _sirinaLevoMm = 30.0;
  double _sirinaDesnoMm = 30.0;
  double _visinaLevoMm = 28.0;
  double _visinaDesnoMm = 28.0;
  bool _negativnaVisinaScetine = false;
  int _noviUreziStevec = 0;
  double _neujemanjeMm = 0.0;
  bool _prepovedanoOznacevanje = false;
  VarnostneKazniModel _varnost = const VarnostneKazniModel();
  bool _imaObstojecZapisnik = false;
  bool _imaSpremembe = false;

  @override
  void initState() {
    super.initState();
    _skupinaZage = widget.tekmovalec.skupinaZage;

    final provider = context.read<PovezavaProvider>();
    final obstojec = provider.pridobiZapisnik(widget.tekmovalec.id, 'zasek');
    if (obstojec != null) {
      _imaObstojecZapisnik = true;
      _cas1 = obstojec.cas1;
      _cas2 = obstojec.cas2;
      _uporabljenaSredina = obstojec.uporabljenaSredina;
      _koncniCas = obstojec.koncniCas;
      if (obstojec.suroveStanjeJson.isNotEmpty) {
        final v = ZasekVhod.fromJson(obstojec.suroveStanjeJson);
        _skupinaZage = v.skupinaZage;
        _odstopanjeSmeriCm = v.odstopanjeSmeriCm;
        _visinaPosevnegaRezaCezOznako = v.visinaPosevnegaRezaCezOznako;
        _krivinaTetiveNad2Cm = v.krivinaTetiveNad2Cm;
        _globinaZasekaCm = v.globinaZasekaCm;
        _lomljenKot = v.lomljenKot;
        _kotM1 = v.kotM1;
        _kotM2 = v.kotM2;
        _sirinaLevoMm = v.sirinaScetineLevoMm;
        _sirinaDesnoMm = v.sirinaScetineDesnoMm;
        _visinaLevoMm = v.visinaScetineLevoMm;
        _visinaDesnoMm = v.visinaScetineDesnoMm;
        _negativnaVisinaScetine = v.negativnaVisinaScetine;
        _noviUreziStevec = v.noviUreziPodzagovanjaStevec;
        _neujemanjeMm = v.neujemanjeRezovMm;
        _prepovedanoOznacevanje = v.prepovedanoOznacevanje;
        _varnost = v.varnost;
      }
    } else {
      _varnost = VarnostneKazniModel(
        osebnaPrvaPomoc: widget.tekmovalec.imaPrvoPomoc,
      );
      _odstopanjeSmeriCm = 0.0;
      _globinaZasekaCm = 0.0;
      _kotM1 = 0.0;
      _kotM2 = 0.0;
      _sirinaLevoMm = 0.0;
      _sirinaDesnoMm = 0.0;
      _visinaLevoMm = 0.0;
      _visinaDesnoMm = 0.0;
    }

    _smerCtrl = TextEditingController(
      text: _imaObstojecZapisnik
          ? (_odstopanjeSmeriCm == 0 ? '0' : _odstopanjeSmeriCm.toStringAsFixed(0))
          : '',
    );
    _globinaCtrl = TextEditingController(
      text: _imaObstojecZapisnik ? _globinaZasekaCm.toStringAsFixed(1) : '',
    );
    _kotM1Ctrl = TextEditingController(
      text: _imaObstojecZapisnik ? _kotM1.toStringAsFixed(0) : '',
    );
    _kotM2Ctrl = TextEditingController(
      text: _imaObstojecZapisnik ? _kotM2.toStringAsFixed(0) : '',
    );
    _sirinaLCtrl = TextEditingController(
      text: _imaObstojecZapisnik ? _sirinaLevoMm.toStringAsFixed(0) : '',
    );
    _sirinaDCtrl = TextEditingController(
      text: _imaObstojecZapisnik ? _sirinaDesnoMm.toStringAsFixed(0) : '',
    );
    _visinaLCtrl = TextEditingController(
      text: _imaObstojecZapisnik ? _visinaLevoMm.toStringAsFixed(0) : '',
    );
    _visinaDCtrl = TextEditingController(
      text: _imaObstojecZapisnik ? _visinaDesnoMm.toStringAsFixed(0) : '',
    );
    _neujemanjeCtrl = TextEditingController(
      text: _imaObstojecZapisnik && _neujemanjeMm > 0
          ? _neujemanjeMm.toStringAsFixed(0)
          : '',
    );
  }

  @override
  void dispose() {
    _smerCtrl.dispose();
    _globinaCtrl.dispose();
    _kotM1Ctrl.dispose();
    _kotM2Ctrl.dispose();
    _sirinaLCtrl.dispose();
    _sirinaDCtrl.dispose();
    _visinaLCtrl.dispose();
    _visinaDCtrl.dispose();
    _neujemanjeCtrl.dispose();
    super.dispose();
  }

  // Serializes current UI measurements into ZasekVhod for live calculation and JSON persistence.
  ZasekVhod _sestaviVhod() {
    return ZasekVhod(
      skupinaZage: _skupinaZage,
      casSekunde: _koncniCas,
      odstopanjeSmeriCm: _odstopanjeSmeriCm,
      visinaPosevnegaRezaCezOznako: _visinaPosevnegaRezaCezOznako,
      krivinaTetiveNad2Cm: _krivinaTetiveNad2Cm,
      globinaZasekaCm: _globinaZasekaCm,
      lomljenKot: _lomljenKot,
      kotM1: _kotM1,
      kotM2: _kotM2,
      sirinaScetineLevoMm: _sirinaLevoMm,
      sirinaScetineDesnoMm: _sirinaDesnoMm,
      visinaScetineLevoMm: _visinaLevoMm,
      visinaScetineDesnoMm: _visinaDesnoMm,
      negativnaVisinaScetine: _negativnaVisinaScetine,
      noviUreziPodzagovanjaStevec: _noviUreziStevec,
      neujemanjeRezovMm: _neujemanjeMm,
      prepovedanoOznacevanje: _prepovedanoOznacevanje,
      varnost: _varnost,
    );
  }

  // Builds draft MeritveniZapisnik (flagging zero score if negativnaVisinaScetine)
  // and pushes ZakljuciZapisnikZaslon; pops back to DomovZaslon on confirmed save.
  void _odpriPodpis(ZasekRezultat rez) {
    if (_varnost.startDovoljen) {
      final manjkajoce = _smerCtrl.text.trim().isEmpty ||
          _globinaCtrl.text.trim().isEmpty ||
          _kotM1Ctrl.text.trim().isEmpty ||
          (_lomljenKot && _kotM2Ctrl.text.trim().isEmpty) ||
          _sirinaLCtrl.text.trim().isEmpty ||
          _sirinaDCtrl.text.trim().isEmpty ||
          _visinaLCtrl.text.trim().isEmpty ||
          _visinaDCtrl.text.trim().isEmpty;
      if (manjkajoce) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Izpolnite vse obvezne meritve zaseka (smer, globina, kot, širina in višina ščetine).',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
    }
    final provider = context.read<PovezavaProvider>();
    final disc = DisciplinaInfo.poId('zasek');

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
      razlogNicTock: (_negativnaVisinaScetine ||
              _visinaLevoMm < 0 ||
              _visinaDesnoMm < 0)
          ? 'Negativna višina ščetine -> 0 točk za celotno disciplino.'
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
    final konf = context.watch<PovezavaProvider>().konfiguracija;
    final vhod = _sestaviVhod();
    final rez = ZasekBackend.izracunaj(vhod, konfiguracija: konf);

    return PopScope(
      canPop: !_imaSpremembe,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) potrdiIzhodBrezShranjevanja(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'IV. Zasek in podžag. — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        body: Listener(
          onPointerDown: (_) {
            if (!_imaSpremembe) _imaSpremembe = true;
          },
          child: Column(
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

                      SodniskaStoparicaWidget(
                        cas1: _cas1,
                        cas2: _cas2,
                        uporabljenaSredina: _uporabljenaSredina,
                        startDovoljen: _varnost.startDovoljen,
                        rumeniPragSek: (konf.zasekOptimalniCasSek - 10).toDouble(),
                        rdeciPragSek: konf.zasekOptimalniCasSek.toDouble(),
                        kriticniPragSek: konf.zasekMaxCasSek.toDouble(),
                        opozoriloOpis:
                            '≤ ${konf.zasekOptimalniCasSek} s = 60 t • ≥ ${konf.zasekMaxCasSek} s = 0 t',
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

                  // Smer podiranja na 15 m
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
                                '2. Smer podiranja (na 15 m)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${rez.tockeSmer} / 400 t',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _smerCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Odstopanje od smeri (cm)',
                              hintText: 'npr. 5',
                              suffixText: 'cm',
                              isDense: true,
                            ),
                            onChanged: (val) => setState(
                              () => _odstopanjeSmeriCm =
                                  max(0.0, parseDoubleSl(val, 0.0)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Mere zaseka (Globina in Kot)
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
                                '5. Globina zaseka (7,0–12,0 cm = 20 t)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${rez.tockeGlobina} t',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _globinaCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Globina zaseka (cm)',
                              hintText: 'npr. 9.0',
                              suffixText: 'cm',
                              isDense: true,
                            ),
                            onChanged: (val) => setState(
                              () => _globinaZasekaCm =
                                  max(0.0, parseDoubleSl(val, 0.0)),
                            ),
                          ),
                          const Divider(height: 20),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '6. Kot zaseka (${rez.kotZasekaStopinje}° -> ${rez.tockeKot} t)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              ChoiceChip(
                                label: Text(
                                  _lomljenKot ? 'Lomljen (M1+M2)' : '1 kot',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                visualDensity: VisualDensity.compact,
                                selected: _lomljenKot,
                                onSelected: (sel) =>
                                    setState(() => _lomljenKot = sel),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _kotM1Ctrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9.,]'),
                                    ),
                                  ],
                                  decoration: InputDecoration(
                                    labelText:
                                        _lomljenKot ? 'Meritev M1 (°)' : 'Kot (°)',
                                    suffixText: '°',
                                    isDense: true,
                                  ),
                                  onChanged: (val) => setState(
                                    () => _kotM1 = parseDoubleSl(val, 50.0),
                                  ),
                                ),
                              ),
                              if (_lomljenKot) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _kotM2Ctrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'[0-9.,]'),
                                      ),
                                    ],
                                    decoration: const InputDecoration(
                                      labelText: 'Meritev M2 (°)',
                                      suffixText: '°',
                                      isDense: true,
                                    ),
                                    onChanged: (val) => setState(
                                      () => _kotM2 = parseDoubleSl(val, 50.0),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Ščetina (Širina in Višina na obeh straneh)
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
                                '7. Širina ščetine (25–35 mm = 60 t)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${rez.tockeSirinaScetine} t',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _sirinaLCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9.,]'),
                                    ),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Leva stran (mm)',
                                    isDense: true,
                                  ),
                                  onChanged: (val) => setState(
                                    () => _sirinaLevoMm =
                                        max(0.0, parseDoubleSl(val, 0.0)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _sirinaDCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9.,]'),
                                    ),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Desna stran (mm)',
                                    isDense: true,
                                  ),
                                  onChanged: (val) => setState(
                                    () => _sirinaDesnoMm =
                                        max(0.0, parseDoubleSl(val, 0.0)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 20),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                '8. Višina ščetine (20–35 mm = 60 t)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${rez.tockeVisinaScetine} t',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _visinaLCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[-0-9.,]'),
                                    ),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Leva stran (mm)',
                                    hintText: 'npr. 28',
                                    isDense: true,
                                  ),
                                  onChanged: (val) => setState(() {
                                    _visinaLevoMm = parseDoubleSl(val, 0.0);
                                    if (_visinaLevoMm < 0) {
                                      _negativnaVisinaScetine = true;
                                    }
                                  }),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _visinaDCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[-0-9.,]'),
                                    ),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Desna stran (mm)',
                                    hintText: 'npr. 28',
                                    isDense: true,
                                  ),
                                  onChanged: (val) => setState(() {
                                    _visinaDesnoMm = parseDoubleSl(val, 0.0);
                                    if (_visinaDesnoMm < 0) {
                                      _negativnaVisinaScetine = true;
                                    }
                                  }),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          StikaloKazniVrstica(
                            naslov:
                                'Negativna višina ščetine (podžagovanje nižje)',
                            odbitkiOpis: '0 točk za celotno disciplino!',
                            vrednost: _negativnaVisinaScetine,
                            kriticno: true,
                            onChanged: (v) =>
                                setState(() => _negativnaVisinaScetine = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Kazni pri zaseku in podžagovanju
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'KAZNI IN NEUJEMANJA (ZAPISNIK IV)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.7,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov:
                                '3. Višina poševnega reza čez oznako (> 25 cm)',
                            odbitkiOpis: '-100 točk',
                            vrednost: _visinaPosevnegaRezaCezOznako,
                            onChanged: (v) => setState(
                              () => _visinaPosevnegaRezaCezOznako = v,
                            ),
                          ),
                          StikaloKazniVrstica(
                            naslov: '4. Krivina tetive podžagovanja > 2 cm',
                            odbitkiOpis: '-100 točk',
                            vrednost: _krivinaTetiveNad2Cm,
                            onChanged: (v) =>
                                setState(() => _krivinaTetiveNad2Cm = v),
                          ),
                          StevecKazniVrstica(
                            naslov: '9. Novi urezi podžagovanja > 10 mm',
                            odbitkiNaEnoto: 20,
                            stevec: _noviUreziStevec,
                            onChanged: (v) =>
                                setState(() => _noviUreziStevec = v),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _neujemanjeCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                            decoration: InputDecoration(
                              labelText:
                                  '10. Neujemanje rezov zaseka (dopustno ≤ 15 mm)',
                              suffixText: 'mm',
                              helperText: _neujemanjeMm.round() > 15
                                  ? 'Odbitek: -${(_neujemanjeMm.round() - 15) * 10} točk'
                                  : 'V mejah tolerance (0 t kazni)',
                              isDense: true,
                            ),
                            onChanged: (val) => setState(
                              () => _neujemanjeMm =
                                  max(0.0, parseDoubleSl(val, 0.0)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          StikaloKazniVrstica(
                            naslov:
                                '11. Prepovedano označevanje (veriga, ostroga, pomagala)',
                            odbitkiOpis: '-50 točk',
                            vrednost: _prepovedanoOznacevanje,
                            onChanged: (v) =>
                                setState(() => _prepovedanoOznacevanje = v),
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
                          zacetnaDisciplinaId: 'zasek',
                        ),
                      ),
                    )
                : null,
          ),
        ],
      ),
        ),
      ),
    );
  }
}
