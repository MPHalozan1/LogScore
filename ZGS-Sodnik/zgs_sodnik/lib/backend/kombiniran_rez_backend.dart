// ============================================================================
// FILE: zgs_sodnik/lib/backend/kombiniran_rez_backend.dart
// ROLE: Pure domain scoring engine and input/output DTOs for Discipline II:
//       Kombinirani rez (Combined Bucking Cut, Zapisnik II, Pravilnik
//       ZGS/IALC 2022, Preglednice 4, 5, 6). Also exports shared angle-deviation
//       rounding helper odstopanjeIzKota() used by Discipline III.
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/kombiniran_rez_frontend.dart (KombiniranRezZaslon): calls
//       KombiniranRezBackend.izracunaj(vhod), serializes
//       KombiniranRezVhod.toJson() into MeritveniZapisnik.suroveStanjeJson, and
//       re-hydrates saved state via KombiniranRezVhod.fromJson(...).
//   - backend/precizni_rez_backend.dart (PrecizniRezBackend): calls
//       KombiniranRezBackend.odstopanjeIzKota(k) for 3-angle perpendicularity.
// OUTBOUND CONNECTIONS:
//   - backend/models.dart: VarnostneKazniModel (jePrvaDisciplina: false),
//     MeritevPostavka.
// CROSS-APP LINKS:
//   - Synced via PovezavaProvider.shraniInPosljiZapisnik -> SK-Evidenca
//     POST /api/rezultat (disciplinaId: 'komb_rez', kljucTocke: 'kombRez',
//     kljucCas: 'casKombRez').
//   - Setting izpadlaVerigaAliMatica = true sets izgubaObracanjaLetve = true,
//     which zeroes obrLetve both locally and on SK-Evidenca.
// ============================================================================

import 'dart:math';

import 'models.dart';

// Per-log measurements and penalties for Combined Bucking (1 of 2 logs: hlod1, hlod2).
class HlodKombiniranPodatki {
  // True = judge enters 4 measured angles around 90°; false = direct deviation in degrees.
  final bool vnosPoKotih;
  // 4 angle measurements around 90.0° taken on the cut face (used when vnosPoKotih == true).
  final List<double> koti;
  // Direct perpendicularity deviation in degrees (used when vnosPoKotih == false).
  final double neposrednoOdstopanje;
  // Step ("zob") between top and bottom cuts measured on the log face (mm).
  final double zobHlodMm;
  // Step ("zob") between top and bottom cuts measured on the cut-off disc (mm).
  final double zobKolutMm;
  // Cutting extended beyond the 10 cm side zone (-50 pts).
  final bool rezanjePreko10CmPasu;
  // Count of cut starts outside the 20 cm upper zone (-50 pts per cut).
  final int zacetekZunaj20CmPasuStevec;
  // Count of scoring/kerf grooves deeper than 10 mm (-20 pts per groove).
  final int zarezeGlobljeOd10MmStevec;
  // Optional measured minimum disc thickness in mm (valid rule range: >= 30.0 mm).
  final double? minDebelinaMm;
  // Optional measured maximum disc thickness in mm (valid rule range: <= 80.0 mm).
  final double? maxDebelinaMm;
  // Manual override flag if disc thickness is out of spec (-50 pts).
  final bool napacnaDebelinaKoluta;

  const HlodKombiniranPodatki({
    this.vnosPoKotih = true,
    this.koti = const <double>[90.0, 90.0, 90.0, 90.0],
    this.neposrednoOdstopanje = 0.0,
    this.zobHlodMm = 0.0,
    this.zobKolutMm = 0.0,
    this.rezanjePreko10CmPasu = false,
    this.zacetekZunaj20CmPasuStevec = 0,
    this.zarezeGlobljeOd10MmStevec = 0,
    this.minDebelinaMm,
    this.maxDebelinaMm,
    this.napacnaDebelinaKoluta = false,
  });

