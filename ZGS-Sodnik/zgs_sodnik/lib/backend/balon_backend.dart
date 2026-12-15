// ============================================================================
// FILE: zgs_sodnik/lib/backend/balon_backend.dart
// ROLE: Pure domain scoring engine and input/output DTOs for Discipline VI:
//       Podiranje droga na balon (Pole Felling onto Balloon / Target Zones,
//       Zapisnik VI), parameterized dynamically by KonfiguracijaPravil.
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/balon_frontend.dart (BalonZaslon): calls
//       BalonBackend.izracunaj(vhod, konf) and BalonBackend.opisPolja(...),
//       serializes BalonVhod.toJson() into MeritveniZapisnik.suroveStanjeJson,
//       and re-hydrates saved state via BalonVhod.fromJson(...).
// OUTBOUND CONNECTIONS:
//   - backend/models.dart: KonfiguracijaPravil (balonCasovnaMeja, balonTockePolj),
//     VarnostneKazniModel (jePrvaDisciplina: false), MeritevPostavka.
// CROSS-APP LINKS:
//   - Uses KonfiguracijaPravil synced from SK-Evidenca GET /api/konfiguracija
//     (allowing State ZGS/IALC [45,30,20,10,5] vs Local/Strojni krožek
//     custom target rings & time limit).
//   - Synced via PovezavaProvider.shraniInPosljiZapisnik -> SK-Evidenca
//     POST /api/rezultat (disciplinaId: 'balon', kljucTocke: 'balon',
//     kljucCas: 'casBalon').
// ============================================================================

import 'dart:math';

import 'models.dart';

// Input state DTO for Discipline VI (Zapisnik VI).
// Saved into MeritveniZapisnik.suroveStanjeJson for later editing.
class BalonVhod {
  final double casSekunde;
  // Zero-based index into KonfiguracijaPravil.balonTockePolj
  // (0 = center balloon/ring; >= length or < 0 = missed all rings -> 0 pts).
  final int izbranoPoljeIndeks;
  // Back-cut height > 20 cm above ground (-10 pts).
  final bool visinaPodzagovanjaNad20Cm;
  // Back-cut plane slope > 11° (-10 pts).
  final bool ravninaNagnjenaNad11Stopinj;
  // Forbidden guiding/pushing by hands, body, or after saw extraction: zeroes ALL points.
  final bool nedovoljenoUsmerjanje;
  final VarnostneKazniModel varnost;

  const BalonVhod({
    this.casSekunde = 0.0,
    this.izbranoPoljeIndeks = 0,
    this.visinaPodzagovanjaNad20Cm = false,
    this.ravninaNagnjenaNad11Stopinj = false,
    this.nedovoljenoUsmerjanje = false,
    this.varnost = const VarnostneKazniModel(),
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'casSekunde': casSekunde,
        'izbranoPoljeIndeks': izbranoPoljeIndeks,
        'visinaPodzagovanjaNad20Cm': visinaPodzagovanjaNad20Cm,
        'ravninaNagnjenaNad11Stopinj': ravninaNagnjenaNad11Stopinj,
        'nedovoljenoUsmerjanje': nedovoljenoUsmerjanje,
        'varnost': varnost.toJson(),
      };

  factory BalonVhod.fromJson(Map<String, dynamic> json) {
    return BalonVhod(
      casSekunde: (json['casSekunde'] as num?)?.toDouble() ?? 0.0,
      izbranoPoljeIndeks: (json['izbranoPoljeIndeks'] as num?)?.toInt() ?? 0,
      visinaPodzagovanjaNad20Cm: json['visinaPodzagovanjaNad20Cm'] == true,
      ravninaNagnjenaNad11Stopinj: json['ravninaNagnjenaNad11Stopinj'] == true,
      nedovoljenoUsmerjanje: json['nedovoljenoUsmerjanje'] == true,
      varnost: json['varnost'] is Map
          ? VarnostneKazniModel.fromJson(
              Map<String, dynamic>.from(json['varnost'] as Map),
            )
          : const VarnostneKazniModel(),
    );
  }
}

// Computed breakdown for Discipline VI consumed by BalonZaslon.
class BalonRezultat {
  final int tockeZadetka;
  final bool prekoracenCas;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final bool nicTockZaNalogo;
  final List<MeritevPostavka> postavke;

  const BalonRezultat({
    required this.tockeZadetka,
    required this.prekoracenCas,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.nicTockZaNalogo,
    required this.postavke,
  });
}

// Scoring calculator for Discipline VI (Podiranje droga na balon),
// parameterized by KonfiguracijaPravil (balonCasovnaMeja & balonTockePolj).
class BalonBackend {
  // Formats a human-readable Slovenian label for the chosen target ring index
  // (also called directly by BalonZaslon UI).
  static String opisPolja(int indeks, List<int> tockePolj) {
    if (indeks <= -2) {
      return 'Ni izbrano (0 t)';
    }
    if (indeks == -1 || indeks >= tockePolj.length) {
      return 'Izven polj (0 t)';
    }
    if (indeks == 0) {
      return 'Osrednje polje / Balon (${tockePolj[0]} t)';
    }
    return '${indeks + 1}. polje (${tockePolj[indeks]} t)';
  }

