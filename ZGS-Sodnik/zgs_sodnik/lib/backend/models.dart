// ============================================================================
// FILE: zgs_sodnik/lib/backend/models.dart
// ROLE: Core domain data models, JSON serialization, discipline registry,
//       Preglednica 1 safety penalty rules, and digital scoring sheet models
//       for the ZGS-Sodnik mobile judge app.
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - backend/povezava_backend.dart (PovezavaProvider)
//   - backend/pdf_izvoz_backend.dart (PdfIzvozBackend)
//   - All 6 discipline backends (obracanje_letve_backend.dart,
//     kombiniran_rez_backend.dart, precizni_rez_backend.dart,
//     zasek_backend.dart, klescenje_backend.dart, balon_backend.dart)
//   - Frontend screens & widgets (domov_frontend.dart, povezava_frontend.dart,
//     podpis_dialog_frontend.dart, pdf_porocila_frontend.dart,
//     varnostne_kazni_widget.dart, stoparica_widget.dart, discipline screens).
// OUTBOUND CONNECTIONS: Flutter material icons (Icons) for DisciplinaInfo.
// CROSS-APP LINKS:
//   - SodnikProfil.toJson() -> SK-Evidenca POST /api/sodnik/prijava &
//     POST /api/rezultat ('sodnik' sub-object).
//   - KonfiguracijaPravil.fromJson() <- SK-Evidenca GET /api/konfiguracija &
//     POST /api/sodnik/prijava ('konfiguracija').
//   - TekmovalecModel.fromJson() <- SK-Evidenca GET /api/tekmovalci
//     (Tekmovalec.toApiJson) & POST /api/sodnik/prijava ('tekmovalci').
//   - DisciplinaInfo.vseDiscipline IDs ('obr_letve', 'komb_rez', 'prec_rez',
//     'zasek', 'klescenje', 'balon') match SK-Evidenca kDisciplineIds in
//     lib/backend/pravilnik_presets.dart.
//   - MeritveniZapisnik fields map to PovezavaProvider.shraniInPosljiZapisnik
//     -> SK-Evidenca POST /api/rezultat -> TekmovanjeProvider.obdelajPrejetiZapisnik
//     & ZapisnikDiscipline.fromJson.
// ============================================================================

import 'package:flutter/material.dart';

// Safely parses a Slovenian-formatted numeric string (converting comma ',' to
// decimal point '.') into a double, returning [privzeto] on empty/invalid input.
// Used throughout field input controllers and JSON string coercion (_asDouble).
double parseDoubleSl(String besedilo, [double privzeto = 0.0]) {
  final ocisceno = besedilo.trim().replaceAll(',', '.');
  if (ocisceno.isEmpty) return privzeto;
  return double.tryParse(ocisceno) ?? privzeto;
}

// Safely coerces dynamic JSON values (int, num, String) to int.
int _asInt(dynamic v, [int privzeto = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? privzeto;
  return privzeto;
}

// Safely coerces dynamic JSON values (double, num, Slovenian String) to double.
double _asDouble(dynamic v, [double privzeto = 0.0]) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  if (v is String) return parseDoubleSl(v, privzeto);
  return privzeto;
}

// Profile of the logged-in judge, stored in SharedPreferences
// ('sodnik_profil_json') and transmitted to SK-Evidenca during registration
// (POST /api/sodnik/prijava) and result submission (POST /api/rezultat).
class SodnikProfil {
  final String sodnikId;
  final String ime;
  final String priimek;
  final String enota;
  final String vloga;
  final List<String> dodeljeneDiscipline;
  final String? podpisSodnikaBase64;

  static const List<String> prednastavljeneEnote = <String>[
    'ZGS OE Maribor',
    'ZGS KE Ptuj',
    'SK Žetalanec',
    'ZGS OE Celje',
    'ZGS OE Slovenj Gradec',
    'ZGS OE Murska Sobota',
  ];

  static const List<String> mozneVloge = <String>[
    'Vodja discipline',
    'Pomočnik',
  ];

  const SodnikProfil({
    this.sodnikId = '',
    this.ime = '',
    this.priimek = '',
    this.enota = '',
    this.vloga = 'Vodja discipline',
    this.dodeljeneDiscipline = const <String>[
      'obr_letve',
      'komb_rez',
      'prec_rez',
      'zasek',
      'klescenje',
      'balon',
    ],
    this.podpisSodnikaBase64,
  });

  static String generirajId() =>
      'sod_${DateTime.now().microsecondsSinceEpoch}';

  // Polno ime sodnika za prikaz in HTTP glave
  String get polnoIme {
    final skupaj = '$ime $priimek'.trim();
    return skupaj.isEmpty ? 'Sodnik' : skupaj;
  }

  // Preveri, ali so izpolnjeni vsi obvezni podatki sodnika (Ime, Priimek, Organizacija)
  bool get jeVeljaven =>
      ime.trim().isNotEmpty &&
      priimek.trim().isNotEmpty &&
      enota.trim().isNotEmpty;

  SodnikProfil copyWith({
    String? sodnikId,
    String? ime,
    String? priimek,
    String? enota,
    String? vloga,
    List<String>? dodeljeneDiscipline,
    String? podpisSodnikaBase64,
    bool pocistiPodpis = false,
  }) {
    return SodnikProfil(
      sodnikId: sodnikId ?? this.sodnikId,
      ime: ime ?? this.ime,
      priimek: priimek ?? this.priimek,
      enota: enota ?? this.enota,
      vloga: vloga ?? this.vloga,
      dodeljeneDiscipline: dodeljeneDiscipline ?? this.dodeljeneDiscipline,
      podpisSodnikaBase64: pocistiPodpis
          ? null
          : (podpisSodnikaBase64 ?? this.podpisSodnikaBase64),
    );
  }

  // Serializes judge profile for SharedPreferences and SK-Evidenca
  // POST /api/sodnik/prijava. Includes alias keys ('discipline' +
  // 'dodeljeneDiscipline', 'podpisBase64' + 'podpisSodnikaBase64') for
  // cross-version compatibility with SK-Evidenca.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'sodnikId': sodnikId,
        'ime': ime,
        'priimek': priimek,
        'enota': enota,
        'vloga': vloga,
        'discipline': dodeljeneDiscipline,
        'dodeljeneDiscipline': dodeljeneDiscipline,
        'podpisBase64': podpisSodnikaBase64 ?? '',
        'podpisSodnikaBase64': podpisSodnikaBase64,
      };

  factory SodnikProfil.fromJson(Map<String, dynamic> json) {
    final rawDisc = json['discipline'] ?? json['dodeljeneDiscipline'];
    final List<String> disc = rawDisc is List
        ? rawDisc.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[
            'obr_letve',
            'komb_rez',
            'prec_rez',
            'zasek',
            'klescenje',
            'balon',
          ];

    final rawPodpis =
        (json['podpisBase64'] ?? json['podpisSodnikaBase64'])?.toString();

    return SodnikProfil(
      sodnikId: (json['sodnikId'] ?? '').toString(),
      ime: (json['ime'] ?? '').toString(),
      priimek: (json['priimek'] ?? '').toString(),
      enota: (json['enota'] ?? '').toString(),
      vloga: (json['vloga'] ?? 'Vodja discipline').toString(),
      dodeljeneDiscipline: disc,
      podpisSodnikaBase64:
          (rawPodpis != null && rawPodpis.isNotEmpty) ? rawPodpis : null,
    );
  }
}