  // Returns true if disc thickness violates the official 30–80 mm window
  // (manual flag OR minDebelinaMm in (0, 30) OR maxDebelinaMm > 80).
  bool get jeDebelinaNapacna {
    if (napacnaDebelinaKoluta) return true;
    if (minDebelinaMm != null && minDebelinaMm! < 30.0) {
      return true;
    }
    if (maxDebelinaMm != null && maxDebelinaMm! > 80.0) {
      return true;
    }
    return false;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vnosPoKotih': vnosPoKotih,
        'koti': koti,
        'neposrednoOdstopanje': neposrednoOdstopanje,
        'zobHlodMm': zobHlodMm,
        'zobKolutMm': zobKolutMm,
        'rezanjePreko10CmPasu': rezanjePreko10CmPasu,
        'zacetekZunaj20CmPasuStevec': zacetekZunaj20CmPasuStevec,
        'zarezeGlobljeOd10MmStevec': zarezeGlobljeOd10MmStevec,
        'minDebelinaMm': minDebelinaMm,
        'maxDebelinaMm': maxDebelinaMm,
        'napacnaDebelinaKoluta': napacnaDebelinaKoluta,
      };

  // Re-hydrates log measurements from JSON, padding/truncating koti to exactly 4 entries.
  factory HlodKombiniranPodatki.fromJson(Map<String, dynamic> json) {
    final rawKoti = json['koti'];
    final kotiList = rawKoti is List
        ? rawKoti.map((e) => (e as num).toDouble()).toList()
        : const <double>[90.0, 90.0, 90.0, 90.0];
    while (kotiList.length < 4) {
      kotiList.add(90.0);
    }
    return HlodKombiniranPodatki(
      vnosPoKotih: json['vnosPoKotih'] != false,
      koti: kotiList.take(4).toList(),
      neposrednoOdstopanje:
          (json['neposrednoOdstopanje'] as num?)?.toDouble() ?? 0.0,
      zobHlodMm: (json['zobHlodMm'] as num?)?.toDouble() ?? 0.0,
      zobKolutMm: (json['zobKolutMm'] as num?)?.toDouble() ?? 0.0,
      rezanjePreko10CmPasu: json['rezanjePreko10CmPasu'] == true,
      zacetekZunaj20CmPasuStevec:
          (json['zacetekZunaj20CmPasuStevec'] as num?)?.toInt() ?? 0,
      zarezeGlobljeOd10MmStevec:
          (json['zarezeGlobljeOd10MmStevec'] as num?)?.toInt() ?? 0,
      minDebelinaMm: (json['minDebelinaMm'] as num?)?.toDouble(),
      maxDebelinaMm: (json['maxDebelinaMm'] as num?)?.toDouble(),
      napacnaDebelinaKoluta: json['napacnaDebelinaKoluta'] == true,
    );
  }
}

// Input state DTO for Discipline II (Zapisnik II).
// Saved into MeritveniZapisnik.suroveStanjeJson for later editing.
class KombiniranRezVhod {
  // Chainsaw engine class: 1 = Group I (<= 55 cm³), 2 = Group II (>= 56 cm³).
  // Sets the 50-point baseline time (30 s for Group I, 27 s for Group II).
  final int skupinaZage;
  final double casSekunde;
  final HlodKombiniranPodatki hlod1;
  final HlodKombiniranPodatki hlod2;
  // Disc did not fall to the ground: zeroes ALL points for Discipline II.
  final bool kolutNiPadelNaTla;
  // Chain jumped/blocked or bar nut/cover fell off:
  // zeroes time points in Discipline II AND cascades to izgubaObracanjaLetve (0 pts in Disc. I).
  final bool izpadlaVerigaAliMatica;
  final VarnostneKazniModel varnost;

