// ============================================================================
// FILE: lib/backend/pravilnik_presets.dart
// ROLE: Uradne konstante, naštevni tipi (enumi), šifranti disciplin,
//       20-točkovni kontrolni seznam tehničnega pregleda motorne žage
//       (Preglednica 2), besedilo izjave o odgovornosti ter pravila
//       normalizacije in razvrščanja (tie-break) po Pravilniku ZGS / IALC 2022.
// LAYER & APP: SK-Evidenca, Backend (Domain Rules & Constants)
// INBOUND CONNECTIONS:
//   - lib/backend.dart & lib/models.dart (re-export)
//   - lib/backend/models.dart (normalizirajDisciplinaId, jeTekmovalecGost, enum-i)
//   - lib/backend/local_server.dart (primerjajTekmovalcaSkupno,
//     primerjajCasNarascajoce, jeTekmovalecGost)
//   - lib/backend/tekmovanje_provider.dart (TipTekmovanja, GostotaTabel,
//     kDisciplineNazivi, normalizirajDisciplinaId)
//   - lib/backend/excel_exporter.dart (primerjajTekmovalcaSkupno,
//     primerjajTekmovalcaPoDisciplini, primerjajCasNarascajoce,
//     jeTekmovalecGost, kategorijaNaziv, kDisciplineKratkiNazivi)
//   - lib/backend/pdf_exporter.dart (kategorijaNaziv, kDisciplineNazivi,
//     normalizirajDisciplinaId)
//   - lib/frontend/theme.dart (GostotaTabel)
//   - lib/frontend/dialogs/competitor_registration_dialog.dart
//     (kPreglednica2Tocke, kBesediloIzjaveOdgovornosti, KategorijaTekmovalca,
//      VrstaDokumenta)
//   - lib/frontend/screens/* & dialogs/zapisnik_detail_dialog.dart &
//     widgets/tactical_widgets.dart (prijazni nazivi, primerjalniki, enum-i)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (KonfiguracijaTekmovanja, Tekmovalec)
// CROSS-APP LINKS: Kanonični ID-ji disciplin ('obr_letve', 'komb_rez',
//   'prec_rez', 'zasek', 'klescenje', 'balon') so usklajeni z ZGS-Sodnik
//   (DisciplinaInfo v ZGS-Sodnik/lib/backend/models.dart); normalizirajDisciplinaId
//   pa preslika tudi starejše in opisne vzdevke iz mobilne aplikacije.
// ============================================================================
//**************
// lib/backend/pravilnik_presets.dart *
// Uradne konstante, šifranti disciplin, 20 točk tehničnega pregleda *
// (Preglednica 2) ter zakonsko besedilo izjave o odgovornosti *
//**************

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'models.dart';

// Vrsta profila tekmovanja (Državno ZGS/IALC 2022 ali prilagodljivo Lokalno).
// - drzavno: zaklenjena uradna pravila (vse 6 disciplin, ekipa 3 člani,
//   Zasek 120s/90s, Balon 45s [45,30,20,10,5,0]) preko KonfiguracijaTekmovanja.uveljaviDrzavnaPravila().
// - lokalno: tekmovanje strojnih krožkov z nastavljivimi polji, časi in točkami.
enum TipTekmovanja {
  drzavno,
  lokalno,
}

// Kategorija tekmovalca za ločevanje domače in gostujoče konkurence ter podskupin.
// Pri razvrščanju gostujočih ekip in posameznikov (SIDG ipd.) jeTekmovalecGost
// izloči gostIzvenKonkurence iz uradne domače lestvice na ZavihekPosamezno in v Excelu.
enum KategorijaTekmovalca {
  domaciClan,
  gostIzvenKonkurence,
  zenske,
  mladi,
}

// Vrsta osebnega dokumenta pri preverjanju identitete v CompetitorRegistrationDialog.
enum VrstaDokumenta {
  osebnaIzkaznica,
  vozniskoDovoljenje,
  potniList,
}

