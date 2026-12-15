// ============================================================================
// FILE: zgs_sodnik/lib/backend/zasek_backend.dart
// ROLE: Pure domain scoring engine and input/output DTOs for Discipline IV:
//       Zasek in podžagovanje (Tree Felling, Zapisnik IV, Pravilnik ZGS/IALC
//       2022, Preglednice 10–14, max 660 pts).
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/zasek_frontend.dart (ZasekZaslon): calls
//       ZasekBackend.izracunaj(vhod), serializes ZasekVhod.toJson() into
//       MeritveniZapisnik.suroveStanjeJson, and re-hydrates saved state via
//       ZasekVhod.fromJson(...).
// OUTBOUND CONNECTIONS:
//   - backend/models.dart: VarnostneKazniModel (jePrvaDisciplina: false),
//     MeritevPostavka.
// CROSS-APP LINKS:
//   - Synced via PovezavaProvider.shraniInPosljiZapisnik -> SK-Evidenca
//     POST /api/rezultat (disciplinaId: 'zasek', kljucTocke: 'zasek',
//     kljucCas: 'casZasek').
// ============================================================================

import 'dart:math';

import 'models.dart';

// Input state DTO for Discipline IV (Zapisnik IV, max 660 pts:
// 60 time + 400 direction + 20 depth + 60 angle + 60 hinge width + 60 hinge height).
// Saved into MeritveniZapisnik.suroveStanjeJson for later editing.
class ZasekVhod {
  final int skupinaZage;
  final double casSekunde;
  // Lateral deviation from the target stake at 15 m distance (cm, 1 pt/cm deduction from 400).
  final double odstopanjeSmeriCm;
  // Sloping top cut exceeded the allowed 25 cm height mark (-100 pts).
  final bool visinaPosevnegaRezaCezOznako;
  // Back-cut ("podžagovanje") chord curvature > 2 cm (-100 pts).
  final bool krivinaTetiveNad2Cm;
  // Notch depth ("globina zaseka") in cm (ideal: 7.0..12.0 cm = 20 pts).
  final double globinaZasekaCm;
  // True if the notch has a broken/double face angle, averaging kotM1 and kotM2.
  final bool lomljenKot;
  // Primary notch angle measurement M1 in degrees (ideal 45°..55° = 60 pts).
  final double kotM1;
  // Secondary notch angle measurement M2 in degrees (used when lomljenKot == true).
  final double kotM2;
  // Hinge ("ščetina") width on left and right sides in mm; worse side determines score.
  final double sirinaScetineLevoMm;
  final double sirinaScetineDesnoMm;
  // Hinge ("ščetina") step height on left and right sides in mm; worse side determines score.
  final double visinaScetineLevoMm;
  final double visinaScetineDesnoMm;
  // Back-cut lower than notch floor (negative hinge height): zeroes ALL points for Discipline IV.
  final bool negativnaVisinaScetine;
  // Count of extra back-cut kerfs > 10 mm ("novi urezi podžagovanja") (-20 pts each).
  final int noviUreziPodzagovanjaStevec;
  // Notch cut mismatch ("neujemanje rezov zaseka") in mm (> 15 mm: -10 pts/mm over 15).
  final double neujemanjeRezovMm;
  // Forbidden marking with chainsaw or aids (-50 pts).
  final bool prepovedanoOznacevanje;
  final VarnostneKazniModel varnost;

