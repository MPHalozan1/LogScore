//**************
// widget_test.dart *
// Preizkus zagona aplikacije ZGS-Sodnik (LogScore), usmerjanja ob *
// prvem/ponovnem zagonu, branja QR JSON kode, dvosmerne sinhronizacije *
// s strežnikom ter preverjanje zaslonov brez prelivov na 360x800 in 430x932 *
//**************

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zgs_sodnik/backend/models.dart';
import 'package:zgs_sodnik/backend/povezava_backend.dart';
import 'package:zgs_sodnik/frontend/editorial_theme.dart';
import 'package:zgs_sodnik/frontend/podpis_dialog_frontend.dart';
import 'package:zgs_sodnik/frontend/povezava_frontend.dart';
import 'package:zgs_sodnik/main.dart';

void main() {
  test('Preveri razčlenjevanje enotne QR kode iz SK-Evidence (vključno s profilom)', () {
    final ok = PovezavaProvider.parsirajQrKodo(
      '{"ip":"192.168.137.1","port":8080,"pin":"5678","wifi_ssid":"LogScore-AP","wifi_password":"Gozd2026","ime":"Janez","priimek":"Kranjec","oe":"OE Maribor","vloga":"Glavni sodnik","discipline":["zasek","balon"],"podpis":"{\\"v\\":1,\\"w\\":340,\\"h\\":150,\\"s\\":[[[10,20],[60,55]]]}"}',
    );
    expect(ok, isNotNull);
    expect(ok!.ip, '192.168.137.1');
    expect(ok.port, '8080');
    expect(ok.pin, '5678');
    expect(ok.ssid, 'LogScore-AP');
    expect(ok.wifiPass, 'Gozd2026');
    expect(ok.ime, 'Janez');
    expect(ok.priimek, 'Kranjec');
    expect(ok.oe, 'OE Maribor');
    expect(ok.vloga, 'Glavni sodnik');
    expect(ok.discipline, <String>['zasek', 'balon']);
    expect(ok.podpis, contains('"v":1'));

    expect(PovezavaProvider.parsirajQrKodo('neveljaven tekst'), isNull);
    expect(PovezavaProvider.parsirajQrKodo('{"port":8080}'), isNull);
  });

  testWidgets('Prvi zagon brez profila odpre prijavo sodnika (PovezavaZaslon)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final provider = PovezavaProvider(avtoSync: false, initAsync: false);
    await tester.runAsync(() => provider.naloziNastavitve());

    await tester.pumpWidget(
      ChangeNotifierProvider<PovezavaProvider>.value(
        value: provider,
        child: const SodniskiKalkulatorApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PovezavaZaslon), findsOneWidget);
    expect(find.text('Poveži in prijavi se'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Vračajoči sodnik pristane na DomovZaslon brez prelivov (360x800 in 430x932, Light & Dark)',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'sodnik_profil_json': jsonEncode(
        const SodnikProfil(
          sodnikId: 'sod-99',
          ime: 'Anton',
          priimek: 'Bedenik',
          enota: 'SK Žetalanec',
          vloga: 'Vodja discipline',
        ).toJson(),
      ),
      'cached_tekmovalci': jsonEncode([
        TekmovalecModel(
          id: 't1',
          startnaSt: 1,
          ime: 'Matjaž',
          priimek: 'Butolen',
          ekipa: 'KLINCI',
          izjavaPodpisana: false,
          imaPrvoPomoc: false,
        ).toJson(),
      ]),
    });

    final provider = PovezavaProvider(avtoSync: false, initAsync: false);
    await tester.runAsync(() => provider.naloziNastavitve());

    for (final size in [const Size(360, 800), const Size(430, 932)]) {
      for (final dark in [false, true]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        provider.isDarkMode = dark;

        await tester.pumpWidget(
          ChangeNotifierProvider<PovezavaProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: EditorialMobileTheme.lightTheme(provider.seedColor),
              darkTheme: EditorialMobileTheme.darkTheme(provider.seedColor),
              themeMode: dark ? ThemeMode.dark : ThemeMode.light,
              home: const PovezavaZaslon(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Overflow na PovezavaZaslon pri $size dark=$dark');

        await tester.pumpWidget(
          ChangeNotifierProvider<PovezavaProvider>.value(
            value: provider,
            child: const SodniskiKalkulatorApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('POVEŽI'), findsOneWidget);
        expect(find.text('Menjava verige'), findsOneWidget);
        expect(find.text('Brez podpisane izjave'), findsOneWidget);
        expect(find.text('Brez 1. pomoči'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Overflow na DomovZaslon pri $size dark=$dark');
      }
    }
    tester.view.resetPhysicalSize();
  });

  test('Dvosmerna prijava sodnika in takojšen prejem tekmovalcev ter pravil s strežnika',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final mockServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    Map<String, dynamic>? prejetaPrijava;
    mockServer.listen((HttpRequest req) async {
      final path = req.uri.path;
      final auth = req.headers.value('Authorization') ?? '';
      if (auth != 'Bearer 4321' && auth != '4321') {
        req.response.statusCode = HttpStatus.unauthorized;
        await req.response.close();
        return;
      }
      if (path == '/api/sodnik/prijava' && req.method == 'POST') {
        final raw = await utf8.decoder.bind(req).join();
        prejetaPrijava = jsonDecode(raw) as Map<String, dynamic>;
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.add(utf8.encode(jsonEncode({
          'status': 'ok',
          'konfiguracija': {
            'tipTekmovanja': 'lokalno',
            'nazivTekmovanja': 'Pokal Žetale',
            'balonMaxCasSek': 60,
            'balonPoljaTocke': [50, 35, 20, 10, 5],
            'verzijaKonfiguracije': 3,
          },
          'tekmovalci': [
            {
              'id': 'tek-1',
              'startnaSt': 7,
              'ime': 'Luka',
              'priimek': 'Kovač',
              'ekipa': 'SK Žetalanec',
              'skupinaZage': 1,
              'steviloMatic': 1,
              'imaPrvoPomoc': true,
              'izjavaPodpisana': true,
            }
          ],
        })));
        await req.response.close();
        return;
      }
      if (path == '/api/konfiguracija') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.add(utf8.encode(jsonEncode({
          'tipTekmovanja': 'lokalno',
          'nazivTekmovanja': 'Pokal Žetale',
          'balonMaxCasSek': 60,
          'balonPoljaTocke': [50, 35, 20, 10, 5],
          'verzijaKonfiguracije': 3,
        })));
        await req.response.close();
        return;
      }
      if (path == '/api/tekmovalci') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.add(utf8.encode(jsonEncode([
          {
            'id': 'tek-1',
            'startnaSt': 7,
            'ime': 'Luka',
            'priimek': 'Kovač',
            'ekipa': 'SK Žetalanec',
            'skupinaZage': 1,
            'steviloMatic': 1,
            'imaPrvoPomoc': true,
            'izjavaPodpisana': true,
          }
        ])));
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    try {
      final provider = PovezavaProvider(avtoSync: false, initAsync: false);
      await provider.shraniNastavitve(
        novIp: '127.0.0.1',
        novPort: '${mockServer.port}',
        novPin: '4321',
        novProfil: const SodnikProfil(
          sodnikId: 's-1',
          ime: 'Marko',
          priimek: 'Horvat',
          enota: 'Gozdarsko društvo Dravinja',
          vloga: 'Pomočnik',
        ),
      );

      final ok = await provider.poveziInOsvezi();
      expect(ok, true);
      expect(provider.jePovezano, true);
      expect(prejetaPrijava, isNotNull);
      expect(prejetaPrijava!['enota'], 'Gozdarsko društvo Dravinja');
      expect(provider.tekmovalci.length, 1);
      expect(provider.tekmovalci.first.ime, 'Luka');
      expect(provider.konfiguracija.balonCasovnaMeja, 60.0);
      expect(provider.konfiguracija.nazivTekmovanja, 'Pokal Žetale');
    } finally {
      await mockServer.close(force: true);
      HttpOverrides.global = prevOverrides;
    }
  });

  test('Offline vrsta Wi-Fi Burst ustvari client_uuid in izvede burst brez podvajanja', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = PovezavaProvider(avtoSync: false, initAsync: false);
    await provider.shraniProfilSodnika(
      const SodnikProfil(
        sodnikId: 'sod-burst',
        ime: 'Miha',
        priimek: 'Novak',
        enota: 'OE Celje',
        vloga: 'Glavni sodnik',
      ),
    );

    final zap = MeritveniZapisnik(
      idZapisnika: 't7_zasek',
      tekmovalecId: 't7',
      startnaSt: 7,
      imeTekmovalca: 'Boštjan',
      priimekTekmovalca: 'Kovač',
      ekipa: 'EKIPA A',
      disciplinaId: 'zasek',
      zapisnikOznaka: 'Zapisnik IV',
      disciplinaNaziv: 'Zasek in podžagovanje',
      cas1: 88.5,
      cas2: null,
      uporabljenaSredina: false,
      koncniCas: 88.5,
      osebnaPrvaPomoc: true,
      skupinaZageAliMaticOpis: 'Skupina II (≥ 56 cm³)',
      postavkeMeritev: const <MeritevPostavka>[],
      varnostneKazni: const VarnostneKazniModel(),
      suroveStanjeJson: const <String, dynamic>{},
      tockeCas: 55,
      tockeKakovost: 520,
      skPlus: 575,
      skMinus: 0,
      skupajTock: 575,
      nicTockZaNalogo: false,
      pritozba: false,
      sodnikIme: 'Miha',
      sodnikPriimek: 'Novak',
      sodnikEnota: 'OE Celje',
      sodnikVloga: 'Glavni sodnik',
      casovniZigIso: DateTime(2026, 6, 1).toIso8601String(),
    );

    // Shrani v offline vrsto brez takojšnjega pošiljanja
    final ok = await provider.shraniInPosljiZapisnik(zap, posljiTakoj: false);
    expect(ok, false);
    expect(provider.cakajociRezultati.length, 1);
    final uuid = provider.cakajociRezultati.first['client_uuid']?.toString() ?? '';
    expect(uuid.length, greaterThanOrEqualTo(32));

    // Preveri še prenos prek mock strežnika
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final mockServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final List<String> uuids = [];
    mockServer.listen((HttpRequest req) async {
      final raw = await utf8.decoder.bind(req).join();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      uuids.add(decoded['client_uuid']?.toString() ?? '');
      req.response.statusCode = HttpStatus.ok;
      req.response.write('{"status":"ok","duplikat":false}');
      await req.response.close();
    });

    try {
      provider.ipNaslov = '127.0.0.1';
      provider.port = '${mockServer.port}';
      final poslani = await provider.posljiCakajoceRezultate(omogociJitter: false);
      expect(poslani, 1);
      expect(uuids, <String>[uuid]);
      expect(provider.cakajociRezultati, isEmpty);
    } finally {
      await mockServer.close(force: true);
      HttpOverrides.global = prevOverrides;
    }
  });

  testWidgets('Stroga pravila podpisov: samodejna raba podpisa sodnika in prazen podpis tekmovalca',
      (WidgetTester tester) async {
    const vectorPodpis = '{"v":1,"w":340,"h":150,"s":[[[10,20],[60,55]]]}';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'sodnik_profil_json': jsonEncode(
        const SodnikProfil(
          sodnikId: 'sod-sig',
          ime: 'Luka',
          priimek: 'Zupan',
          enota: 'OE Postojna',
          vloga: 'Glavni sodnik',
          podpisSodnikaBase64: vectorPodpis,
        ).toJson(),
      ),
    });
    final provider = PovezavaProvider(avtoSync: false, initAsync: false);
    await tester.runAsync(() => provider.naloziNastavitve());

    final osnutek = MeritveniZapisnik(
      idZapisnika: 't1_balon',
      tekmovalecId: 't1',
      startnaSt: 1,
      imeTekmovalca: 'Ana',
      priimekTekmovalca: 'Horvat',
      ekipa: 'OE Kranj',
      disciplinaId: 'balon',
      zapisnikOznaka: 'Zapisnik VI',
      disciplinaNaziv: 'Podiranje na balon',
      cas1: 25.0,
      cas2: null,
      uporabljenaSredina: false,
      koncniCas: 25.0,
      osebnaPrvaPomoc: true,
      skupinaZageAliMaticOpis: 'Skupina I',
      postavkeMeritev: const <MeritevPostavka>[],
      varnostneKazni: const VarnostneKazniModel(),
      suroveStanjeJson: const <String, dynamic>{},
      tockeCas: 0,
      tockeKakovost: 45,
      skPlus: 45,
      skMinus: 0,
      skupajTock: 45,
      nicTockZaNalogo: false,
      pritozba: false,
      sodnikIme: 'Luka',
      sodnikPriimek: 'Zupan',
      sodnikEnota: 'OE Postojna',
      sodnikVloga: 'Glavni sodnik',
      casovniZigIso: DateTime(2026, 6, 1).toIso8601String(),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<PovezavaProvider>.value(
        value: provider,
        child: MaterialApp(
          home: ZakljuciZapisnikZaslon(osnutekZapisnika: osnutek),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shranjen podpis sodnika priložen'), findsOneWidget);
    expect(find.text('Spremeni podpis sodnika'), findsOneWidget);

    // Klik na gumb za spremembo odpre platno za nov podpis sodnika
    await tester.tap(find.text('Spremeni podpis sodnika'));
    await tester.pumpAndSettle();
    expect(find.text('Vnesite nov podpis sodnika za vse nadaljnje zapisnike:'), findsOneWidget);
  });
}