// Gostota prikaza vrstic v tabelah in karticah uporabniškega vmesnika.
// Nadzoruje se v TekmovanjeProvider.gostotaTabel (SharedPreferences 'ui_table_density')
// in preslika v padding/višine v TacticalTheme (lib/frontend/theme.dart).
enum GostotaTabel {
  kompaktna,
  standardna,
  udobna,
}

// Kanonični identifikatorji 6 uradnih tekmovalnih disciplin v sistemu LogScore.
// Vrstni red ustreza uradnemu Pravilniku ZGS / IALC (I. do VI. disciplina).
// Uporablja se v KonfiguracijaTekmovanja.uveljaviDrzavnaPravila() in pri izračunu skupnih točk.
const List<String> kDisciplineIds = [
  'obr_letve',
  'komb_rez',
  'prec_rez',
  'zasek',
  'klescenje',
  'balon',
];

// Slovenski prijazni nazivi disciplin za prikaz v vmesniku
const Map<String, String> kDisciplineNazivi = {
  'obr_letve': 'Obračanje letve',
  'komb_rez': 'Kombinirani rez',
  'prec_rez': 'Precizni rez',
  'zasek': 'Zasek in podžagovanje',
  'klescenje': 'Kleščenje',
  'balon': 'Podiranje na balon',
  'ocena_teze': 'Ocena teže hloda',
};

// Kratki nazivi disciplin za kompaktne stolpce tabel
const Map<String, String> kDisciplineKratkiNazivi = {
  'obr_letve': 'OBR.LET.',
  'komb_rez': 'KOMB.R',
  'prec_rez': 'PREC.R',
  'zasek': 'ZASEK',
  'klescenje': 'KLEŠČ.',
  'balon': 'BALON',
  'ocena_teze': 'TEŽA HLODA',
};

// Nazivi kategorij tekmovalcev za prikaz v UI, Excelu (ZavihekPosamezno),
// PDF osebnem kartonu (PdfExporter.izvoziOsebniKartonPDF) in API JSON (Tekmovalec.toApiJson).
String kategorijaNaziv(KategorijaTekmovalca k) {
  switch (k) {
    case KategorijaTekmovalca.domaciClan:
      return 'Domači / Član';
    case KategorijaTekmovalca.gostIzvenKonkurence:
      return 'Gost / Izven konkurence';
    case KategorijaTekmovalca.zenske:
      return 'Ženske';
    case KategorijaTekmovalca.mladi:
      return 'Mladi';
  }
}

// Pretvorba niza (iz JSON ali starih zapisov) v KategorijaTekmovalca s podporo
// tako enum imenom ('gostIzvenKonkurence') kot berljivim nazivom ('Gost / Izven konkurence').
KategorijaTekmovalca kategorijaIzNiza(String? raw) {
  if (raw == null || raw.isEmpty) return KategorijaTekmovalca.domaciClan;
  final lower = raw.toLowerCase();
  if (lower.contains('gost') || lower.contains('izven') || lower == 'gostizvenkonkurence') {
    return KategorijaTekmovalca.gostIzvenKonkurence;
  }
  if (lower.contains('žensk') || lower.contains('zensk') || lower == 'zenske') {
    return KategorijaTekmovalca.zenske;
  }
  if (lower.contains('mlad') || lower == 'mladi') {
    return KategorijaTekmovalca.mladi;
  }
  return KategorijaTekmovalca.domaciClan;
}

// Slovenski naziv vrste osebnega dokumenta za prikaz v registracijskem dialogu.
String vrstaDokumentaNaziv(VrstaDokumenta d) {
  switch (d) {
    case VrstaDokumenta.osebnaIzkaznica:
      return 'Osebna izkaznica';
    case VrstaDokumenta.vozniskoDovoljenje:
      return 'Vozniško dovoljenje';
    case VrstaDokumenta.potniList:
      return 'Potni list';
  }
}