  const ZasekVhod({
    this.skupinaZage = 2,
    this.casSekunde = 0.0,
    this.odstopanjeSmeriCm = 0.0,
    this.visinaPosevnegaRezaCezOznako = false,
    this.krivinaTetiveNad2Cm = false,
    this.globinaZasekaCm = 9.0,
    this.lomljenKot = false,
    this.kotM1 = 50.0,
    this.kotM2 = 50.0,
    this.sirinaScetineLevoMm = 30.0,
    this.sirinaScetineDesnoMm = 30.0,
    this.visinaScetineLevoMm = 28.0,
    this.visinaScetineDesnoMm = 28.0,
    this.negativnaVisinaScetine = false,
    this.noviUreziPodzagovanjaStevec = 0,
    this.neujemanjeRezovMm = 0.0,
    this.prepovedanoOznacevanje = false,
    this.varnost = const VarnostneKazniModel(),
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'skupinaZage': skupinaZage,
        'casSekunde': casSekunde,
        'odstopanjeSmeriCm': odstopanjeSmeriCm,
        'visinaPosevnegaRezaCezOznako': visinaPosevnegaRezaCezOznako,
        'krivinaTetiveNad2Cm': krivinaTetiveNad2Cm,
        'globinaZasekaCm': globinaZasekaCm,
        'lomljenKot': lomljenKot,
        'kotM1': kotM1,
        'kotM2': kotM2,
        'sirinaScetineLevoMm': sirinaScetineLevoMm,
        'sirinaScetineDesnoMm': sirinaScetineDesnoMm,
        'visinaScetineLevoMm': visinaScetineLevoMm,
        'visinaScetineDesnoMm': visinaScetineDesnoMm,
        'negativnaVisinaScetine': negativnaVisinaScetine,
        'noviUreziPodzagovanjaStevec': noviUreziPodzagovanjaStevec,
        'neujemanjeRezovMm': neujemanjeRezovMm,
        'prepovedanoOznacevanje': prepovedanoOznacevanje,
        'varnost': varnost.toJson(),
      };

  factory ZasekVhod.fromJson(Map<String, dynamic> json) {
    return ZasekVhod(
      skupinaZage: (json['skupinaZage'] as num?)?.toInt() == 1 ? 1 : 2,
      casSekunde: (json['casSekunde'] as num?)?.toDouble() ?? 0.0,
      odstopanjeSmeriCm: (json['odstopanjeSmeriCm'] as num?)?.toDouble() ?? 0.0,
      visinaPosevnegaRezaCezOznako:
          json['visinaPosevnegaRezaCezOznako'] == true,
      krivinaTetiveNad2Cm: json['krivinaTetiveNad2Cm'] == true,
      globinaZasekaCm: (json['globinaZasekaCm'] as num?)?.toDouble() ?? 9.0,
      lomljenKot: json['lomljenKot'] == true,
      kotM1: (json['kotM1'] as num?)?.toDouble() ?? 50.0,
      kotM2: (json['kotM2'] as num?)?.toDouble() ?? 50.0,
      sirinaScetineLevoMm:
          (json['sirinaScetineLevoMm'] as num?)?.toDouble() ?? 30.0,
      sirinaScetineDesnoMm:
          (json['sirinaScetineDesnoMm'] as num?)?.toDouble() ?? 30.0,
      visinaScetineLevoMm:
          (json['visinaScetineLevoMm'] as num?)?.toDouble() ?? 28.0,
      visinaScetineDesnoMm:
          (json['visinaScetineDesnoMm'] as num?)?.toDouble() ?? 28.0,
      negativnaVisinaScetine: json['negativnaVisinaScetine'] == true,
      noviUreziPodzagovanjaStevec:
          (json['noviUreziPodzagovanjaStevec'] as num?)?.toInt() ?? 0,
      neujemanjeRezovMm: (json['neujemanjeRezovMm'] as num?)?.toDouble() ?? 0.0,
      prepovedanoOznacevanje: json['prepovedanoOznacevanje'] == true,
      varnost: json['varnost'] is Map
          ? VarnostneKazniModel.fromJson(
              Map<String, dynamic>.from(json['varnost'] as Map),
            )
          : const VarnostneKazniModel(),
    );
  }
}

// Computed breakdown for Discipline IV consumed by ZasekZaslon.
class ZasekRezultat {
  final int tockeCas;
  final int tockeSmer;
  final int tockeGlobina;
  final int kotZasekaStopinje;
  final int tockeKot;
  final int tockeSirinaScetine;
  final int tockeVisinaScetine;
  final int tockeKakovost;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final bool nicTockZaNalogo;
  final List<MeritevPostavka> postavke;

  const ZasekRezultat({
    required this.tockeCas,
    required this.tockeSmer,
    required this.tockeGlobina,
    required this.kotZasekaStopinje,
    required this.tockeKot,
    required this.tockeSirinaScetine,
    required this.tockeVisinaScetine,
    required this.tockeKakovost,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.nicTockZaNalogo,
    required this.postavke,
  });
}

// Scoring calculator for Discipline IV (Zasek in podžagovanje, max 660 pts)
// per Pravilnik ZGS/IALC 2022, Preglednice 10–14.
class ZasekBackend {
  // 1. Time points:
  // - <= optimalniCasSek (default 90 s): 60 pts
  // - > optimalniCasSek .. < maxCasSek: 60 - (sek - optimalniCasSek) * 2
  // - >= maxCasSek (default 120 s): 0 pts
  static int izracunajTockeZaCas(
    double casSekunde, {
    int optimalniCasSek = 90,
    int maxCasSek = 120,
  }) {
    if (casSekunde <= 0) return 0;
    final int sek = casSekunde.round();
    if (sek <= optimalniCasSek) return 60;
    if (sek >= maxCasSek) return 0;
    return max(0, 60 - (sek - optimalniCasSek) * 2);
  }