// Competition rules configuration model distinguishing State (Državno
// ZGS/IALC 2022) vs. Local / Machinery Ring (Lokalno / Strojni krožek) profiles.
// Synced from SK-Evidenca GET /api/konfiguracija (or inline in
// POST /api/sodnik/prijava) and persisted locally under
// SharedPreferences key 'konfiguracija_pravil_json'.
// Consumed by BalonBackend.izracunaj (balonCasovnaMeja, balonTockePolj) and
// PovezavaProvider.aktivneDiscipline (aktivneDiscipline).
class KonfiguracijaPravil {
  final String nazivTekmovanja;
  final String organizator;
  final String kraj;
  final String tipTekmovanja;
  final double balonCasovnaMeja;
  final List<int> balonTockePolj;
  final Map<String, bool> aktivneDiscipline;
  final int zasekOptimalniCasSek;
  final int zasekMaxCasSek;
  final int klescenjeSteviloKolickov;
  final int klescenjeOsnovneTocke;
  final int verzijaKonfiguracije;

  static List<int> ocistiBalonPolja(List<int> polja) {
    final f = polja.where((v) => v > 0).toList();
    return f.isEmpty ? const <int>[45, 30, 20, 10, 5] : f;
  }

  const KonfiguracijaPravil({
    this.nazivTekmovanja = 'Državno tekmovanje lastnikov gozdov Slovenije',
    this.organizator = 'Strojni krožek',
    this.kraj = '',
    this.tipTekmovanja = 'drzavno',
    this.balonCasovnaMeja = 45.0,
    this.balonTockePolj = const <int>[45, 30, 20, 10, 5],
    this.aktivneDiscipline = const <String, bool>{
      'obr_letve': true,
      'komb_rez': true,
      'prec_rez': true,
      'zasek': true,
      'klescenje': true,
      'balon': true,
    },
    this.zasekOptimalniCasSek = 90,
    this.zasekMaxCasSek = 120,
    this.klescenjeSteviloKolickov = 30,
    this.klescenjeOsnovneTocke = 200,
    this.verzijaKonfiguracije = 1,
  });

  factory KonfiguracijaPravil.lokalniProfil({
    String naziv = 'Lokalno tekmovanje / Strojni krožek',
    String organizator = 'Strojni krožek',
    String kraj = '',
    double balonCasovnaMeja = 45.0,
    List<int> balonTockePolj = const <int>[45, 30, 20, 15, 10, 5],
  }) {
    return KonfiguracijaPravil(
      nazivTekmovanja: naziv,
      organizator: organizator,
      kraj: kraj,
      tipTekmovanja: 'lokalno',
      balonCasovnaMeja: balonCasovnaMeja,
      balonTockePolj: ocistiBalonPolja(balonTockePolj),
    );
  }

  bool get jeDrzavno => tipTekmovanja.toLowerCase() == 'drzavno';

  String get opisProfila =>
      jeDrzavno ? 'Državno (ZGS/IALC)' : 'Lokalno / Strojni krožek';

  bool jeDisciplinaAktivna(String id) => aktivneDiscipline[id] ?? true;

  KonfiguracijaPravil copyWith({
    String? nazivTekmovanja,
    String? organizator,
    String? kraj,
    String? tipTekmovanja,
    double? balonCasovnaMeja,
    List<int>? balonTockePolj,
    Map<String, bool>? aktivneDiscipline,
    int? zasekOptimalniCasSek,
    int? zasekMaxCasSek,
    int? klescenjeSteviloKolickov,
    int? klescenjeOsnovneTocke,
    int? verzijaKonfiguracije,
  }) {
    return KonfiguracijaPravil(
      nazivTekmovanja: nazivTekmovanja ?? this.nazivTekmovanja,
      organizator: organizator ?? this.organizator,
      kraj: kraj ?? this.kraj,
      tipTekmovanja: tipTekmovanja ?? this.tipTekmovanja,
      balonCasovnaMeja: balonCasovnaMeja ?? this.balonCasovnaMeja,
      balonTockePolj: balonTockePolj != null ? ocistiBalonPolja(balonTockePolj) : this.balonTockePolj,
      aktivneDiscipline: aktivneDiscipline ?? this.aktivneDiscipline,
      zasekOptimalniCasSek: zasekOptimalniCasSek ?? this.zasekOptimalniCasSek,
      zasekMaxCasSek: zasekMaxCasSek ?? this.zasekMaxCasSek,
      klescenjeSteviloKolickov:
          klescenjeSteviloKolickov ?? this.klescenjeSteviloKolickov,
      klescenjeOsnovneTocke:
          klescenjeOsnovneTocke ?? this.klescenjeOsnovneTocke,
      verzijaKonfiguracije: verzijaKonfiguracije ?? this.verzijaKonfiguracije,
    );
  }