// Pretvorba shranjenega niza iz JSON v VrstaDokumenta (privzeto osebna izkaznica).
VrstaDokumenta vrstaDokumentaIzNiza(String? raw) {
  if (raw == null) return VrstaDokumenta.osebnaIzkaznica;
  final lower = raw.toLowerCase();
  if (lower.contains('vozn')) return VrstaDokumenta.vozniskoDovoljenje;
  if (lower.contains('potn')) return VrstaDokumenta.potniList;
  return VrstaDokumenta.osebnaIzkaznica;
}

//**************
// Normalizacija različic imen disciplin iz mobilne aplikacije *
// ZGS-Sodnik ali starejših zapisov v kanonični ključ *
//**************
// KAJ: Pretvori različne zapise ID-jev disciplin (velike/male črke, vezaji,
//      presledki, številke '1'..'7' ter sinonimi iz starejših verzij ZGS-Sodnik,
//      npr. 'menjava_verige' -> 'obr_letve', 'kombiniran_rez' -> 'komb_rez',
//      'podiranje' -> 'zasek', 'teza_hloda' -> 'ocena_teze') v enoten ključ.
// KLICATELJI: KonfiguracijaTekmovanja.jeDisciplinaAktivna/fromJson,
//             SodnikZGS.fromJson, ZapisnikDiscipline.fromJson,
//             Tekmovalec.tockeZaDisciplino/casZaDisciplino/fromJson,
//             TekmovanjeProvider.obdelajPrijavoSodnika/obdelajPrejetiZapisnik,
//             PdfExporter.izvoziUradniZapisnikPDF, primerjajTekmovalcaPoDisciplini.
String normalizirajDisciplinaId(String raw) {
  final c = raw.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
  if (c == 'obr_letve' ||
      c == 'obrletve' ||
      c == 'obracanje_letve' ||
      c == 'menjava_verige' ||
      c == '1') {
    return 'obr_letve';
  }
  if (c == 'komb_rez' ||
      c == 'kombrez' ||
      c == 'kombiniran_rez' ||
      c == 'kombinirani_rez' ||
      c == '2') {
    return 'komb_rez';
  }
  if (c == 'prec_rez' ||
      c == 'precrez' ||
      c == 'precizni_rez' ||
      c == '3') {
    return 'prec_rez';
  }
  if (c == 'zasek' ||
      c == 'podiranje' ||
      c == 'zasek_podzagovanje' ||
      c == 'zasek_in_podzagovanje' ||
      c == '4') {
    return 'zasek';
  }
  if (c == 'klescenje' || c == 'kleščenje' || c == '5') {
    return 'klescenje';
  }
  if (c == 'balon' || c == 'podiranje_balon' || c == 'podiranje_na_balon' || c == '6') {
    return 'balon';
  }
  if (c == 'ocena_teze' || c == 'ocena_teze_hloda' || c == 'teza_hloda' || c == '7') {
    return 'ocena_teze';
  }
  return c;
}

//**************
// Uradni seznam 20 točk tehničnega pregleda motorne žage in opreme *
// po Preglednici 2 Pravilnika za gozdarska tekmovanja ZGS / IALC *
//**************
// Neposredno ustreza 20 elementom v TehnicniPregledZage.tockePregleda (indeksi 0..19).
// Prikazuje in potrjuje se v CompetitorRegistrationDialog
// (lib/frontend/dialogs/competitor_registration_dialog.dart).
const List<String> kPreglednica2Tocke = [
  '1. Ščitnik desne roke nepoškodovan in trdno pritrjen',
  '2. Varnostni vzvod za dodajanje plina brezhibno delujoč',
  '3. Stikalo za izklop motorja brezhibno in jasno označeno',
  '4. Sprednji in zadnji ročaj brez razpok ter varno pritrjena',
  '5. Lovilec verige nameščen in nepoškodovan',
  '6. Zavora verige brezhibno delujoča (ročni in vztrajnostni sprožilec)',
  '7. Vsi vijaki in matice na žagi čvrsto priviti',
  '8. Brezhibni navoji matic in sornikov pokrova sklopke',
  '9. Usmerjevalec žagovine / zaščitna guma nameščena',
  '10. Ostroga serijska, nepredelana in čvrsto pritrjena',
  '11. Letev (meč) brez naknadnih oznak, gravur ali predelav',
  '12. Pogonsko vreteno (verižnik) brez prekomerne obrabe',
  '13. Napenjalec verige brezhibno delujoč',
  '14. Blažilci tresljajev (amortizerji) celi in nepoškodovani',
  '15. Ohišje motorne žage brez razpok in puščanja goriva/olja',
  '16. Izpušni lonec originalen, nepredelan in trdno pritrjen',
  '17. Zaganjalnik brezhiben, vrvica in ročaj nepoškodovana',
  '18. Na žagi izključno originalne tovarniške oznake',
  '19. Pregled do 4 verig z dolžino rezilnih zob ≥ 3 mm',
  '20. Nalepljene uradne kontrolne nalepke ZGS na žagi in letvi',
];

