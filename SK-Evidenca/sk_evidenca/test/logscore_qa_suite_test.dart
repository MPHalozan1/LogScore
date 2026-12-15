//**************
// test/logscore_qa_suite_test.dart *
// Avtomatizirana QA testna zbirka za aplikacijo SK-Evidenca (Naloga 9): *
// T6 (HTTP avtentikacija, /live & CORS za Web), T7 (HTTP robustnost), *
// T8 (Medaplikacijski payload ZGS->SK), T10 (Excel .xlsx izvoz), *
// T11b (Digitalna izjava, mladoletnost, tehnični pregled žage) *
//**************

import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart' as ex;
import 'package:flutter_test/flutter_test.dart';
import 'package:gozdarska_evidenca/backend.dart';

const String _kTestPng1x1Base64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

TekmovanjeProvider _pripraviTestniProvider() {
  final provider = TekmovanjeProvider(initAsync: false);
  final tekmovalci = <Tekmovalec>[
    Tekmovalec(
      id: 'tek-7',
      startnaSt: 7,
      ime: 'Žiga',
      priimek: 'Šuštarčič',
      ekipa: 'SK Žetalanec',
      izjavaPodpisana: true,
      obrLetve: 130,
      casObrLetve: 12.1,
      tehnicniPregled: TehnicniPregledZage.legacyDefault(),
    ),
  ];
  provider.ustvariNovoTekmovanje(
    DateTime(2026, 12, 8),
    <SodnikZGS>[],
    <Oseba>[],
    tekmovalci,
    konfiguracija: KonfiguracijaTekmovanja.drzavno(),
    izzrebajStartneStevilke: false,
  );
  return provider;
}