  // Serializes KonfiguracijaPravil for SharedPreferences caching.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'nazivTekmovanja': nazivTekmovanja,
        'organizator': organizator,
        'kraj': kraj,
        'tipTekmovanja': tipTekmovanja,
        'balonCasovnaMeja': balonCasovnaMeja,
        'balonMaxCasSek': balonCasovnaMeja,
        'balonTockePolj': balonTockePolj,
        'balonPoljaTocke': balonTockePolj,
        'aktivneDiscipline': aktivneDiscipline,
        'zasekOptimalniCasSek': zasekOptimalniCasSek,
        'zasekMaxCasSek': zasekMaxCasSek,
        'klescenjeSteviloKolickov': klescenjeSteviloKolickov,
        'klescenjeOsnovneTocke': klescenjeOsnovneTocke,
        'verzijaKonfiguracije': verzijaKonfiguracije,
      };

  // Deserializes competition rules from SK-Evidenca GET /api/konfiguracija
  // or local SharedPreferences cache. Preserves fractional balonCasovnaMeja
  // and strips trailing <= 0 values from balonPoljaTocke.
  factory KonfiguracijaPravil.fromJson(Map<String, dynamic> json) {
    final rawPolja =
        json['balonPoljaTocke'] ?? json['balonTockePolj'] ?? json['poljaBalon'];
    List<int> polja = const <int>[45, 30, 20, 10, 5];
    if (rawPolja is List && rawPolja.isNotEmpty) {
      polja = ocistiBalonPolja(rawPolja.map((e) => _asInt(e)).toList());
    }

    final tip = (json['tipTekmovanja'] ??
            json['tip'] ??
            json['profil'] ??
            'drzavno')
        .toString();

    final discMap = <String, bool>{
      'obr_letve': true,
      'komb_rez': true,
      'prec_rez': true,
      'zasek': true,
      'klescenje': true,
      'balon': true,
    };
    if (json['aktivneDiscipline'] is Map) {
      (json['aktivneDiscipline'] as Map).forEach((k, v) {
        discMap[k.toString()] = v == true;
      });
    }

    final optZasek = _asInt(
      json['zasekOptimalniCasSek'] ?? json['zasekMaxCasSkupina2Sek'],
      90,
    );
    final maxZasek = _asInt(
      json['zasekMaxCasSek'] ?? json['zasekMaxCasSkupina1Sek'],
      120,
    );

    return KonfiguracijaPravil(
      nazivTekmovanja: (json['nazivTekmovanja'] ??
              json['naziv'] ??
              'Državno tekmovanje lastnikov gozdov Slovenije')
          .toString(),
      organizator: (json['organizator'] ?? 'Strojni krožek').toString(),
      kraj: (json['kraj'] ?? '').toString(),
      tipTekmovanja: tip.toLowerCase() == 'lokalno' ? 'lokalno' : 'drzavno',
      balonCasovnaMeja: _asDouble(
        json['balonCasovnaMeja'] ??
            json['balonMaxCasSek'] ??
            json['casovnaMejaBalon'],
        45.0,
      ),
      balonTockePolj: polja,
      aktivneDiscipline: discMap,
      zasekOptimalniCasSek: optZasek,
      zasekMaxCasSek: maxZasek < optZasek ? optZasek + 30 : maxZasek,
      klescenjeSteviloKolickov: _asInt(json['klescenjeSteviloKolickov'], 30),
      klescenjeOsnovneTocke: _asInt(json['klescenjeOsnovneTocke'], 200),
      verzijaKonfiguracije: _asInt(json['verzijaKonfiguracije'], 1),
    );
  }
}

// Competitor model representing a single contestant received from SK-Evidenca
// GET /api/tekmovalci (or POST /api/sodnik/prijava) and cached locally under
// SharedPreferences key 'cached_tekmovalci'.
// Holds technical saw metadata (steviloMatic, skupinaZage), compliance flags
// (imaPrvoPomoc, izjavaPodpisana, tehnicnoBrezhiben, blokiranNastop),
// cascade disqualification flag (izgubaObracanjaLetve), and per-discipline
// points & times.
class TekmovalecModel {
  final String id;
  final int startnaSt;
  final String ime;
  final String priimek;
  final String ekipa;
  final String kategorija;

  // Tehnični podatki žage in status skladnosti tekmovalca
  int steviloMatic;
  int skupinaZage;
  bool imaPrvoPomoc;
  bool izjavaPodpisana;
  bool tehnicnoBrezhiben;
  bool blokiranNastop;
  bool izgubaObracanjaLetve;

  // Trenutne točke in časi po disciplinah
  int obrLetve, kombRez, precRez, zasek, klescenje, balon;
  double casObrLetve, casKombRez, casPrecRez, casZasek, casKlescenje, casBalon;

  TekmovalecModel({
    required this.id,
    required this.startnaSt,
    required this.ime,
    required this.priimek,
    required this.ekipa,
    this.kategorija = '',
    this.steviloMatic = 2,
    this.skupinaZage = 2,
    this.imaPrvoPomoc = true,
    this.izjavaPodpisana = true,
    this.tehnicnoBrezhiben = true,
    this.blokiranNastop = false,
    this.izgubaObracanjaLetve = false,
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
  });

  // Skupno število točk tekmovalca v vseh 6 disciplinah
  int get skupajTockVsehDisciplin =>
      (izgubaObracanjaLetve ? 0 : obrLetve) +
      kombRez +
      precRez +
      zasek +
      klescenje +
      balon;

  // Skupni seštevek izmerjenih časov vseh disciplin
  double get skupajCasVsehDisciplin =>
      casObrLetve +
      casKombRez +
      casPrecRez +
      casZasek +
      casKlescenje +
      casBalon;

  // Deserializes competitor payload from SK-Evidenca GET /api/tekmovalci
  // (Tekmovalec.toApiJson) or local 'cached_tekmovalci' JSON.
  // Maps SK-Evidenca's 'izgubljenoObracanjeLetve' (or 'izgubaObracanjaLetve')
  // and forces obrLetve = 0 whenever izguba == true.
  factory TekmovalecModel.fromJson(Map<String, dynamic> json) {
    final matici = _asInt(json['steviloMatic'] ?? json['matic'], 2);
    final skupina = _asInt(json['skupinaZage'] ?? json['skupina'], 2);
    final izguba = json['izgubljenoObracanjeLetve'] == true ||
        json['izgubaObracanjaLetve'] == true;

    return TekmovalecModel(
      id: (json['id'] ?? '').toString(),
      startnaSt: _asInt(json['startnaSt']),
      ime: (json['ime'] ?? '').toString(),
      priimek: (json['priimek'] ?? '').toString(),
      ekipa: (json['ekipa'] ?? '').toString(),
      kategorija: (json['kategorija'] ?? '').toString(),
      steviloMatic: matici == 1 ? 1 : 2,
      skupinaZage: skupina == 1 ? 1 : 2,
      imaPrvoPomoc: json['imaPrvoPomoc'] != false,
      izjavaPodpisana: json['izjavaPodpisana'] != false,
      tehnicnoBrezhiben: json['tehnicnoBrezhiben'] != false,
      blokiranNastop: json['blokiranNastop'] == true,
      izgubaObracanjaLetve: izguba,
      obrLetve: izguba ? 0 : _asInt(json['obrLetve']),
      kombRez: _asInt(json['kombRez']),
      precRez: _asInt(json['precRez']),
      zasek: _asInt(json['zasek']),
      klescenje: _asInt(json['klescenje']),
      balon: _asInt(json['balon']),
      casObrLetve: _asDouble(json['casObrLetve']),
      casKombRez: _asDouble(json['casKombRez']),
      casPrecRez: _asDouble(json['casPrecRez']),
      casZasek: _asDouble(json['casZasek']),
      casKlescenje: _asDouble(json['casKlescenje']),
      casBalon: _asDouble(json['casBalon']),
    );
  }

