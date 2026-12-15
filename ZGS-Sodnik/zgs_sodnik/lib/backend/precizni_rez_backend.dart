// ============================================================================
// FILE: zgs_sodnik/lib/backend/precizni_rez_backend.dart
// ROLE: Pure domain scoring engine and input/output DTOs for Discipline III:
//       Precizni rez (Precision Bucking Cut on Board, Zapisnik III, Pravilnik
//       ZGS/IALC 2022, Preglednice 7, 8, 9).
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/precizni_rez_frontend.dart (PrecizniRezZaslon): calls
//       PrecizniRezBackend.izracunaj(vhod), serializes
//       PrecizniRezVhod.toJson() into MeritveniZapisnik.suroveStanjeJson, and
//       re-hydrates saved state via PrecizniRezVhod.fromJson(...).
// OUTBOUND CONNECTIONS:
//   - backend/kombiniran_rez_backend.dart: delegates angle-to-deviation rounding
//       to KombiniranRezBackend.odstopanjeIzKota(k).
//   - backend/models.dart: VarnostneKazniModel (jePrvaDisciplina: false),
//     MeritevPostavka.
// CROSS-APP LINKS:
//   - Synced via PovezavaProvider.shraniInPosljiZapisnik -> SK-Evidenca
//     POST /api/rezultat (disciplinaId: 'prec_rez', kljucTocke: 'precRez',
//     kljucCas: 'casPrecRez').
//   - Setting izpadlaVerigaAliMatica = true sets izgubaObracanjaLetve = true,
//     cascading obrLetve = 0 locally and on SK-Evidenca.
// ============================================================================

import 'dart:math';

import 'kombiniran_rez_backend.dart';
import 'models.dart';

// Per-log measurements and penalties for Precision Bucking (1 of 2 logs: hlod1, hlod2).
class HlodPrecizniPodatki {
  // True = judge enters 3 measured angles around 90°; false = direct deviation in degrees.
  final bool vnosPoKotih;
  // 3 angle measurements around 90.0° taken on the cut face (used when vnosPoKotih == true).
  final List<double> koti;
  // Direct perpendicularity deviation in degrees (used when vnosPoKotih == false).
  final double neposrednoOdstopanje;
  // Uncut wood/bark thickness remaining above the board ("ostanek", in mm).
  // Rounded to integer mm: 0 mm = 80 pts, -2 pts per mm (>= 40 mm = 0 pts).
  final double ostanekMm;
  // Saw kerf cut into the underlying support board ("zareza v desko"):
  // zeroes BOTH perpendicularity and precision points for this specific log.
  final bool zarezaVDesko;
  // Optional measured minimum disc thickness in mm (valid range >= 30.0 mm).
  final double? minDebelinaMm;
  // Optional measured maximum disc thickness in mm (valid range <= 80.0 mm).
  final double? maxDebelinaMm;
  // Manual override flag if disc thickness is out of 30–80 mm spec (-50 pts).
  final bool napacnaDebelinaKoluta;
  // Count of competitor stepping over the log or support (-50 pts per violation).
  final int prestopStevec;
  // Count of scoring/kerf grooves deeper than 10 mm (-20 pts per groove).
  final int zarezeGlobljeOd10MmStevec;

  const HlodPrecizniPodatki({
    this.vnosPoKotih = true,
    this.koti = const <double>[90.0, 90.0, 90.0],
    this.neposrednoOdstopanje = 0.0,
    this.ostanekMm = 0.0,
    this.zarezaVDesko = false,
    this.minDebelinaMm,
    this.maxDebelinaMm,
    this.napacnaDebelinaKoluta = false,
    this.prestopStevec = 0,
    this.zarezeGlobljeOd10MmStevec = 0,
  });

