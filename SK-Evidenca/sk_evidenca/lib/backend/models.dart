// ============================================================================
// FILE: lib/backend/models.dart
// ROLE: Jedrni podatkovni modeli aplikacije SK-Evidenca za konfiguracijo
//       tekmovanja/pravilnika, predloge pravil, sodnike ZGS, redarje,
//       20-točkovni tehnični pregled motorne žage, elektronske sodniške
//       zapisnike, tekmovalce, obvestila v živo in omrežno diagnostiko.
// LAYER & APP: SK-Evidenca, Backend (Domain & Serialization Models)
// INBOUND CONNECTIONS:
//   - lib/backend.dart & lib/models.dart (re-export)
//   - lib/backend/pravilnik_presets.dart (jeTekmovalecGost, primerjalniki)
//   - lib/backend/local_server.dart (LocalServerManager uporablja
//     KonfiguracijaTekmovanja, Tekmovalec.toApiJson, ZadnjiLiveRezultat,
//     DnevnikVnosa, NetworkInterfaceInfo, PovezanaNaprava)
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider uporablja vse modele)
//   - lib/backend/excel_exporter.dart (ExcelExporter)
//   - lib/backend/pdf_exporter.dart (PdfExporter)
//   - lib/frontend/dialogs/* & lib/frontend/screens/* (UI obrazci in tabele)
// OUTBOUND CONNECTIONS:
//   - lib/backend/pravilnik_presets.dart (TipTekmovanja, KategorijaTekmovalca,
//     VrstaDokumenta, normalizirajDisciplinaId, jeTekmovalecGost, kategorijaNaziv)
// CROSS-APP LINKS:
//   - KonfiguracijaTekmovanja.toJson() -> ZGS-Sodnik KonfiguracijaPravil.fromJson()
//     (prek GET /api/konfiguracija in POST /api/sodnik/prijava)
//   - Tekmovalec.toApiJson() -> ZGS-Sodnik TekmovalecModel.fromJson()
//     (prek GET /api/tekmovalci in POST /api/sodnik/prijava)
//   - ZGS-Sodnik PovezavaProvider.shraniInPosljiZapisnik() -> POST /api/rezultat
//     -> ZapisnikDiscipline.fromJson() (dvojna združljivost ključev)
// ============================================================================
//**************
// lib/backend/models.dart *
// Podatkovni modeli za konfiguracijo tekmovanja, digitalno prijavo, *
// tehnični pregled motorne žage, sodniške zapisnike, osebje in strežnik *
//**************

import 'pravilnik_presets.dart';

//**************
// Konfiguracija tekmovanja in pravilnika (Državno ZGS/IALC 2022 *
// ali prilagodljivo Lokalno tekmovanje strojnih krožkov) *
//**************
// Lastništvo stanja: Hrani ga Tekmovanje.konfiguracija; ob spremembah ga
// posodobi TekmovanjeProvider.posodobiKonfiguracijo(), ki poveča
// verzijaKonfiguracije za samodejno zaznavo v ZGS-Sodnik (/api/ping).
class KonfiguracijaTekmovanja {
  TipTekmovanja tip;
  String nazivTekmovanja;
  String organizator;
  String kraj;
  Map<String, bool> aktivneDiscipline;
  bool vklopiOcenoTezeHloda;
  double dejanskaTezaHlodaKg;
  int balonMaxCasSek;
  List<int> balonPoljaTocke;
  int zasekOptimalniCasSek;
  int zasekMaxCasSek;
  int klescenjeSteviloKolickov;
  int klescenjeOsnovneTocke;
  int steviloClanovEkipe;
  bool locenaGostujocaKonkurenca;
  List<String> gostujoceEkipe;
  bool blokirajBrezIzjaveAliPrvePomoci;
  int verzijaKonfiguracije;
  DateTime? posodobljenoOb;

  static List<int> ocistiBalonPolja(List<int> polja) {
    final filtrirana = polja.where((v) => v > 0).toList();
    return filtrirana.isEmpty ? [45, 30, 20, 10, 5] : filtrirana;
  }

  KonfiguracijaTekmovanja({
    this.tip = TipTekmovanja.lokalno,
    this.nazivTekmovanja = 'Gozdarsko tekmovanje strojnih krožkov',
    this.organizator = 'Strojni krožek Žetalanec',
    this.kraj = 'Žetale',
    Map<String, bool>? aktivneDiscipline,
    this.vklopiOcenoTezeHloda = false,
    this.dejanskaTezaHlodaKg = 0.0,
    this.balonMaxCasSek = 45,
    List<int>? balonPoljaTocke,
    this.zasekOptimalniCasSek = 90,
    this.zasekMaxCasSek = 120,
    this.klescenjeSteviloKolickov = 30,
    this.klescenjeOsnovneTocke = 200,
    this.steviloClanovEkipe = 3,
    this.locenaGostujocaKonkurenca = true,
    List<String>? gostujoceEkipe,
    this.blokirajBrezIzjaveAliPrvePomoci = true,
    this.verzijaKonfiguracije = 1,
    this.posodobljenoOb,
  })  : aktivneDiscipline = aktivneDiscipline ??
            {
              'obr_letve': true,
              'komb_rez': true,
              'prec_rez': true,
              'zasek': true,
              'klescenje': true,
              'balon': true,
            },
        balonPoljaTocke = ocistiBalonPolja(balonPoljaTocke ?? [45, 30, 20, 15, 10, 5]),
        gostujoceEkipe = gostujoceEkipe ?? ['SIDG', 'SIDG2'];

  // Uradni zaklenjeni profil po Pravilniku ZGS / IALC 2022.
  // Razlika proti .lokalno(): tip je drzavno, uveljaviDrzavnaPravila() pa zaklene
  // vseh 6 disciplin, onemogoči revialno oceno teže hloda, določi polja Balon
  // [45, 30, 20, 10, 5] (5 notranjih polj na vsako stran -> 9 polj skupno + Izven 0)
  // in nastavi Zasek 90s optimalni / 120s meja, Kleščenje 30 količkov / 200 t, ekipo 3.
  factory KonfiguracijaTekmovanja.drzavno({
    String? naziv,
    String? organizator,
    String? kraj,
  }) {
    final konfig = KonfiguracijaTekmovanja(
      tip: TipTekmovanja.drzavno,
      nazivTekmovanja: naziv ?? 'Državno gozdarsko tekmovanje sekačev',
      organizator: organizator ?? 'ZGS / Strojni krožek Žetalanec',
      kraj: kraj ?? 'Slovenija',
    );
    konfig.uveljaviDrzavnaPravila();
    return konfig;
  }

  // Prilagodljivi profil za lokalno tekmovanje strojnega krožka.
  // Privzeto dovoljuje prilagajanje v ZavihekKonfiguracija (npr. vključitev
  // ocene teže hloda, polja Balon z vmesno vrednostjo 15, drugačno št. članov ekipe).
  factory KonfiguracijaTekmovanja.lokalno({
    String? naziv,
    String? organizator,
    String? kraj,
  }) {
    return KonfiguracijaTekmovanja(
      tip: TipTekmovanja.lokalno,
      nazivTekmovanja: naziv ?? 'Gozdarsko tekmovanje strojnih krožkov',
      organizator: organizator ?? 'Strojni krožek Žetalanec',
      kraj: kraj ?? 'Žetale',
    );
  }

  // Zaklene vse tekmovalne parametre na uradne vrednosti ZGS / IALC 2022.
  // Kliče se v .drzavno(), copyWith(), fromJson() ter v
  // TekmovanjeProvider.posodobiKonfiguracijo() kadar je tip == TipTekmovanja.drzavno.
  void uveljaviDrzavnaPravila() {
    tip = TipTekmovanja.drzavno;
    for (final id in kDisciplineIds) {
      aktivneDiscipline[id] = true;
    }
    vklopiOcenoTezeHloda = false;
    balonMaxCasSek = 45;
    balonPoljaTocke = [45, 30, 20, 10, 5];
    zasekOptimalniCasSek = 90;
    zasekMaxCasSek = 120;
    klescenjeSteviloKolickov = 30;
    klescenjeOsnovneTocke = 200;
    steviloClanovEkipe = 3;
    blokirajBrezIzjaveAliPrvePomoci = true;
  }