  // Pretvorba v JSON za lokalni predpomnilnik (offline način)
  // Serializes judge profile for SharedPreferences and SK-Evidenca
  // POST /api/sodnik/prijava. Includes alias keys ('discipline' +
  // 'dodeljeneDiscipline', 'podpisBase64' + 'podpisSodnikaBase64') for
  // cross-version compatibility with SK-Evidenca.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'startnaSt': startnaSt,
        'ime': ime,
        'priimek': priimek,
        'ekipa': ekipa,
        'kategorija': kategorija,
        'steviloMatic': steviloMatic,
        'skupinaZage': skupinaZage,
        'imaPrvoPomoc': imaPrvoPomoc,
        'izjavaPodpisana': izjavaPodpisana,
        'tehnicnoBrezhiben': tehnicnoBrezhiben,
        'blokiranNastop': blokiranNastop,
        'izgubaObracanjaLetve': izgubaObracanjaLetve,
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
      };

  // Vrne že vpisane točke za določen ključ discipline
  int getTockeZaDisciplino(String kljucTocke) {
    switch (kljucTocke) {
      case 'obrLetve':
        return izgubaObracanjaLetve ? 0 : obrLetve;
      case 'kombRez':
        return kombRez;
      case 'precRez':
        return precRez;
      case 'zasek':
        return zasek;
      case 'klescenje':
        return klescenje;
      case 'balon':
        return balon;
      default:
        return 0;
    }
  }

  // Vrne že vpisan čas za določen ključ discipline
  double getCasZaDisciplino(String kljucCas) {
    switch (kljucCas) {
      case 'casObrLetve':
        return casObrLetve;
      case 'casKombRez':
        return casKombRez;
      case 'casPrecRez':
        return casPrecRez;
      case 'casZasek':
        return casZasek;
      case 'casKlescenje':
        return casKlescenje;
      case 'casBalon':
        return casBalon;
      default:
        return 0.0;
    }
  }

  // Updates this competitor's local score and time fields immediately after
  // saving a MeritveniZapisnik (via PovezavaProvider.shraniInPosljiZapisnik)
  // or when merging unsent local sheets during server sync
  // (PovezavaProvider._uveljaviPrejeteTekmovalce).
  // Respects izgubaObracanjaLetve by keeping obrLetve clamped to 0.
  void posodobiLokalno(
    String kljucTocke,
    int tocke,
    String kljucCas,
    double cas,
  ) {
    switch (kljucTocke) {
      case 'obrLetve':
        obrLetve = izgubaObracanjaLetve ? 0 : tocke;
        casObrLetve = cas;
        break;
      case 'kombRez':
        kombRez = tocke;
        casKombRez = cas;
        break;
      case 'precRez':
        precRez = tocke;
        casPrecRez = cas;
        break;
      case 'zasek':
        zasek = tocke;
        casZasek = cas;
        break;
      case 'klescenje':
        klescenje = tocke;
        casKlescenje = cas;
        break;
      case 'balon':
        balon = tocke;
        casBalon = cas;
        break;
    }
  }
}

// Static metadata descriptor for each of the 6 official forestry disciplines
// (I–VI), binding UI labels, icons, max scores, and TekmovalecModel field keys.
class DisciplinaInfo {
  final String id;
  final String rimskaStevilka;
  final String zapisnikNaziv;
  final String naziv;
  final String kratkiNaziv;
  final String kljucTocke;
  final String kljucCas;
  final int maxTock;
  final IconData ikona;

  const DisciplinaInfo({
    required this.id,
    required this.rimskaStevilka,
    required this.zapisnikNaziv,
    required this.naziv,
    required this.kratkiNaziv,
    required this.kljucTocke,
    required this.kljucCas,
    required this.maxTock,
    required this.ikona,
  });

  // Canonical list of all 6 official ZGS/IALC 2022 disciplines (I–VI).
  // The canonical IDs ('obr_letve', 'komb_rez', 'prec_rez', 'zasek',
  // 'klescenje', 'balon') MUST stay aligned with SK-Evidenca's kDisciplineIds
  // in SK-Evidenca/lib/backend/pravilnik_presets.dart.
  static const List<DisciplinaInfo> vseDiscipline = <DisciplinaInfo>[
    DisciplinaInfo(
      id: 'obr_letve',
      rimskaStevilka: 'I',
      zapisnikNaziv: 'Zapisnik I',
      naziv: 'Menjava verige in obračanje letve',
      kratkiNaziv: 'Menjava verige',
      kljucTocke: 'obrLetve',
      kljucCas: 'casObrLetve',
      maxTock: 140,
      ikona: Icons.sync,
    ),
    DisciplinaInfo(
      id: 'komb_rez',
      rimskaStevilka: 'II',
      zapisnikNaziv: 'Zapisnik II',
      naziv: 'Kombinirani rez',
      kratkiNaziv: 'Kombinirani rez',
      kljucTocke: 'kombRez',
      kljucCas: 'casKombRez',
      maxTock: 200,
      ikona: Icons.content_cut,
    ),
    DisciplinaInfo(
      id: 'prec_rez',
      rimskaStevilka: 'III',
      zapisnikNaziv: 'Zapisnik III',
      naziv: 'Precizni rez',
      kratkiNaziv: 'Precizni rez',
      kljucTocke: 'precRez',
      kljucCas: 'casPrecRez',
      maxTock: 250,
      ikona: Icons.straighten,
    ),
    DisciplinaInfo(
      id: 'zasek',
      rimskaStevilka: 'IV',
      zapisnikNaziv: 'Zapisnik IV',
      naziv: 'Zasek in podžagovanje',
      kratkiNaziv: 'Zasek in podžag.',
      kljucTocke: 'zasek',
      kljucCas: 'casZasek',
      maxTock: 660,
      ikona: Icons.forest,
    ),
    DisciplinaInfo(
      id: 'klescenje',
      rimskaStevilka: 'V',
      zapisnikNaziv: 'Zapisnik V',
      naziv: 'Kleščenje',
      kratkiNaziv: 'Kleščenje',
      kljucTocke: 'klescenje',
      kljucCas: 'casKlescenje',
      maxTock: 400,
      ikona: Icons.park,
    ),
    DisciplinaInfo(
      id: 'balon',
      rimskaStevilka: 'VI',
      zapisnikNaziv: 'Zapisnik VI',
      naziv: 'Podiranje droga na balon',
      kratkiNaziv: 'Podiranje na balon',
      kljucTocke: 'balon',
      kljucCas: 'casBalon',
      maxTock: 45,
      ikona: Icons.radio_button_checked,
    ),
  ];

  // Vrne disciplino po njenem ID-ju
  static DisciplinaInfo poId(String id) {
    return vseDiscipline.firstWhere(
      (d) => d.id == id,
      orElse: () => vseDiscipline.first,
    );
  }
}

