//**************
// test/logscore_qa_suite_test.dart *
// Avtomatizirana QA testna zbirka za aplikacijo ZGS-Sodnik (Naloga 9): *
// T1, T2, T3 (EP + BVA + Widget), T4 (Odločitvena tabela), *
// T5 (Prehodi stanj & offline vrsta), T9 (JSON sheme SK->ZGS), T11a (PDF) *
//**************

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zgs_sodnik/backend/balon_backend.dart';
import 'package:zgs_sodnik/backend/klescenje_backend.dart';
import 'package:zgs_sodnik/backend/kombiniran_rez_backend.dart';
import 'package:zgs_sodnik/backend/models.dart';
import 'package:zgs_sodnik/backend/obracanje_letve_backend.dart';
import 'package:zgs_sodnik/backend/pdf_izvoz_backend.dart';
import 'package:zgs_sodnik/backend/povezava_backend.dart';
import 'package:zgs_sodnik/backend/zasek_backend.dart';
import 'package:zgs_sodnik/frontend/podpis_dialog_frontend.dart';
import 'package:zgs_sodnik/frontend/stoparica_widget.dart';

// Veljaven 1x1 prozoren PNG v Base64 za testiranje digitalnih podpisov
const String _kTestPng1x1Base64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

MeritveniZapisnik _narediTestniZapisnik({
  String tekmovalecId = 'tek-1',
  int startnaSt = 1,
  String disciplinaId = 'balon',
  int tocke = 45,
  double cas = 32.5,
  bool pritozba = false,
  String razlogPritozbe = '',
}) {
  final disc = DisciplinaInfo.poId(disciplinaId);
  return MeritveniZapisnik(
    idZapisnika: '${tekmovalecId}_${disc.id}',
    tekmovalecId: tekmovalecId,
    startnaSt: startnaSt,
    imeTekmovalca: 'Žiga',
    priimekTekmovalca: 'Šuštarčič',
    ekipa: 'SK Žetalanec',
    disciplinaId: disc.id,
    zapisnikOznaka: disc.zapisnikNaziv,
    disciplinaNaziv: disc.naziv,
    cas1: cas,
    cas2: null,
    uporabljenaSredina: false,
    koncniCas: cas,
    osebnaPrvaPomoc: true,
    skupinaZageAliMaticOpis: 'Skupina II (≥ 56 cm³)',
    postavkeMeritev: BalonBackend.izracunaj(
      BalonVhod(casSekunde: cas, izbranoPoljeIndeks: 0),
      const KonfiguracijaPravil(),
    ).postavke,
    varnostneKazni: const VarnostneKazniModel(),
    suroveStanjeJson: const <String, dynamic>{},
    tockeCas: 0,
    tockeKakovost: tocke,
    skPlus: tocke,
    skMinus: 0,
    skupajTock: tocke,
    nicTockZaNalogo: tocke == 0,
    pritozba: pritozba,
    razlogPritozbe: razlogPritozbe,
    sodnikIme: 'Anton',
    sodnikPriimek: 'Černe',
    sodnikEnota: 'ZGS KE Ptuj',
    sodnikVloga: 'Vodja discipline',
    podpisSodnikaBase64: _kTestPng1x1Base64,
    podpisTekmovalcaBase64: pritozba ? null : _kTestPng1x1Base64,
    casovniZigIso: '2026-12-08T10:00:00',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // T1: EP + BVA — I. Obračanje letve & VI. Balon
  test('T1: EP + BVA — Obračanje letve (1 in 2 matici) in Podiranje na balon',
      () {
    // 1 matica
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: -5.0,
      ),
      0,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 0.0,
      ),
      0,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 4.5,
      ),
      142,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 4.6,
      ),
      140,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 4.9,
      ),
      140,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 5.0,
      ),
      138,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 12.9,
      ),
      100,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 1,
        casSekunde: 13.0,
      ),
      99,
    );

    // 2 matici
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 8.0,
      ),
      142,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 8.1,
      ),
      140,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 18.5,
      ),
      100,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 18.6,
      ),
      99,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 28.0,
      ),
      81,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 28.1,
      ),
      80,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 39.0,
      ),
      70,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 39.1,
      ),
      69,
    );
    expect(
      ObracanjeLetveBackend.izracunajTockeZaCas(
        steviloMatic: 2,
        casSekunde: 100.0,
      ),
      0,
    );

    // Omejitev nenegativnosti pri visokih kaznih (skPlus < skMinus -> 0)
    final visokeKazni = ObracanjeLetveBackend.izracunaj(
      const ObracanjeLetveVhod(
        steviloMatic: 2,
        casSekunde: 39.0, // 70 t
        neobrnjenaLetev: true, // -50
        napacnoNapetaVeriga: true, // -50
        nastavitevPoKoncu: true, // -50
      ),
    );
    expect(visokeKazni.skPlus, 70);
    expect(visokeKazni.skMinus, 150);
    expect(visokeKazni.skupajTock, 0);

    // Balon — Državni profil (meja 45.0 s)
    const drzavniProfil = KonfiguracijaPravil();
    final mejaOk = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 45.00, izbranoPoljeIndeks: 0),
      drzavniProfil,
    );
    expect(mejaOk.skupajTock, 45);
    expect(mejaOk.prekoracenCas, false);

    final mejaPrekoracena = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 45.01, izbranoPoljeIndeks: 0),
      drzavniProfil,
    );
    expect(mejaPrekoracena.skupajTock, 0);
    expect(mejaPrekoracena.prekoracenCas, true);

    final indeksNeg = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 30.0, izbranoPoljeIndeks: -1),
      drzavniProfil,
    );
    expect(indeksNeg.tockeZadetka, 0);
    expect(indeksNeg.skupajTock, 0);

    final indeksVelik = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 30.0, izbranoPoljeIndeks: 99),
      drzavniProfil,
    );
    expect(indeksVelik.tockeZadetka, 0);
    expect(indeksVelik.skupajTock, 0);

    final balonKazni = BalonBackend.izracunaj(
      const BalonVhod(
        casSekunde: 30.0,
        izbranoPoljeIndeks: 3, // 10 t
        visinaPodzagovanjaNad20Cm: true, // -10 t
        ravninaNagnjenaNad11Stopinj: true, // -10 t
        varnost: VarnostneKazniModel(vstopBrezPoziva: true), // -50 t
      ),
      drzavniProfil,
    );
    expect(balonKazni.skPlus, 10);
    expect(balonKazni.skMinus, 70);
    expect(balonKazni.skupajTock, 0);
  });

  // T2: EP + BVA — IV. Zasek & V. Kleščenje
  test('T2: EP + BVA — Zasek in podžagovanje ter Kleščenje', () {
    // Zasek: čas
    expect(ZasekBackend.izracunajTockeZaCas(0.0), 0);
    expect(ZasekBackend.izracunajTockeZaCas(90.0), 60);
    expect(ZasekBackend.izracunajTockeZaCas(91.0), 58);
    expect(ZasekBackend.izracunajTockeZaCas(119.0), 2);
    expect(ZasekBackend.izracunajTockeZaCas(120.0), 0);
    expect(ZasekBackend.izracunajTockeZaCas(125.0), 0);

    // Zasek: globina (cm)
    expect(ZasekBackend.izracunajTockeGlobina(3.9), 0);
    expect(ZasekBackend.izracunajTockeGlobina(4.0), 5);
    expect(ZasekBackend.izracunajTockeGlobina(6.9), 15);
    expect(ZasekBackend.izracunajTockeGlobina(7.0), 20);
    expect(ZasekBackend.izracunajTockeGlobina(12.0), 20);
    expect(ZasekBackend.izracunajTockeGlobina(12.1), 15);
    expect(ZasekBackend.izracunajTockeGlobina(15.0), 5);
    expect(ZasekBackend.izracunajTockeGlobina(15.1), 0);

    // Zasek: kot (°)
    expect(ZasekBackend.izracunajTockeKot(39), 0);
    expect(ZasekBackend.izracunajTockeKot(40), 10);
    expect(ZasekBackend.izracunajTockeKot(45), 60);
    expect(ZasekBackend.izracunajTockeKot(55), 60);
    expect(ZasekBackend.izracunajTockeKot(60), 10);
    expect(ZasekBackend.izracunajTockeKot(61), 0);

    // Zasek: neujemanje rezov (15 mm = 0 kazni vs 16 mm = -10)
    final neujemanje15 = ZasekBackend.izracunaj(
      const ZasekVhod(casSekunde: 80.0, neujemanjeRezovMm: 15.0),
    );
    expect(neujemanje15.skMinus, 0);

    final neujemanje16 = ZasekBackend.izracunaj(
      const ZasekVhod(casSekunde: 80.0, neujemanjeRezovMm: 16.0),
    );
    expect(neujemanje16.skMinus, 10);

    // Zasek: negativna višina ščetine -> 0 točk za nalogo
    final negScetina = ZasekBackend.izracunaj(
      const ZasekVhod(casSekunde: 80.0, negativnaVisinaScetine: true),
    );
    expect(negScetina.nicTockZaNalogo, true);
    expect(negScetina.skupajTock, 0);

    // Kleščenje: časovni razredi
    expect(KlescenjeBackend.izracunajTockeZaCas(0.0), 0);
    expect(KlescenjeBackend.izracunajTockeZaCas(30.0), 200);
    expect(KlescenjeBackend.izracunajTockeZaCas(30.4), 200);
    expect(KlescenjeBackend.izracunajTockeZaCas(30.5), 198);
    expect(KlescenjeBackend.izracunajTockeZaCas(80.0), 0);

    // Kleščenje: ekstremne kazni -> clamp na 0
    final klescKazni = KlescenjeBackend.izracunaj(
      const KlescenjeVhod(
        casSekunde: 40.0,
        strceljNad5MmStevec: 10,
        neoklescenKolicekStevec: 10,
        ureznineNad35MmStevec: 5,
      ),
    );
    expect(klescKazni.skupajTock, 0);
  });

  // T3: EP + BVA + Widget — Štoparica, sredina, parseDoubleSl in blokada brez prve pomoči
  test('T3a: EP + BVA — parseDoubleSl in aritmetična sredina štoparic', () {
    expect(parseDoubleSl('28,45'), 28.45);
    expect(parseDoubleSl(' 28.45 '), 28.45);
    expect(parseDoubleSl('', 7.5), 7.5);
    expect(parseDoubleSl('abc', 7.5), 7.5);
    expect(parseDoubleSl('-1.5'), -1.5);

    expect(SodniskaStoparicaWidget.izracunajSredino(12.34, 12.37), 12.36);
    expect(SodniskaStoparicaWidget.izracunajSredino(0.0, 0.01), 0.01);
  });

  testWidgets(
      'T3b: Widget — Štoparica blokira štart, če tekmovalec nima prve pomoči',
      (WidgetTester tester) async {
    bool callbackCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SodniskaStoparicaWidget(
              cas1: 0.0,
              startDovoljen: false,
              onCasChanged: (_, _, _, _) {
                callbackCalled = true;
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('ŠTART'));
    await tester.pump();

    expect(
      find.text('ŠTART NI DOVOLJEN — Tekmovalec nima prve pomoči!'),
      findsOneWidget,
    );
    expect(find.text('STOP'), findsNothing);
    expect(callbackCalled, false);
  });

  // T4: Odločitvena tabela (Pravila R1–R6)
  test('T4: Odločitvena tabela — pravila tekmovanja, prva pomoč, izpad verige in pritožba',
      () {
    const drzavno = KonfiguracijaPravil();
    final lokalno60 = KonfiguracijaPravil.lokalniProfil(
      balonCasovnaMeja: 60.0,
      balonTockePolj: const <int>[45, 30, 20, 15, 10, 5],
    );

    // R1: Državno + PP=true + čas=44.5 s + polje 0 -> 45 t
    final r1 = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 44.5, izbranoPoljeIndeks: 0),
      drzavno,
    );
    expect(r1.skupajTock, 45);
    expect(r1.nicTockZaNalogo, false);

    // R2: Državno + PP=true + čas=50.0 s -> 0 t (prekoračitev meje 45 s)
    final r2 = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 50.0, izbranoPoljeIndeks: 0),
      drzavno,
    );
    expect(r2.skupajTock, 0);
    expect(r2.prekoracenCas, true);

    // R3: Lokalno (60 s) + PP=true + čas=50.0 s + polje 3 (15 t) -> 15 t
    final r3 = BalonBackend.izracunaj(
      const BalonVhod(casSekunde: 50.0, izbranoPoljeIndeks: 3),
      lokalno60,
    );
    expect(r3.skupajTock, 15);
    expect(r3.prekoracenCas, false);

    // R4: Lokalno + PP=false + čas=30.0 s -> 0 t, nicTockZaNalogo=true
    final r4 = BalonBackend.izracunaj(
      const BalonVhod(
        casSekunde: 30.0,
        izbranoPoljeIndeks: 0,
        varnost: VarnostneKazniModel(osebnaPrvaPomoc: false),
      ),
      lokalno60,
    );
    expect(r4.skupajTock, 0);
    expect(r4.nicTockZaNalogo, true);

    // R5: Kombinirani rez + PP=true + izpad verige -> čas 0 t, kakovost 150 t, izguba I. discipline
    final r5 = KombiniranRezBackend.izracunaj(
      const KombiniranRezVhod(
        skupinaZage: 2,
        casSekunde: 27.0,
        izpadlaVerigaAliMatica: true,
      ),
    );
    expect(r5.tockeCas, 0);
    expect(r5.tockeKakovost, 150);
    expect(r5.skupajTock, 150);
    expect(r5.izgubaObracanjaLetve, true);

    // R6: Zapisnik s pritožbo brez podpisa tekmovalca
    final r6 = _narediTestniZapisnik(
      pritozba: true,
      razlogPritozbe: 'Nestrinjanje z meritvijo na 1. hlodu',
    );
    expect(r6.pritozba, true);
    expect(r6.podpisTekmovalcaBase64, isNull);
    expect(r6.razlogPritozbe, 'Nestrinjanje z meritvijo na 1. hlodu');
  });

  // T5: Prehodi stanj — življenjski cikel zapisnika in offline čakalna vrsta
  testWidgets(
      'T5a: Prehod stanj — ZakljuciZapisnikZaslon blokira oddajo brez podpisa tekmovalca',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final provider = PovezavaProvider(avtoSync: false);
    final osnutek = _narediTestniZapisnik();

    await tester.pumpWidget(
      ChangeNotifierProvider<PovezavaProvider>.value(
        value: provider,
        child: MaterialApp(
          home: ZakljuciZapisnikZaslon(osnutekZapisnika: osnutek),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final gumb = find.text('PODPIŠI IN POŠLJI');
    await tester.ensureVisible(gumb);
    await tester.tap(gumb);
    await tester.pump();

    expect(
      find.text('Tekmovalec se mora najprej podpisati na platno!'),
      findsOneWidget,
    );
    expect(provider.lokalniZapisniki.isEmpty, true);
    expect(provider.cakajociRezultati.isEmpty, true);
  });

  test(
      'T5b: Prehod stanj — offline vrsta (Čaka v vrsti), deduplikacija in sinhronizacija ob vzpostavitvi strežnika',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final provider = PovezavaProvider(avtoSync: false);

      // Pridobimo prost, vendar zaprt port, da bo POST zagotovo spodletel (offline stanje)
      final tempSocket =
          await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final deadPort = tempSocket.port;
      await tempSocket.close();

      provider.ipNaslov = '127.0.0.1';
      provider.port = '$deadPort';

      final zap1 = _narediTestniZapisnik(
        tekmovalecId: 'tek-5',
        startnaSt: 5,
        disciplinaId: 'balon',
        tocke: 30,
        cas: 29.1,
      );

      final ok1 = await provider.shraniInPosljiZapisnik(zap1);
      expect(ok1, false);
      expect(provider.jePovezano, false);
      expect(provider.cakajociRezultati.length, 1);
      final kljuc = provider.kljucZapisnika('tek-5', 'balon');
      expect(provider.lokalniZapisniki[kljuc]!.sinhronizirano, false);

      // Ponovni zapis za istega tekmovalca in disciplino mora zamenjati element v vrsti
      final zap2 = _narediTestniZapisnik(
        tekmovalecId: 'tek-5',
        startnaSt: 5,
        disciplinaId: 'balon',
        tocke: 45,
        cas: 28.4,
      );
      final ok2 = await provider.shraniInPosljiZapisnik(zap2);
      expect(ok2, false);
      expect(provider.cakajociRezultati.length, 1);
      expect(provider.cakajociRezultati.first['skupajTock'], 45);

      // Vzpostavitev mock strežnika na localhost za naknadno sinhronizacijo čakalne vrste
      final mockServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final List<Map<String, dynamic>> prejeti = <Map<String, dynamic>>[];
      mockServer.listen((HttpRequest req) async {
        final raw = await utf8.decoder.bind(req).join();
        prejeti.add(jsonDecode(raw) as Map<String, dynamic>);
        req.response.statusCode = HttpStatus.ok;
        req.response.write('{"status":"ok"}');
        await req.response.close();
      });

      try {
        provider.port = '${mockServer.port}';
        final steviloPoslanih = await provider.posljiCakajoceRezultate();
        expect(steviloPoslanih, 1);
        expect(provider.cakajociRezultati.isEmpty, true);
        expect(provider.jePovezano, true);
        expect(provider.lokalniZapisniki[kljuc]!.sinhronizirano, true);
        expect(prejeti.length, 1);
        expect(prejeti.first['balon'], 45);
      } finally {
        await mockServer.close(force: true);
      }
    } finally {
      HttpOverrides.global = prevOverrides;
    }
  });

  // T9: Medaplikacijska JSON kompatibilnost (SK-Evidenca -> ZGS-Sodnik)
  // Ta test preveri točna imena polj, ki jih oddaja SK-Evidenca (models.dart:200-226, 761-794)
  test(
      'T9: Medaplikacijska sinhronizacija — ZGS-Sodnik pravilno prebere JSON iz SK-Evidenca',
      () {
    // Točen JSON iz SK-Evidenca KonfiguracijaTekmovanja.toJson()
    final skKonfigJson = <String, dynamic>{
      'tip': 'lokalno',
      'tipTekmovanja': 'lokalno',
      'nazivTekmovanja': 'Lokalna tekma Žetale',
      'balonMaxCasSek': 60,
      'balonPoljaTocke': <int>[50, 35, 25, 15, 10, 5],
    };
    final konf = KonfiguracijaPravil.fromJson(skKonfigJson);
    expect(konf.balonCasovnaMeja, 60.0);
    expect(konf.balonTockePolj, <int>[50, 35, 25, 15, 10, 5]);

    // Točen JSON iz SK-Evidenca Tekmovalec.toApiJson()
    final skTekmovalecJson = <String, dynamic>{
      'id': 't1',
      'startnaSt': 1,
      'ime': 'Žiga',
      'priimek': 'Černe',
      'ekipa': 'KLINCI',
      'izgubljenoObracanjeLetve': true,
      'obrLetve': 120,
    };
    final tm = TekmovalecModel.fromJson(skTekmovalecJson);
    expect(tm.izgubaObracanjaLetve, true);
    expect(tm.obrLetve, 0);
  });

  // T11a: PDF izvoz z vdelanima PNG podpisoma in slovenskimi šumniki
  test('T11a: PDF izvoz zapisnika in skupnega kartona z vdelanima Base64 podpisoma in šumniki',
      () async {
    final zapisnik = _narediTestniZapisnik(
      tekmovalecId: 't-pdf',
      startnaSt: 12,
      disciplinaId: 'balon',
      tocke: 45,
      cas: 27.84,
    );

    final pdfSingle = await PdfIzvozBackend.generirajPdfZapisnikDiscipline(
      zapisnik,
      const KonfiguracijaPravil(),
    );
    expect(pdfSingle.length, greaterThan(1000));
    expect(String.fromCharCodes(pdfSingle.take(4)), '%PDF');

    final tekmovalec = TekmovalecModel(
      id: 't-pdf',
      startnaSt: 12,
      ime: 'Žiga',
      priimek: 'Šuštarčič',
      ekipa: 'SK Žetalanec',
      balon: 45,
      casBalon: 27.84,
    );
    final pdfKarton =
        await PdfIzvozBackend.generirajSkupniPdfKartonTekmovalca(
      tekmovalec: tekmovalec,
      zapisnikiTekmovalca: <MeritveniZapisnik>[zapisnik],
      konf: const KonfiguracijaPravil(),
      sodnik: const SodnikProfil(
        ime: 'Anton',
        priimek: 'Černe',
        enota: 'ZGS KE Ptuj',
        podpisSodnikaBase64: _kTestPng1x1Base64,
      ),
    );
    expect(pdfKarton.length, greaterThan(1500));
    expect(String.fromCharCodes(pdfKarton.take(4)), '%PDF');
  });
}
