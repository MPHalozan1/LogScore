// ============================================================================
// FILE: zgs_sodnik/lib/backend/obracanje_letve_backend.dart
// ROLE: Pure domain scoring engine and input/output DTOs for Discipline I:
//       Menjava verige in obračanje letve (Chain Fitting / Guide Bar Turnover,
//       Zapisnik I, Pravilnik ZGS/IALC 2022, Preglednica 3).
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/obracanje_letve_frontend.dart (ObracanjeLetveZaslon):
//       calls ObracanjeLetveBackend.izracunaj(vhod), serializes
//       ObracanjeLetveVhod.toJson() into MeritveniZapisnik.suroveStanjeJson, and
//       re-hydrates saved state via ObracanjeLetveVhod.fromJson(...).
// OUTBOUND CONNECTIONS:
//   - backend/models.dart: VarnostneKazniModel (Preglednica 1 with
//     jePrvaDisciplina: true), MeritevPostavka.
// CROSS-APP LINKS:
//   - Results are persisted via PovezavaProvider.shraniInPosljiZapisnik ->
//     SK-Evidenca POST /api/rezultat (disciplinaId: 'obr_letve', kljucTocke:
//     'obrLetve', kljucCas: 'casObrLetve').
//   - Note: Later chain/nut/cover drop in Discipline II or III sets
//     izgubaObracanjaLetve = true and cascades obrLetve = 0 in both apps.
// ============================================================================

import 'dart:math';

import 'models.dart';

// Input state DTO for Discipline I (Zapisnik I).
// Serialized to/from MeritveniZapisnik.suroveStanjeJson so ObracanjeLetveZaslon
// can re-open and edit a previously recorded discipline sheet.
class ObracanjeLetveVhod {
  // Chainsaw guide bar attachment type: 1 = 1 nut (1 matica), 2 = 2 nuts (2 matici).
  // Determines which Preglednica 3 time-to-points curve is used.
  final int steviloMatic;
  // Measured net execution time in seconds (from 1 stopwatch or arithmetic mean of 2).
  final double casSekunde;
  // Count of dropped parts (chain, nut, clutch cover, or scrench) hitting the ground (-20 pts each).
  final int padecDelovStevec;
  // Guide bar was not turned upside down (-50 pts).
  final bool neobrnjenaLetev;
  // Improperly tensioned chain (visible light gap or chain does not seat/run properly) (-50 pts).
  final bool napacnoNapetaVeriga;
  // Competitor adjusted or repaired cutting parts after completing the discipline (-50 pts).
  final bool nastavitevPoKoncu;
  // Count of hand injuries sustained while changing chain/turning bar (-20 pts each).
  final int poskodbeRokStevec;
  // Disqualification cascade triggered in Discipline II or III (izpadlaVerigaAliMatica),
  // zeroing all time points and total points for Discipline I.
  final bool izgubaZaradiKasnejseDisciplin;
  // Preglednica 1 safety rules (evaluated with jePrvaDisciplina: true).
  final VarnostneKazniModel varnost;

  const ObracanjeLetveVhod({
    this.steviloMatic = 2,
    this.casSekunde = 0.0,
    this.padecDelovStevec = 0,
    this.neobrnjenaLetev = false,
    this.napacnoNapetaVeriga = false,
    this.nastavitevPoKoncu = false,
    this.poskodbeRokStevec = 0,
    this.izgubaZaradiKasnejseDisciplin = false,
    this.varnost = const VarnostneKazniModel(),
  });