  // Ustvari globoko kopijo konfiguracije
  KonfiguracijaTekmovanja copyWith({
    TipTekmovanja? tip,
    String? nazivTekmovanja,
    String? organizator,
    String? kraj,
    Map<String, bool>? aktivneDiscipline,
    bool? vklopiOcenoTezeHloda,
    double? dejanskaTezaHlodaKg,
    int? balonMaxCasSek,
    List<int>? balonPoljaTocke,
    int? zasekOptimalniCasSek,
    int? zasekMaxCasSek,
    int? klescenjeSteviloKolickov,
    int? klescenjeOsnovneTocke,
    int? steviloClanovEkipe,
    bool? locenaGostujocaKonkurenca,
    List<String>? gostujoceEkipe,
    bool? blokirajBrezIzjaveAliPrvePomoci,
    int? verzijaKonfiguracije,
    DateTime? posodobljenoOb,
  }) {
    final c = KonfiguracijaTekmovanja(
      tip: tip ?? this.tip,
      nazivTekmovanja: nazivTekmovanja ?? this.nazivTekmovanja,
      organizator: organizator ?? this.organizator,
      kraj: kraj ?? this.kraj,
      aktivneDiscipline: Map<String, bool>.from(aktivneDiscipline ?? this.aktivneDiscipline),
      vklopiOcenoTezeHloda: vklopiOcenoTezeHloda ?? this.vklopiOcenoTezeHloda,
      dejanskaTezaHlodaKg: dejanskaTezaHlodaKg ?? this.dejanskaTezaHlodaKg,
      balonMaxCasSek: balonMaxCasSek ?? this.balonMaxCasSek,
      balonPoljaTocke: List<int>.from(balonPoljaTocke ?? this.balonPoljaTocke),
      zasekOptimalniCasSek: zasekOptimalniCasSek ?? this.zasekOptimalniCasSek,
      zasekMaxCasSek: zasekMaxCasSek ?? this.zasekMaxCasSek,
      klescenjeSteviloKolickov: klescenjeSteviloKolickov ?? this.klescenjeSteviloKolickov,
      klescenjeOsnovneTocke: klescenjeOsnovneTocke ?? this.klescenjeOsnovneTocke,
      steviloClanovEkipe: steviloClanovEkipe ?? this.steviloClanovEkipe,
      locenaGostujocaKonkurenca: locenaGostujocaKonkurenca ?? this.locenaGostujocaKonkurenca,
      gostujoceEkipe: List<String>.from(gostujoceEkipe ?? this.gostujoceEkipe),
      blokirajBrezIzjaveAliPrvePomoci: blokirajBrezIzjaveAliPrvePomoci ?? this.blokirajBrezIzjaveAliPrvePomoci,
      verzijaKonfiguracije: verzijaKonfiguracije ?? this.verzijaKonfiguracije,
      posodobljenoOb: posodobljenoOb ?? this.posodobljenoOb,
    );
    if (c.tip == TipTekmovanja.drzavno) {
      c.uveljaviDrzavnaPravila();
    }
    return c;
  }

  // Najvišje število točk na polju Balon (običajno 45)
  int get balonMaxTocke => balonPoljaTocke.isNotEmpty ? balonPoljaTocke.reduce((a, b) => a > b ? a : b) : 45;

  bool jeDisciplinaAktivna(String id) {
    final norm = normalizirajDisciplinaId(id);
    if (norm == 'ocena_teze') return vklopiOcenoTezeHloda;
    return aktivneDiscipline[norm] ?? true;
  }

  // Serializacija konfiguracije v JSON za lokalno shrambo in HTTP API.
  // KROS-APLIKACIJSKA POGODBA: To obliko prejme ZGS-Sodnik prek GET /api/konfiguracija
  // in POST /api/sodnik/prijava ter jo prebere v KonfiguracijaPravil.fromJson().
  Map<String, dynamic> toJson() => {
        'tip': tip.name,
        'tipTekmovanja': tip.name,
        'nazivTekmovanja': nazivTekmovanja,
        'organizator': organizator,
        'kraj': kraj,
        'aktivneDiscipline': aktivneDiscipline,
        'vklopiOcenoTezeHloda': vklopiOcenoTezeHloda,
        'dejanskaTezaHlodaKg': dejanskaTezaHlodaKg,
        'balonMaxCasSek': balonMaxCasSek,
        'balonPoljaTocke': balonPoljaTocke,
        'zasekOptimalniCasSek': zasekOptimalniCasSek,
        'zasekMaxCasSek': zasekMaxCasSek,
        'klescenjeSteviloKolickov': klescenjeSteviloKolickov,
        'klescenjeOsnovneTocke': klescenjeOsnovneTocke,
        'steviloClanovEkipe': steviloClanovEkipe,
        'locenaGostujocaKonkurenca': locenaGostujocaKonkurenca,
        'gostujoceEkipe': gostujoceEkipe,
        'blokirajBrezIzjaveAliPrvePomoci': blokirajBrezIzjaveAliPrvePomoci,
        'verzijaKonfiguracije': verzijaKonfiguracije,
        'posodobljenoOb': posodobljenoOb?.toIso8601String(),
      };

  factory KonfiguracijaTekmovanja.fromJson(Map<String, dynamic>? j) {
    if (j == null) return KonfiguracijaTekmovanja.lokalno();
    final tipStr = (j['tip'] ?? j['tipTekmovanja'] ?? 'lokalno').toString();
    final tip = tipStr == 'drzavno' ? TipTekmovanja.drzavno : TipTekmovanja.lokalno;

    final discMap = <String, bool>{
      'obr_letve': true,
      'komb_rez': true,
      'prec_rez': true,
      'zasek': true,
      'klescenje': true,
      'balon': true,
    };
    if (j['aktivneDiscipline'] is Map) {
      (j['aktivneDiscipline'] as Map).forEach((k, v) {
        discMap[normalizirajDisciplinaId(k.toString())] = v == true;
      });
    }

    final optZasek = (j['zasekOptimalniCasSek'] as num?)?.toInt() ??
        (j['zasekMaxCasSkupina2Sek'] as num?)?.toInt() ??
        90;
    final maxZasek = (j['zasekMaxCasSek'] as num?)?.toInt() ??
        (j['zasekMaxCasSkupina1Sek'] as num?)?.toInt() ??
        120;

    final konfig = KonfiguracijaTekmovanja(
      tip: tip,
      nazivTekmovanja: (j['nazivTekmovanja'] ?? 'Gozdarsko tekmovanje strojnih krožkov').toString(),
      organizator: (j['organizator'] ?? 'Strojni krožek Žetalanec').toString(),
      kraj: (j['kraj'] ?? 'Žetale').toString(),
      aktivneDiscipline: discMap,
      vklopiOcenoTezeHloda: j['vklopiOcenoTezeHloda'] == true,
      dejanskaTezaHlodaKg: (j['dejanskaTezaHlodaKg'] as num?)?.toDouble() ?? 0.0,
      balonMaxCasSek: (j['balonMaxCasSek'] as num?)?.toInt() ?? 45,
      balonPoljaTocke: (j['balonPoljaTocke'] as List?)?.map((e) => (e as num).toInt()).toList() ?? [45, 30, 20, 15, 10, 5],
      zasekOptimalniCasSek: optZasek,
      zasekMaxCasSek: maxZasek < optZasek ? optZasek + 30 : maxZasek,
      klescenjeSteviloKolickov: (j['klescenjeSteviloKolickov'] as num?)?.toInt() ?? 30,
      klescenjeOsnovneTocke: (j['klescenjeOsnovneTocke'] as num?)?.toInt() ?? 200,
      steviloClanovEkipe: (j['steviloClanovEkipe'] as num?)?.toInt() ?? 3,
      locenaGostujocaKonkurenca: j['locenaGostujocaKonkurenca'] ?? true,
      gostujoceEkipe: (j['gostujoceEkipe'] as List?)?.map((e) => e.toString()).toList() ?? ['SIDG', 'SIDG2'],
      blokirajBrezIzjaveAliPrvePomoci: j['blokirajBrezIzjaveAliPrvePomoci'] ?? true,
      verzijaKonfiguracije: (j['verzijaKonfiguracije'] as num?)?.toInt() ?? 1,
      posodobljenoOb: j['posodobljenoOb'] != null ? DateTime.tryParse(j['posodobljenoOb'].toString()) : null,
    );
    if (tip == TipTekmovanja.drzavno) {
      konfig.uveljaviDrzavnaPravila();
    }
    return konfig;
  }
}