// Safety & personal protective equipment (PPE / OVO) penalty model per
// Pravilnik ZGS/IALC 2022, Preglednica 1.
// Contains the mandatory pre-start gate (osebnaPrvaPomoc) plus 10 safety rules
// edited via VarnostneKazniWidget and evaluated by every discipline backend.
class VarnostneKazniModel {
  // Mandatory start gate: competitor may start ONLY if carrying personal first
  // aid kit (osebnaPrvaPomoc == true). False zeroes the entire discipline.
  final bool osebnaPrvaPomoc;
  // Rule 1: Entering competition area without judge's call (-50 pts).
  final bool vstopBrezPoziva;
  // Rule 2: Starting work without prescribed PPE/OVO (-20 pts per missing item).
  final int brezPredpisaneOvoStevec;
  // Rule 3 (skipped in Disc. I): Improper chainsaw starting technique (-30 pts).
  final bool nepravilenVziganje;
  // Rule 4 (skipped in Disc. I): Touching chain with running engine (-50 pts).
  final bool dotikVerige;
  // Rule 5 (skipped in Disc. I): One-handed chainsaw use with moving chain (-50 pts).
  final bool uporabaZEnoRoko;
  // Rule 6 (skipped in Disc. I): Walking/moving with rotating chain (-20 pts/move).
  final int premikanjePriVrteciVerigiStevec;
  // Rule 7 (3. in Disc. I): Carrying saw without bar/chain scabbard (-20 pts/offense).
  final int prenasanjeBrezScitnikaStevec;
  // Rule 8 (skipped in Disc. I): Saw fails to start within 5 minutes, 2nd saw (-30 pts).
  final bool zagaNeVzgeV5Min;
  // Rule 9 (4. in Disc. I): Injury not requiring medical care (-20 pts/injury).
  final int poskodbaBrezOskrbeStevec;
  // Rule 10 (5. in Disc. I): Injury requiring medical care (-50 pts).
  final bool poskodbaZZdravniskoOskrbo;

  const VarnostneKazniModel({
    this.osebnaPrvaPomoc = true,
    this.vstopBrezPoziva = false,
    this.brezPredpisaneOvoStevec = 0,
    this.nepravilenVziganje = false,
    this.dotikVerige = false,
    this.uporabaZEnoRoko = false,
    this.premikanjePriVrteciVerigiStevec = 0,
    this.prenasanjeBrezScitnikaStevec = 0,
    this.zagaNeVzgeV5Min = false,
    this.poskodbaBrezOskrbeStevec = 0,
    this.poskodbaZZdravniskoOskrbo = false,
  });

  // Start gate check: per Pravilnik, competitor cannot start without personal first aid.
  bool get startDovoljen => osebnaPrvaPomoc;

  VarnostneKazniModel copyWith({
    bool? osebnaPrvaPomoc,
    bool? vstopBrezPoziva,
    int? brezPredpisaneOvoStevec,
    bool? nepravilenVziganje,
    bool? dotikVerige,
    bool? uporabaZEnoRoko,
    int? premikanjePriVrteciVerigiStevec,
    int? prenasanjeBrezScitnikaStevec,
    bool? zagaNeVzgeV5Min,
    int? poskodbaBrezOskrbeStevec,
    bool? poskodbaZZdravniskoOskrbo,
  }) {
    return VarnostneKazniModel(
      osebnaPrvaPomoc: osebnaPrvaPomoc ?? this.osebnaPrvaPomoc,
      vstopBrezPoziva: vstopBrezPoziva ?? this.vstopBrezPoziva,
      brezPredpisaneOvoStevec:
          (brezPredpisaneOvoStevec ?? this.brezPredpisaneOvoStevec).clamp(0, 99),
      nepravilenVziganje: nepravilenVziganje ?? this.nepravilenVziganje,
      dotikVerige: dotikVerige ?? this.dotikVerige,
      uporabaZEnoRoko: uporabaZEnoRoko ?? this.uporabaZEnoRoko,
      premikanjePriVrteciVerigiStevec:
          (premikanjePriVrteciVerigiStevec ??
                  this.premikanjePriVrteciVerigiStevec)
              .clamp(0, 99),
      prenasanjeBrezScitnikaStevec:
          (prenasanjeBrezScitnikaStevec ?? this.prenasanjeBrezScitnikaStevec)
              .clamp(0, 99),
      zagaNeVzgeV5Min: zagaNeVzgeV5Min ?? this.zagaNeVzgeV5Min,
      poskodbaBrezOskrbeStevec:
          (poskodbaBrezOskrbeStevec ?? this.poskodbaBrezOskrbeStevec)
              .clamp(0, 99),
      poskodbaZZdravniskoOskrbo:
          poskodbaZZdravniskoOskrbo ?? this.poskodbaZZdravniskoOskrbo,
    );
  }

  // Computes total Preglednica 1 penalty points (added to Sk-).
  // When jePrvaDisciplina == true (Discipline I: Menjava verige in obračanje letve),
  // the 5 engine-running / starting rules (nepravilenVziganje, dotikVerige,
  // uporabaZEnoRoko, premikanjePriVrteciVerigiStevec, zagaNeVzgeV5Min) are skipped
  // because the chainsaw is not started in Discipline I.
  int izracunajKazenskeTocke({required bool jePrvaDisciplina}) {
    int vsota = 0;
    if (vstopBrezPoziva) vsota += 50;
    vsota += brezPredpisaneOvoStevec * 20;
    if (!jePrvaDisciplina) {
      if (nepravilenVziganje) vsota += 30;
      if (dotikVerige) vsota += 50;
      if (uporabaZEnoRoko) vsota += 50;
      vsota += premikanjePriVrteciVerigiStevec * 20;
      if (zagaNeVzgeV5Min) vsota += 30;
    }
    vsota += prenasanjeBrezScitnikaStevec * 20;
    vsota += poskodbaBrezOskrbeStevec * 20;
    if (poskodbaZZdravniskoOskrbo) vsota += 50;
    return vsota;
  }