  // Returns true if disc thickness violates the official 30–80 mm window.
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
        'ostanekMm': ostanekMm,
        'zarezaVDesko': zarezaVDesko,
        'minDebelinaMm': minDebelinaMm,
        'maxDebelinaMm': maxDebelinaMm,
        'napacnaDebelinaKoluta': napacnaDebelinaKoluta,
        'prestopStevec': prestopStevec,
        'zarezeGlobljeOd10MmStevec': zarezeGlobljeOd10MmStevec,
      };

  // Re-hydrates log measurements from JSON, padding/truncating koti to 3 entries.
  factory HlodPrecizniPodatki.fromJson(Map<String, dynamic> json) {
    final rawKoti = json['koti'];
    final kotiList = rawKoti is List
        ? rawKoti.map((e) => (e as num).toDouble()).toList()
        : const <double>[90.0, 90.0, 90.0];
    while (kotiList.length < 3) {
      kotiList.add(90.0);
    }
    return HlodPrecizniPodatki(
      vnosPoKotih: json['vnosPoKotih'] != false,
      koti: kotiList.take(3).toList(),
      neposrednoOdstopanje:
          (json['neposrednoOdstopanje'] as num?)?.toDouble() ?? 0.0,
      ostanekMm: (json['ostanekMm'] as num?)?.toDouble() ?? 0.0,
      zarezaVDesko: json['zarezaVDesko'] == true,
      minDebelinaMm: (json['minDebelinaMm'] as num?)?.toDouble(),
      maxDebelinaMm: (json['maxDebelinaMm'] as num?)?.toDouble(),
      napacnaDebelinaKoluta: json['napacnaDebelinaKoluta'] == true,
      prestopStevec: (json['prestopStevec'] as num?)?.toInt() ?? 0,
      zarezeGlobljeOd10MmStevec:
          (json['zarezeGlobljeOd10MmStevec'] as num?)?.toInt() ?? 0,
    );
  }
}

// Input state DTO for Discipline III (Zapisnik III).
// Saved into MeritveniZapisnik.suroveStanjeJson for later editing.
class PrecizniRezVhod {
  // Chainsaw engine class: 1 = Group I (<= 55 cm³), 2 = Group II (>= 56 cm³).
  // Sets the 50-point baseline time (30 s for Group I, 27 s for Group II).
  final int skupinaZage;
  final double casSekunde;
  final HlodPrecizniPodatki hlod1;
  final HlodPrecizniPodatki hlod2;
  // Removing sawdust by hand, foot, or saw: zeroes ALL points for Discipline III.
  final bool odstranjevanjeZagovine;
  // Moving/pushing the log support with guide bar or hand: zeroes ALL points for Discipline III.
  final bool odmikPodpornika;
  // Chain jumped/blocked or bar nut/cover fell off:
  // zeroes time points in Discipline III AND cascades izgubaObracanjaLetve (0 pts in Disc. I).
  final bool izpadlaVerigaAliMatica;
  final VarnostneKazniModel varnost;

  const PrecizniRezVhod({
    this.skupinaZage = 2,
    this.casSekunde = 0.0,
    this.hlod1 = const HlodPrecizniPodatki(),
    this.hlod2 = const HlodPrecizniPodatki(),
    this.odstranjevanjeZagovine = false,
    this.odmikPodpornika = false,
    this.izpadlaVerigaAliMatica = false,
    this.varnost = const VarnostneKazniModel(),
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'skupinaZage': skupinaZage,
        'casSekunde': casSekunde,
        'hlod1': hlod1.toJson(),
        'hlod2': hlod2.toJson(),
        'odstranjevanjeZagovine': odstranjevanjeZagovine,
        'odmikPodpornika': odmikPodpornika,
        'izpadlaVerigaAliMatica': izpadlaVerigaAliMatica,
        'varnost': varnost.toJson(),
      };

  factory PrecizniRezVhod.fromJson(Map<String, dynamic> json) {
    return PrecizniRezVhod(
      skupinaZage: (json['skupinaZage'] as num?)?.toInt() == 1 ? 1 : 2,
      casSekunde: (json['casSekunde'] as num?)?.toDouble() ?? 0.0,
      hlod1: json['hlod1'] is Map
          ? HlodPrecizniPodatki.fromJson(
              Map<String, dynamic>.from(json['hlod1'] as Map),
            )
          : const HlodPrecizniPodatki(),
      hlod2: json['hlod2'] is Map
          ? HlodPrecizniPodatki.fromJson(
              Map<String, dynamic>.from(json['hlod2'] as Map),
            )
          : const HlodPrecizniPodatki(),
      odstranjevanjeZagovine: json['odstranjevanjeZagovine'] == true,
      odmikPodpornika: json['odmikPodpornika'] == true,
      izpadlaVerigaAliMatica: json['izpadlaVerigaAliMatica'] == true,
      varnost: json['varnost'] is Map
          ? VarnostneKazniModel.fromJson(
              Map<String, dynamic>.from(json['varnost'] as Map),
            )
          : const VarnostneKazniModel(),
    );
  }
}

// Computed breakdown for Discipline III consumed by PrecizniRezZaslon.
class PrecizniRezRezultat {
  final int tockeCas;
  final int tockePravokotnostHlod1;
  final int tockePravokotnostHlod2;
  final double odstopanjeHlod1;
  final double odstopanjeHlod2;
  final int tockeNatancnostHlod1;
  final int tockeNatancnostHlod2;
  final int zaokrozenOstanekHlod1;
  final int zaokrozenOstanekHlod2;
  final int tockeKakovost;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final bool nicTockZaNalogo;
  // Mirrors vhod.izpadlaVerigaAliMatica so caller propagates Disc. I zeroing.
  final bool izgubaObracanjaLetve;
  final List<MeritevPostavka> postavke;