// Shranjena uporabniška predloga pravil za hitro ponovno uporabo v
// ZavihekKonfiguracija in NovaTekmaZaslon. Perzistira se v SharedPreferences
// pod ključem 'pravilnik_predloge' prek TekmovanjeProvider.shraniPodatkeZnotraj().
class PredlogaPravil {
  String id;
  String imePredloge;
  KonfiguracijaTekmovanja konfiguracija;

  PredlogaPravil({
    required this.id,
    required this.imePredloge,
    required this.konfiguracija,
  });

  // Serializacija predloge pravil v JSON za shranjevanje v SharedPreferences
  // ('pravilnik_predloge' prek TekmovanjeProvider.shraniPodatkeZnotraj).
  Map<String, dynamic> toJson() => {
        'id': id,
        'imePredloge': imePredloge,
        'konfiguracija': konfiguracija.toJson(),
      };

  factory PredlogaPravil.fromJson(Map<String, dynamic> j) => PredlogaPravil(
        id: (j['id'] ?? '').toString(),
        imePredloge: (j['imePredloge'] ?? 'Predloga').toString(),
        konfiguracija: KonfiguracijaTekmovanja.fromJson(j['konfiguracija'] as Map<String, dynamic>?),
      );
}

//**************
// Model za delavce in redarje na tekmovanju *
//**************
// Upravlja se v ZavihekOsebje in NovaTekmaZaslon ter izvozi v ExcelExporter
// (sekcija 'Delavci in redarji:').
class Oseba {
  String id;
  String ime;
  String vlogaPripis;

  Oseba({
    required this.id,
    required this.ime,
    required this.vlogaPripis,
  });

  // Serializacija osebe (delavca/redarja) v JSON znotraj Tekmovanje.delavci.
  Map<String, dynamic> toJson() => {
        'id': id,
        'ime': ime,
        'vlogaPripis': vlogaPripis,
      };

  factory Oseba.fromJson(Map<String, dynamic> j) => Oseba(
        id: (j['id'] ?? '').toString(),
        ime: (j['ime'] ?? '').toString(),
        vlogaPripis: (j['vlogaPripis'] ?? '').toString(),
      );
}

//**************
// Model SodnikZGS za uradno evidenco sodnikov ZGS, *
// dodeljenih disciplin, podpisov in stanja povezave v živo *
//**************
// Vir podatkov: ročni vnos v ZavihekOsebje/NovaTekmaZaslon ali samodejna prijava
// telefona ZGS-Sodnik prek POST /api/sodnik/prijava -> TekmovanjeProvider.obdelajPrijavoSodnika().
// Izpisuje se v ExcelExporter (sekcija 'Sodniki ZG RS:') in v seznamu osebja.
class SodnikZGS {
  String sodnikId;
  String ime;
  String priimek;
  String enota;
  String vloga;
  List<String> discipline;
  String podpisBase64;
  String ipNaslov;
  DateTime? zadnjiPing;

  SodnikZGS({
    required this.sodnikId,
    required this.ime,
    required this.priimek,
    this.enota = 'ZGS',
    this.vloga = 'Vodja discipline',
    List<String>? discipline,
    this.podpisBase64 = '',
    this.ipNaslov = '',
    this.zadnjiPing,
  }) : discipline = discipline ?? [];

  String get polnoIme => '$ime $priimek'.trim();

  // Sodnik šteje kot aktivno povezan v zadnjih 5 minutah od zadnjega HTTP zahteva/pinga.
  bool get jeAktivnoPovezan {
    if (zadnjiPing == null) return false;
    return DateTime.now().difference(zadnjiPing!).inMinutes < 5;
  }

  // Serializacija sodnika ZGS v JSON znotraj Tekmovanje.sodnikiZgs.
  Map<String, dynamic> toJson() => {
        'sodnikId': sodnikId,
        'ime': ime,
        'priimek': priimek,
        'enota': enota,
        'vloga': vloga,
        'discipline': discipline,
        'podpisBase64': podpisBase64,
        'ipNaslov': ipNaslov,
        'zadnjiPing': zadnjiPing?.toIso8601String(),
      };

  factory SodnikZGS.fromJson(Map<String, dynamic> j) => SodnikZGS(
        sodnikId: (j['sodnikId'] ?? j['id'] ?? DateTime.now().microsecondsSinceEpoch.toString()).toString(),
        ime: (j['ime'] ?? '').toString(),
        priimek: (j['priimek'] ?? '').toString(),
        enota: (j['enota'] ?? 'ZGS').toString(),
        vloga: (j['vloga'] ?? 'Vodja discipline').toString(),
        discipline: (j['discipline'] as List?)?.map((e) => normalizirajDisciplinaId(e.toString())).toList() ?? [],
        podpisBase64: (j['podpisBase64'] ?? '').toString(),
        ipNaslov: (j['ipNaslov'] ?? '').toString(),
        zadnjiPing: j['zadnjiPing'] != null ? DateTime.tryParse(j['zadnjiPing'].toString()) : null,
      );

  // Pretvorba starega zapisa Oseba v SodnikZGS za združljivost za nazaj
  factory SodnikZGS.izStareOsebe(Oseba o) {
    final deli = o.ime.trim().split(RegExp(r'\s+'));
    final ime = deli.isNotEmpty ? deli.first : '';
    final priimek = deli.length > 1 ? deli.sublist(1).join(' ') : '';
    return SodnikZGS(
      sodnikId: o.id,
      ime: ime,
      priimek: priimek,
      enota: o.vlogaPripis.isEmpty ? 'ZGS' : o.vlogaPripis,
      vloga: 'Vodja discipline',
    );
  }
}

//**************
// Tehnični pregled motorne žage in opreme (Preglednica 2 Pravilnika) *
//**************
// Sodelavci: Ureja se v CompetitorRegistrationDialog (uporablja 20 opisov iz
// kPreglednica2Tocke v pravilnik_presets.dart). Polja skupinaZage, steviloMatic,
// imaPrvoPomoc in tehnicnoBrezhiben se prek Tekmovalec.toApiJson pošljejo v
// ZGS-Sodnik (TekmovalecModel.fromJson), kjer vplivajo na izračun in blokado nastopa.
class TehnicniPregledZage {
  int skupinaZage;
  String modelZage;
  int steviloMatic;
  bool imaPrvoPomoc;
  List<bool> tockePregleda;
  String pregledovalec;
  DateTime? casPregleda;
  String opomba;

  TehnicniPregledZage({
    this.skupinaZage = 2,
    this.modelZage = '',
    this.steviloMatic = 2,
    this.imaPrvoPomoc = false,
    List<bool>? tockePregleda,
    this.pregledovalec = '',
    this.casPregleda,
    this.opomba = '',
  }) : tockePregleda = _normalizirajTocke(tockePregleda);

  // Privzeto stanje za starejše zapise brez tehničnega pregleda
  factory TehnicniPregledZage.legacyDefault() => TehnicniPregledZage(
        skupinaZage: 2,
        steviloMatic: 2,
        imaPrvoPomoc: true,
        tockePregleda: List<bool>.filled(20, true),
      );

  static List<bool> _normalizirajTocke(List<bool>? raw) {
    final list = List<bool>.filled(20, false);
    if (raw != null) {
      for (int i = 0; i < 20 && i < raw.length; i++) {
        list[i] = raw[i];
      }
    }
    return list;
  }

