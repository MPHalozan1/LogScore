// ============================================================================
// FILE: zgs_sodnik/lib/backend/klescenje_backend.dart
// ROLE: Pure domain scoring engine and input/output DTOs for Discipline V:
//       Kleščenje (Limbing, Zapisnik V, Pravilnik ZGS/IALC 2022, Preglednica 15).
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/klescenje_frontend.dart (KlescenjeZaslon): calls
//       KlescenjeBackend.izracunaj(vhod), serializes KlescenjeVhod.toJson()
//       into MeritveniZapisnik.suroveStanjeJson, and re-hydrates saved state
//       via KlescenjeVhod.fromJson(...).
// OUTBOUND CONNECTIONS:
//   - backend/models.dart: VarnostneKazniModel (jePrvaDisciplina: false),
//     MeritevPostavka.
// CROSS-APP LINKS:
//   - Synced via PovezavaProvider.shraniInPosljiZapisnik -> SK-Evidenca
//     POST /api/rezultat (disciplinaId: 'klescenje', kljucTocke: 'klescenje',
//     kljucCas: 'casKlescenje').
// ============================================================================

import 'dart:math';

import 'models.dart';

// Input state DTO for Discipline V (Zapisnik V).
// Saved into MeritveniZapisnik.suroveStanjeJson for later editing.
class KlescenjeVhod {
  // Whether the limbing task was completed; false zeroes both 200 base pts and time pts.
  final bool nalogaOpravljena;
  final double casSekunde;
  // Count of remaining stubs >= 5 mm ("štrcelj >= 5 mm") (-20 pts each).
  final int strceljNad5MmStevec;
  // Count of unlimbed or partially nicked dowels ("neokleščen/delno zarezan količek") (-30 pts each).
  final int neoklescenKolicekStevec;
  // Count of cuts into the trunk longer than 35 mm (-40 pts each).
  final int ureznineNad35MmStevec;
  // Count of removing cut dowels by hand while the chain is running (-20 pts each).
  final int odstranjevanjeKolickovStevec;
  // Guide bar or body crossed the start line before the start signal (-20 pts).
  final bool letevAliTeloCezStartnoCrto;
  // False start (-20 pts).
  final bool prehiterStart;
  // Count of illegal foot movements while the chain is running (-20 pts each).
  final int nedovoljenoPremikanjeNogStevec;
  final VarnostneKazniModel varnost;

  const KlescenjeVhod({
    this.nalogaOpravljena = true,
    this.casSekunde = 0.0,
    this.strceljNad5MmStevec = 0,
    this.neoklescenKolicekStevec = 0,
    this.ureznineNad35MmStevec = 0,
    this.odstranjevanjeKolickovStevec = 0,
    this.letevAliTeloCezStartnoCrto = false,
    this.prehiterStart = false,
    this.nedovoljenoPremikanjeNogStevec = 0,
    this.varnost = const VarnostneKazniModel(),
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'nalogaOpravljena': nalogaOpravljena,
        'casSekunde': casSekunde,
        'strceljNad5MmStevec': strceljNad5MmStevec,
        'neoklescenKolicekStevec': neoklescenKolicekStevec,
        'ureznineNad35MmStevec': ureznineNad35MmStevec,
        'odstranjevanjeKolickovStevec': odstranjevanjeKolickovStevec,
        'letevAliTeloCezStartnoCrto': letevAliTeloCezStartnoCrto,
        'prehiterStart': prehiterStart,
        'nedovoljenoPremikanjeNogStevec': nedovoljenoPremikanjeNogStevec,
        'varnost': varnost.toJson(),
      };

  factory KlescenjeVhod.fromJson(Map<String, dynamic> json) {
    return KlescenjeVhod(
      nalogaOpravljena: json['nalogaOpravljena'] != false,
      casSekunde: (json['casSekunde'] as num?)?.toDouble() ?? 0.0,
      strceljNad5MmStevec: (json['strceljNad5MmStevec'] as num?)?.toInt() ?? 0,
      neoklescenKolicekStevec:
          (json['neoklescenKolicekStevec'] as num?)?.toInt() ?? 0,
      ureznineNad35MmStevec:
          (json['ureznineNad35MmStevec'] as num?)?.toInt() ?? 0,
      odstranjevanjeKolickovStevec:
          (json['odstranjevanjeKolickovStevec'] as num?)?.toInt() ?? 0,
      letevAliTeloCezStartnoCrto: json['letevAliTeloCezStartnoCrto'] == true,
      prehiterStart: json['prehiterStart'] == true,
      nedovoljenoPremikanjeNogStevec:
          (json['nedovoljenoPremikanjeNogStevec'] as num?)?.toInt() ?? 0,
      varnost: json['varnost'] is Map
          ? VarnostneKazniModel.fromJson(
              Map<String, dynamic>.from(json['varnost'] as Map),
            )
          : const VarnostneKazniModel(),
    );
  }
}

// Computed breakdown for Discipline V consumed by KlescenjeZaslon.
class KlescenjeRezultat {
  final int osnovneTocke;
  final int tockeCas;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final List<MeritevPostavka> postavke;