void main() {
  // T6: HTTP avtentikacija, /live in CORS preflight za ZGS-Sodnik Web
  test('T6: HTTP avtentikacija (/api/*), javni /live in CORS za ZGS-Sodnik Web',
      () async {
    final provider = _pripraviTestniProvider();
    await provider.server.start('9876', customPort: 0, skipInterfaceScan: true);
    final port = provider.server.port;
    final client = HttpClient();

    try {
      // 1. Javni /live brez PIN-a vrne 200 HTML
      var req = await client.get('127.0.0.1', port, '/live');
      var res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final html = await utf8.decoder.bind(res).join();
      expect(html, contains('LogScore'));

      // 2. Javni /api/public_rezultati brez PIN-a vrne 200 JSON
      req = await client.get('127.0.0.1', port, '/api/public_rezultati');
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final pubJson =
          jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      expect(pubJson.containsKey('posamezno'), true);

      // 3. /api/ping brez PIN-a -> 401
      req = await client.get('127.0.0.1', port, '/api/ping');
      res = await req.close();
      expect(res.statusCode, HttpStatus.unauthorized);
      await res.drain<void>();

      // 4. /api/ping z napačnim PIN-om -> 401
      req = await client.get('127.0.0.1', port, '/api/ping');
      req.headers.set('Authorization', '0000');
      res = await req.close();
      expect(res.statusCode, HttpStatus.unauthorized);
      await res.drain<void>();

      // 5. /api/ping z veljavnim PIN-om -> 200
      req = await client.get('127.0.0.1', port, '/api/ping');
      req.headers.set('Authorization', '9876');
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      await res.drain<void>();

      // 6. /api/ping z Bearer PIN-om -> 200
      req = await client.get('127.0.0.1', port, '/api/ping');
      req.headers.set('Authorization', 'Bearer 9876');
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      await res.drain<void>();

      // 7. CORS preflight OPTIONS z dejanskimi glavami aplikacije ZGS-Sodnik
      req = await client.open('OPTIONS', '127.0.0.1', port, '/api/ping');
      req.headers.set('Origin', 'http://localhost:5000');
      req.headers.set('Access-Control-Request-Method', 'GET');
      req.headers.set(
        'Access-Control-Request-Headers',
        'authorization, content-type, x-judge-name, x-judge-unit, x-judge-role',
      );
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final allowHeaders =
          (res.headers.value('Access-Control-Allow-Headers') ?? '').toLowerCase();
      await res.drain<void>();

      expect(allowHeaders, contains('x-judge-unit'));
      expect(allowHeaders, contains('x-judge-role'));
    } finally {
      client.close(force: true);
      await provider.server.stop();
    }
  });

  // T7: Robustnost HTTP API — pokvarjen JSON, neobstoječ tekmovalec in podvojeno pošiljanje
  test('T7: Robustnost HTTP API — pokvarjen JSON, neznan tekmovalec, deduplikacija',
      () async {
    final provider = _pripraviTestniProvider();
    await provider.server.start('1234', customPort: 0, skipInterfaceScan: true);
    final port = provider.server.port;
    final client = HttpClient();

    try {
      // 1. Pokvarjen JSON -> 400
      var req = await client.post('127.0.0.1', port, '/api/rezultat');
      req.headers.set('Authorization', '1234');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode('{pokvarjen: '));
      var res = await req.close();
      expect(res.statusCode, HttpStatus.badRequest);
      await res.drain<void>();

      // 2. Neobstoječ tekmovalec -> 400
      req = await client.post('127.0.0.1', port, '/api/rezultat');
      req.headers.set('Authorization', '1234');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(<String, dynamic>{
        'tekmovalecId': 'ne-obstaja',
        'startnaSt': 999,
        'disciplinaId': 'balon',
        'tocke': 45,
        'cas': 20.0,
      })));
      res = await req.close();
      expect(res.statusCode, HttpStatus.badRequest);
      await res.drain<void>();

      // 3. Podvojeno / posodobljeno pošiljanje (120 -> 126) brez podvajanja zapisov
      for (final tocke in <int>[120, 126]) {
        req = await client.post('127.0.0.1', port, '/api/rezultat');
        req.headers.set('Authorization', '1234');
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(<String, dynamic>{
          'tekmovalecId': 'tek-7',
          'startnaSt': 7,
          'disciplinaId': 'obr_letve',
          'tocke': tocke,
          'cas': 14.5,
        })));
        res = await req.close();
        expect(res.statusCode, HttpStatus.ok);
        await res.drain<void>();
      }

      final tekList = provider.aktivnoTekmovanje!.tekmovalci;
      expect(tekList.length, 1);
      expect(tekList.first.obrLetve, 126);
      expect(tekList.first.zapisniki.length, 1);
      expect(tekList.first.zapisniki['obr_letve']!.tocke, 126);
    } finally {
      client.close(force: true);
      await provider.server.stop();
    }
  });

  // T8: Medaplikacijska integracija — realni payload iz ZGS-Sodnik na POST /api/rezultat in /api/sodnik/prijava
  test(
      'T8: Medaplikacijska integracija — SK-Evidenca sprejme in v celoti shrani realni ZGS-Sodnik payload',
      () async {
    final provider = _pripraviTestniProvider();
    await provider.server.start('1234', customPort: 0, skipInterfaceScan: true);
    final port = provider.server.port;
    final client = HttpClient();

    try {
      // Najprej prijava sodnika s točnim payloadom iz SodnikProfil.toJson()
      var req = await client.post('127.0.0.1', port, '/api/sodnik/prijava');
      req.headers.set('Authorization', '1234');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(<String, dynamic>{
        'ime': 'Anton',
        'priimek': 'Černe',
        'enota': 'ZGS KE Ptuj',
        'vloga': 'Vodja discipline',
        'dodeljeneDiscipline': <String>['komb_rez'],
        'podpisSodnikaBase64': _kTestPng1x1Base64,
      })));
      var res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      await res.drain<void>();

      // Nato oddaja zapisnika s točnim payloadom iz PovezavaProvider.shraniInPosljiZapisnik()
      req = await client.post('127.0.0.1', port, '/api/rezultat');
      req.headers.set('Authorization', '1234');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(<String, dynamic>{
        'id': 'tek-7',
        'startnaSt': 7,
        'disciplinaId': 'komb_rez',
        'kombRez': 168,
        'casKombRez': 25.4,
        'cas1': 25.3,
        'cas2': 25.5,
        'uporabljenaSredina': true,
        'skPlus': 188,
        'skMinus': 20,
        'skupajTock': 168,
        'osebnaPrvaPomoc': true,
        'pritozba': true,
        'razlogPritozbe': 'Nestrinjanje z meritvijo kota',
        'meritve': <Map<String, dynamic>>[
          <String, dynamic>{
            'zaporednaSt': '1.',
            'naziv': 'Čas',
            'enota': 'sekund',
            'rezultatOpis': '25.40 s',
            'tockePlus': 52,
            'tockeMinus': null,
            'opomba': '',
          },
        ],
        'varnostneKazni': <String, dynamic>{
          'osebnaPrvaPomoc': true,
          'premikanjePriVrteciVerigiStevec': 1,
        },
        'sodnik': <String, dynamic>{
          'ime': 'Anton',
          'priimek': 'Černe',
          'enota': 'ZGS KE Ptuj',
          'vloga': 'Vodja discipline',
        },
        'podpisSodnikaBase64': _kTestPng1x1Base64,
        'podpisTekmovalcaBase64': _kTestPng1x1Base64,
        'casovniZig': '2026-12-08T10:15:00',
      })));
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      await res.drain<void>();

      final tek = provider.aktivnoTekmovanje!.tekmovalci.first;
      expect(tek.kombRez, 168);
      final zap = tek.zapisniki['komb_rez']!;
      expect(zap.tocke, 168);
      expect(zap.podpisSodnikaBase64, _kTestPng1x1Base64);
      expect(zap.podpisTekmovalcaBase64, _kTestPng1x1Base64);

      // Ta preverjanja razkrijejo tiho izgubo podrobnosti zapisnika zaradi neujemanja JSON ključev
      expect(zap.skupajPlus, 188);
      expect(zap.skupajMinus, 20);
      expect(zap.stoparica1, 25.3);
      expect(zap.meritve.isNotEmpty, true);
      expect(zap.kazenskeTocke.isNotEmpty, true);
      expect(zap.opomba, contains('Nestrinjanje'));
    } finally {
      client.close(force: true);
      await provider.server.stop();
    }
  });

  // T10: Celovit test izvoza Excel tabele tekmovanja (.xlsx)
  test(
      'T10: Excel izvoz — šumniki Č/Š/Ž, izenačene točke, nepopolni vnosi, vsi zavihki in formule',
      () async {
    final konfig = KonfiguracijaTekmovanja.lokalno(
      naziv: '26. Gozdarsko tekmovanje Žetale',
      organizator: 'Strojni krožek Žetalanec',
      kraj: 'Žetale',
    );
    konfig.vklopiOcenoTezeHloda = true;
    konfig.dejanskaTezaHlodaKg = 215.5;
    konfig.locenaGostujocaKonkurenca = true;
    konfig.gostujoceEkipe = <String>['SIDG'];

    final tekma = Tekmovanje(
      id: 'tekma-xlsx-qa',
      datum: DateTime(2026, 12, 8),
      konfiguracija: konfig,
      sodnikiZgs: <SodnikZGS>[
        SodnikZGS(
          sodnikId: 's1',
          ime: 'Štefan',
          priimek: 'Černe',
          enota: 'ZGS KE Ptuj',
          vloga: 'Vodja discipline',
          discipline: <String>['zasek', 'balon'],
        ),
      ],
      delavci: <Oseba>[
        Oseba(id: 'd1', ime: 'Jože Žnidarič', vlogaPripis: 'Redar'),
      ],
      tekmovalci: <Tekmovalec>[
        // #3 in #2 imata izenačenih 1450 t -> odloča višji zasek (#2: 620 > #3: 600)
        Tekmovalec(
          id: 't3',
          startnaSt: 3,
          ime: 'Špela',
          priimek: 'Kovačič',
          ekipa: 'KLINCI',
          kategorija: KategorijaTekmovalca.zenske,
          izjavaPodpisana: true,
          obrLetve: 140,
          kombRez: 190,
          precRez: 230,
          zasek: 600,
          klescenje: 260,
          balon: 30,
          casObrLetve: 15.0,
          casKombRez: 25.0,
          casPrecRez: 24.0,
          casZasek: 20.0,
          casKlescenje: 16.0,
          casBalon: 24.00,
          ocenaTezeHlodaKg: 210.0,
        ),
        Tekmovalec(
          id: 't1',
          startnaSt: 1,
          ime: 'Žiga',
          priimek: 'Šuštarčič',
          ekipa: 'SK Žetalanec',
          kategorija: KategorijaTekmovalca.domaciClan,
          izjavaPodpisana: true,
          obrLetve: 140,
          kombRez: 190,
          precRez: 240,
          zasek: 640,
          klescenje: 410,
          balon: 45,
          casObrLetve: 14.0,
          casKombRez: 23.0,
          casPrecRez: 22.0,
          casZasek: 21.0,
          casKlescenje: 18.0,
          casBalon: 22.10,
          ocenaTezeHlodaKg: 215.0,
        ),
        Tekmovalec(
          id: 't2',
          startnaSt: 2,
          ime: 'Črtomir',
          priimek: 'Pečnik',
          ekipa: 'SK Žetalanec',
          kategorija: KategorijaTekmovalca.domaciClan,
          izjavaPodpisana: true,
          obrLetve: 130,
          kombRez: 180,
          precRez: 230,
          zasek: 620,
          klescenje: 250,
          balon: 40,
          casObrLetve: 16.0,
          casKombRez: 26.0,
          casPrecRez: 25.0,
          casZasek: 22.0,
          casKlescenje: 19.0,
          casBalon: 25.00,
          ocenaTezeHlodaKg: 220.0,
        ),
        // #4 in #5 imata 1300 t, enak zasek (550) in klescenje (240) -> odloča nižji skupajCas (#4: 95 s < #5: 110 s)
        Tekmovalec(
          id: 't5',
          startnaSt: 5,
          ime: 'Boštjan',
          priimek: 'Černe',
          ekipa: 'SIDG',
          kategorija: KategorijaTekmovalca.gostIzvenKonkurence,
          izjavaPodpisana: true,
          obrLetve: 120,
          kombRez: 160,
          precRez: 200,
          zasek: 550,
          klescenje: 240,
          balon: 30,
          casObrLetve: 18.0,
          casKombRez: 22.0,
          casPrecRez: 20.0,
          casZasek: 12.0,
          casKlescenje: 10.0,
          casBalon: 28.00,
          ocenaTezeHlodaKg: 200.0,
        ),
        Tekmovalec(
          id: 't4',
          startnaSt: 4,
          ime: 'Miha',
          priimek: 'Žnidaršič',
          ekipa: 'KLINCI',
          kategorija: KategorijaTekmovalca.domaciClan,
          izjavaPodpisana: true,
          obrLetve: 120,
          kombRez: 160,
          precRez: 200,
          zasek: 550,
          klescenje: 240,
          balon: 30,
          casObrLetve: 18.0,
          casKombRez: 18.0,
          casPrecRez: 17.0,
          casZasek: 12.0,
          casKlescenje: 10.0,
          casBalon: 20.00,
          ocenaTezeHlodaKg: 218.0,
        ),
        // #6 nepopolne discipline + nepodpisana izjava
        Tekmovalec(
          id: 't6',
          startnaSt: 6,
          ime: 'Franc',
          priimek: 'Kovač',
          ekipa: 'SK Žetalanec',
          kategorija: KategorijaTekmovalca.domaciClan,
          izjavaPodpisana: false,
          obrLetve: 100,
          kombRez: 120,
          precRez: 150,
          zasek: 0,
          klescenje: 0,
          balon: 0,
          casObrLetve: 15.0,
          casKombRez: 15.0,
          casPrecRez: 15.0,
        ),
      ],
    );

    final bytes = ExcelExporter.ustvariExcelBajte(tekma);
    expect(bytes, isNotNull);
    expect(bytes!.length, greaterThan(5000));
    expect(bytes[0], 0x50); // 'P'
    expect(bytes[1], 0x4B); // 'K'

    final tempFile = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}logscore_qa_test_${DateTime.now().millisecondsSinceEpoch}.xlsx',
    );
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      expect(await tempFile.exists(), true);
      final readBytes = await tempFile.readAsBytes();
      final decoded = ex.Excel.decodeBytes(readBytes);

      const pricakovaniZavihki = <String>[
        'REZULTATI',
        'REZULTATI POSAMEZNO',
        'REZULTATI EKIPNO',
        'OBRAČANJE LETVE',
        'KOMBINIRAN REZ',
        'PRECIZNI REZ',
        'ZASEK',
        'KLEŠČENJE',
        'BALON',
        'OCENA TEŽE HLODA',
      ];
      for (final zavihek in pricakovaniZavihki) {
        expect(decoded.tables.containsKey(zavihek), true,
            reason: 'Manjka zavihek $zavihek');
      }

      // 1. Preveri glave na REZULTATI (A1-M1 in O1-Z1)
      final rez = decoded.tables['REZULTATI']!;
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 0)).value.toString(),
        'Št. št.',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: 0)).value.toString(),
        'KLEŠČ.',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 0)).value.toString(),
        'SKUPAJ',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 14, rowIndex: 0)).value.toString(),
        'Mesto (Domači)',
      );

      // 2. Preveri vrstni red in šumnike na REZULTATI:
      // Row 1: #1 Žiga Šuštarčič (1665)
      // Row 2: #2 Črtomir Pečnik (1450, zasek 620)
      // Row 3: #3 Špela Kovačič (1450, zasek 600)
      // Row 4: #4 Miha Žnidaršič (1300, cas 95.0)
      // Row 5: #5 Boštjan Černe (1300, cas 110.0, gost)
      // Row 6: #6 Franc Kovač (370, izjava 'ne')
      final vrstniRedStartnih = <int>[1, 2, 3, 4, 5, 6];
      for (int i = 0; i < vrstniRedStartnih.length; i++) {
        final stCell = rez
            .cell(ex.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: i + 1))
            .value;
        expect(stCell.toString(), '${vrstniRedStartnih[i]}');
      }
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1)).value.toString(),
        'Žiga',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1)).value.toString(),
        'Šuštarčič',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 2)).value.toString(),
        'Črtomir',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: 1)).value.toString(),
        'da',
      );
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: 6)).value.toString(),
        'ne',
      );

      // Gost Boštjan Černe (#5) ne sme biti v desni tabeli domačih (O-Z), zato mora biti v vrstici 5 (#6 Franc)
      expect(
        rez.cell(ex.CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: 5)).value.toString(),
        '6',
      );

      // 3. Preveri aktivno formulo SUM(E2:J2) na REZULTATI
      final fRez = rez
          .cell(ex.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 1))
          .value;
      expect(fRez, isA<ex.FormulaCellValue>());
      expect((fRez as ex.FormulaCellValue).formula, 'SUM(E2:J2)');

      // 4. Preveri REZULTATI POSAMEZNO: formula SUM(G3:L3) in IZJAVA 'NE' za #6
      final pos = decoded.tables['REZULTATI POSAMEZNO']!;
      final fPos = pos
          .cell(ex.CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: 2))
          .value;
      expect(fPos, isA<ex.FormulaCellValue>());
      expect((fPos as ex.FormulaCellValue).formula, 'SUM(G3:L3)');
      expect(
        pos.cell(ex.CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: 7)).value.toString(),
        'NE',
      );

      // 5. Preveri REZULTATI EKIPNO: formula SUM(E3:E5) za prvo ekipo (SK Žetalanec)
      final ek = decoded.tables['REZULTATI EKIPNO']!;
      final fEk = ek
          .cell(ex.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 5))
          .value;
      expect(fEk, isA<ex.FormulaCellValue>());
      expect((fEk as ex.FormulaCellValue).formula, 'SUM(E3:E5)');

      // 6. Preveri OCENA TEŽE HLODA: formula ABS(F3-$F$1) in vrstni red (#1 Žiga 215.0 odstopa 0.5 kg)
      final teza = decoded.tables['OCENA TEŽE HLODA']!;
      expect(
        teza.cell(ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 2)).value.toString(),
        'Žiga',
      );
      final fTeza = teza
          .cell(ex.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 2))
          .value;
      expect(fTeza, isA<ex.FormulaCellValue>());
      expect((fTeza as ex.FormulaCellValue).formula, 'ABS(F3-\$F\$1)');
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  });

  // T11b: Digitalna izjava, mladoletnost, 20-točkovni tehnični pregled žage in blokada nastopa
  test(
      'T11b: Digitalna izjava, preverjanje mladoletnosti in 20-točkovni tehnični pregled žage',
      () {
    // Tehnični pregled žage (Preglednica 2)
    final nepopoln = TehnicniPregledZage(
      imaPrvoPomoc: true,
      tockePregleda: List<bool>.generate(20, (i) => i < 19),
    );
    expect(nepopoln.steviloOkTock, 19);
    expect(nepopoln.vseTockeOk, false);
    expect(nepopoln.tehnicnoBrezhiben, false);

    final brezPP = TehnicniPregledZage(
      imaPrvoPomoc: false,
      tockePregleda: List<bool>.filled(20, true),
    );
    expect(brezPP.vseTockeOk, true);
    expect(brezPP.tehnicnoBrezhiben, false);

    final brezhiben = TehnicniPregledZage(
      imaPrvoPomoc: true,
      tockePregleda: List<bool>.filled(20, true),
    );
    expect(brezhiben.tehnicnoBrezhiben, true);

    // Mladoletnost na dan tekmovanja
    final datumTekme = DateTime(2026, 12, 8);
    final mladoleten = Tekmovalec(
      id: 'm1',
      ime: 'Luka',
      priimek: 'Mladi',
      ekipa: 'KLINCI',
      datumRojstva: DateTime(2008, 12, 9), // 17 let, 364 dni
    );
    expect(mladoleten.jeMladoletenNaDatum(datumTekme), true);

    final polnoleten = Tekmovalec(
      id: 'm2',
      ime: 'Ana',
      priimek: 'Polnoletna',
      ekipa: 'KLINCI',
      datumRojstva: DateTime(2008, 12, 8), // natanko 18 let
    );
    expect(polnoleten.jeMladoletenNaDatum(datumTekme), false);

    // Blokada nastopa brez izjave ali prve pomoči v toApiJson
    final konfig = KonfiguracijaTekmovanja.drzavno();
    final brezIzjave = Tekmovalec(
      id: 'b1',
      ime: 'Test',
      priimek: 'BrezIzjave',
      ekipa: 'A',
      izjavaPodpisana: false,
      tehnicniPregled: brezhiben,
    );
    expect(brezIzjave.toApiJson(konfig)['blokiranNastop'], true);

    final brezPrvePomociTek = Tekmovalec(
      id: 'b2',
      ime: 'Test',
      priimek: 'BrezPP',
      ekipa: 'A',
      izjavaPodpisana: true,
      tehnicniPregled: brezPP,
    );
    expect(brezPrvePomociTek.toApiJson(konfig)['blokiranNastop'], true);

    final dovoljen = Tekmovalec(
      id: 'b3',
      ime: 'Test',
      priimek: 'OK',
      ekipa: 'A',
      izjavaPodpisana: true,
      tehnicniPregled: brezhiben,
    );
    expect(dovoljen.toApiJson(konfig)['blokiranNastop'], false);
  });
}