  // Converts all Preglednica 1 rules into MeritevPostavka rows for PDF export
  // (PdfIzvozBackend._zgradiVsebinoZapisnika) and SK-Evidenca audit sheets.
  // Renumbers rules 3..5 when jePrvaDisciplina == true to match Zapisnik I.
  List<MeritevPostavka> vPostavkeZapisnika({required bool jePrvaDisciplina}) {
    final postavke = <MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: '1.',
        naziv: 'Vstop v tekmovalni prostor brez poziva',
        enota: '- 50 točk',
        rezultatOpis: vstopBrezPoziva ? 'da' : 'ne',
        tockeMinus: vstopBrezPoziva ? 50 : 0,
      ),
      MeritevPostavka(
        zaporednaSt: '2.',
        naziv: jePrvaDisciplina
            ? 'Začetek dela brez varovalnih čevljev in hlač z vlakni'
            : 'Začetek dela brez predpisane OVO (za vsak kos)',
        enota: '- 20 točk / kos',
        rezultatOpis:
            brezPredpisaneOvoStevec > 0 ? '${brezPredpisaneOvoStevec}x da' : 'ne',
        tockeMinus: brezPredpisaneOvoStevec * 20,
      ),
    ];

    if (!jePrvaDisciplina) {
      postavke.addAll(<MeritevPostavka>[
        MeritevPostavka(
          zaporednaSt: '3.',
          naziv: 'Nepravilen način vžiganja motorne žage',
          enota: '- 30 točk',
          rezultatOpis: nepravilenVziganje ? 'da' : 'ne',
          tockeMinus: nepravilenVziganje ? 30 : 0,
        ),
        MeritevPostavka(
          zaporednaSt: '4.',
          naziv: 'Dotik verige pri vžgani motorni žagi',
          enota: '- 50 točk',
          rezultatOpis: dotikVerige ? 'da' : 'ne',
          tockeMinus: dotikVerige ? 50 : 0,
        ),
        MeritevPostavka(
          zaporednaSt: '5.',
          naziv: 'Uporaba motorne žage z eno roko pri vrteči verigi',
          enota: '- 50 točk',
          rezultatOpis: uporabaZEnoRoko ? 'da' : 'ne',
          tockeMinus: uporabaZEnoRoko ? 50 : 0,
        ),
        MeritevPostavka(
          zaporednaSt: '6.',
          naziv: 'Premikanje pri vrteči verigi',
          enota: '- 20 točk / premik',
          rezultatOpis: premikanjePriVrteciVerigiStevec > 0
              ? '${premikanjePriVrteciVerigiStevec}x da'
              : 'ne',
          tockeMinus: premikanjePriVrteciVerigiStevec * 20,
        ),
      ]);
    }

    postavke.add(
      MeritevPostavka(
        zaporednaSt: jePrvaDisciplina ? '3.' : '7.',
        naziv: 'Prenašanje motorne žage brez ščitnika verige in letve',
        enota: '- 20 točk / prekršek',
        rezultatOpis: prenasanjeBrezScitnikaStevec > 0
            ? '${prenasanjeBrezScitnikaStevec}x da'
            : 'ne',
        tockeMinus: prenasanjeBrezScitnikaStevec * 20,
      ),
    );

    if (!jePrvaDisciplina) {
      postavke.add(
        MeritevPostavka(
          zaporednaSt: '8.',
          naziv: 'Če žaga ne vžge v 5 minutah (druga pregledana žaga)',
          enota: '- 30 točk',
          rezultatOpis: zagaNeVzgeV5Min ? 'da' : 'ne',
          tockeMinus: zagaNeVzgeV5Min ? 30 : 0,
        ),
      );
    }

    postavke.addAll(<MeritevPostavka>[
      MeritevPostavka(
        zaporednaSt: jePrvaDisciplina ? '4.' : '9.',
        naziv: 'Poškodba, pri kateri ni potrebna zdravniška oskrba',
        enota: '- 20 točk / pošk.',
        rezultatOpis:
            poskodbaBrezOskrbeStevec > 0 ? '${poskodbaBrezOskrbeStevec}x da' : 'ne',
        tockeMinus: poskodbaBrezOskrbeStevec * 20,
      ),
      MeritevPostavka(
        zaporednaSt: jePrvaDisciplina ? '5.' : '10.',
        naziv: 'Poškodba, pri kateri je potrebna zdravniška oskrba',
        enota: '- 50 točk',
        rezultatOpis: poskodbaZZdravniskoOskrbo ? 'da' : 'ne',
        tockeMinus: poskodbaZZdravniskoOskrbo ? 50 : 0,
      ),
    ]);

    return postavke;
  }

  // Serializes judge profile for SharedPreferences and SK-Evidenca
  // POST /api/sodnik/prijava. Includes alias keys ('discipline' +
  // 'dodeljeneDiscipline', 'podpisBase64' + 'podpisSodnikaBase64') for
  // cross-version compatibility with SK-Evidenca.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'osebnaPrvaPomoc': osebnaPrvaPomoc,
        'vstopBrezPoziva': vstopBrezPoziva,
        'brezPredpisaneOvoStevec': brezPredpisaneOvoStevec,
        'nepravilenVziganje': nepravilenVziganje,
        'dotikVerige': dotikVerige,
        'uporabaZEnoRoko': uporabaZEnoRoko,
        'premikanjePriVrteciVerigiStevec': premikanjePriVrteciVerigiStevec,
        'prenasanjeBrezScitnikaStevec': prenasanjeBrezScitnikaStevec,
        'zagaNeVzgeV5Min': zagaNeVzgeV5Min,
        'poskodbaBrezOskrbeStevec': poskodbaBrezOskrbeStevec,
        'poskodbaZZdravniskoOskrbo': poskodbaZZdravniskoOskrbo,
      };

  factory VarnostneKazniModel.fromJson(Map<String, dynamic> json) {
    return VarnostneKazniModel(
      osebnaPrvaPomoc: json['osebnaPrvaPomoc'] != false,
      vstopBrezPoziva: json['vstopBrezPoziva'] == true,
      brezPredpisaneOvoStevec: _asInt(json['brezPredpisaneOvoStevec']),
      nepravilenVziganje: json['nepravilenVziganje'] == true,
      dotikVerige: json['dotikVerige'] == true,
      uporabaZEnoRoko: json['uporabaZEnoRoko'] == true,
      premikanjePriVrteciVerigiStevec:
          _asInt(json['premikanjePriVrteciVerigiStevec']),
      prenasanjeBrezScitnikaStevec:
          _asInt(json['prenasanjeBrezScitnikaStevec']),
      zagaNeVzgeV5Min: json['zagaNeVzgeV5Min'] == true,
      poskodbaBrezOskrbeStevec: _asInt(json['poskodbaBrezOskrbeStevec']),
      poskodbaZZdravniskoOskrbo: json['poskodbaZZdravniskoOskrbo'] == true,
    );
  }
}

// Single tabular line item inside an official Zapisnik I–VI.
// Generated by discipline backends and VarnostneKazniModel.vPostavkeZapisnika(),
// rendered by PdfIzvozBackend._vrsticaPostavke(), and sent inside
// POST /api/rezultat['meritve'] where SK-Evidenca ZapisnikDiscipline.fromJson
// parses each item into its meritve map.
class MeritevPostavka {
  final String zaporednaSt;
  final String naziv;
  final String enota;
  final String rezultatOpis;
  final int? tockePlus;
  final int? tockeMinus;
  final String opomba;

  const MeritevPostavka({
    required this.zaporednaSt,
    required this.naziv,
    required this.enota,
    required this.rezultatOpis,
    this.tockePlus,
    this.tockeMinus,
    this.opomba = '',
  });