  // 2. Felling direction deviation at 15 m (Preglednica 10):
  // 400 - rounded cm deviation (clamped >= 0).
  static int izracunajTockeSmer(double odstopanjeCm) {
    return max(0, 400 - max(0, odstopanjeCm.round()));
  }

  // 5. Notch depth in cm (Preglednica 11), quantized to 0.1 cm (tenthsCm):
  // - 7.0 .. 12.0 cm (70..120): 20 pts
  // - 6.0 .. 6.9 or 12.1 .. 13.0 cm: 15 pts
  // - 5.0 .. 5.9 or 13.1 .. 14.0 cm: 10 pts
  // - 4.0 .. 4.9 or 14.1 .. 15.0 cm: 5 pts
  // - < 4.0 or > 15.0 cm: 0 pts
  static int izracunajTockeGlobina(double globinaCm) {
    final int tenthsCm = (globinaCm * 10).round();
    if (tenthsCm >= 70 && tenthsCm <= 120) return 20;
    if ((tenthsCm >= 60 && tenthsCm <= 69) ||
        (tenthsCm >= 121 && tenthsCm <= 130)) {
      return 15;
    }
    if ((tenthsCm >= 50 && tenthsCm <= 59) ||
        (tenthsCm >= 131 && tenthsCm <= 140)) {
      return 10;
    }
    if ((tenthsCm >= 40 && tenthsCm <= 49) ||
        (tenthsCm >= 141 && tenthsCm <= 150)) {
      return 5;
    }
    return 0;
  }

  // 6a. Computes effective notch angle in whole degrees:
  // single measurement kotM1.round(), or ((kotM1 + kotM2) / 2.0).round() if lomljenKot.
  static int izracunajKoncniKot({
    required bool lomljenKot,
    required double kotM1,
    required double kotM2,
  }) {
    if (!lomljenKot) return kotM1.round();
    return ((kotM1 + kotM2) / 2.0).round();
  }

  // 6b. Notch angle points (Preglednica 12):
  // - 45°..55°: 60 pts
  // - <= 39° or >= 61°: 0 pts
  // - 40°..44° or 56°..60°: -10 pts per degree outside 45°..55°
  static int izracunajTockeKot(int kotStopinje) {
    if (kotStopinje >= 45 && kotStopinje <= 55) return 60;
    if (kotStopinje <= 39 || kotStopinje >= 61) return 0;
    if (kotStopinje < 45) {
      return max(0, 60 - (45 - kotStopinje) * 10);
    }
    return max(0, 60 - (kotStopinje - 55) * 10);
  }

  // 7. Hinge ("ščetina") width points for one side in mm (Preglednica 13):
  // - 25..35 mm: 60 pts
  // - <= 10 or >= 50 mm: 0 pts
  // - 11..24 or 36..49 mm: -4 pts per mm outside 25..35 mm
  static int izracunajTockeSirinaEneStrani(double sirinaMm) {
    final int mm = sirinaMm.round();
    if (mm >= 25 && mm <= 35) return 60;
    if (mm <= 10 || mm >= 50) return 0;
    if (mm < 25) return max(0, 60 - (25 - mm) * 4);
    return max(0, 60 - (mm - 35) * 4);
  }

  // 8. Hinge ("ščetina") height points for one side in mm (Preglednica 14):
  // - 20..35 mm: 60 pts
  // - <= 8 or >= 47 mm: 0 pts
  // - 9..19 or 36..46 mm: -5 pts per mm outside 20..35 mm
  static int izracunajTockeVisinaEneStrani(double visinaMm) {
    final int mm = visinaMm.round();
    if (mm >= 20 && mm <= 35) return 60;
    if (mm <= 8 || mm >= 47) return 0;
    if (mm < 20) return max(0, 60 - (20 - mm) * 5);
    return max(0, 60 - (mm - 35) * 5);
  }