  const KombiniranRezVhod({
    this.skupinaZage = 2,
    this.casSekunde = 0.0,
    this.hlod1 = const HlodKombiniranPodatki(),
    this.hlod2 = const HlodKombiniranPodatki(),
    this.kolutNiPadelNaTla = false,
    this.izpadlaVerigaAliMatica = false,
    this.varnost = const VarnostneKazniModel(),
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'skupinaZage': skupinaZage,
        'casSekunde': casSekunde,
        'hlod1': hlod1.toJson(),
        'hlod2': hlod2.toJson(),
        'kolutNiPadelNaTla': kolutNiPadelNaTla,
        'izpadlaVerigaAliMatica': izpadlaVerigaAliMatica,
        'varnost': varnost.toJson(),
      };

  factory KombiniranRezVhod.fromJson(Map<String, dynamic> json) {
    return KombiniranRezVhod(
      skupinaZage: (json['skupinaZage'] as num?)?.toInt() == 1 ? 1 : 2,
      casSekunde: (json['casSekunde'] as num?)?.toDouble() ?? 0.0,
      hlod1: json['hlod1'] is Map
          ? HlodKombiniranPodatki.fromJson(
              Map<String, dynamic>.from(json['hlod1'] as Map),
            )
          : const HlodKombiniranPodatki(),
      hlod2: json['hlod2'] is Map
          ? HlodKombiniranPodatki.fromJson(
              Map<String, dynamic>.from(json['hlod2'] as Map),
            )
          : const HlodKombiniranPodatki(),
      kolutNiPadelNaTla: json['kolutNiPadelNaTla'] == true,
      izpadlaVerigaAliMatica: json['izpadlaVerigaAliMatica'] == true,
      varnost: json['varnost'] is Map
          ? VarnostneKazniModel.fromJson(
              Map<String, dynamic>.from(json['varnost'] as Map),
            )
          : const VarnostneKazniModel(),
    );
  }
}

// Computed breakdown for Discipline II consumed by KombiniranRezZaslon.
class KombiniranRezRezultat {
  final int tockeCas;
  final int tockePravokotnostHlod1;
  final int tockePravokotnostHlod2;
  final double odstopanjeHlod1;
  final double odstopanjeHlod2;
  final int tockeZobHlod1;
  final int tockeZobHlod2;
  final int zobMmHlod1;
  final int zobMmHlod2;
  final int tockeKakovost;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final bool nicTockZaNalogo;
  // Mirrors vhod.izpadlaVerigaAliMatica so caller propagates the Disc. I penalty.
  final bool izgubaObracanjaLetve;
  final List<MeritevPostavka> postavke;

  const KombiniranRezRezultat({
    required this.tockeCas,
    required this.tockePravokotnostHlod1,
    required this.tockePravokotnostHlod2,
    required this.odstopanjeHlod1,
    required this.odstopanjeHlod2,
    required this.tockeZobHlod1,
    required this.tockeZobHlod2,
    required this.zobMmHlod1,
    required this.zobMmHlod2,
    required this.tockeKakovost,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.nicTockZaNalogo,
    required this.izgubaObracanjaLetve,
    required this.postavke,
  });
}

// Scoring calculator for Discipline II (Kombinirani rez, max 200 pts nominal:
// 50+ time + 2*30 perpendicularity + 2*45 step/"zob") per Preglednice 4, 5, 6.
class KombiniranRezBackend {
  // Computes time points per Preglednica 4:
  // Baseline 50 pts at optimalniCas (30 s for Group I, 27 s for Group II),
  // +/- 1 pt per rounded second away from optimalniCas, floored at 0.
  static int izracunajTockeZaCas({
    required int skupinaZage,
    required double casSekunde,
  }) {
    if (casSekunde <= 0) return 0;
    final int optimalniCas = skupinaZage == 1 ? 30 : 27;
    return max(0, 50 + (optimalniCas - casSekunde.round()));
  }

  // Shared perpendicularity helper (also called by PrecizniRezBackend.izracunajNajvecjeOdstopanje):
  // Rounds an angle measured around 90° to the nearest 0.5° using
  // ((izmerjenKot + 0.25) * 2).floor() / 2.0, then returns |rounded - 90.0|.
  static double odstopanjeIzKota(double izmerjenKot) {
    final double zaokrozen = ((izmerjenKot + 0.25) * 2).floor() / 2.0;
    return (zaokrozen - 90.0).abs();
  }

