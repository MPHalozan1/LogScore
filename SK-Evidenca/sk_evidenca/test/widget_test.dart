//**************
// test/widget_test.dart *
// Preizkus zagona prenovljenega uporabniškega vmesnika, *
// urejevalnika pravil, predlog pravil, profilov (Državno vs Lokalno), *
// Excel izvoza ter preverjanje vseh zaslonov brez RenderFlex prelivov *
//**************

import 'package:excel/excel.dart' as ex;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gozdarska_evidenca/backend.dart';
import 'package:gozdarska_evidenca/frontend.dart';
import 'package:gozdarska_evidenca/main.dart';
import 'package:provider/provider.dart';

TekmovanjeProvider _narediTestniProvider() {
  final provider = TekmovanjeProvider(initAsync: false);
  final tekmovalci = [
    Tekmovalec(
      id: 't-1',
      startnaSt: 1,
      ime: 'Matjaž',
      priimek: 'Butolen',
      ekipa: 'KLINCI',
      izjavaPodpisana: true,
      obrLetve: 128,
      kombRez: 152,
      precRez: 241,
      zasek: 638,
      klescenje: 402,
      balon: 45,
      casBalon: 32.66,
      tehnicniPregled: TehnicniPregledZage.legacyDefault(),
    ),
    Tekmovalec(
      id: 't-2',
      startnaSt: 2,
      ime: 'Šimen',
      priimek: 'Drašler',
      ekipa: 'SIDG',
      kategorija: KategorijaTekmovalca.gostIzvenKonkurence,
      izjavaPodpisana: false,
      obrLetve: 120,
      balon: 30,
      casBalon: 20.1,
      tehnicniPregled: TehnicniPregledZage(imaPrvoPomoc: false),
    ),
  ];
  provider.ustvariNovoTekmovanje(
    DateTime(2026, 4, 26),
    [
      SodnikZGS(
        sodnikId: 's-1',
        ime: 'Anton',
        priimek: 'Bedenik',
        enota: 'SK Žetalanec',
        vloga: 'Vodja discipline',
        discipline: ['balon', 'zasek'],
        zadnjiPing: DateTime.now(),
      ),
    ],
    [Oseba(id: 'd-1', ime: 'Jože Butolen', vlogaPripis: 'Redar')],
    tekmovalci,
    konfiguracija: KonfiguracijaTekmovanja.lokalno(
      naziv: '25. Gozdarsko tekmovanje Žetale',
      organizator: 'Strojni krožek Žetalanec',
      kraj: 'Žetale',
    ),
    izzrebajStartneStevilke: false,
  );
  return provider;
}