  // Serializes judge profile for SharedPreferences and SK-Evidenca
  // POST /api/sodnik/prijava. Includes alias keys ('discipline' +
  // 'dodeljeneDiscipline', 'podpisBase64' + 'podpisSodnikaBase64') for
  // cross-version compatibility with SK-Evidenca.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'zaporednaSt': zaporednaSt,
        'naziv': naziv,
        'enota': enota,
        'rezultatOpis': rezultatOpis,
        'tockePlus': tockePlus,
        'tockeMinus': tockeMinus,
        'opomba': opomba,
      };

  factory MeritevPostavka.fromJson(Map<String, dynamic> json) {
    return MeritevPostavka(
      zaporednaSt: (json['zaporednaSt'] ?? '').toString(),
      naziv: (json['naziv'] ?? '').toString(),
      enota: (json['enota'] ?? '').toString(),
      rezultatOpis: (json['rezultatOpis'] ?? '').toString(),
      tockePlus: json['tockePlus'] == null ? null : _asInt(json['tockePlus']),
      tockeMinus: json['tockeMinus'] == null ? null : _asInt(json['tockeMinus']),
      opomba: (json['opomba'] ?? '').toString(),
    );
  }
}

// Complete signed digital scoring sheet for one competitor in one discipline.
// Created by discipline screens + PodpisZakljucekDialog (podpis_dialog_frontend.dart),
// persisted via PovezavaProvider.shraniInPosljiZapisnik into:
// - in-memory PovezavaProvider.lokalniZapisniki['${tekmovalecId}_${disciplinaId}']
// - <appDocs>/zgs_zapisniki.json + SharedPreferences 'cached_zapisniki_json'
// - SK-Evidenca POST /api/rezultat
// - PdfIzvozBackend (official PDF Zapisnik I–VI & Zbirni karton).
class MeritveniZapisnik {
  final String idZapisnika;
  final String? clientUuid;
  final String tekmovalecId;
  final int startnaSt;
  final String imeTekmovalca;
  final String priimekTekmovalca;
  final String ekipa;
  final String disciplinaId;
  final String zapisnikOznaka;
  final String disciplinaNaziv;
  final double cas1;
  final double? cas2;
  final bool uporabljenaSredina;
  final double koncniCas;
  final bool osebnaPrvaPomoc;
  final String skupinaZageAliMaticOpis;
  final List<MeritevPostavka> postavkeMeritev;
  final VarnostneKazniModel varnostneKazni;
  // Raw discipline *Vhod.toJson() snapshot enabling full UI re-hydration when
  // a judge re-opens an already scored discipline sheet for review/editing.
  final Map<String, dynamic> suroveStanjeJson;
  final int tockeCas;
  final int tockeKakovost;
  final int skPlus;
  final int skMinus;
  final int skupajTock;
  final bool nicTockZaNalogo;
  final String razlogNicTock;
  final bool izgubaObracanjaLetve;
  final double? ostanekOdstopanjeMm;
  final bool pritozba;
  final String razlogPritozbe;
  final String sodnikIme;
  final String sodnikPriimek;
  final String sodnikEnota;
  final String sodnikVloga;
  final String? podpisSodnikaBase64;
  final String? podpisTekmovalcaBase64;
  final String casovniZigIso;
  // True once acknowledged with HTTP 200 by SK-Evidenca POST /api/rezultat;
  // false keeps local values protected during _uveljaviPrejeteTekmovalce merges.
  bool sinhronizirano;

  MeritveniZapisnik({
    required this.idZapisnika,
    this.clientUuid,
    required this.tekmovalecId,
    required this.startnaSt,
    required this.imeTekmovalca,
    required this.priimekTekmovalca,
    required this.ekipa,
    required this.disciplinaId,
    required this.zapisnikOznaka,
    required this.disciplinaNaziv,
    required this.cas1,
    this.cas2,
    required this.uporabljenaSredina,
    required this.koncniCas,
    required this.osebnaPrvaPomoc,
    required this.skupinaZageAliMaticOpis,
    required this.postavkeMeritev,
    required this.varnostneKazni,
    required this.suroveStanjeJson,
    required this.tockeCas,
    required this.tockeKakovost,
    required this.skPlus,
    required this.skMinus,
    required this.skupajTock,
    required this.nicTockZaNalogo,
    this.razlogNicTock = '',
    this.izgubaObracanjaLetve = false,
    this.ostanekOdstopanjeMm,
    required this.pritozba,
    this.razlogPritozbe = '',
    required this.sodnikIme,
    required this.sodnikPriimek,
    required this.sodnikEnota,
    required this.sodnikVloga,
    this.podpisSodnikaBase64,
    this.podpisTekmovalcaBase64,
    required this.casovniZigIso,
    this.sinhronizirano = false,
  });

  String get polnoImeTekmovalca => '$imeTekmovalca $priimekTekmovalca'.trim();

  String get polnoImeSodnika => '$sodnikIme $sodnikPriimek'.trim();

  MeritveniZapisnik copyWith({
    String? clientUuid,
    String? tekmovalecId,
    int? startnaSt,
    String? imeTekmovalca,
    String? priimekTekmovalca,
    String? ekipa,
    bool? pritozba,
    String? razlogPritozbe,
    String? podpisSodnikaBase64,
    String? podpisTekmovalcaBase64,
    bool pocistiPodpisSodnika = false,
    bool pocistiPodpisTekmovalca = false,
    String? sodnikIme,
    String? sodnikPriimek,
    String? sodnikEnota,
    String? sodnikVloga,
    String? casovniZigIso,
    bool? sinhronizirano,
    int? skPlus,
    int? skMinus,
    int? skupajTock,
    int? tockeCas,
    int? tockeKakovost,
    bool? nicTockZaNalogo,
    String? razlogNicTock,
    double? ostanekOdstopanjeMm,
  }) {
    return MeritveniZapisnik(
      idZapisnika: idZapisnika,
      clientUuid: clientUuid ?? this.clientUuid,
      tekmovalecId: tekmovalecId ?? this.tekmovalecId,
      startnaSt: startnaSt ?? this.startnaSt,
      imeTekmovalca: imeTekmovalca ?? this.imeTekmovalca,
      priimekTekmovalca: priimekTekmovalca ?? this.priimekTekmovalca,
      ekipa: ekipa ?? this.ekipa,
      disciplinaId: disciplinaId,
      zapisnikOznaka: zapisnikOznaka,
      disciplinaNaziv: disciplinaNaziv,
      cas1: cas1,
      cas2: cas2,
      uporabljenaSredina: uporabljenaSredina,
      koncniCas: koncniCas,
      osebnaPrvaPomoc: osebnaPrvaPomoc,
      skupinaZageAliMaticOpis: skupinaZageAliMaticOpis,
      postavkeMeritev: postavkeMeritev,
      varnostneKazni: varnostneKazni,
      suroveStanjeJson: suroveStanjeJson,
      tockeCas: tockeCas ?? this.tockeCas,
      tockeKakovost: tockeKakovost ?? this.tockeKakovost,
      skPlus: skPlus ?? this.skPlus,
      skMinus: skMinus ?? this.skMinus,
      skupajTock: skupajTock ?? this.skupajTock,
      nicTockZaNalogo: nicTockZaNalogo ?? this.nicTockZaNalogo,
      razlogNicTock: razlogNicTock ?? this.razlogNicTock,
      izgubaObracanjaLetve: izgubaObracanjaLetve,
      ostanekOdstopanjeMm: ostanekOdstopanjeMm ?? this.ostanekOdstopanjeMm,
      pritozba: pritozba ?? this.pritozba,
      razlogPritozbe: razlogPritozbe ?? this.razlogPritozbe,
      sodnikIme: sodnikIme ?? this.sodnikIme,
      sodnikPriimek: sodnikPriimek ?? this.sodnikPriimek,
      sodnikEnota: sodnikEnota ?? this.sodnikEnota,
      sodnikVloga: sodnikVloga ?? this.sodnikVloga,
      podpisSodnikaBase64: pocistiPodpisSodnika
          ? null
          : (podpisSodnikaBase64 ?? this.podpisSodnikaBase64),
      podpisTekmovalcaBase64: pocistiPodpisTekmovalca
          ? null
          : (podpisTekmovalcaBase64 ?? this.podpisTekmovalcaBase64),
      casovniZigIso: casovniZigIso ?? this.casovniZigIso,
      sinhronizirano: sinhronizirano ?? this.sinhronizirano,
    );
  }