  // Serializes raw judge inputs into MeritveniZapisnik.suroveStanjeJson.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'steviloMatic': steviloMatic,
        'casSekunde': casSekunde,
        'padecDelovStevec': padecDelovStevec,
        'neobrnjenaLetev': neobrnjenaLetev,
        'napacnoNapetaVeriga': napacnoNapetaVeriga,
        'nastavitevPoKoncu': nastavitevPoKoncu,
        'poskodbeRokStevec': poskodbeRokStevec,
        'izgubaZaradiKasnejseDisciplin': izgubaZaradiKasnejseDisciplin,
        'varnost': varnost.toJson(),
      };

  // Re-hydrates raw judge inputs from MeritveniZapisnik.suroveStanjeJson.
  // Clamps steviloMatic to 1 or 2 (defaulting to 2).
  factory ObracanjeLetveVhod.fromJson(Map<String, dynamic> json) {
    return ObracanjeLetveVhod(
      steviloMatic: (json['steviloMatic'] as num?)?.toInt() == 1 ? 1 : 2,
      casSekunde: (json['casSekunde'] as num?)?.toDouble() ?? 0.0,
      padecDelovStevec: (json['padecDelovStevec'] as num?)?.toInt() ?? 0,
      neobrnjenaLetev: json['neobrnjenaLetev'] == true,
      napacnoNapetaVeriga: json['napacnoNapetaVeriga'] == true,
      nastavitevPoKoncu: json['nastavitevPoKoncu'] == true,
      poskodbeRokStevec: (json['poskodbeRokStevec'] as num?)?.toInt() ?? 0,
      izgubaZaradiKasnejseDisciplin:
          json['izgubaZaradiKasnejseDisciplin'] == true,
      varnost: json['varnost'] is Map
          ? VarnostneKazniModel.fromJson(
              Map<String, dynamic>.from(json['varnost'] as Map),
            )
          : const VarnostneKazniModel(),
    );
  }
}

// Computed score breakdown returned by ObracanjeLetveBackend.izracunaj()
// and consumed by ObracanjeLetveZaslon (HUD + Zapisnik I generation).
class ObracanjeLetveRezultat {
  final int tockeCas;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final List<MeritevPostavka> postavke;

  const ObracanjeLetveRezultat({
    required this.tockeCas,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.postavke,
  });
}

// Scoring calculator for Discipline I (Menjava verige in obračanje letve)
// implementing Pravilnik ZGS/IALC 2022, Preglednica 3.
class ObracanjeLetveBackend {
  // Computes time points per Preglednica 3 (Pravilnik 2022).
  // Time is rounded to 0.1 s (tenths = (casSekunde * 10).round()):
  // - steviloMatic == 1 (1-nut bar):
  //   - < 4.6 s (tenths < 46): 140 base + 2 pts per 0.4 s bracket faster than 4.6 s
  //   - 4.6 s .. 12.9 s (46 <= tenths <= 129): 140 - 2 pts per 0.4 s bracket
  //   - >= 13.0 s (tenths >= 130): 99 - 1 pt per 0.4 s bracket, floored at 0
  // - steviloMatic == 2 (2-nut bar):
  //   - < 8.1 s (tenths < 81): 140 base + 2 pts per 0.5 s bracket faster than 8.1 s
  //   - 8.1 s .. 18.5 s (81 <= tenths <= 185): 140 - 2 pts per 0.5 s bracket
  //   - 18.6 s .. 28.0 s (186 <= tenths <= 280): 99 - 1 pt per 0.5 s bracket
  //   - 28.1 s .. 39.0 s (281 <= tenths <= 390): 80 - 1 pt per 1.0 s bracket (official 1.0 s step for 80..70 pts)
  //   - >= 39.1 s (tenths >= 391): 69 - 1 pt per 0.5 s bracket, floored at 0
  static int izracunajTockeZaCas({
    required int steviloMatic,
    required double casSekunde,
  }) {
    if (casSekunde <= 0) return 0;
    final int tenths = (casSekunde * 10).round();
    if (tenths <= 0) return 0;

    if (steviloMatic == 1) {
      if (tenths < 46) {
        return 140 + (((45 - tenths) ~/ 4) + 1) * 2;
      }
      if (tenths <= 129) {
        return 140 - ((tenths - 46) ~/ 4) * 2;
      }
      return max(0, 99 - ((tenths - 130) ~/ 4));
    } else {
      if (tenths < 81) {
        return 140 + (((80 - tenths) ~/ 5) + 1) * 2;
      }
      if (tenths <= 185) {
        return 140 - ((tenths - 81) ~/ 5) * 2;
      }
      if (tenths <= 280) {
        return 99 - ((tenths - 186) ~/ 5);
      }
      // Uradni korak 1,0 s za območje od 80 do 70 točk (28,1–39,0 s)
      if (tenths <= 390) {
        return 80 - ((tenths - 281) ~/ 10);
      }
      return max(0, 69 - ((tenths - 391) ~/ 5));
    }
  }

