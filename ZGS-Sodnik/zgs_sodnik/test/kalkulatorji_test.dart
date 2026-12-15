//**************
// kalkulatorji_test.dart *
// Enotni testi vseh 6 uradnih kalkulatorjev po Pravilniku 2022, *
// sredine dveh štoparic in generiranja PDF dokumentov s šumniki *
//**************

import 'package:flutter_test/flutter_test.dart';
import 'package:zgs_sodnik/backend/balon_backend.dart';
import 'package:zgs_sodnik/backend/klescenje_backend.dart';
import 'package:zgs_sodnik/backend/kombiniran_rez_backend.dart';
import 'package:zgs_sodnik/backend/models.dart';
import 'package:zgs_sodnik/backend/obracanje_letve_backend.dart';
import 'package:zgs_sodnik/backend/pdf_izvoz_backend.dart';
import 'package:zgs_sodnik/backend/precizni_rez_backend.dart';
import 'package:zgs_sodnik/backend/zasek_backend.dart';
import 'package:zgs_sodnik/frontend/stoparica_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('I. Menjava verige in obračanje letve (Preglednica 3)', () {
    test('1 matica — mejne vrednosti časa', () {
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
          casSekunde: 12.6,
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
      expect(
        ObracanjeLetveBackend.izracunajTockeZaCas(
          steviloMatic: 1,
          casSekunde: 34.6,
        ),
        45,
      );
      expect(
        ObracanjeLetveBackend.izracunajTockeZaCas(
          steviloMatic: 1,
          casSekunde: 4.2,
        ),
        142,
      );
    });

    test('2 matici — koraki 0,5 s in uradni korak 1,0 s (80..70 t)', () {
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
          casSekunde: 29.0,
        ),
        80,
      );
      expect(
        ObracanjeLetveBackend.izracunajTockeZaCas(
          steviloMatic: 2,
          casSekunde: 38.1,
        ),
        70,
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
          casSekunde: 51.1,
        ),
        45,
      );
    });

    test('Kazni in izguba točk zaradi poznejše discipline', () {
      final rez = ObracanjeLetveBackend.izracunaj(
        const ObracanjeLetveVhod(
          steviloMatic: 2,
          casSekunde: 18.5,
          padecDelovStevec: 1,
          varnost: VarnostneKazniModel(prenasanjeBrezScitnikaStevec: 1),
        ),
      );
      expect(rez.tockeCas, 100);
      expect(rez.skMinus, 40);
      expect(rez.skupajTock, 60);

      final izguba = ObracanjeLetveBackend.izracunaj(
        const ObracanjeLetveVhod(
          steviloMatic: 2,
          casSekunde: 18.5,
          izgubaZaradiKasnejseDisciplin: true,
        ),
      );
      expect(izguba.skupajTock, 0);
    });
  });

  group('II. Kombinirani rez', () {
    test('Čas po skupinah, pravokotnost (Preglednica 5) in zob (Preglednica 6)',
        () {
      expect(
        KombiniranRezBackend.izracunajTockeZaCas(
          skupinaZage: 1,
          casSekunde: 30.0,
        ),
        50,
      );
      expect(
        KombiniranRezBackend.izracunajTockeZaCas(
          skupinaZage: 2,
          casSekunde: 22.0,
        ),
        55,
      );

      expect(
        KombiniranRezBackend.izracunajTockePravokotnost(
          KombiniranRezBackend.odstopanjeIzKota(88.75),
        ),
        30,
      );
      expect(
        KombiniranRezBackend.izracunajTockePravokotnost(
          KombiniranRezBackend.odstopanjeIzKota(88.74),
        ),
        27,
      );
      expect(
        KombiniranRezBackend.izracunajTockePravokotnost(
          KombiniranRezBackend.odstopanjeIzKota(95.74),
        ),
        3,
      );
      expect(
        KombiniranRezBackend.izracunajTockePravokotnost(
          KombiniranRezBackend.odstopanjeIzKota(95.75),
        ),
        0,
      );

      expect(KombiniranRezBackend.izracunajTockeZob(1), 45);
      expect(KombiniranRezBackend.izracunajTockeZob(2), 40);
      expect(KombiniranRezBackend.izracunajTockeZob(3), 36);
      expect(KombiniranRezBackend.izracunajTockeZob(4), 33);
      expect(KombiniranRezBackend.izracunajTockeZob(14), 3);
      expect(KombiniranRezBackend.izracunajTockeZob(15), 0);
    });

    test('Izpad verige pusti kakovost in sproži izgubaObracanjaLetve', () {
      final rez = KombiniranRezBackend.izracunaj(
        const KombiniranRezVhod(
          skupinaZage: 2,
          casSekunde: 27.0,
          izpadlaVerigaAliMatica: true,
        ),
      );
      expect(rez.tockeCas, 0);
      expect(rez.tockeKakovost, 150);
      expect(rez.izgubaObracanjaLetve, true);

      final nic = KombiniranRezBackend.izracunaj(
        const KombiniranRezVhod(
          skupinaZage: 2,
          casSekunde: 27.0,
          kolutNiPadelNaTla: true,
        ),
      );
      expect(nic.skupajTock, 0);
      expect(nic.nicTockZaNalogo, true);
    });
  });

  group('III. Precizni rez', () {
    test('Pravokotnost, ostanek (0,49 vs 0,50 mm) in zarez deske na 1. hlodu',
        () {
      expect(
        PrecizniRezBackend.izracunajTockePravokotnost(
          KombiniranRezBackend.odstopanjeIzKota(88.75),
        ),
        20,
      );
      expect(
        PrecizniRezBackend.izracunajTockePravokotnost(
          KombiniranRezBackend.odstopanjeIzKota(85.74),
        ),
        0,
      );
      expect(PrecizniRezBackend.izracunajTockeNatancnost(0.49), 80);
      expect(PrecizniRezBackend.izracunajTockeNatancnost(0.50), 78);
      expect(PrecizniRezBackend.izracunajTockeNatancnost(40.0), 0);

      final rez = PrecizniRezBackend.izracunaj(
        const PrecizniRezVhod(
          skupinaZage: 2,
          casSekunde: 27.0,
          hlod1: HlodPrecizniPodatki(zarezaVDesko: true, ostanekMm: 0.0),
          hlod2: HlodPrecizniPodatki(zarezaVDesko: false, ostanekMm: 0.4),
        ),
      );
      expect(rez.tockeCas, 50);
      expect(rez.tockePravokotnostHlod1, 0);
      expect(rez.tockeNatancnostHlod1, 0);
      expect(rez.tockePravokotnostHlod2, 20);
      expect(rez.tockeNatancnostHlod2, 80);
      expect(rez.skupajTock, 150);
    });
  });

  group('IV. Zasek in podžagovanje', () {
    test('Maksimalnih 660 točk, lomljen kot, ščetina in negativna višina', () {
      final maxRez = ZasekBackend.izracunaj(const ZasekVhod(casSekunde: 85.0));
      expect(maxRez.skupajTock, 660);

      final rez = ZasekBackend.izracunaj(
        const ZasekVhod(
          casSekunde: 91.0,
          odstopanjeSmeriCm: 10,
          globinaZasekaCm: 6.5,
          lomljenKot: true,
          kotM1: 44,
          kotM2: 46,
          sirinaScetineLevoMm: 30,
          sirinaScetineDesnoMm: 24,
          visinaScetineLevoMm: 25,
          visinaScetineDesnoMm: 19,
          neujemanjeRezovMm: 18,
        ),
      );
      expect(rez.tockeCas, 58);
      expect(rez.tockeSmer, 390);
      expect(rez.tockeGlobina, 15);
      expect(rez.kotZasekaStopinje, 45);
      expect(rez.tockeKot, 60);
      expect(rez.tockeSirinaScetine, 56);
      expect(rez.tockeVisinaScetine, 55);
      expect(rez.skMinus, 30);
      expect(rez.skupajTock, 58 + 390 + 15 + 60 + 56 + 55 - 30);

      final neg = ZasekBackend.izracunaj(
        const ZasekVhod(casSekunde: 80.0, negativnaVisinaScetine: true),
      );
      expect(neg.skupajTock, 0);
    });
  });

  group('V. Kleščenje (Preglednica 15)', () {
    test('Časovni razredi in kazni za kakovost', () {
      expect(KlescenjeBackend.izracunajTockeZaCas(30.0), 200);
      expect(KlescenjeBackend.izracunajTockeZaCas(30.4), 200);
      expect(KlescenjeBackend.izracunajTockeZaCas(11.0), 276);
      expect(KlescenjeBackend.izracunajTockeZaCas(39.4), 164);

      final rez = KlescenjeBackend.izracunaj(
        const KlescenjeVhod(
          casSekunde: 30.2,
          strceljNad5MmStevec: 1,
          ureznineNad35MmStevec: 1,
        ),
      );
      expect(rez.skPlus, 400);
      expect(rez.skMinus, 60);
      expect(rez.skupajTock, 340);
    });
  });

  group('VI. Podiranje droga na balon', () {
    test('Državni in lokalni profil ter prekoračitev časa', () {
      const drzavno = KonfiguracijaPravil();
      final lokalno = KonfiguracijaPravil.lokalniProfil(
        balonCasovnaMeja: 60.0,
        balonTockePolj: const <int>[45, 30, 20, 15, 10, 5],
      );

      final ok = BalonBackend.izracunaj(
        const BalonVhod(casSekunde: 45.0, izbranoPoljeIndeks: 0),
        drzavno,
      );
      expect(ok.skupajTock, 45);

      final prepozno = BalonBackend.izracunaj(
        const BalonVhod(casSekunde: 45.01, izbranoPoljeIndeks: 0),
        drzavno,
      );
      expect(prepozno.skupajTock, 0);
      expect(prepozno.prekoracenCas, true);

      final lokRez = BalonBackend.izracunaj(
        const BalonVhod(casSekunde: 52.0, izbranoPoljeIndeks: 3),
        lokalno,
      );
      expect(lokRez.tockeZadetka, 15);
      expect(lokRez.skupajTock, 15);
    });
  });

  group('Štoparica in PDF izvoz s šumniki', () {
    test('Aritmetična sredina dveh štoparic', () {
      expect(SodniskaStoparicaWidget.izracunajSredino(12.34, 12.37), 12.36);
    });

    test('Generira veljavne PDF datoteke s šumniki č, š, ž', () async {
      final zapisnik = MeritveniZapisnik(
        idZapisnika: 't1_zasek',
        tekmovalecId: 't1',
        startnaSt: 7,
        imeTekmovalca: 'Žiga',
        priimekTekmovalca: 'Šuštarčič',
        ekipa: 'ZGS KE Ptuj',
        disciplinaId: 'zasek',
        zapisnikOznaka: 'Zapisnik IV',
        disciplinaNaziv: 'Zasek in podžagovanje',
        cas1: 84.10,
        cas2: 84.30,
        uporabljenaSredina: true,
        koncniCas: 84.20,
        osebnaPrvaPomoc: true,
        skupinaZageAliMaticOpis: 'Skupina II (≥ 56 cm³)',
        postavkeMeritev: ZasekBackend.izracunaj(
          const ZasekVhod(casSekunde: 84.20),
        ).postavke,
        varnostneKazni: const VarnostneKazniModel(),
        suroveStanjeJson: const <String, dynamic>{},
        tockeCas: 60,
        tockeKakovost: 600,
        skPlus: 660,
        skMinus: 0,
        skupajTock: 660,
        nicTockZaNalogo: false,
        pritozba: false,
        sodnikIme: 'Janez',
        sodnikPriimek: 'Černe',
        sodnikEnota: 'ZGS KE Ptuj',
        sodnikVloga: 'Vodja discipline',
        casovniZigIso: '2026-12-01T14:30:00',
      );

      final pdfSingle = await PdfIzvozBackend.generirajPdfZapisnikDiscipline(
        zapisnik,
        const KonfiguracijaPravil(),
      );
      expect(pdfSingle.length, greaterThan(1000));
      expect(String.fromCharCodes(pdfSingle.take(4)), '%PDF');

      final tekmovalec = TekmovalecModel(
        id: 't1',
        startnaSt: 7,
        ime: 'Žiga',
        priimek: 'Šuštarčič',
        ekipa: 'ZGS KE Ptuj',
        zasek: 660,
        casZasek: 84.20,
      );
      final pdfKarton =
          await PdfIzvozBackend.generirajSkupniPdfKartonTekmovalca(
        tekmovalec: tekmovalec,
        zapisnikiTekmovalca: <MeritveniZapisnik>[zapisnik],
        konf: const KonfiguracijaPravil(),
        sodnik: const SodnikProfil(
          ime: 'Janez',
          priimek: 'Černe',
          enota: 'ZGS KE Ptuj',
        ),
      );
      expect(pdfKarton.length, greaterThan(1500));
      expect(String.fromCharCodes(pdfKarton.take(4)), '%PDF');
    });
  });

  group('Dopolnitve Pravilnika ZGS/IALC 2022', () {
    test('Zasek: 90s optimalno / 120s meja za obe skupini in negativna višina ščetine = 0 t', () {
      expect(ZasekBackend.izracunajTockeZaCas(90.0), 60);
      expect(ZasekBackend.izracunajTockeZaCas(91.0), 58);
      expect(ZasekBackend.izracunajTockeZaCas(120.0), 0);

      final zaSkupino1 = ZasekBackend.izracunaj(
        const ZasekVhod(
          skupinaZage: 1,
          casSekunde: 90.0,
          varnost: VarnostneKazniModel(osebnaPrvaPomoc: true),
        ),
        konfiguracija: const KonfiguracijaPravil(),
      );
      expect(zaSkupino1.tockeCas, 60);

      final customCas = ZasekBackend.izracunaj(
        const ZasekVhod(
          skupinaZage: 2,
          casSekunde: 100.0,
          varnost: VarnostneKazniModel(osebnaPrvaPomoc: true),
        ),
        konfiguracija: const KonfiguracijaPravil(
          zasekOptimalniCasSek: 80,
          zasekMaxCasSek: 110,
        ),
      );
      expect(customCas.tockeCas, 20);

      final negScetina = ZasekBackend.izracunaj(
        const ZasekVhod(
          casSekunde: 75.0,
          visinaScetineLevoMm: -2.0,
          varnost: VarnostneKazniModel(osebnaPrvaPomoc: true),
        ),
        konfiguracija: const KonfiguracijaPravil(),
      );
      expect(negScetina.nicTockZaNalogo, true);
      expect(negScetina.skupajTock, 0);
    });

    test('Balon: 5 krogov [45,30,20,10,5] in stroga meja > 45.00 s', () {
      const konf = KonfiguracijaPravil();
      expect(konf.balonTockePolj, [45, 30, 20, 10, 5]);
      final natanko45 = BalonBackend.izracunaj(
        const BalonVhod(
          casSekunde: 45.00,
          izbranoPoljeIndeks: 0,
          varnost: VarnostneKazniModel(osebnaPrvaPomoc: true),
        ),
        konf,
      );
      expect(natanko45.prekoracenCas, false);
      expect(natanko45.skupajTock, 45);

      final cezMejo = BalonBackend.izracunaj(
        const BalonVhod(
          casSekunde: 45.01,
          izbranoPoljeIndeks: 0,
          varnost: VarnostneKazniModel(osebnaPrvaPomoc: true),
        ),
        konf,
      );
      expect(cezMejo.prekoracenCas, true);
      expect(cezMejo.skupajTock, 0);
    });

    test('Kleščenje: prilagodljive osnovne točke in število količkov', () {
      final res = KlescenjeBackend.izracunaj(
        const KlescenjeVhod(
          casSekunde: 30.0,
          varnost: VarnostneKazniModel(osebnaPrvaPomoc: true),
        ),
        konfiguracija: const KonfiguracijaPravil(
          klescenjeOsnovneTocke: 150,
          klescenjeSteviloKolickov: 24,
        ),
      );
      expect(res.osnovneTocke, 150);
      expect(res.tockeCas, 200);
      expect(res.skupajTock, 350);
    });

    test('Kombinirani & Precizni rez: debelina koluta 0.0 mm (< 30 mm) je napačna', () {
      const k = HlodKombiniranPodatki(minDebelinaMm: 0.0);
      const p = HlodPrecizniPodatki(minDebelinaMm: 29.9);
      const kOk = HlodKombiniranPodatki(minDebelinaMm: 30.0, maxDebelinaMm: 80.0);
      expect(k.jeDebelinaNapacna, true);
      expect(p.jeDebelinaNapacna, true);
      expect(kOk.jeDebelinaNapacna, false);
    });
  });
}