  const KlescenjeRezultat({
    required this.osnovneTocke,
    required this.tockeCas,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.postavke,
  });
}

// Scoring calculator for Discipline V (Kleščenje) per Preglednica 15 (Pravilnik 2022).
class KlescenjeBackend {
  // Computes time points per Preglednica 15:
  // Time is quantized into 0.5 s buckets: tenths = (casSekunde * 10).round(),
  // bucket = tenths ~/ 5. Bucket 60 (30.0–30.4 s) yields 200 pts, +/- 2 pts per
  // 0.5 s bucket faster/slower, floored at 0.
  static int izracunajTockeZaCas(double casSekunde) {
    if (casSekunde <= 0) return 0;
    final int tenths = (casSekunde * 10).round();
    if (tenths <= 0) return 0;
    final int bucket = tenths ~/ 5;
    return max(0, 200 + (60 - bucket) * 2);
  }

  // Evaluates full Discipline V score, penalties, and Zapisnik V line items.
  // Domain rules:
  // - veljavna = vhod.nalogaOpravljena && vhod.varnost.osebnaPrvaPomoc.
  // - If valid, competitor starts with 200 base credit points (osnovneTocke) +
  //   time points from Preglednica 15 -> skPlus = osnovneTocke + tockeCas.
  // - Specific penalties: stubs >= 5 mm (-20), unlimbed dowel (-30), trunk cuts
  //   > 35 mm (-40), removing dowels by hand with running chain (-20), crossing
  //   start line (-20), false start (-20), illegal foot movement (-20/move),
  //   plus Preglednica 1 safety penalties (jePrvaDisciplina: false).
  // - skupajTock = veljavna ? max(0, skPlus - skMinus) : 0.
  static KlescenjeRezultat izracunaj(
    KlescenjeVhod vhod, {
    KonfiguracijaPravil? konfiguracija,
  }) {
    final bool brezPrvePomoci = !vhod.varnost.osebnaPrvaPomoc;
    final bool veljavna = vhod.nalogaOpravljena && !brezPrvePomoci;
    final int osnovaKonf = konfiguracija?.klescenjeOsnovneTocke ?? 200;
    final int kolickiKonf = konfiguracija?.klescenjeSteviloKolickov ?? 30;

    final int osnovneTocke = veljavna ? osnovaKonf : 0;
    final int tockeCas =
        veljavna ? izracunajTockeZaCas(vhod.casSekunde) : 0;
    final int skPlus = osnovneTocke + tockeCas;

    final int kStrcelj = vhod.strceljNad5MmStevec * 20;
    final int kNeoklescen = vhod.neoklescenKolicekStevec * 30;
    final int kUreznine = vhod.ureznineNad35MmStevec * 40;
    final int kOdstranjevanje = vhod.odstranjevanjeKolickovStevec * 20;
    final int kStartnaCrta = vhod.letevAliTeloCezStartnoCrto ? 20 : 0;
    final int kPrehiterStart = vhod.prehiterStart ? 20 : 0;
    final int kPremikNog = vhod.nedovoljenoPremikanjeNogStevec * 20;

    final int specKazni = kStrcelj +
        kNeoklescen +
        kUreznine +
        kOdstranjevanje +
        kStartnaCrta +
        kPrehiterStart +
        kPremikNog;
    final int varnostneKazni =
        vhod.varnost.izracunajKazenskeTocke(jePrvaDisciplina: false);

    final int skMinus = specKazni + varnostneKazni;
    final int skupajTock = veljavna ? max(0, skPlus - skMinus) : 0;

    final postavke = <MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: '1.',
        naziv: 'Osnovne kreditne točke za kleščenje ($kolickiKonf količkov)',
        enota: '$osnovaKonf točk',
        rezultatOpis: vhod.nalogaOpravljena ? 'opravljeno' : 'ni opravljeno',
        tockePlus: osnovneTocke,
      ),
      MeritevPostavka(
        zaporednaSt: '2.',
        naziv: 'Čas (30,0–30,4 s = 200 t; ±2 t / 0,5 s)',
        enota: 'sekund',
        rezultatOpis: vhod.casSekunde > 0
            ? '${vhod.casSekunde.toStringAsFixed(2)} s'
            : '-',
        tockePlus: tockeCas,
      ),
      MeritevPostavka(
        zaporednaSt: '3.',
        naziv: 'Štrcelj ≥ 5 mm',
        enota: '- 20 točk / prekr.',
        rezultatOpis: vhod.strceljNad5MmStevec > 0
            ? '${vhod.strceljNad5MmStevec}x da'
            : 'ne',
        tockeMinus: kStrcelj,
      ),
      MeritevPostavka(
        zaporednaSt: '4.',
        naziv: 'Neokleščen ali delno zarezan količek',
        enota: '- 30 točk / prekr.',
        rezultatOpis: vhod.neoklescenKolicekStevec > 0
            ? '${vhod.neoklescenKolicekStevec}x da'
            : 'ne',
        tockeMinus: kNeoklescen,
      ),
      MeritevPostavka(
        zaporednaSt: '5.',
        naziv: 'Ureznine v deblo, daljše od 35 mm',
        enota: '- 40 točk / prekr.',
        rezultatOpis: vhod.ureznineNad35MmStevec > 0
            ? '${vhod.ureznineNad35MmStevec}x da'
            : 'ne',
        tockeMinus: kUreznine,
      ),
      MeritevPostavka(
        zaporednaSt: '6.',
        naziv: 'Odstranjevanje količkov z rokami pri vrteči verigi',
        enota: '- 20 točk / prekr.',
        rezultatOpis: vhod.odstranjevanjeKolickovStevec > 0
            ? '${vhod.odstranjevanjeKolickovStevec}x da'
            : 'ne',
        tockeMinus: kOdstranjevanje,
      ),
      MeritevPostavka(
        zaporednaSt: '7.',
        naziv: 'Letev ali del telesa čez štartno črto pred znakom',
        enota: '- 20 točk',
        rezultatOpis: vhod.letevAliTeloCezStartnoCrto ? 'da' : 'ne',
        tockeMinus: kStartnaCrta,
      ),
      MeritevPostavka(
        zaporednaSt: '8.',
        naziv: 'Prehiter štart',
        enota: '- 20 točk',
        rezultatOpis: vhod.prehiterStart ? 'da' : 'ne',
        tockeMinus: kPrehiterStart,
      ),
      MeritevPostavka(
        zaporednaSt: '9.',
        naziv: 'Nedovoljeno premikanje nog pri vrteči verigi',
        enota: '- 20 točk / premik',
        rezultatOpis: vhod.nedovoljenoPremikanjeNogStevec > 0
            ? '${vhod.nedovoljenoPremikanjeNogStevec}x da'
            : 'ne',
        tockeMinus: kPremikNog,
      ),
    ];

    return KlescenjeRezultat(
      osnovneTocke: osnovneTocke,
      tockeCas: tockeCas,
      skPlus: skPlus,
      skMinus: skMinus,
      skupajTock: skupajTock,
      postavke: postavke,
    );
  }
}