  const PrecizniRezRezultat({
    required this.tockeCas,
    required this.tockePravokotnostHlod1,
    required this.tockePravokotnostHlod2,
    required this.odstopanjeHlod1,
    required this.odstopanjeHlod2,
    required this.tockeNatancnostHlod1,
    required this.tockeNatancnostHlod2,
    required this.zaokrozenOstanekHlod1,
    required this.zaokrozenOstanekHlod2,
    required this.tockeKakovost,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.nicTockZaNalogo,
    required this.izgubaObracanjaLetve,
    required this.postavke,
  });
}

// Scoring calculator for Discipline III (Precizni rez, max 250 pts nominal:
// 50+ time + 2*20 perpendicularity + 2*80 precision) per Preglednice 7, 8, 9.
class PrecizniRezBackend {
  // Computes time points per Preglednica 7:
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

  // Determines maximum perpendicularity deviation across 3 measured angles
  // (delegating angle rounding to KombiniranRezBackend.odstopanjeIzKota), or
  // direct 0.5°-rounded deviation when !hlod.vnosPoKotih.
  static double izracunajNajvecjeOdstopanje(HlodPrecizniPodatki hlod) {
    if (!hlod.vnosPoKotih) {
      return (hlod.neposrednoOdstopanje.abs() * 2).round() / 2.0;
    }
    double maxOdst = 0.0;
    for (final k in hlod.koti) {
      final odst = KombiniranRezBackend.odstopanjeIzKota(k);
      if (odst > maxOdst) maxOdst = odst;
    }
    return maxOdst;
  }

  // Computes perpendicularity points for 1 log per Preglednica 8 (0..20 pts):
  // - <= 1.0° (halfSteps <= 2): 20 pts
  // - >= 4.5° (halfSteps >= 9): 0 pts
  // - 1.5° .. 4.0°: 20 - (halfSteps - 2) * 3 (-3 pts per 0.5° step)
  static int izracunajTockePravokotnost(double odstopanje) {
    final int halfSteps = (odstopanje.abs() * 2).round();
    if (halfSteps <= 2) return 20;
    if (halfSteps >= 9) return 0;
    return 20 - (halfSteps - 2) * 3;
  }

  // Computes precision-cut points for 1 log per Preglednica 9 (0..80 pts):
  // Rounds ostanekMm to nearest integer >= 0; 80 - 2 * zaokrozenMm, floored at 0.
  static int izracunajTockeNatancnost(double ostanekMm) {
    final int zaokrozenMm = max(0, ostanekMm.round());
    return max(0, 80 - 2 * zaokrozenMm);
  }