  // Število potrjenih točk od 20 v Preglednici 2.
  int get steviloOkTock => tockePregleda.where((e) => e).length;
  // Vseh 20 točk pregleda motorne žage mora biti brezhibnih.
  bool get vseTockeOk => steviloOkTock == 20;
  // Tekmovalec je tehnično brezhiben le, če ima osebno prvo pomoč IN vseh 20 točk OK.
  // Če je false in je konfig.blokirajBrezIzjaveAliPrvePomoci == true, Tekmovalec.toApiJson
  // označi blokiranNastop = true ob manjkajoči prvi pomoči ali izjavi.
  bool get tehnicnoBrezhiben => imaPrvoPomoc && vseTockeOk;

  void nastaviVseOk(bool vrednost) {
    for (int i = 0; i < tockePregleda.length; i++) {
      tockePregleda[i] = vrednost;
    }
  }

  // Serializacija 20-točkovnega tehničnega pregleda motorne žage v JSON.
  Map<String, dynamic> toJson() => {
        'skupinaZage': skupinaZage,
        'modelZage': modelZage,
        'steviloMatic': steviloMatic,
        'imaPrvoPomoc': imaPrvoPomoc,
        'tockePregleda': tockePregleda,
        'pregledovalec': pregledovalec,
        'casPregleda': casPregleda?.toIso8601String(),
        'opomba': opomba,
      };

  factory TehnicniPregledZage.fromJson(Map<String, dynamic>? j) {
    if (j == null) return TehnicniPregledZage.legacyDefault();
    return TehnicniPregledZage(
      skupinaZage: (j['skupinaZage'] as num?)?.toInt() ?? 2,
      modelZage: (j['modelZage'] ?? '').toString(),
      steviloMatic: (j['steviloMatic'] as num?)?.toInt() ?? 2,
      imaPrvoPomoc: j['imaPrvoPomoc'] ?? false,
      tockePregleda: (j['tockePregleda'] as List?)?.map((e) => e == true).toList(),
      pregledovalec: (j['pregledovalec'] ?? '').toString(),
      casPregleda: j['casPregleda'] != null ? DateTime.tryParse(j['casPregleda'].toString()) : null,
      opomba: (j['opomba'] ?? '').toString(),
    );
  }
}

//**************
// Celoten elektronski sodniški zapisnik ene discipline, *
// prejet iz mobilne aplikacije ZGS-Sodnik preko HTTP API-ja *
//**************
// Shranjen v Tekmovalec.zapisniki[disciplinaId]. Pregleduje se v
// ZapisnikDetailDialog in tiska z PdfExporter.izvoziUradniZapisnikPDF().
class ZapisnikDiscipline {
  String disciplinaId;
  String? clientUuid;
  int tocke;
  double cas;
  double? stoparica1;
  double? stoparica2;
  Map<String, dynamic> meritve;
  List<Map<String, dynamic>> kazenskeTocke;
  int skupajPlus;
  int skupajMinus;
  bool izgubaObracanjaLetve;
  bool pritozba;
  String opomba;
  String podpisTekmovalcaBase64;
  String podpisSodnikaBase64;
  String sodnikIme;
  String sodnikPriimek;
  String sodnikEnota;
  String sodnikVloga;
  DateTime casZakljucka;

  ZapisnikDiscipline({
    required this.disciplinaId,
    this.clientUuid,
    required this.tocke,
    required this.cas,
    this.stoparica1,
    this.stoparica2,
    Map<String, dynamic>? meritve,
    List<Map<String, dynamic>>? kazenskeTocke,
    this.skupajPlus = 0,
    this.skupajMinus = 0,
    this.izgubaObracanjaLetve = false,
    this.pritozba = false,
    this.opomba = '',
    this.podpisTekmovalcaBase64 = '',
    this.podpisSodnikaBase64 = '',
    this.sodnikIme = '',
    this.sodnikPriimek = '',
    this.sodnikEnota = '',
    this.sodnikVloga = '',
    DateTime? casZakljucka,
  })  : meritve = meritve ?? {},
        kazenskeTocke = kazenskeTocke ?? [],
        casZakljucka = casZakljucka ?? DateTime.now();

  String get polnoImeSodnika => '$sodnikIme $sodnikPriimek'.trim();

  // Serializacija elektronskega zapisnika discipline za lokalno shrambo in API odgovor.
  Map<String, dynamic> toJson() => {
        'disciplinaId': disciplinaId,
        if (clientUuid != null && clientUuid!.isNotEmpty) 'client_uuid': clientUuid,
        'tocke': tocke,
        'cas': cas,
        'casSredinaPodrobnosti': {
          if (stoparica1 != null) 'stoparica1': stoparica1,
          if (stoparica2 != null) 'stoparica2': stoparica2,
        },
        'meritve': meritve,
        'kazenskeTocke': kazenskeTocke,
        'skupajPlus': skupajPlus,
        'skupajMinus': skupajMinus,
        'izgubaObracanjaLetve': izgubaObracanjaLetve,
        'pritozba': pritozba,
        'opomba': opomba,
        'podpisTekmovalcaBase64': podpisTekmovalcaBase64,
        'podpisSodnikaBase64': podpisSodnikaBase64,
        'sodnik': {
          'ime': sodnikIme,
          'priimek': sodnikPriimek,
          'enota': sodnikEnota,
          'vloga': sodnikVloga,
        },
        'casZakljucka': casZakljucka.toIso8601String(),
      };