// Uradno besedilo digitalne Izjave o lastni odgovornosti in poškodbah.
// Prikazuje se tekmovalcu pred lastnoročnim podpisom na tablici/ekranu v
// CompetitorRegistrationDialog (lib/frontend/dialogs/competitor_registration_dialog.dart).
const String kBesediloIzjaveOdgovornosti = '''
IZJAVA TEKMOVALCA O LASTNI ODGOVORNOSTI, VARNOSTI IN POŠKODBAH

Spodaj podpisani tekmovalec izjavljam, da na gozdarskem tekmovanju nastopam prostovoljno in na lastno odgovornost.

1. Poznam in v celoti sprejemam določila veljavnega Pravilnika za gozdarska tekmovanja sekačev ter se zavezujem, da bom dosledno spoštoval vsa varnostna navodila, navodila sodnikov ZGS, redarjev in vodstva tekmovanja.
2. Izjavljam, da sem zdravstveno sposoben za opravljanje zahtevnih del z motorno žago, nisem pod vplivom alkohola ali drugih psihoaktivnih snovi ter imam s seboj predpisano osebno prvo pomoč.
3. Med tekmovanjem in ogrevanjem bom brez izjeme uporabljal predpisano brezhibno osebno varovalno opremo (OVO: zaščitna čelada z vizirjem in glušniki, protiurezne hlače, protiurezni gozdarski čevlji, zaščitne rokavice).
4. Strojni krožek, organizator tekmovanja, lastnik zemljišča ter sodniki ZGS in redarji ne prevzemajo nikakršne materialne, kazenske ali odškodninske odgovornosti za morebitne telesne poškodbe tekmovalca, škodo na njegovi opremi ali škodo, povzročeno tretjim osebam med tekmovanjem ali izven tekmovališča.
5. Soglašam z obdelavo osebnih podatkov za potrebe vodenja uradne evidence tekmovanja, objave rezultatov in izdelave uradnih zapisnikov.
''';

//**************
// Pomožne funkcije za razvrščanje tekmovalcev in ekip po pravilih ZGS *
//**************
// Določi, ali tekmovalec nastopa kot gost izven uradne domače konkurence.
// Vrne true, če ima kategorijo gostIzvenKonkurence ALI če je v konfig vključena
// locenaGostujocaKonkurenca in se ime njegove ekipe ujema z gostujoceEkipe (npr. SIDG).
// Uporabljajo ga Tekmovalec.toApiJson ('jeGost'), LocalServerManager._obdelajJavneRezultate,
// ExcelExporter in Live TV / rezultatski zavihki.
bool jeTekmovalecGost(Tekmovalec t, KonfiguracijaTekmovanja konfig) {
  if (t.kategorija == KategorijaTekmovalca.gostIzvenKonkurence) return true;
  if (!konfig.locenaGostujocaKonkurenca) return false;
  final ek = t.ekipa.trim().toLowerCase();
  if (ek.isEmpty) return false;
  for (final g in konfig.gostujoceEkipe) {
    if (g.trim().isNotEmpty && ek == g.trim().toLowerCase()) {
      return true;
    }
  }
  return false;
}