  // Returns the worst (maximum) perpendicularity deviation across the log's
  // 4 angle measurements (or direct rounded-to-0.5° deviation if !vnosPoKotih).
  static double izracunajNajvecjeOdstopanje(HlodKombiniranPodatki hlod) {
    if (!hlod.vnosPoKotih) {
      final double zaokrozeno = (hlod.neposrednoOdstopanje.abs() * 2).round() / 2.0;
      return zaokrozeno;
    }
    double maxOdst = 0.0;
    for (final k in hlod.koti) {
      final odst = odstopanjeIzKota(k);
      if (odst > maxOdst) maxOdst = odst;
    }
    return maxOdst;
  }

  // Computes perpendicularity points for 1 log per Preglednica 5 (0..30 pts):
  // - <= 1.0° (halfSteps <= 2): 30 pts
  // - >= 6.0° (halfSteps >= 12): 0 pts
  // - 1.5° .. 5.5°: 30 - (halfSteps - 2) * 3 (-3 pts per 0.5° step)
  static int izracunajTockePravokotnost(double odstopanje) {
    final int halfSteps = (odstopanje.abs() * 2).round();
    if (halfSteps <= 2) return 30;
    if (halfSteps >= 12) return 0;
    return 30 - (halfSteps - 2) * 3;
  }

  // Computes cut-mismatch ("zob") points for 1 log per Preglednica 6 (0..45 pts):
  // - <= 1 mm: 45 pts
  // - 2 mm: 40 pts
  // - 3 mm: 36 pts
  // - 4..14 mm: 33 - (zobMm - 4) * 3
  // - >= 15 mm: 0 pts
  static int izracunajTockeZob(int zobMm) {
    if (zobMm <= 1) return 45;
    if (zobMm == 2) return 40;
    if (zobMm == 3) return 36;
    if (zobMm >= 15) return 0;
    return 33 - (zobMm - 4) * 3;
  }