void main() {
  testWidgets('Preveri zagon prenovljene aplikacije in lastne zgornje vrstice', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final provider = TekmovanjeProvider(initAsync: false);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TekmovanjeProvider>.value(value: provider),
        ],
        child: const GozdarskaAplikacija(),
      ),
    );

    expect(find.text('LOGSCORE — SK-EVIDENCA'), findsOneWidget);
    expect(find.text('USTVARI NOVO TEKMO'), findsOneWidget);
    expect(find.text('Strežnik in Hotspot izklopljena'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Preveri zaklenjeni profil Državno vs prilagodljivi profil Lokalno in predloge', () {
    final drzavno = KonfiguracijaTekmovanja.drzavno();
    expect(drzavno.tip, TipTekmovanja.drzavno);
    expect(drzavno.balonMaxCasSek, 45);
    expect(drzavno.balonPoljaTocke, [45, 30, 20, 10, 5]);
    expect(drzavno.zasekOptimalniCasSek, 90);
    expect(drzavno.zasekMaxCasSek, 120);
    expect(drzavno.klescenjeSteviloKolickov, 30);
    expect(drzavno.klescenjeOsnovneTocke, 200);

    final provider = _narediTestniProvider();
    final lokalno = KonfiguracijaTekmovanja.lokalno(organizator: 'Strojni krožek Žetalanec');
    lokalno.balonMaxCasSek = 60;
    lokalno.vklopiOcenoTezeHloda = true;
    lokalno.dejanskaTezaHlodaKg = 245.5;
    provider.posodobiKonfiguracijo(lokalno);

    expect(provider.aktivnoTekmovanje!.konfiguracija.tip, TipTekmovanja.lokalno);
    expect(provider.aktivnoTekmovanje!.konfiguracija.balonMaxCasSek, 60);
    expect(provider.aktivnoTekmovanje!.konfiguracija.verzijaKonfiguracije, 2);

    provider.shraniPredlogoPravil('Pokal Žetale', provider.aktivnoTekmovanje!.konfiguracija);
    expect(provider.predlogePravil.length, 1);
    expect(provider.predlogePravil.first.imePredloge, 'Pokal Žetale');
    provider.izbrisiPredlogoPravil(provider.predlogePravil.first.id);
    expect(provider.predlogePravil.isEmpty, true);
  });

  testWidgets('Urejevalnik pravilnika shrani spremembe in poveča verzijo konfiguracije', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final provider = _narediTestniProvider();
    final zacetnaVerzija = provider.aktivnoTekmovanje!.konfiguracija.verzijaKonfiguracije;

    await tester.pumpWidget(
      ChangeNotifierProvider<TekmovanjeProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: TacticalTheme.lightTheme(provider.seedColor, provider.gostotaTabel),
          home: Scaffold(
            body: ZavihekKonfiguracija(
              tekma: provider.aktivnoTekmovanje!,
              provider: provider,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('60 s'));
    await tester.pump();
    await tester.tap(find.text('Shrani in sinhroniziraj s sodniki'));
    await tester.pumpAndSettle();

    expect(provider.aktivnoTekmovanje!.konfiguracija.balonMaxCasSek, 60);
    expect(provider.aktivnoTekmovanje!.konfiguracija.verzijaKonfiguracije, greaterThan(zacetnaVerzija));
    expect(tester.takeException(), isNull);
  });

  testWidgets('NadzornaPlosca in vsi zavihki (vključno z Live TV) brez prelivov na 1280x720 in 1920x1080',
      (WidgetTester tester) async {
    for (final size in [const Size(1280, 720), const Size(1920, 1080)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      final provider = _narediTestniProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<TekmovanjeProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: TacticalTheme.lightTheme(provider.seedColor, provider.gostotaTabel),
            home: NadzornaPlosca(key: ValueKey(size)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final label in [
        'Posamezno',
        'Ekipno',
        'Live TV',
        'Osebje',
        'Pravilnik',
        'Strežnik / PIN',
      ]) {
        await tester.tap(find.text(label));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'Overflow na zavihku $label pri $size');
      }
    }
    tester.view.resetPhysicalSize();
  });

  test('Preveri strukturo Excel izvoza z aktivnimi formulami in vsemi zavihki', () {
    final konfig = KonfiguracijaTekmovanja.lokalno(
      naziv: '25. Gozdarsko tekmovanje',
      organizator: 'Strojni krožek Žetalanec',
      kraj: 'Žetale',
    );
    konfig.vklopiOcenoTezeHloda = true;
    konfig.dejanskaTezaHlodaKg = 180.0;

    final tekma = Tekmovanje(
      id: 't-excel',
      datum: DateTime(2026, 4, 26),
      konfiguracija: konfig,
      sodnikiZgs: [
        SodnikZGS(
          sodnikId: 's1',
          ime: 'Dejan',
          priimek: 'Munda',
          enota: 'ZGS',
          vloga: 'Vodja discipline',
          discipline: ['balon'],
        ),
      ],
      delavci: [Oseba(id: 'd1', ime: 'Jože Butolen', vlogaPripis: 'Redar')],
      tekmovalci: [
        Tekmovalec(
          id: '1',
          startnaSt: 5,
          ime: 'Šimen',
          priimek: 'Drašler',
          ekipa: 'SIDG',
          kategorija: KategorijaTekmovalca.gostIzvenKonkurence,
          izjavaPodpisana: true,
          obrLetve: 126,
          kombRez: 188,
          precRez: 234,
          zasek: 630,
          klescenje: 430,
          balon: 20,
          casBalon: 10.14,
          ocenaTezeHlodaKg: 178.0,
        ),
        Tekmovalec(
          id: '2',
          startnaSt: 11,
          ime: 'Matjaž',
          priimek: 'Butolen',
          ekipa: 'KLINCI',
          kategorija: KategorijaTekmovalca.domaciClan,
          izjavaPodpisana: true,
          obrLetve: 128,
          kombRez: 152,
          precRez: 241,
          zasek: 638,
          klescenje: 402,
          balon: 45,
          casBalon: 32.66,
          ocenaTezeHlodaKg: 185.0,
        ),
      ],
    );

    final bytes = ExcelExporter.ustvariExcelBajte(tekma);
    expect(bytes, isNotNull);
    final decoded = ex.Excel.decodeBytes(bytes!);

    expect(decoded.tables.containsKey('REZULTATI'), true);
    expect(decoded.tables.containsKey('REZULTATI POSAMEZNO'), true);
    expect(decoded.tables.containsKey('REZULTATI EKIPNO'), true);
    expect(decoded.tables.containsKey('OBRAČANJE LETVE'), true);
    expect(decoded.tables.containsKey('KOMBINIRAN REZ'), true);
    expect(decoded.tables.containsKey('PRECIZNI REZ'), true);
    expect(decoded.tables.containsKey('ZASEK'), true);
    expect(decoded.tables.containsKey('KLEŠČENJE'), true);
    expect(decoded.tables.containsKey('BALON'), true);
    expect(decoded.tables.containsKey('OCENA TEŽE HLODA'), true);

    final rezSheet = decoded.tables['REZULTATI']!;
    final skupajCell = rezSheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 1));
    expect(skupajCell.value, isA<ex.FormulaCellValue>());
    expect((skupajCell.value as ex.FormulaCellValue).formula, 'SUM(E2:J2)');

    final domaciIme = rezSheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 16, rowIndex: 1));
    expect(domaciIme.value.toString(), contains('Matjaž'));
  });
}