  // Razčleni JSON zapisnika z dvojno združljivostjo ključev med:
  // 1) Notranjim zapisom SK-Evidenca (ZapisnikDiscipline.toJson)
  // 2) Mobilno aplikacijo ZGS-Sodnik (PovezavaProvider.shraniInPosljiZapisnik -> POST /api/rezultat):
  //    - točke/čas: 'tocke'|'skupajTock', 'cas'|'koncniCas'
  //    - štoparici: 'casSredinaPodrobnosti.stoparica1/2' ali vrhnja 'cas1'/'cas2'
  //    - seštevki: 'skupajPlus'|'skPlus', 'skupajMinus'|'skMinus'
  //    - meritve: Map (SK-Evidenca) ali List<MeritevPostavka> (ZGS-Sodnik)
  //    - kazni: 'kazenskeTocke' (List) in/ali 'varnostneKazni' (Map iz VarnostneKazniModel.toJson)
  //    - opomba/pritožba: 'opomba' ali 'razlogPritozbe'
  //    - čas zaključka: 'casZakljucka' ali 'casovniZig'
  factory ZapisnikDiscipline.fromJson(Map<String, dynamic> j) {
    final podrobnosti = j['casSredinaPodrobnosti'] is Map
        ? Map<String, dynamic>.from(j['casSredinaPodrobnosti'] as Map)
        : <String, dynamic>{};
    final sodnikMap = j['sodnik'] is Map
        ? Map<String, dynamic>.from(j['sodnik'] as Map)
        : <String, dynamic>{};

    // Pretvorba meritev iz Map ali seznama MeritevPostavka iz ZGS-Sodnik
    final meritveMap = <String, dynamic>{};
    if (j['meritve'] is Map) {
      meritveMap.addAll(Map<String, dynamic>.from(j['meritve'] as Map));
    } else if (j['meritve'] is List) {
      for (final item in (j['meritve'] as List)) {
        if (item is Map) {
          final st = (item['zaporednaSt'] ?? '').toString().trim();
          final naziv = (item['naziv'] ?? '').toString().trim();
          final opis = (item['rezultatOpis'] ?? '').toString().trim();
          final tPlus = item['tockePlus'];
          final tMinus = item['tockeMinus'];
          final kljuc = '$st $naziv'.trim();
          if (kljuc.isNotEmpty) {
            String vrednost = opis;
            if (tPlus is num) {
              vrednost = '$vrednost (+${tPlus.toInt()} t)'.trim();
            } else if (tMinus is num && tMinus > 0) {
              vrednost = '$vrednost (-${tMinus.toInt()} t)'.trim();
            }
            meritveMap[kljuc] = vrednost.isEmpty ? '-' : vrednost;
          }
        }
      }
    }
    if (j['ostanekOdstopanjeMm'] is num) {
      meritveMap['ostanekOdstopanjeMm'] = (j['ostanekOdstopanjeMm'] as num).toDouble();
    }

    // Združitev eksplicitnih kazenskih točk in polja varnostneKazni iz ZGS-Sodnik
    final kazni = <Map<String, dynamic>>[];
    if (j['kazenskeTocke'] is List) {
      for (final item in (j['kazenskeTocke'] as List)) {
        if (item is Map) {
          kazni.add(Map<String, dynamic>.from(item));
        } else {
          kazni.add({'opis': item.toString()});
        }
      }
    }
    if (j['varnostneKazni'] is Map) {
      final vk = Map<String, dynamic>.from(j['varnostneKazni'] as Map);
      vk.forEach((key, val) {
        if (key == 'osebnaPrvaPomoc') {
          if (val == false) {
            kazni.add({'vrsta': key, 'opis': 'Manjka osebna prva pomoč'});
          }
        } else if (val == true || (val is num && val > 0)) {
          kazni.add({'vrsta': key, 'vrednost': val});
        }
      });
    }

    final rawOpomba = (j['opomba'] ?? '').toString().trim();
    final rawPritozba = (j['razlogPritozbe'] ?? '').toString().trim();
    final opomba = rawOpomba.isNotEmpty ? rawOpomba : rawPritozba;

    final rawCas = j['casZakljucka'] ?? j['casovniZig'];

    return ZapisnikDiscipline(
      disciplinaId: normalizirajDisciplinaId((j['disciplinaId'] ?? '').toString()),
      clientUuid: (j['client_uuid'] ?? j['clientUuid'])?.toString(),
      tocke: ((j['tocke'] ?? j['skupajTock']) as num?)?.toInt() ?? 0,
      cas: ((j['cas'] ?? j['koncniCas']) as num?)?.toDouble() ?? 0.0,
      stoparica1: ((podrobnosti['stoparica1'] ?? j['cas1']) as num?)?.toDouble(),
      stoparica2: ((podrobnosti['stoparica2'] ?? j['cas2']) as num?)?.toDouble(),
      meritve: meritveMap,
      kazenskeTocke: kazni,
      skupajPlus: ((j['skupajPlus'] ?? j['skPlus']) as num?)?.toInt() ?? 0,
      skupajMinus: ((j['skupajMinus'] ?? j['skMinus']) as num?)?.toInt() ?? 0,
      izgubaObracanjaLetve: j['izgubaObracanjaLetve'] == true,
      pritozba: j['pritozba'] == true,
      opomba: opomba,
      podpisTekmovalcaBase64: (j['podpisTekmovalcaBase64'] ?? '').toString(),
      podpisSodnikaBase64: (j['podpisSodnikaBase64'] ?? '').toString(),
      sodnikIme: (sodnikMap['ime'] ?? j['sodnikIme'] ?? '').toString(),
      sodnikPriimek: (sodnikMap['priimek'] ?? j['sodnikPriimek'] ?? '').toString(),
      sodnikEnota: (sodnikMap['enota'] ?? j['sodnikEnota'] ?? '').toString(),
      sodnikVloga: (sodnikMap['vloga'] ?? j['sodnikVloga'] ?? '').toString(),
      casZakljucka: rawCas != null
          ? (DateTime.tryParse(rawCas.toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

//**************
// Model Tekmovalec hrani osebne podatke, identiteto, digitalno izjavo, *
// tehnični pregled žage, točke/čase disciplin in elektronske zapisnike *
//**************
// Osrednji domenski model tekmovalca:
// - Ureja se v CompetitorRegistrationDialog ter v ZavihekVnos.
// - Pošilja se v ZGS-Sodnik prek toApiJson() in prejema rezultate v zapisniki
//   prek TekmovanjeProvider.obdelajPrejetiZapisnik().
// - Izguba obračanja letve (izgubljenoObracanjeLetve) ponastavi obrLetve = 0 po
//   Pravilniku ZGS ob izpadu matice/verige/pokrova v Komb. ali Prec. rezu.
class Tekmovalec {
  String id;
  int startnaSt;
  String ime;
  String priimek;
  String ekipa;
  KategorijaTekmovalca kategorija;
  DateTime? datumRojstva;
  String email;
  String iceTelefon;

  // Preverjanje identitete
  VrstaDokumenta vrstaDokumenta;
  String stevilkaDokumenta;
  bool identitetaPreverjena;
  String imePopisovalca;
  DateTime? casPreverjanjaIdentitete;

  // Mladoletni tekmovalci in zakoniti zastopnik
  bool soglasjeZastopnika;
  String imeZastopnika;
  String podpisZastopnikaBase64;

  // Digitalna izjava o lastni odgovornosti
  bool izjavaPodpisana;
  String podpisIzjaveBase64;
  DateTime? casPodpisaIzjave;
  bool blokiranNastop;

  // Tehnični pregled motorne žage
  TehnicniPregledZage tehnicniPregled;

  // Točke in časi po posameznih disciplinah
  int obrLetve, kombRez, precRez, zasek, klescenje, balon;
  double casObrLetve, casKombRez, casPrecRez, casZasek, casKlescenje, casBalon;
  double? ocenaTezeHlodaKg;

  // Zaznavanje izgube obračanja letve po Pravilniku
  bool izgubljenoObracanjeLetve;
  String razlogIzgubeObrLetve;

  // Prejeti sodniški zapisniki po kanoničnih ID-jih disciplin
  Map<String, ZapisnikDiscipline> zapisniki;

  Tekmovalec({
    required this.id,
    this.startnaSt = 0,
    required this.ime,
    required this.priimek,
    required this.ekipa,
    this.kategorija = KategorijaTekmovalca.domaciClan,
    this.datumRojstva,
    this.email = '',
    this.iceTelefon = '',
    this.vrstaDokumenta = VrstaDokumenta.osebnaIzkaznica,
    this.stevilkaDokumenta = '',
    this.identitetaPreverjena = false,
    this.imePopisovalca = '',
    this.casPreverjanjaIdentitete,
    this.soglasjeZastopnika = false,
    this.imeZastopnika = '',
    this.podpisZastopnikaBase64 = '',
    this.izjavaPodpisana = false,
    this.podpisIzjaveBase64 = '',
    this.casPodpisaIzjave,
    this.blokiranNastop = false,
    TehnicniPregledZage? tehnicniPregled,
    this.obrLetve = 0,
    this.kombRez = 0,
    this.precRez = 0,
    this.zasek = 0,
    this.klescenje = 0,
    this.balon = 0,
    this.casObrLetve = 0.0,
    this.casKombRez = 0.0,
    this.casPrecRez = 0.0,
    this.casZasek = 0.0,
    this.casKlescenje = 0.0,
    this.casBalon = 0.0,
    this.ocenaTezeHlodaKg,
    this.izgubljenoObracanjeLetve = false,
    this.razlogIzgubeObrLetve = '',
    Map<String, ZapisnikDiscipline>? zapisniki,
  })  : tehnicniPregled = tehnicniPregled ?? TehnicniPregledZage(),
        zapisniki = zapisniki ?? {};

  int get skupinaZage => tehnicniPregled.skupinaZage;
  int get steviloMatic => tehnicniPregled.steviloMatic;
  bool get imaPrvoPomoc => tehnicniPregled.imaPrvoPomoc;
  bool get tehnicnoBrezhiben => tehnicniPregled.tehnicnoBrezhiben;

  static bool jeMladoleten(DateTime? datumRojstva, KategorijaTekmovalca kategorija, DateTime datumTekme) {
    if (datumRojstva == null) return kategorija == KategorijaTekmovalca.mladi;
    int leta = datumTekme.year - datumRojstva.year;
    if (datumTekme.month < datumRojstva.month ||
        (datumTekme.month == datumRojstva.month && datumTekme.day < datumRojstva.day)) {
      leta--;
    }
    return leta < 18;
  }

  // Preveri, ali je tekmovalec na dan tekme mladoleten (< 18 let)
  bool jeMladoletenNaDatum(DateTime datumTekme) =>
      jeMladoleten(datumRojstva, kategorija, datumTekme);

  // Izračun skupnega seštevka točk vseh 6 glavnih disciplin
  int get skupajTocke => obrLetve + kombRez + precRez + zasek + klescenje + balon;

  // Izračun skupnega seštevka časa vseh 6 glavnih disciplin
  double get skupajCas => casObrLetve + casKombRez + casPrecRez + casZasek + casKlescenje + casBalon;

  // Vrne točke za izbrani kanonični ID discipline
  int tockeZaDisciplino(String id) {
    switch (normalizirajDisciplinaId(id)) {
      case 'obr_letve':
        return obrLetve;
      case 'komb_rez':
        return kombRez;
      case 'prec_rez':
        return precRez;
      case 'zasek':
        return zasek;
      case 'klescenje':
        return klescenje;
      case 'balon':
        return balon;
      default:
        return skupajTocke;
    }
  }

  // Vrne čas za izbrani kanonični ID discipline
  double casZaDisciplino(String id) {
    switch (normalizirajDisciplinaId(id)) {
      case 'obr_letve':
        return casObrLetve;
      case 'komb_rez':
        return casKombRez;
      case 'prec_rez':
        return casPrecRez;
      case 'zasek':
        return casZasek;
      case 'klescenje':
        return casKlescenje;
      case 'balon':
        return casBalon;
      default:
        return skupajCas;
    }
  }

  // Pretvorba za API odgovor aplikaciji ZGS-Sodnik (GET /api/tekmovalci in
  // POST /api/sodnik/prijava v LocalServerManager).
  // KROS-APLIKACIJSKA POGODBA: Bere ga ZGS-Sodnik TekmovalecModel.fromJson().
  // Pomembno: 'blokiranNastop' združi ročno blokado tekmovalca z avtomatsko
  // pravilniško blokado, če je konfig.blokirajBrezIzjaveAliPrvePomoci == true
  // in manjka podpisana izjava ali osebna prva pomoč.
  Map<String, dynamic> toApiJson(KonfiguracijaTekmovanja konfig) => {
        'id': id,
        'startnaSt': startnaSt,
        'ime': ime,
        'priimek': priimek,
        'ekipa': ekipa,
        'kategorija': kategorijaNaziv(kategorija),
        'jeGost': jeTekmovalecGost(this, konfig),
        'skupinaZage': tehnicniPregled.skupinaZage,
        'steviloMatic': tehnicniPregled.steviloMatic,
        'imaPrvoPomoc': tehnicniPregled.imaPrvoPomoc,
        'tehnicnoBrezhiben': tehnicniPregled.tehnicnoBrezhiben,
        'izjavaPodpisana': izjavaPodpisana,
        'blokiranNastop': blokiranNastop ||
            (konfig.blokirajBrezIzjaveAliPrvePomoci && (!izjavaPodpisana || !tehnicniPregled.imaPrvoPomoc)),
        'obrLetve': obrLetve,
        'kombRez': kombRez,
        'precRez': precRez,
        'zasek': zasek,
        'klescenje': klescenje,
        'balon': balon,
        'casObrLetve': casObrLetve,
        'casKombRez': casKombRez,
        'casPrecRez': casPrecRez,
        'casZasek': casZasek,
        'casKlescenje': casKlescenje,
        'casBalon': casBalon,
        'ocenaTezeHlodaKg': ocenaTezeHlodaKg,
        'skupajTocke': skupajTocke,
        'skupajCas': skupajCas,
        'izgubljenoObracanjeLetve': izgubljenoObracanjeLetve,
        'razlogIzgubeObrLetve': razlogIzgubeObrLetve,
        'zapisniki': zapisniki.map((k, v) => MapEntry(k, v.toJson())),
      };

  // Polna pretvorba v JSON za lokalno bazo SharedPreferences in živo sinhronizacijo
  // (sk_evidenca_live_sync.json). Ohranja oba ključa 'izjavaPodpisana' in 'izjava'
  // ter podvojena polja žage za združljivost za nazaj s starejšimi zapisi.
  Map<String, dynamic> toJson() => {
        'id': id,
        'startnaSt': startnaSt,
        'ime': ime,
        'priimek': priimek,
        'ekipa': ekipa,
        'kategorija': kategorija.name,
        'datumRojstva': datumRojstva?.toIso8601String(),
        'email': email,
        'iceTelefon': iceTelefon,
        'vrstaDokumenta': vrstaDokumenta.name,
        'stevilkaDokumenta': stevilkaDokumenta,
        'identitetaPreverjena': identitetaPreverjena,
        'imePopisovalca': imePopisovalca,
        'casPreverjanjaIdentitete': casPreverjanjaIdentitete?.toIso8601String(),
        'soglasjeZastopnika': soglasjeZastopnika,
        'imeZastopnika': imeZastopnika,
        'podpisZastopnikaBase64': podpisZastopnikaBase64,
        'izjavaPodpisana': izjavaPodpisana,
        'izjava': izjavaPodpisana,
        'podpisIzjaveBase64': podpisIzjaveBase64,
        'casPodpisaIzjave': casPodpisaIzjave?.toIso8601String(),
        'blokiranNastop': blokiranNastop,
        'skupinaZage': tehnicniPregled.skupinaZage,
        'steviloMatic': tehnicniPregled.steviloMatic,
        'imaPrvoPomoc': tehnicniPregled.imaPrvoPomoc,
        'tehnicniPregled': tehnicniPregled.toJson(),
        'obrLetve': obrLetve,
        'kombRez': kombRez,
        'precRez': precRez,
        'zasek': zasek,
        'klescenje': klescenje,
        'balon': balon,
        'casObrLetve': casObrLetve,
        'casKombRez': casKombRez,
        'casPrecRez': casPrecRez,
        'casZasek': casZasek,
        'casKlescenje': casKlescenje,
        'casBalon': casBalon,
        'ocenaTezeHlodaKg': ocenaTezeHlodaKg,
        'skupajTocke': skupajTocke,
        'skupajCas': skupajCas,
        'izgubljenoObracanjeLetve': izgubljenoObracanjeLetve,
        'razlogIzgubeObrLetve': razlogIzgubeObrLetve,
        'zapisniki': zapisniki.map((k, v) => MapEntry(k, v.toJson())),
      };

  // Branje podatkov tekmovalca iz JSON zapisa (z združljivostjo za nazaj)
  factory Tekmovalec.fromJson(Map<String, dynamic> json) {
    final zapMap = <String, ZapisnikDiscipline>{};
    if (json['zapisniki'] is Map) {
      (json['zapisniki'] as Map).forEach((k, v) {
        if (v is Map<String, dynamic>) {
          zapMap[normalizirajDisciplinaId(k.toString())] = ZapisnikDiscipline.fromJson(v);
        } else if (v is Map) {
          zapMap[normalizirajDisciplinaId(k.toString())] =
              ZapisnikDiscipline.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }

    final teh = json['tehnicniPregled'] is Map
        ? TehnicniPregledZage.fromJson(Map<String, dynamic>.from(json['tehnicniPregled'] as Map))
        : TehnicniPregledZage.legacyDefault();

    return Tekmovalec(
      id: (json['id'] ?? '').toString(),
      startnaSt: (json['startnaSt'] as num?)?.toInt() ?? 0,
      ime: (json['ime'] ?? '').toString(),
      priimek: (json['priimek'] ?? '').toString(),
      ekipa: (json['ekipa'] ?? '').toString(),
      kategorija: kategorijaIzNiza(json['kategorija']?.toString()),
      datumRojstva: json['datumRojstva'] != null ? DateTime.tryParse(json['datumRojstva'].toString()) : null,
      email: (json['email'] ?? '').toString(),
      iceTelefon: (json['iceTelefon'] ?? '').toString(),
      vrstaDokumenta: vrstaDokumentaIzNiza(json['vrstaDokumenta']?.toString()),
      stevilkaDokumenta: (json['stevilkaDokumenta'] ?? '').toString(),
      identitetaPreverjena: json['identitetaPreverjena'] == true,
      imePopisovalca: (json['imePopisovalca'] ?? '').toString(),
      casPreverjanjaIdentitete: json['casPreverjanjaIdentitete'] != null
          ? DateTime.tryParse(json['casPreverjanjaIdentitete'].toString())
          : null,
      soglasjeZastopnika: json['soglasjeZastopnika'] == true,
      imeZastopnika: (json['imeZastopnika'] ?? '').toString(),
      podpisZastopnikaBase64: (json['podpisZastopnikaBase64'] ?? '').toString(),
      izjavaPodpisana: json['izjavaPodpisana'] ?? json['izjava'] ?? true,
      podpisIzjaveBase64: (json['podpisIzjaveBase64'] ?? '').toString(),
      casPodpisaIzjave: json['casPodpisaIzjave'] != null
          ? DateTime.tryParse(json['casPodpisaIzjave'].toString())
          : null,
      blokiranNastop: json['blokiranNastop'] == true,
      tehnicniPregled: teh,
      obrLetve: (json['obrLetve'] as num?)?.toInt() ?? 0,
      kombRez: (json['kombRez'] as num?)?.toInt() ?? 0,
      precRez: (json['precRez'] as num?)?.toInt() ?? 0,
      zasek: (json['zasek'] as num?)?.toInt() ?? 0,
      klescenje: (json['klescenje'] as num?)?.toInt() ?? 0,
      balon: (json['balon'] as num?)?.toInt() ?? 0,
      casObrLetve: (json['casObrLetve'] as num?)?.toDouble() ?? 0.0,
      casKombRez: (json['casKombRez'] as num?)?.toDouble() ?? 0.0,
      casPrecRez: (json['casPrecRez'] as num?)?.toDouble() ?? 0.0,
      casZasek: (json['casZasek'] as num?)?.toDouble() ?? 0.0,
      casKlescenje: (json['casKlescenje'] as num?)?.toDouble() ?? 0.0,
      casBalon: (json['casBalon'] as num?)?.toDouble() ?? 0.0,
      ocenaTezeHlodaKg: (json['ocenaTezeHlodaKg'] as num?)?.toDouble(),
      izgubljenoObracanjeLetve: json['izgubljenoObracanjeLetve'] == true,
      razlogIzgubeObrLetve: (json['razlogIzgubeObrLetve'] ?? '').toString(),
      zapisniki: zapMap,
    );
  }
}

//**************
// Podatek o zadnjem prejetem rezultatu za prikaz obvestil *
// v živo na Live TV zaslonu in v brskalniku *
//**************
// Ustvari ga TekmovanjeProvider.obdelajPrejetiZapisnik ob uspešnem POST /api/rezultat.
// Pošilja se v /api/public_rezultati ('zadnjiRezultat') za HTML projektor (/live)
// ter v sk_evidenca_live_sync.json ('zadnjiLiveRezultat' in 'zadnjiRezultatiFeed')
// za toast pasico v LiveTvPogled in LiveTvWindowApp.
class ZadnjiLiveRezultat {
  final String dogodekId;
  final String tekmovalecId;
  final int startnaSt;
  final String tekmovalecIme;
  final String ekipa;
  final String disciplinaId;
  final String disciplinaNaziv;
  final int tocke;
  final double cas;
  final String sodnikIme;
  final bool opozoriloIzgubaLetve;
  final DateTime prejetoOb;

  ZadnjiLiveRezultat({
    required this.dogodekId,
    required this.tekmovalecId,
    required this.startnaSt,
    required this.tekmovalecIme,
    required this.ekipa,
    required this.disciplinaId,
    required this.disciplinaNaziv,
    required this.tocke,
    required this.cas,
    required this.sodnikIme,
    this.opozoriloIzgubaLetve = false,
    required this.prejetoOb,
  });

  // Serializacija obvestila o zadnjem rezultatu za /api/public_rezultati in live_sync JSON.
  Map<String, dynamic> toJson() => {
        'dogodekId': dogodekId,
        'tekmovalecId': tekmovalecId,
        'startnaSt': startnaSt,
        'tekmovalecIme': tekmovalecIme,
        'ekipa': ekipa,
        'disciplinaId': disciplinaId,
        'disciplinaNaziv': disciplinaNaziv,
        'tocke': tocke,
        'cas': cas,
        'sodnikIme': sodnikIme,
        'opozoriloIzgubaLetve': opozoriloIzgubaLetve,
        'prejetoOb': prejetoOb.toIso8601String(),
      };

  factory ZadnjiLiveRezultat.fromJson(Map<String, dynamic> j) => ZadnjiLiveRezultat(
        dogodekId: (j['dogodekId'] ?? '').toString(),
        tekmovalecId: (j['tekmovalecId'] ?? '').toString(),
        startnaSt: (j['startnaSt'] as num?)?.toInt() ?? 0,
        tekmovalecIme: (j['tekmovalecIme'] ?? '').toString(),
        ekipa: (j['ekipa'] ?? '').toString(),
        disciplinaId: (j['disciplinaId'] ?? '').toString(),
        disciplinaNaziv: (j['disciplinaNaziv'] ?? '').toString(),
        tocke: (j['tocke'] as num?)?.toInt() ?? 0,
        cas: (j['cas'] as num?)?.toDouble() ?? 0.0,
        sodnikIme: (j['sodnikIme'] ?? '').toString(),
        opozoriloIzgubaLetve: j['opozoriloIzgubaLetve'] == true,
        prejetoOb: j['prejetoOb'] != null
            ? (DateTime.tryParse(j['prejetoOb'].toString()) ?? DateTime.now())
            : DateTime.now(),
      );
}

// Model za zapis dnevnika prejetih rezultatov, opozoril (npr. izguba obračanja letve)
// in napak strežnika. Uporablja se v LocalServerManager.dnevnik (v pomnilniku, do 100
// vnosov za ZavihekServer) ter trajno v Tekmovanje.dnevnikSpremembe.
class DnevnikVnosa {
  final DateTime cas;
  final String sporocilo;
  final bool isError;
  final bool isWarning;

  DnevnikVnosa({
    required this.cas,
    required this.sporocilo,
    this.isError = false,
    this.isWarning = false,
  });

  // Serializacija vnosa dnevnika v JSON znotraj Tekmovanje.dnevnikSpremembe.
  Map<String, dynamic> toJson() => {
        'cas': cas.toIso8601String(),
        'sporocilo': sporocilo,
        'isError': isError,
        'isWarning': isWarning,
      };

  factory DnevnikVnosa.fromJson(Map<String, dynamic> j) => DnevnikVnosa(
        cas: j['cas'] != null ? (DateTime.tryParse(j['cas'].toString()) ?? DateTime.now()) : DateTime.now(),
        sporocilo: (j['sporocilo'] ?? '').toString(),
        isError: j['isError'] == true,
        isWarning: j['isWarning'] == true,
      );
}

// Opis razvrščenega omrežnega vmesnika za izbiro Hotspot / LAN naslova v
// LocalServerManager.rankNetworkInterfaces() in prikaz v ZavihekServer.
class NetworkInterfaceInfo {
  final String ip;
  final String interfaceName;
  final bool isPreferredHotspot;
  final bool isVirtual;
  final int priorityScore;

  const NetworkInterfaceInfo({
    required this.ip,
    required this.interfaceName,
    required this.isPreferredHotspot,
    required this.isVirtual,
    required this.priorityScore,
  });

  String get oznakaTipa {
    if (ip.startsWith('192.168.137.') || ip.startsWith('10.42.')) {
      return 'Hotspot';
    }
    if (isVirtual) return 'Navidezen';
    if (isPreferredHotspot) return 'Wi-Fi / LAN';
    return 'Omrežje';
  }

  String get displayLabel => '$ip ($interfaceName)';
}

// Model za sledenje povezanim mobilnim napravam (telefonom ZGS-Sodnik) v
// LocalServerManager.povezaneNaprave; posodablja ga registrirajNapravo() ob vsakem
// avtoriziranem HTTP klicu ter prikazuje ZavihekServer in CustomWindowTitleBar.
class PovezanaNaprava {
  final String ip;
  String sodnikId;
  String imeSodnika;
  String enota;
  DateTime zadnjaAktivnost;

  PovezanaNaprava({
    required this.ip,
    this.sodnikId = '',
    required this.imeSodnika,
    this.enota = '',
    required this.zadnjaAktivnost,
  });
}

//**************************************************************************
// Zapisnik spletne forme Prva pomoč (/prva-pomoc), shranjen v SQLite WAL *
// z zaščito client_uuid idempotence ter vektorskima/PNG podpisoma.        *
//**************************************************************************
class PrvaPomocZapisnik {
  String id;
  String? clientUuid;
  String tekmovalecId;
  int startnaSt;
  String tekmovalecIme;
  bool imaOsebnoPrvoPomoc;
  bool opravil;
  int tocke;
  String opomba;
  String ocenjevalecIme;
  String ocenjevalecEnota;
  String podpisTekmovalca;
  String podpisOcenjevalca;
  DateTime casVpisa;

  PrvaPomocZapisnik({
    required this.id,
    this.clientUuid,
    required this.tekmovalecId,
    this.startnaSt = 0,
    this.tekmovalecIme = '',
    this.imaOsebnoPrvoPomoc = true,
    this.opravil = true,
    this.tocke = 0,
    this.opomba = '',
    this.ocenjevalecIme = '',
    this.ocenjevalecEnota = '',
    this.podpisTekmovalca = '',
    this.podpisOcenjevalca = '',
    DateTime? casVpisa,
  }) : casVpisa = casVpisa ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        if (clientUuid != null && clientUuid!.isNotEmpty) 'client_uuid': clientUuid,
        'tekmovalecId': tekmovalecId,
        'startnaSt': startnaSt,
        'tekmovalecIme': tekmovalecIme,
        'imaOsebnoPrvoPomoc': imaOsebnoPrvoPomoc,
        'opravil': opravil,
        'tocke': tocke,
        'opomba': opomba,
        'ocenjevalecIme': ocenjevalecIme,
        'ocenjevalecEnota': ocenjevalecEnota,
        'podpisTekmovalca': podpisTekmovalca,
        'podpisOcenjevalca': podpisOcenjevalca,
        'casVpisa': casVpisa.toIso8601String(),
      };

  factory PrvaPomocZapisnik.fromJson(Map<String, dynamic> j) => PrvaPomocZapisnik(
        id: (j['id'] ?? '').toString(),
        clientUuid: (j['client_uuid'] ?? j['clientUuid'])?.toString(),
        tekmovalecId: (j['tekmovalecId'] ?? j['tekmovalec_id'] ?? '').toString(),
        startnaSt: (j['startnaSt'] as num?)?.toInt() ?? 0,
        tekmovalecIme: (j['tekmovalecIme'] ?? '').toString(),
        imaOsebnoPrvoPomoc: j['imaOsebnoPrvoPomoc'] != false,
        opravil: j['opravil'] != false,
        tocke: (j['tocke'] as num?)?.toInt() ?? 0,
        opomba: (j['opomba'] ?? '').toString(),
        ocenjevalecIme: (j['ocenjevalecIme'] ?? '').toString(),
        ocenjevalecEnota: (j['ocenjevalecEnota'] ?? '').toString(),
        podpisTekmovalca: (j['podpisTekmovalca'] ?? '').toString(),
        podpisOcenjevalca: (j['podpisOcenjevalca'] ?? '').toString(),
        casVpisa: DateTime.tryParse((j['casVpisa'] ?? '').toString()) ?? DateTime.now(),
      );
}

//**************
// Model Tekmovanje združuje datum, konfiguracijo pravilnika, *
// sodnike ZGS, delavce/redarje, tekmovalce in dnevnik sprememb *
//**************
// Korenski agregat posameznega tekmovanja v TekmovanjeProvider.zgodovina in
// aktivnoTekmovanje. Perzistira se v SQLite WAL ('tekmovanja')
// ter sinhronizira z --live-tv oknom prek sk_evidenca_live_sync.json.
class Tekmovanje {
  String id;
  DateTime datum;
  KonfiguracijaTekmovanja konfiguracija;
  List<SodnikZGS> sodnikiZgs;
  List<Oseba> delavci;
  List<Tekmovalec> tekmovalci;
  List<DnevnikVnosa> dnevnikSpremembe;
  List<PrvaPomocZapisnik> prvaPomocZapisniki;
  bool isArchived;

  Tekmovanje({
    required this.id,
    required this.datum,
    KonfiguracijaTekmovanja? konfiguracija,
    List<SodnikZGS>? sodnikiZgs,
    List<Oseba>? delavci,
    List<Tekmovalec>? tekmovalci,
    List<DnevnikVnosa>? dnevnikSpremembe,
    List<PrvaPomocZapisnik>? prvaPomocZapisniki,
    this.isArchived = false,
  })  : konfiguracija = konfiguracija ?? KonfiguracijaTekmovanja.lokalno(),
        sodnikiZgs = sodnikiZgs ?? [],
        delavci = delavci ?? [],
        tekmovalci = tekmovalci ?? [],
        dnevnikSpremembe = dnevnikSpremembe ?? [],
        prvaPomocZapisniki = prvaPomocZapisniki ?? [];

  // Serializacija celotnega tekmovanja v JSON za SQLite WAL in live_sync datoteko.
  Map<String, dynamic> toJson() => {
        'id': id,
        'datum': datum.toIso8601String(),
        'konfiguracija': konfiguracija.toJson(),
        'sodnikiZgs': sodnikiZgs.map((e) => e.toJson()).toList(),
        'delavci': delavci.map((e) => e.toJson()).toList(),
        'tekmovalci': tekmovalci.map((t) => t.toJson()).toList(),
        'dnevnikSpremembe': dnevnikSpremembe.map((d) => d.toJson()).toList(),
        'prvaPomocZapisniki': prvaPomocZapisniki.map((p) => p.toJson()).toList(),
        'isArchived': isArchived,
      };

  factory Tekmovanje.fromJson(Map<String, dynamic> json) {
    final zgsList = <SodnikZGS>[];
    if (json['sodnikiZgs'] is List) {
      for (final item in (json['sodnikiZgs'] as List)) {
        if (item is Map) {
          zgsList.add(SodnikZGS.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    } else if (json['sodniki'] is List) {
      for (final item in (json['sodniki'] as List)) {
        if (item is Map) {
          zgsList.add(SodnikZGS.izStareOsebe(Oseba.fromJson(Map<String, dynamic>.from(item))));
        }
      }
    }

    return Tekmovanje(
      id: (json['id'] ?? '').toString(),
      datum: DateTime.tryParse((json['datum'] ?? '').toString()) ?? DateTime.now(),
      konfiguracija: KonfiguracijaTekmovanja.fromJson(
        json['konfiguracija'] is Map ? Map<String, dynamic>.from(json['konfiguracija'] as Map) : null,
      ),
      sodnikiZgs: zgsList,
      delavci: (json['delavci'] as List?)
              ?.whereType<Map>()
              .map((e) => Oseba.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
      tekmovalci: (json['tekmovalci'] as List?)
              ?.whereType<Map>()
              .map((t) => Tekmovalec.fromJson(Map<String, dynamic>.from(t)))
              .toList() ??
          [],
      dnevnikSpremembe: (json['dnevnikSpremembe'] as List?)
              ?.whereType<Map>()
              .map((d) => DnevnikVnosa.fromJson(Map<String, dynamic>.from(d)))
              .toList() ??
          [],
      prvaPomocZapisniki: (json['prvaPomocZapisniki'] as List?)
              ?.whereType<Map>()
              .map((p) => PrvaPomocZapisnik.fromJson(Map<String, dynamic>.from(p)))
              .toList() ??
          [],
      isArchived: json['isArchived'] == true,
    );
  }
}