  // Evaluates full Discipline III score, per-log deductions, safety penalties,
  // and Zapisnik III line items.
  // Domain rules:
  // - odstranjevanjeZagovine, odmikPodpornika, or !osebnaPrvaPomoc -> nicTockZaNalogo = true (0 pts total).
  // - Per-log zarezaVDesko zeroes BOTH perpendicularity and precision points for that log only.
  // - izpadlaVerigaAliMatica zeroes time points and flags izgubaObracanjaLetve = true.
  // - Penalties: wrong disc thickness (-50/log), stepping over log/support (-50/count),
  //   grooves > 10 mm (-20/count), plus Preglednica 1 safety rules (jePrvaDisciplina: false).
  static PrecizniRezRezultat izracunaj(PrecizniRezVhod vhod) {
    final bool brezPrvePomoci = !vhod.varnost.osebnaPrvaPomoc;
    final bool nicTockZaNalogo =
        vhod.odstranjevanjeZagovine || vhod.odmikPodpornika || brezPrvePomoci;

    final int tockeCas = (nicTockZaNalogo || vhod.izpadlaVerigaAliMatica)
        ? 0
        : izracunajTockeZaCas(
            skupinaZage: vhod.skupinaZage,
            casSekunde: vhod.casSekunde,
          );

    final double odst1 = izracunajNajvecjeOdstopanje(vhod.hlod1);
    final double odst2 = izracunajNajvecjeOdstopanje(vhod.hlod2);
    final int zaokOstanek1 = max(0, vhod.hlod1.ostanekMm.round());
    final int zaokOstanek2 = max(0, vhod.hlod2.ostanekMm.round());

    final int tPrav1 = (nicTockZaNalogo || vhod.hlod1.zarezaVDesko)
        ? 0
        : izracunajTockePravokotnost(odst1);
    final int tPrav2 = (nicTockZaNalogo || vhod.hlod2.zarezaVDesko)
        ? 0
        : izracunajTockePravokotnost(odst2);

    final int tNat1 = (nicTockZaNalogo || vhod.hlod1.zarezaVDesko)
        ? 0
        : izracunajTockeNatancnost(vhod.hlod1.ostanekMm);
    final int tNat2 = (nicTockZaNalogo || vhod.hlod2.zarezaVDesko)
        ? 0
        : izracunajTockeNatancnost(vhod.hlod2.ostanekMm);

    final int tockeKakovost = tPrav1 + tPrav2 + tNat1 + tNat2;
    final int skPlus = nicTockZaNalogo ? 0 : (tockeCas + tockeKakovost);

    final int kDeb1 = vhod.hlod1.jeDebelinaNapacna ? 50 : 0;
    final int kDeb2 = vhod.hlod2.jeDebelinaNapacna ? 50 : 0;
    final int kPre1 = vhod.hlod1.prestopStevec * 50;
    final int kPre2 = vhod.hlod2.prestopStevec * 50;
    final int kZar1 = vhod.hlod1.zarezeGlobljeOd10MmStevec * 20;
    final int kZar2 = vhod.hlod2.zarezeGlobljeOd10MmStevec * 20;

    final int specKazni = kDeb1 + kDeb2 + kPre1 + kPre2 + kZar1 + kZar2;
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
        naziv: 'Pravokotnost rezov (3 meritve) — 1. hlod',
        enota: '° odstop.',
        rezultatOpis: '${odst1.toStringAsFixed(1)}°',
        tockePlus: tPrav1,
        opomba: vhod.hlod1.zarezaVDesko ? 'Zarez deske -> 0 t' : '',
      ),
      MeritevPostavka(
        zaporednaSt: '2b.',
        naziv: 'Pravokotnost rezov (3 meritve) — 2. hlod',
        enota: '° odstop.',
        rezultatOpis: '${odst2.toStringAsFixed(1)}°',
        tockePlus: tPrav2,
        opomba: vhod.hlod2.zarezaVDesko ? 'Zarez deske -> 0 t' : '',
      ),
      MeritevPostavka(
        zaporednaSt: '3a.',
        naziv: 'Natančnost reza (ostanek) — 1. hlod',
        enota: 'mm',
        rezultatOpis:
            '${vhod.hlod1.ostanekMm.toStringAsFixed(1)} mm ($zaokOstanek1 mm)${vhod.hlod1.zarezaVDesko ? ' • Zarez deske' : ''}',
        tockePlus: tNat1,
      ),
      MeritevPostavka(
        zaporednaSt: '3b.',
        naziv: 'Natančnost reza (ostanek) — 2. hlod',
        enota: 'mm',
        rezultatOpis:
            '${vhod.hlod2.ostanekMm.toStringAsFixed(1)} mm ($zaokOstanek2 mm)${vhod.hlod2.zarezaVDesko ? ' • Zarez deske' : ''}',
        tockePlus: tNat2,
      ),
      MeritevPostavka(
        zaporednaSt: '4a.',
        naziv: 'Debelina koluta < 30 mm ali > 80 mm — 1. hlod',
        enota: '- 50 točk',
        rezultatOpis: vhod.hlod1.jeDebelinaNapacna ? 'da' : 'ne',
        tockeMinus: kDeb1,
      ),
      MeritevPostavka(
        zaporednaSt: '4b.',
        naziv: 'Debelina koluta < 30 mm ali > 80 mm — 2. hlod',
        enota: '- 50 točk',
        rezultatOpis: vhod.hlod2.jeDebelinaNapacna ? 'da' : 'ne',
        tockeMinus: kDeb2,
      ),
      MeritevPostavka(
        zaporednaSt: '5a.',
        naziv: 'Prestop hloda ali podpornika — 1. hlod',
        enota: '- 50 točk / prest.',
        rezultatOpis: vhod.hlod1.prestopStevec > 0
            ? '${vhod.hlod1.prestopStevec}x da'
            : 'ne',
        tockeMinus: kPre1,
      ),
      MeritevPostavka(
        zaporednaSt: '5b.',
        naziv: 'Prestop hloda ali podpornika — 2. hlod',
        enota: '- 50 točk / prest.',
        rezultatOpis: vhod.hlod2.prestopStevec > 0
            ? '${vhod.hlod2.prestopStevec}x da'
            : 'ne',
        tockeMinus: kPre2,
      ),
      MeritevPostavka(
        zaporednaSt: '6a.',
        naziv: 'Zareza globlja od 10 mm — 1. hlod',
        enota: '- 20 točk / zar.',
        rezultatOpis: vhod.hlod1.zarezeGlobljeOd10MmStevec > 0
            ? '${vhod.hlod1.zarezeGlobljeOd10MmStevec}x da'
            : 'ne',
        tockeMinus: kZar1,
      ),
      MeritevPostavka(
        zaporednaSt: '6b.',
        naziv: 'Zareza globlja od 10 mm — 2. hlod',
        enota: '- 20 točk / zar.',
        rezultatOpis: vhod.hlod2.zarezeGlobljeOd10MmStevec > 0
            ? '${vhod.hlod2.zarezeGlobljeOd10MmStevec}x da'
            : 'ne',
        tockeMinus: kZar2,
      ),
      MeritevPostavka(
        zaporednaSt: '7.',
        naziv: 'Odstranjevanje žagovine (roka, noga, žaga)',
        enota: '0 t za nalogo',
        rezultatOpis: vhod.odstranjevanjeZagovine ? 'da' : 'ne',
      ),
      MeritevPostavka(
        zaporednaSt: '8.',
        naziv: 'Odmik podpornika s potiskom letve ali roko',
        enota: '0 t za nalogo',
        rezultatOpis: vhod.odmikPodpornika ? 'da' : 'ne',
      ),
      MeritevPostavka(
        zaporednaSt: '9.',
        naziv: 'Izpadla/blokirana veriga, odpadla matica ali pokrov',
        enota: '0 t čas + I. disc.',
        rezultatOpis: vhod.izpadlaVerigaAliMatica ? 'da' : 'ne',
        opomba: vhod.izpadlaVerigaAliMatica
            ? 'Izguba vseh točk v I. disciplini'
            : '',
      ),
    ];

    return PrecizniRezRezultat(
      tockeCas: tockeCas,
      tockePravokotnostHlod1: tPrav1,
      tockePravokotnostHlod2: tPrav2,
      odstopanjeHlod1: odst1,
      odstopanjeHlod2: odst2,
      tockeNatancnostHlod1: tNat1,
      tockeNatancnostHlod2: tNat2,
      zaokrozenOstanekHlod1: zaokOstanek1,
      zaokrozenOstanekHlod2: zaokOstanek2,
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