  // Evaluates full Discipline I score, penalties, and official Zapisnik I line items.
  // Domain rules:
  // - Missing personal first aid (!osebnaPrvaPomoc) or cascade loss from Discipline II/III
  //   (izgubaZaradiKasnejseDisciplin) sets nicZaradiDiskv = true -> tockeCas = 0 and skupajTock = 0.
  // - Discipline-specific penalties:
  //   - padecDelovStevec * 20 (dropped parts)
  //   - neobrnjenaLetev ? 50 (bar not turned)
  //   - napacnoNapetaVeriga ? 50 (improper chain tension)
  //   - nastavitevPoKoncu ? 50 (post-finish adjustment)
  //   - poskodbeRokStevec * 20 (hand injuries during bar/chain work)
  // - Safety penalties (Preglednica 1) use jePrvaDisciplina: true (excludes the 5
  //   running-saw/ignition rules because the saw is not started in Discipline I).
  // - skupajTock = nicZaradiDiskv ? 0 : max(0, skPlus - skMinus).
  static ObracanjeLetveRezultat izracunaj(ObracanjeLetveVhod vhod) {
    final bool brezPrvePomoci = !vhod.varnost.osebnaPrvaPomoc;
    final bool nicZaradiDiskv =
        vhod.izgubaZaradiKasnejseDisciplin || brezPrvePomoci;

    final int tockeCas = nicZaradiDiskv
        ? 0
        : izracunajTockeZaCas(
            steviloMatic: vhod.steviloMatic,
            casSekunde: vhod.casSekunde,
          );

    final int kPadec = vhod.padecDelovStevec * 20;
    final int kNeobrnjena = vhod.neobrnjenaLetev ? 50 : 0;
    final int kNapetost = vhod.napacnoNapetaVeriga ? 50 : 0;
    final int kNastavitev = vhod.nastavitevPoKoncu ? 50 : 0;
    final int kPoskodbeRok = vhod.poskodbeRokStevec * 20;

    final int specKazni =
        kPadec + kNeobrnjena + kNapetost + kNastavitev + kPoskodbeRok;
    final int varnostneKazni =
        vhod.varnost.izracunajKazenskeTocke(jePrvaDisciplina: true);

    final int skPlus = tockeCas;
    final int skMinus = specKazni + varnostneKazni;
    final int skupajTock = nicZaradiDiskv ? 0 : max(0, skPlus - skMinus);

    final postavke = <MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: '1.',
        naziv: 'Čas (v sekundah in stotinkah)',
        enota: 'sekund',
        rezultatOpis: vhod.casSekunde > 0
            ? '${vhod.casSekunde.toStringAsFixed(2)} s'
            : '-',
        tockePlus: tockeCas,
        opomba: vhod.izgubaZaradiKasnejseDisciplin
            ? 'Izguba točk (II./III. disc.)'
            : '',
      ),
      MeritevPostavka(
        zaporednaSt: '2.',
        naziv: 'Padec verige, matice, pokrova ali ključa na tla',
        enota: '- 20 točk / prekr.',
        rezultatOpis:
            vhod.padecDelovStevec > 0 ? '${vhod.padecDelovStevec}x da' : 'ne',
        tockeMinus: kPadec,
      ),
      MeritevPostavka(
        zaporednaSt: '3.',
        naziv: 'Neobrnjena letev',
        enota: '- 50 točk',
        rezultatOpis: vhod.neobrnjenaLetev ? 'da' : 'ne',
        tockeMinus: kNeobrnjena,
      ),
      MeritevPostavka(
        zaporednaSt: '4.',
        naziv: 'Napačno napeta veriga (vidna svetloba / ne nalega)',
        enota: '- 50 točk',
        rezultatOpis: vhod.napacnoNapetaVeriga ? 'da' : 'ne',
        tockeMinus: kNapetost,
      ),
      MeritevPostavka(
        zaporednaSt: '5.',
        naziv: 'Nastavitev / popravljanje žagalnih delov po končani disciplini',
        enota: '- 50 točk',
        rezultatOpis: vhod.nastavitevPoKoncu ? 'da' : 'ne',
        tockeMinus: kNastavitev,
      ),
      MeritevPostavka(
        zaporednaSt: '6.',
        naziv: 'Poškodbe rok, nastale pri menjavi verige in obračanju letve',
        enota: '- 20 točk / pošk.',
        rezultatOpis:
            vhod.poskodbeRokStevec > 0 ? '${vhod.poskodbeRokStevec}x da' : 'ne',
        tockeMinus: kPoskodbeRok,
      ),
    ];

    return ObracanjeLetveRezultat(
      tockeCas: tockeCas,
      skPlus: skPlus,
      skMinus: skMinus,
      skupajTock: skupajTock,
      postavke: postavke,
    );
  }
}