  // Serializes MeritveniZapisnik to JSON for local backup (zgs_zapisniki.json
  // and SharedPreferences 'cached_zapisniki_json').
  Map<String, dynamic> toJson() => <String, dynamic>{
        'idZapisnika': idZapisnika,
        if (clientUuid != null && clientUuid!.isNotEmpty) 'client_uuid': clientUuid,
        'tekmovalecId': tekmovalecId,
        'startnaSt': startnaSt,
        'imeTekmovalca': imeTekmovalca,
        'priimekTekmovalca': priimekTekmovalca,
        'ekipa': ekipa,
        'disciplinaId': disciplinaId,
        'zapisnikOznaka': zapisnikOznaka,
        'disciplinaNaziv': disciplinaNaziv,
        'cas1': cas1,
        'cas2': cas2,
        'uporabljenaSredina': uporabljenaSredina,
        'koncniCas': koncniCas,
        'osebnaPrvaPomoc': osebnaPrvaPomoc,
        'skupinaZageAliMaticOpis': skupinaZageAliMaticOpis,
        'postavkeMeritev': postavkeMeritev.map((e) => e.toJson()).toList(),
        'varnostneKazni': varnostneKazni.toJson(),
        'suroveStanjeJson': suroveStanjeJson,
        'tockeCas': tockeCas,
        'tockeKakovost': tockeKakovost,
        'skPlus': skPlus,
        'skMinus': skMinus,
        'skupajTock': skupajTock,
        'nicTockZaNalogo': nicTockZaNalogo,
        'razlogNicTock': razlogNicTock,
        'izgubaObracanjaLetve': izgubaObracanjaLetve,
        if (ostanekOdstopanjeMm != null)
          'ostanekOdstopanjeMm': ostanekOdstopanjeMm,
        'pritozba': pritozba,
        'razlogPritozbe': razlogPritozbe,
        'sodnikIme': sodnikIme,
        'sodnikPriimek': sodnikPriimek,
        'sodnikEnota': sodnikEnota,
        'sodnikVloga': sodnikVloga,
        'podpisSodnikaBase64': podpisSodnikaBase64,
        'podpisTekmovalcaBase64': podpisTekmovalcaBase64,
        'casovniZigIso': casovniZigIso,
        'sinhronizirano': sinhronizirano,
      };

  factory MeritveniZapisnik.fromJson(Map<String, dynamic> json) {
    final rawPostavke = json['postavkeMeritev'];
    final List<MeritevPostavka> postavke = rawPostavke is List
        ? rawPostavke
            .map((e) =>
                MeritevPostavka.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
        : <MeritevPostavka>[];

    final rawVarnost = json['varnostneKazni'];
    final varnost = rawVarnost is Map
        ? VarnostneKazniModel.fromJson(Map<String, dynamic>.from(rawVarnost))
        : const VarnostneKazniModel();

    final rawSurovo = json['suroveStanjeJson'];
    final surovo = rawSurovo is Map
        ? Map<String, dynamic>.from(rawSurovo)
        : <String, dynamic>{};

    return MeritveniZapisnik(
      idZapisnika: (json['idZapisnika'] ?? '').toString(),
      clientUuid: (json['client_uuid'] ?? json['clientUuid'])?.toString(),
      tekmovalecId: (json['tekmovalecId'] ?? '').toString(),
      startnaSt: _asInt(json['startnaSt']),
      imeTekmovalca: (json['imeTekmovalca'] ?? '').toString(),
      priimekTekmovalca: (json['priimekTekmovalca'] ?? '').toString(),
      ekipa: (json['ekipa'] ?? '').toString(),
      disciplinaId: (json['disciplinaId'] ?? '').toString(),
      zapisnikOznaka: (json['zapisnikOznaka'] ?? '').toString(),
      disciplinaNaziv: (json['disciplinaNaziv'] ?? '').toString(),
      cas1: _asDouble(json['cas1']),
      cas2: json['cas2'] == null ? null : _asDouble(json['cas2']),
      uporabljenaSredina: json['uporabljenaSredina'] == true,
      koncniCas: _asDouble(json['koncniCas']),
      osebnaPrvaPomoc: json['osebnaPrvaPomoc'] != false,
      skupinaZageAliMaticOpis:
          (json['skupinaZageAliMaticOpis'] ?? '').toString(),
      postavkeMeritev: postavke,
      varnostneKazni: varnost,
      suroveStanjeJson: surovo,
      tockeCas: _asInt(json['tockeCas']),
      tockeKakovost: _asInt(json['tockeKakovost']),
      skPlus: _asInt(json['skPlus']),
      skMinus: _asInt(json['skMinus']),
      skupajTock: _asInt(json['skupajTock']),
      nicTockZaNalogo: json['nicTockZaNalogo'] == true,
      razlogNicTock: (json['razlogNicTock'] ?? '').toString(),
      izgubaObracanjaLetve: json['izgubaObracanjaLetve'] == true,
      ostanekOdstopanjeMm: json['ostanekOdstopanjeMm'] is num
          ? (json['ostanekOdstopanjeMm'] as num).toDouble()
          : null,
      pritozba: json['pritozba'] == true,
      razlogPritozbe: (json['razlogPritozbe'] ?? '').toString(),
      sodnikIme: (json['sodnikIme'] ?? '').toString(),
      sodnikPriimek: (json['sodnikPriimek'] ?? '').toString(),
      sodnikEnota: (json['sodnikEnota'] ?? '').toString(),
      sodnikVloga: (json['sodnikVloga'] ?? '').toString(),
      podpisSodnikaBase64: json['podpisSodnikaBase64'] as String?,
      podpisTekmovalcaBase64: json['podpisTekmovalcaBase64'] as String?,
      casovniZigIso: (json['casovniZigIso'] ?? '').toString(),
      sinhronizirano: json['sinhronizirano'] == true,
    );
  }
}