// Primerjava časov naraščajoče (hitrejši čas je boljši):
// Pozitivni časi (> 0) imajo prednost pred nevnesenimi/ničelnimi časi (<= 0.0),
// da tekmovalci brez izmerjenega časa pri enakih točkah ne prehitijo tistih z veljavnim časom.
int primerjajCasNarascajoce(double a, double b) {
  if (a <= 0 && b <= 0) return 0;
  if (a <= 0) return 1;
  if (b <= 0) return -1;
  return a.compareTo(b);
}

// Skupno razvrščanje tekmovalcev po uradnih tie-break pravilih ZGS / IALC:
// 1. Višje skupno število točk (skupajTocke)
// 2. Višje točke pri Zaseku in podžagovanju (zasek)
// 3. Višje točke pri Kleščenju (klescenje)
// 4. Hitrejši skupni čas (primerjajCasNarascajoce)
// 5. Nižja štartna številka kot končni deterministični razločevalec
int primerjajTekmovalcaSkupno(Tekmovalec a, Tekmovalec b) {
  int c = b.skupajTocke.compareTo(a.skupajTocke);
  if (c != 0) return c;
  c = b.zasek.compareTo(a.zasek);
  if (c != 0) return c;
  c = b.klescenje.compareTo(a.klescenje);
  if (c != 0) return c;
  c = primerjajCasNarascajoce(a.skupajCas, b.skupajCas);
  if (c != 0) return c;
  return a.startnaSt.compareTo(b.startnaSt);
}

// Razvrščanje tekmovalcev znotraj posamezne discipline (npr. za zavihke v ExcelExporter):
// 1. Višje točke v tej disciplini
// 2. Posebnost za 'prec_rez' (Precizni rez): manjše absolutno odstopanje ostanka (mm)
//    iz zapisnika prek _preberiOstanekOdstopanje
// 3. Hitrejši čas v tej disciplini
// 4. Rezervni tie-break po skupnem seštevku (primerjajTekmovalcaSkupno)
int primerjajTekmovalcaPoDisciplini(Tekmovalec a, Tekmovalec b, String disciplinaId) {
  final id = normalizirajDisciplinaId(disciplinaId);
  int tA = a.tockeZaDisciplino(id);
  int tB = b.tockeZaDisciplino(id);
  int c = tB.compareTo(tA);
  if (c != 0) return c;

  if (id == 'prec_rez') {
    final ostA = _preberiOstanekOdstopanje(a);
    final ostB = _preberiOstanekOdstopanje(b);
    if (ostA != null && ostB != null) {
      c = ostA.compareTo(ostB);
      if (c != 0) return c;
    }
  }

  c = primerjajCasNarascajoce(a.casZaDisciplino(id), b.casZaDisciplino(id));
  if (c != 0) return c;
  return primerjajTekmovalcaSkupno(a, b);
}

// Izvleče absolutno odstopanje ostanka lesa (v mm) iz shranjenega zapisnika
// za Precizni rez ('prec_rez') za potrebe razločevanja pri enakih točkah.
double? _preberiOstanekOdstopanje(Tekmovalec t) {
  final z = t.zapisniki['prec_rez'];
  if (z == null) return null;
  final raw = z.meritve['ostanekOdstopanjeMm'] ??
      z.meritve['odstopanjeOstanka'] ??
      z.meritve['ostanekMm'];
  if (raw is num) return raw.abs().toDouble();
  return null;
}

// Skupni razred za rezultat posamezne ekipe (uporablja ga izracunajEkipnoLestvico
// za Excel, PDF, strežnik /api/public_rezultati, ZavihekEkipno in Live TV).
class EkipaRezultat {
  final String ekipa;
  final int skupajTocke;
  final double skupajCas;
  final bool jeGost;
  final List<Tekmovalec> upostevaniClani;
  final List<Tekmovalec> vsiClani;
  int mestoSkupno;
  int? mestoDomaci;