  // Evaluates full Discipline II score, per-log deductions, safety penalties,
  // and Zapisnik II line items.
  // Domain rules:
  // - kolutNiPadelNaTla or !osebnaPrvaPomoc -> nicTockZaNalogo = true (0 pts total).
  // - izpadlaVerigaAliMatica -> tockeCas = 0 AND izgubaObracanjaLetve = true
  //   (quality points on logs still count unless nicTockZaNalogo is set).
  // - Effective "zob" per log = max(zobHlodMm, zobKolutMm).round().
  static KombiniranRezRezultat izracunaj(KombiniranRezVhod vhod) {
    final bool brezPrvePomoci = !vhod.varnost.osebnaPrvaPomoc;
    final bool nicTockZaNalogo = vhod.kolutNiPadelNaTla || brezPrvePomoci;

    final int tockeCas = (nicTockZaNalogo || vhod.izpadlaVerigaAliMatica)
        ? 0
        : izracunajTockeZaCas(
            skupinaZage: vhod.skupinaZage,
            casSekunde: vhod.casSekunde,
          );

    final double odst1 = izracunajNajvecjeOdstopanje(vhod.hlod1);
    final double odst2 = izracunajNajvecjeOdstopanje(vhod.hlod2);
    final int tPrav1 =
        nicTockZaNalogo ? 0 : izracunajTockePravokotnost(odst1);
    final int tPrav2 =
        nicTockZaNalogo ? 0 : izracunajTockePravokotnost(odst2);

    final int zob1Mm = max(vhod.hlod1.zobHlodMm, vhod.hlod1.zobKolutMm).round();
    final int zob2Mm = max(vhod.hlod2.zobHlodMm, vhod.hlod2.zobKolutMm).round();
    final int tZob1 = nicTockZaNalogo ? 0 : izracunajTockeZob(zob1Mm);
    final int tZob2 = nicTockZaNalogo ? 0 : izracunajTockeZob(zob2Mm);

    final int tockeKakovost = tPrav1 + tPrav2 + tZob1 + tZob2;
    final int skPlus = nicTockZaNalogo ? 0 : (tockeCas + tockeKakovost);

    final int kPas1 = vhod.hlod1.rezanjePreko10CmPasu ? 50 : 0;
    final int kPas2 = vhod.hlod2.rezanjePreko10CmPasu ? 50 : 0;
    final int kZac1 = vhod.hlod1.zacetekZunaj20CmPasuStevec * 50;
    final int kZac2 = vhod.hlod2.zacetekZunaj20CmPasuStevec * 50;
    final int kZar1 = vhod.hlod1.zarezeGlobljeOd10MmStevec * 20;
    final int kZar2 = vhod.hlod2.zarezeGlobljeOd10MmStevec * 20;
    final int kDeb1 = vhod.hlod1.jeDebelinaNapacna ? 50 : 0;
    final int kDeb2 = vhod.hlod2.jeDebelinaNapacna ? 50 : 0;

    final int specKazni =
        kPas1 + kPas2 + kZac1 + kZac2 + kZar1 + kZar2 + kDeb1 + kDeb2;
    final int varnostneKazni =
        vhod.varnost.izracunajKazenskeTocke(jePrvaDisciplina: false);

    final int skMinus = specKazni + varnostneKazni;
    final int skupajTock = nicTockZaNalogo ? 0 : max(0, skPlus - skMinus);

    final postavke = <MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: '1.',
        naziv: 'Čas (Skupina ${vhod.skupinaZage == 1 ? 'I' : 'II'})',
        enota: 'sekund',
        rezultatOpis: vhod.casSekunde > 0
            ? '${vhod.casSekunde.toStringAsFixed(2)} s'
            : '-',
        tockePlus: tockeCas,
        opomba: vhod.izpadlaVerigaAliMatica ? '0 t za čas (izpad verige)' : '',
      ),
      MeritevPostavka(
        zaporednaSt: '2a.',
        naziv: 'Pravokotnost rezov — 1. hlod',
        enota: '° odstop.',
        rezultatOpis: '${odst1.toStringAsFixed(1)}°',
        tockePlus: tPrav1,
      ),
      MeritevPostavka(
        zaporednaSt: '2b.',
        naziv: 'Pravokotnost rezov — 2. hlod',
        enota: '° odstop.',
        rezultatOpis: '${odst2.toStringAsFixed(1)}°',
        tockePlus: tPrav2,
      ),
      MeritevPostavka(
        zaporednaSt: '3a.',
        naziv: 'Razlika rezov ("zob") — 1. hlod',
        enota: 'mm',
        rezultatOpis: '$zob1Mm mm',
        tockePlus: tZob1,
      ),
      MeritevPostavka(
        zaporednaSt: '3b.',
        naziv: 'Razlika rezov ("zob") — 2. hlod',
        enota: 'mm',
        rezultatOpis: '$zob2Mm mm',
        tockePlus: tZob2,
      ),
      MeritevPostavka(
        zaporednaSt: '4a.',
        naziv: 'Rezanje preko 10-cm stranskega pasu — 1. hlod',
        enota: '- 50 točk',
        rezultatOpis: vhod.hlod1.rezanjePreko10CmPasu ? 'da' : 'ne',
        tockeMinus: kPas1,
      ),
      MeritevPostavka(
        zaporednaSt: '4b.',
        naziv: 'Rezanje preko 10-cm stranskega pasu — 2. hlod',
        enota: '- 50 točk',
        rezultatOpis: vhod.hlod2.rezanjePreko10CmPasu ? 'da' : 'ne',
        tockeMinus: kPas2,
      ),
      MeritevPostavka(
        zaporednaSt: '5a.',
        naziv: 'Začetek reza zunaj 20-cm zgornjega pasu — 1. hlod',
        enota: '- 50 točk / rez',
        rezultatOpis: vhod.hlod1.zacetekZunaj20CmPasuStevec > 0
            ? '${vhod.hlod1.zacetekZunaj20CmPasuStevec}x da'
            : 'ne',
        tockeMinus: kZac1,
      ),
      MeritevPostavka(
        zaporednaSt: '5b.',
        naziv: 'Začetek reza zunaj 20-cm zgornjega pasu — 2. hlod',
        enota: '- 50 točk / rez',
        rezultatOpis: vhod.hlod2.zacetekZunaj20CmPasuStevec > 0
            ? '${vhod.hlod2.zacetekZunaj20CmPasuStevec}x da'
            : 'ne',
        tockeMinus: kZac2,
      ),
      MeritevPostavka(
        zaporednaSt: '6a.',
        naziv: 'Zareze globlje od 10 mm — 1. hlod',
        enota: '- 20 točk / zar.',
        rezultatOpis: vhod.hlod1.zarezeGlobljeOd10MmStevec > 0
            ? '${vhod.hlod1.zarezeGlobljeOd10MmStevec}x da'
            : 'ne',
        tockeMinus: kZar1,
      ),
      MeritevPostavka(
        zaporednaSt: '6b.',
        naziv: 'Zareze globlje od 10 mm — 2. hlod',
        enota: '- 20 točk / zar.',
        rezultatOpis: vhod.hlod2.zarezeGlobljeOd10MmStevec > 0
            ? '${vhod.hlod2.zarezeGlobljeOd10MmStevec}x da'
            : 'ne',
        tockeMinus: kZar2,
      ),
      MeritevPostavka(
        zaporednaSt: '7a.',
        naziv: 'Debelina koluta < 30 mm ali > 80 mm — 1. hlod',
        enota: '- 50 točk',
        rezultatOpis: vhod.hlod1.jeDebelinaNapacna ? 'da' : 'ne',
        tockeMinus: kDeb1,
      ),
      MeritevPostavka(
        zaporednaSt: '7b.',
        naziv: 'Debelina koluta < 30 mm ali > 80 mm — 2. hlod',
        enota: '- 50 točk',
        rezultatOpis: vhod.hlod2.jeDebelinaNapacna ? 'da' : 'ne',
        tockeMinus: kDeb2,
      ),
      MeritevPostavka(
        zaporednaSt: '8.',
        naziv: 'Izpadla/blokirana veriga, odpadla matica ali pokrov',
        enota: '0 t čas + I. disc.',
        rezultatOpis: vhod.izpadlaVerigaAliMatica ? 'da' : 'ne',
        opomba: vhod.izpadlaVerigaAliMatica
            ? 'Izguba vseh točk v I. disciplini'
            : '',
      ),
      MeritevPostavka(
        zaporednaSt: '9.',
        naziv: 'Kolut ni padel na tla',
        enota: '0 t za nalogo',
        rezultatOpis: vhod.kolutNiPadelNaTla ? 'da' : 'ne',
        opomba: vhod.kolutNiPadelNaTla ? '0 točk za celotno disciplino' : '',
      ),
    ];

    return KombiniranRezRezultat(
      tockeCas: tockeCas,
      tockePravokotnostHlod1: tPrav1,
      tockePravokotnostHlod2: tPrav2,
      odstopanjeHlod1: odst1,
      odstopanjeHlod2: odst2,
      tockeZobHlod1: tZob1,
      tockeZobHlod2: tZob2,
      zobMmHlod1: zob1Mm,
      zobMmHlod2: zob2Mm,
      tockeKakovost: tockeKakovost,
      skPlus: skPlus,
      skMinus: skMinus,
      skupajTock: skupajTock,
      nicTockZaNalogo: nicTockZaNalogo,
      izgubaObracanjaLetve: vhod.izpadlaVerigaAliMatica,
      postavke: postavke,
    );
  }
}