  // Evaluates full Discipline IV score, deductions, and Zapisnik IV line items.
  // Domain rules:
  // - negativnaVisinaScetine or !osebnaPrvaPomoc -> nicTockZaNalogo = true (0 pts total).
  // - Hinge width and hinge height each take the LESS favorable side:
  //   min(left, right).
  // - Penalties: sloping cut > 25 cm (-100), chord curvature > 2 cm (-100),
  //   extra back-cut kerfs > 10 mm (-20/cut), notch cut mismatch > 15 mm
  //   (-10 pts per mm above 15 mm), forbidden marking (-50), plus Preglednica 1.
  static ZasekRezultat izracunaj(
    ZasekVhod vhod, {
    KonfiguracijaPravil? konfiguracija,
  }) {
    final int optCas = konfiguracija?.zasekOptimalniCasSek ?? 90;
    final int maxCas = konfiguracija?.zasekMaxCasSek ?? 120;
    final bool brezPrvePomoci = !vhod.varnost.osebnaPrvaPomoc;
    final bool negativnaVisina = vhod.negativnaVisinaScetine ||
        vhod.visinaScetineLevoMm < 0 ||
        vhod.visinaScetineDesnoMm < 0;
    final bool nicTockZaNalogo = negativnaVisina || brezPrvePomoci;

    final int tockeCas = nicTockZaNalogo
        ? 0
        : izracunajTockeZaCas(
            vhod.casSekunde,
            optimalniCasSek: optCas,
            maxCasSek: maxCas,
          );
    final int tockeSmer =
        nicTockZaNalogo ? 0 : izracunajTockeSmer(vhod.odstopanjeSmeriCm);
    final int tockeGlobina =
        nicTockZaNalogo ? 0 : izracunajTockeGlobina(vhod.globinaZasekaCm);

    final int koncniKot = izracunajKoncniKot(
      lomljenKot: vhod.lomljenKot,
      kotM1: vhod.kotM1,
      kotM2: vhod.kotM2,
    );
    final int tockeKot = nicTockZaNalogo ? 0 : izracunajTockeKot(koncniKot);

    final int sirinaL = izracunajTockeSirinaEneStrani(vhod.sirinaScetineLevoMm);
    final int sirinaD =
        izracunajTockeSirinaEneStrani(vhod.sirinaScetineDesnoMm);
    final int tockeSirina = nicTockZaNalogo ? 0 : min(sirinaL, sirinaD);

    final int visinaL = izracunajTockeVisinaEneStrani(vhod.visinaScetineLevoMm);
    final int visinaD =
        izracunajTockeVisinaEneStrani(vhod.visinaScetineDesnoMm);
    final int tockeVisina = nicTockZaNalogo ? 0 : min(visinaL, visinaD);

    final int tockeKakovost =
        tockeSmer + tockeGlobina + tockeKot + tockeSirina + tockeVisina;
    final int skPlus = nicTockZaNalogo ? 0 : (tockeCas + tockeKakovost);

    final int kVisinaPosevnega = vhod.visinaPosevnegaRezaCezOznako ? 100 : 0;
    final int kKrivina = vhod.krivinaTetiveNad2Cm ? 100 : 0;
    final int kNoviUrezi = vhod.noviUreziPodzagovanjaStevec * 20;
    final int neujemanjeMm = max(0, vhod.neujemanjeRezovMm.round());
    final int kNeujemanje = neujemanjeMm > 15 ? (neujemanjeMm - 15) * 10 : 0;
    final int kOznacevanje = vhod.prepovedanoOznacevanje ? 50 : 0;

    final int specKazni =
        kVisinaPosevnega + kKrivina + kNoviUrezi + kNeujemanje + kOznacevanje;
    final int varnostneKazni =
        vhod.varnost.izracunajKazenskeTocke(jePrvaDisciplina: false);

    final int skMinus = specKazni + varnostneKazni;
    final int skupajTock = nicTockZaNalogo ? 0 : max(0, skPlus - skMinus);

    final postavke = <MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: '1.',
        naziv:
            'Čas (≤ $optCas s = 60 t; nad $optCas s = -2 t/s; ≥ $maxCas s = 0 t)',
        enota: 'sekund',
        rezultatOpis: vhod.casSekunde > 0
            ? '${vhod.casSekunde.toStringAsFixed(2)} s'
            : '-',
        tockePlus: tockeCas,
      ),
      MeritevPostavka(
        zaporednaSt: '2.',
        naziv: 'Odstopanje od smeri podiranja (na 15 m)',
        enota: 'cm',
        rezultatOpis: '${vhod.odstopanjeSmeriCm.round()} cm',
        tockePlus: tockeSmer,
      ),
      MeritevPostavka(
        zaporednaSt: '3.',
        naziv: 'Višina poševnega reza čez dovoljeno oznako (> 25 cm)',
        enota: '- 100 točk',
        rezultatOpis: vhod.visinaPosevnegaRezaCezOznako ? 'da' : 'ne',
        tockeMinus: kVisinaPosevnega,
      ),
      MeritevPostavka(
        zaporednaSt: '4.',
        naziv: 'Krivina tetive podžagovanja > 2 cm',
        enota: '- 100 točk',
        rezultatOpis: vhod.krivinaTetiveNad2Cm ? 'da' : 'ne',
        tockeMinus: kKrivina,
      ),
      MeritevPostavka(
        zaporednaSt: '5.',
        naziv: 'Globina zaseka',
        enota: 'cm',
        rezultatOpis: '${vhod.globinaZasekaCm.toStringAsFixed(1)} cm',
        tockePlus: tockeGlobina,
      ),
      MeritevPostavka(
        zaporednaSt: '6.',
        naziv: 'Kot zaseka',
        enota: 'stopinja (°)',
        rezultatOpis: vhod.lomljenKot
            ? 'M1:${vhod.kotM1.round()}° / M2:${vhod.kotM2.round()}° -> $koncniKot°'
            : '$koncniKot°',
        tockePlus: tockeKot,
      ),
      MeritevPostavka(
        zaporednaSt: '7.',
        naziv: 'Širina ščetine (upoštevana manj ugodna stran)',
        enota: 'mm',
        rezultatOpis:
            'L:${vhod.sirinaScetineLevoMm.round()} mm / D:${vhod.sirinaScetineDesnoMm.round()} mm',
        tockePlus: tockeSirina,
      ),
      MeritevPostavka(
        zaporednaSt: '8.',
        naziv: 'Višina ščetine (upoštevana manj ugodna stran)',
        enota: 'mm',
        rezultatOpis:
            'L:${vhod.visinaScetineLevoMm.round()} mm / D:${vhod.visinaScetineDesnoMm.round()} mm',
        tockePlus: tockeVisina,
      ),
      MeritevPostavka(
        zaporednaSt: '8a.',
        naziv: 'Negativna višina ščetine (podžagovanje nižje)',
        enota: '0 t za nalogo',
        rezultatOpis: vhod.negativnaVisinaScetine ? 'da' : 'ne',
        opomba: vhod.negativnaVisinaScetine
            ? '0 točk za celotno disciplino'
            : '',
      ),
      MeritevPostavka(
        zaporednaSt: '9.',
        naziv: 'Novi urezi podžagovanja > 10 mm',
        enota: '- 20 točk / urez',
        rezultatOpis: vhod.noviUreziPodzagovanjaStevec > 0
            ? '${vhod.noviUreziPodzagovanjaStevec}x da'
            : 'ne',
        tockeMinus: kNoviUrezi,
      ),
      MeritevPostavka(
        zaporednaSt: '10.',
        naziv: 'Neujemanje rezov zaseka (> 15 mm: -10 t/mm)',
        enota: 'mm',
        rezultatOpis: '$neujemanjeMm mm',
        tockeMinus: kNeujemanje,
      ),
      MeritevPostavka(
        zaporednaSt: '11.',
        naziv: 'Prepovedano označevanje z motorno žago ali pomagali',
        enota: '- 50 točk',
        rezultatOpis: vhod.prepovedanoOznacevanje ? 'da' : 'ne',
        tockeMinus: kOznacevanje,
      ),
    ];

    return ZasekRezultat(
      tockeCas: tockeCas,
      tockeSmer: tockeSmer,
      tockeGlobina: tockeGlobina,
      kotZasekaStopinje: koncniKot,
      tockeKot: tockeKot,
      tockeSirinaScetine: tockeSirina,
      tockeVisinaScetine: tockeVisina,
      tockeKakovost: tockeKakovost,
      skPlus: skPlus,
      skMinus: skMinus,
      skupajTock: skupajTock,
      nicTockZaNalogo: nicTockZaNalogo,
      postavke: postavke,
    );
  }
}