  EkipaRezultat({
    required this.ekipa,
    required this.skupajTocke,
    required this.skupajCas,
    required this.jeGost,
    required this.upostevaniClani,
    required this.vsiClani,
    this.mestoSkupno = 0,
    this.mestoDomaci,
  });
}

// Enotni preračun ekipne lestvice po Pravilniku ZGS:
// Člane vsake ekipe najprej razvrsti po primerjajTekmovalcaSkupno in sešteje
// najboljših konfig.steviloClanovEkipe članov, nato razvrsti ekipe po točkah in času.
List<EkipaRezultat> izracunajEkipnoLestvico(
  List<Tekmovalec> tekmovalci,
  KonfiguracijaTekmovanja konfig, {
  bool samoDomaci = false,
}) {
  final Map<String, List<Tekmovalec>> ekipeMap = {};
  for (final t in tekmovalci) {
    final ek = t.ekipa.trim();
    if (ek.isNotEmpty) {
      ekipeMap.putIfAbsent(ek, () => []).add(t);
    }
  }

  final seznam = ekipeMap.entries.map((entry) {
    final clani = List<Tekmovalec>.from(entry.value)..sort(primerjajTekmovalcaSkupno);
    final upostevani = clani.take(konfig.steviloClanovEkipe).toList();
    final skupajT = upostevani.fold(0, (sum, t) => sum + t.skupajTocke);
    final skupajC = upostevani.fold(0.0, (sum, t) => sum + t.skupajCas);
    final jeGost = upostevani.isNotEmpty && upostevani.every((t) => jeTekmovalecGost(t, konfig));
    return EkipaRezultat(
      ekipa: entry.key,
      skupajTocke: skupajT,
      skupajCas: skupajC,
      jeGost: jeGost,
      upostevaniClani: upostevani,
      vsiClani: clani,
    );
  }).toList();

  seznam.sort((a, b) {
    final c = b.skupajTocke.compareTo(a.skupajTocke);
    return c != 0 ? c : primerjajCasNarascajoce(a.skupajCas, b.skupajCas);
  });

  int domRank = 1;
  for (int i = 0; i < seznam.length; i++) {
    seznam[i].mestoSkupno = i + 1;
    if (!seznam[i].jeGost || !konfig.locenaGostujocaKonkurenca) {
      seznam[i].mestoDomaci = domRank++;
    }
  }

  if (samoDomaci && konfig.locenaGostujocaKonkurenca) {
    return seznam.where((e) => !e.jeGost).toList();
  }
  return seznam;
}

// Primerjava tekmovalcev pri revialni disciplini Ocena teže hloda (manjše odstopanje zmaga).
int primerjajOcenoTezeHloda(Tekmovalec a, Tekmovalec b, double dejanskaTezaKg) {
  final oA = a.ocenaTezeHlodaKg;
  final oB = b.ocenaTezeHlodaKg;
  if (oA == null && oB == null) return a.startnaSt.compareTo(b.startnaSt);
  if (oA == null) return 1;
  if (oB == null) return -1;
  final c = (oA - dejanskaTezaKg).abs().compareTo((oB - dejanskaTezaKg).abs());
  return c != 0 ? c : a.startnaSt.compareTo(b.startnaSt);
}

// Skupni dekoder Base64 PNG podpisov (podpira surovi Base64 ali data-URI predpono).
Uint8List? dekodirajBase64Sliko(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final clean = raw.contains(',') ? raw.split(',').last : raw;
    final bytes = base64Decode(clean.trim());
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

// Skupno razreševanje mape Prenosi (Downloads) za PDF in Excel izvoze.
Future<Directory> razresiMapoPrenosi() async {
  Directory dir;
  if (Platform.isWindows) {
    dir = Directory('${Platform.environment['USERPROFILE']}\\Downloads');
  } else if (Platform.isLinux || Platform.isMacOS) {
    dir = Directory('${Platform.environment['HOME']}/Downloads');
    if (!await dir.exists()) {
      dir = Directory.current;
    }
  } else {
    dir = Directory.current;
  }
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}