  // Evaluates full Discipline VI score using live KonfiguracijaPravil rules.
  // Domain rules:
  // - Time limit check: casSekunde > konfiguracija.balonCasovnaMeja (default 45.0 s)
  //   sets prekoracenCas = true -> 0 pts for the entire discipline.
  // - nedovoljenoUsmerjanje or !osebnaPrvaPomoc also triggers nicTockZaNalogo = true.
  // - Target points (tockeZadetka) are looked up from konfiguracija.balonTockePolj[izbranoPoljeIndeks]
  //   when valid and in bounds (0 otherwise).
  // - Penalties: back-cut height > 20 cm (-10), back-cut plane slope > 11° (-10),
  //   plus Preglednica 1 safety rules (jePrvaDisciplina: false).
  // - skupajTock = nicTockZaNalogo ? 0 : max(0, skPlus - skMinus).
  static BalonRezultat izracunaj(
    BalonVhod vhod,
    KonfiguracijaPravil konfiguracija,
  ) {
    final bool brezPrvePomoci = !vhod.varnost.osebnaPrvaPomoc;
    final bool prekoracenCas =
        vhod.casSekunde > konfiguracija.balonCasovnaMeja;
    final bool nicTockZaNalogo =
        prekoracenCas || vhod.nedovoljenoUsmerjanje || brezPrvePomoci;

    final polja = konfiguracija.balonTockePolj;
    int tockeZadetka = 0;
    if (!nicTockZaNalogo &&
        vhod.izbranoPoljeIndeks >= 0 &&
        vhod.izbranoPoljeIndeks < polja.length) {
      tockeZadetka = polja[vhod.izbranoPoljeIndeks];
    }

    final int skPlus = nicTockZaNalogo ? 0 : tockeZadetka;

    final int kVisina = vhod.visinaPodzagovanjaNad20Cm ? 10 : 0;
    final int kRavnina = vhod.ravninaNagnjenaNad11Stopinj ? 10 : 0;
    final int specKazni = kVisina + kRavnina;
    final int varnostneKazni =
        vhod.varnost.izracunajKazenskeTocke(jePrvaDisciplina: false);

    final int skMinus = specKazni + varnostneKazni;
    final int skupajTock = nicTockZaNalogo ? 0 : max(0, skPlus - skMinus);

    final postavke = <MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: '1.',
        naziv:
            'Čas (dovoljeni čas: ${konfiguracija.balonCasovnaMeja.toStringAsFixed(1)} s)',
        enota: 'sekund',
        rezultatOpis: vhod.casSekunde > 0
            ? '${vhod.casSekunde.toStringAsFixed(2)} s'
            : '-',
        opomba: prekoracenCas ? 'Prekoračen čas -> 0 t' : 'V času',
      ),
      MeritevPostavka(
        zaporednaSt: '2.',
        naziv: 'Točnost zadetka cilja',
        enota: 'polje',
        rezultatOpis: opisPolja(vhod.izbranoPoljeIndeks, polja),
        tockePlus: tockeZadetka,
      ),
      MeritevPostavka(
        zaporednaSt: '3.',
        naziv: 'Višina podžagovanja > 20 cm od tal',
        enota: '- 10 točk',
        rezultatOpis: vhod.visinaPodzagovanjaNad20Cm ? 'da' : 'ne',
        tockeMinus: kVisina,
      ),
      MeritevPostavka(
        zaporednaSt: '4.',
        naziv: 'Ravnina podžagovanja nagnjena > 11°',
        enota: '- 10 točk',
        rezultatOpis: vhod.ravninaNagnjenaNad11Stopinj ? 'da' : 'ne',
        tockeMinus: kRavnina,
      ),
      MeritevPostavka(
        zaporednaSt: '5.',
        naziv: 'Nedovoljeno usmerjanje (z rokami/telesom ali po izvleku)',
        enota: '0 t za nalogo',
        rezultatOpis: vhod.nedovoljenoUsmerjanje ? 'da' : 'ne',
        opomba:
            vhod.nedovoljenoUsmerjanje ? '0 točk za celotno disciplino' : '',
      ),
    ];

    return BalonRezultat(
      tockeZadetka: tockeZadetka,
      prekoracenCas: prekoracenCas,
      skPlus: skPlus,
      skMinus: skMinus,
      skupajTock: skupajTock,
      nicTockZaNalogo: nicTockZaNalogo,
      postavke: postavke,
    );
  }
}
