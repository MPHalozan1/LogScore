// ============================================================================
// FILE: lib/backend/tekmovanje_provider.dart
// ROLE: Osrednji upravljalec stanja (ChangeNotifier / Provider) za aplikacijo
//       SK-Evidenca. Upravlja življenjski cikel tekmovanj, perzistenco v
//       SharedPreferences, samodejno arhiviranje, lokalni HTTP strežnik,
//       obdelavo prijav sodnikov in zapisnikov iz ZGS-Sodnik, živo
//       sinhronizacijo z ločenim --live-tv oknom ter izvoz v Excel in PDF.
// LAYER & APP: SK-Evidenca, Backend (State Management & Business Orchestration)
// INBOUND CONNECTIONS:
//   - lib/main.dart (MultiProvider -> ChangeNotifierProvider(TekmovanjeProvider);
//     GozdarskaAplikacija context.select; onWindowClose -> shraniVsePredIzhodom)
//   - lib/backend.dart (re-export TekmovanjeProvider)
//   - lib/frontend/screens/* (home_screen.dart, dashboard_screen.dart,
//     vnos_tab.dart, config_tab.dart, staff_tab.dart, server_tab.dart,
//     live_tv_screen.dart -> LiveTvPogled & LiveTvWindowApp)
//   - lib/frontend/dialogs/zapisnik_detail_dialog.dart (izvoziZapisnikPDF)
//   - lib/frontend/widgets/custom_title_bar.dart & tactical_widgets.dart
//   - test/logscore_qa_suite_test.dart & test/server_api_test.dart & test/widget_test.dart
// OUTBOUND CONNECTIONS:
//   - lib/backend/local_server.dart (LocalServerManager, RezultatObdelave)
//   - lib/backend/models.dart (Tekmovanje, Tekmovalec, SodnikZGS, Oseba,
//     KonfiguracijaTekmovanja, PredlogaPravil, ZapisnikDiscipline,
//     ZadnjiLiveRezultat, DnevnikVnosa)
//   - lib/backend/pravilnik_presets.dart (TipTekmovanja, GostotaTabel,
//     kDisciplineNazivi, normalizirajDisciplinaId)
//   - lib/backend/excel_exporter.dart (ExcelExporter.izvoziVDatoteko)
//   - lib/backend/pdf_exporter.dart (PdfExporter.izvoziOsebniKartonPDF,
//     PdfExporter.izvoziUradniZapisnikPDF)
//   - package:shared_preferences/shared_preferences.dart
//   - dart:io (File za sk_evidenca_live_sync.json v Directory.systemTemp)
// CROSS-APP LINKS:
//   - obdelajPrijavoSodnika() <- LocalServerManager POST /api/sodnik/prijava
//     <- ZGS-Sodnik PovezavaProvider.poveziInOsvezi()
//   - obdelajPrejetiZapisnik() <- LocalServerManager POST /api/rezultat
//     <- ZGS-Sodnik PovezavaProvider.shraniInPosljiZapisnik()
//   - posodobiKonfiguracijo() poveča verzijaKonfiguracije -> ZGS-Sodnik
//     PovezavaProvider._izvediHeartbeat() (/api/ping) samodejno osveži pravila
// ============================================================================
//**************
// lib/backend/tekmovanje_provider.dart *
// Glavni upravljalec stanja aplikacije SK-Evidenca (Provider): *
// shramba tekmovanj, predlog pravil, obdelava zapisnikov iz ZGS-Sodnik, *
// ziva sinhronizacija za loceno TV okno ter klici izvoza v Excel/PDF *
//**************

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'database_helper.dart';
import 'excel_exporter.dart';
import 'local_server.dart';
import 'models.dart';
import 'pdf_exporter.dart';
import 'pravilnik_presets.dart';

// Glavni Provider stanja aplikacije SK-Evidenca.
// Sodelavci: LocalServerManager (lastništvo v polju server), ExcelExporter,
// PdfExporter ter vsi frontend zasloni.
class TekmovanjeProvider extends ChangeNotifier {
  // Ključi v SharedPreferences za trajno shranjevanje baze in nastavitev UI:
  // - 'tekmovanja_zgodovina': JSON seznam vseh objektov Tekmovanje (aktivnih in arhiviranih)
  // - 'ui_dark_mode': svetli/temni način glavnega okna
  // - 'ui_tv_dark_mode': neodvisni svetli/temni način za LiveTvPogled / LiveTvWindowApp
  // - 'ui_seed_color': ARGB int vrednost poudarne barve teme (privzeto gozdno zelena 0xFF2D6A4F)
  // - 'ui_table_density': indeks enum-a GostotaTabel (kompaktna/standardna/udobna)
  // - 'pravilnik_predloge': JSON seznam shranjenih uporabniških predlog pravil (PredlogaPravil)
  static const String _prefsTekmovanja = 'tekmovanja_zgodovina';
  static const String _prefsDark = 'ui_dark_mode';
  static const String _prefsTvDark = 'ui_tv_dark_mode';
  static const String _prefsColor = 'ui_seed_color';
  static const String _prefsDensity = 'ui_table_density';
  static const String _prefsTemplates = 'pravilnik_predloge';

  List<Tekmovanje> zgodovina = [];
  Tekmovanje? aktivnoTekmovanje;
  List<PredlogaPravil> predlogePravil = [];

  bool isDarkMode = false;
  bool isTvDarkMode = true;
  Color seedColor = const Color(0xFF2D6A4F);
  GostotaTabel gostotaTabel = GostotaTabel.standardna;
  bool hasUnsavedChanges = false;
  bool isStandaloneTvMode = false;

  // Zadnji prejeti rezultat in drseči seznam zadnjih 15 rezultatov za Live TV toast
  ZadnjiLiveRezultat? zadnjiLiveRezultat;
  List<ZadnjiLiveRezultat> zadnjiRezultatiFeed = [];
  String? zadnjiSyncHash;

  late LocalServerManager server;
  final DatabaseHelper _db = DatabaseHelper();
  final Set<String> _obdelaniClientUuids = {};
  final Set<String> _obdelaniPrvaPomocUuids = {};
  final bool _autoStartServer;
  Process? _liveTvProcess;

  // Konstruktor poveže vse povratne klice na LocalServerManager brez krožne
  // odvisnosti ter glede na isStandaloneTvMode bodisi naloži zgolj TV nastavitve
  // + live_sync JSON, bodisi celotno SQLite WAL bazo in omrežne vmesnike.
  // Parameter initAsync = false se uporablja v enotskih testih za sinhrono pripravo.
  TekmovanjeProvider({bool initAsync = true, this.isStandaloneTvMode = false})
      : _autoStartServer = initAsync {
    server = LocalServerManager(
      onScoreUpdate: obdelajPrejetiZapisnik,
      onJudgeLogin: obdelajPrijavoSodnika,
      onOfflineCompetitorSync: obdelajOfflineTekmovalca,
      onCompetitorTechUpdate: obdelajTehnikoTekmovalca,
      onPrvaPomocSubmit: obdelajPrvoPomoc,
      getTekmovalci: () => aktivnoTekmovanje?.tekmovalci ?? [],
      getPrvaPomocZapisniki: () => aktivnoTekmovanje?.prvaPomocZapisniki ?? [],
      getKonfiguracija: () => aktivnoTekmovanje?.konfiguracija ?? KonfiguracijaTekmovanja.lokalno(),
      getDatumTekme: () => aktivnoTekmovanje?.datum,
      getZadnjiLiveRezultat: () => zadnjiLiveRezultat,
      onStateChange: () => notifyListeners(),
    );
    if (initAsync) {
      if (isStandaloneTvMode) {
        naloziNastavitveSamoZaTv();
      } else {
        naloziPodatke();
      }
    }
  }

  // Omogoči odprtje WAL SQLite baze v pomnilniku za enotske teste.
  Future<void> initDatabase({bool inMemory = false, String? customPath}) async {
    await _db.open(inMemory: inMemory, customPath: customPath);
    final loadedUuids = await _db.loadAllClientUuids();
    _obdelaniClientUuids.addAll(loadedUuids);
  }

  DatabaseHelper get databaseHelper => _db;

  // Pot do začasne datoteke sk_evidenca_live_sync.json v sistemski mapi Temp
  // za medprocesno sinhronizacijo med glavnim oknom (zapisiLiveSyncDatoteko)
  // in ločenim --live-tv oknom LiveTvWindowApp (preberiLiveSyncDatoteko).
  static File get liveSyncFile =>
      File('${Directory.systemTemp.path}${Platform.pathSeparator}sk_evidenca_live_sync.json');

  void toggleTheme() {
    isDarkMode = !isDarkMode;
    _shraniNastavitveVmesnika();
    notifyListeners();
  }

  void toggleTvTheme() {
    isTvDarkMode = !isTvDarkMode;
    _shraniNastavitveVmesnika();
    notifyListeners();
  }

  void spremeniBarvoTeme(Color novaBarva) {
    seedColor = novaBarva;
    _shraniNastavitveVmesnika();
    notifyListeners();
  }

  void spremeniGostotoTabel(GostotaTabel nova) {
    gostotaTabel = nova;
    _shraniNastavitveVmesnika();
    notifyListeners();
  }

  // Enkratni zaganjalnik ločenega --live-tv okna (prepreči podvojena okna).
  Future<bool> odpriLocenoTvOkno() async {
    await zapisiLiveSyncDatoteko();
    try {
      if (_liveTvProcess != null) {
        // Če je proces še živ, ne odpiramo dvojnika
        final exitFut = _liveTvProcess!.exitCode;
        bool exited = false;
        await Future.any([
          exitFut.then((_) => exited = true),
          Future.delayed(const Duration(milliseconds: 50)),
        ]);
        if (!exited) {
          return false;
        }
        _liveTvProcess = null;
      }
      _liveTvProcess = await Process.start(
        Platform.resolvedExecutable,
        ['--live-tv'],
        mode: ProcessStartMode.detachedWithStdio,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  // Shrani vizualne nastavitve v SharedPreferences (_prefsDark, _prefsTvDark,
  // _prefsColor, _prefsDensity) brez blokiranja klicatelja.
  Future<void> _shraniNastavitveVmesnika() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsDark, isDarkMode);
      await prefs.setBool(_prefsTvDark, isTvDarkMode);
      await prefs.setInt(_prefsColor, seedColor.toARGB32());
      await prefs.setInt(_prefsDensity, gostotaTabel.index);
    } catch (_) {}
  }

  // Zagon za ločeno --live-tv okno: naloži le UI nastavitve in takoj prebere
  // sk_evidenca_live_sync.json (ne odpira zgodovine in ne skenira omrežja).
  Future<void> naloziNastavitveSamoZaTv() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      isDarkMode = prefs.getBool(_prefsDark) ?? false;
      isTvDarkMode = prefs.getBool(_prefsTvDark) ?? true;
      final cVal = prefs.getInt(_prefsColor);
      if (cVal != null) seedColor = Color(cVal);
    } catch (_) {}
    await preberiLiveSyncDatoteko();
    notifyListeners();
  }

  // Nalaganje vseh tekmovanj in predlog iz SQLite WAL baze (z enkratno migracijo
  // iz SharedPreferences, če je baza še prazna) ter UI nastavitev.
  // Vključuje samodejno arhiviranje tekmovanj, starejših od 180 dni,
  // in začetno zaznavo IPv4 vmesnikov prek server.osveziOmrezneVmesnike().
  Future<void> naloziPodatke() async {
    try {
      await _db.open();
      _obdelaniClientUuids
        ..clear()
        ..addAll(await _db.loadAllClientUuids());

      final prefs = await SharedPreferences.getInstance();
      isDarkMode = prefs.getBool(_prefsDark) ?? false;
      isTvDarkMode = prefs.getBool(_prefsTvDark) ?? true;
      final cVal = prefs.getInt(_prefsColor);
      if (cVal != null) seedColor = Color(cVal);
      final dIdx = prefs.getInt(_prefsDensity);
      if (dIdx != null && dIdx >= 0 && dIdx < GostotaTabel.values.length) {
        gostotaTabel = GostotaTabel.values[dIdx];
      }

      final dbPredloge = await _db.loadPredloge();
      if (dbPredloge.isNotEmpty) {
        predlogePravil = dbPredloge;
      } else {
        final predData = prefs.getString(_prefsTemplates);
        if (predData != null) {
          final List dec = jsonDecode(predData);
          predlogePravil = dec
              .whereType<Map>()
              .map((e) => PredlogaPravil.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (predlogePravil.isNotEmpty) {
            await _db.savePredloge(predlogePravil);
          }
        }
      }

      final dbTekmovanja = await _db.loadTekmovanja();
      bool migratedOrUpdated = false;
      if (dbTekmovanja.isNotEmpty) {
        zgodovina = dbTekmovanja;
      } else {
        final data = prefs.getString(_prefsTekmovanja);
        if (data != null) {
          final List dec = jsonDecode(data);
          zgodovina = dec
              .whereType<Map>()
              .map((e) => Tekmovanje.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (zgodovina.isNotEmpty) {
            migratedOrUpdated = true;
          }
        }
      }

      final zdaj = DateTime.now();
      // Pravilo 180-dnevnega arhiviranja: stara tekmovanja se samodejno
      // premaknejo v arhiv na ZacetniZaslon, da ostane aktivni seznam pregleden.
      for (final t in zgodovina) {
        if (!t.isArchived && zdaj.difference(t.datum).inDays > 180) {
          t.isArchived = true;
          migratedOrUpdated = true;
        }
      }
      if (migratedOrUpdated) {
        await shraniPodatkeZnotraj();
      }
      await server.osveziOmrezneVmesnike();
    } catch (_) {}
    notifyListeners();
  }

  // Zapiše zgodovino tekmovanj in predloge pravil v SQLite WAL bazo
  // (ter SharedPreferences varnostno kopijo), ponastavi hasUnsavedChanges
  // in posodobi live_sync datoteko za morebitno odprto --live-tv okno.
  Future<void> shraniPodatkeZnotraj() async {
    try {
      if (_db.isOpen) {
        await _db.saveTekmovanja(zgodovina);
        await _db.savePredloge(predlogePravil);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsTekmovanja,
        jsonEncode(zgodovina.map((e) => e.toJson()).toList()),
      );
      await prefs.setString(
        _prefsTemplates,
        jsonEncode(predlogePravil.map((e) => e.toJson()).toList()),
      );
      hasUnsavedChanges = false;
    } catch (_) {}
    await zapisiLiveSyncDatoteko();
  }

  Future<void> shraniPodatke() async {
    await shraniPodatkeZnotraj();
    notifyListeners();
  }

  // Označi neshranjene spremembe, takoj osveži UI (notifyListeners) in
  // asinhrono shrani podatke v ozadju (uporablja se med vnosom v ZavihekVnos
  // in ob prejemu API zapisnika brez zamrzovanja vmesnika).
  void posodobiPodatke() {
    hasUnsavedChanges = true;
    notifyListeners();
    shraniPodatkeZnotraj();
  }

  // Varno zapiranje iz potrdiIzhodIzAplikacije (custom_title_bar.dart):
  // zapiše vsa tekmovanja, UI nastavitve in po potrebi zaustavi HTTP strežnik.
  Future<void> shraniVsePredIzhodom() async {
    await shraniPodatkeZnotraj();
    await _shraniNastavitveVmesnika();
    if (server.isRunning || server.hotspot.isActive) {
      await server.stop(stopHotspot: true);
    }
    await _db.close();
    notifyListeners();
  }

  Future<void> zapriAktivnoTekmovanje() async {
    await shraniPodatkeZnotraj();
    if (server.isRunning) {
      await server.stop(stopHotspot: false);
    }
    aktivnoTekmovanje = null;
    notifyListeners();
  }

  // Zapiše posnetek aktivnega tekmovanja v začasno datoteko za ločeno TV okno.
  // ATOMSKI ZAPIS: Najprej zapiše v '<path>.tmp' z flush: true, nato prekopira
  // čez sk_evidenca_live_sync.json in pobriše .tmp, da --live-tv bralnik nikoli
  // ne prebere napol zapisanega JSON-a.
  Future<void> zapisiLiveSyncDatoteko() async {
    if (isStandaloneTvMode || aktivnoTekmovanje == null) return;
    try {
      final payload = jsonEncode({
        'timestamp': DateTime.now().toIso8601String(),
        'seedColor': seedColor.toARGB32(),
        'tekmovanje': aktivnoTekmovanje!.toJson(),
        'zadnjiLiveRezultat': zadnjiLiveRezultat?.toJson(),
        'zadnjiRezultatiFeed': zadnjiRezultatiFeed.map((e) => e.toJson()).toList(),
      });
      final tmp = File('${liveSyncFile.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.copy(liveSyncFile.path);
      if (await tmp.exists()) {
        await tmp.delete();
      }
    } catch (_) {}
  }

  // Branje žive sinhronizacije v ločenem oknu --live-tv (kliče LiveTvWindowApp
  // periodično vsakih ~1.5s). S primerjavo zadnjiSyncHash preskoči nespremenjeno
  // vsebino ter zavestno NE prepiše isTvDarkMode, da TV okno ohrani lastno temo.
  Future<void> preberiLiveSyncDatoteko() async {
    try {
      final file = liveSyncFile;
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.isEmpty || raw == zadnjiSyncHash) return;
      zadnjiSyncHash = raw;
      final dec = jsonDecode(raw) as Map<String, dynamic>;
      if (dec['tekmovanje'] is Map) {
        aktivnoTekmovanje = Tekmovanje.fromJson(Map<String, dynamic>.from(dec['tekmovanje'] as Map));
      }
      if (dec['zadnjiLiveRezultat'] is Map) {
        zadnjiLiveRezultat = ZadnjiLiveRezultat.fromJson(
          Map<String, dynamic>.from(dec['zadnjiLiveRezultat'] as Map),
        );
      }
      if (dec['zadnjiRezultatiFeed'] is List) {
        zadnjiRezultatiFeed = (dec['zadnjiRezultatiFeed'] as List)
            .whereType<Map>()
            .map((e) => ZadnjiLiveRezultat.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (dec['seedColor'] is int) seedColor = Color(dec['seedColor'] as int);
      notifyListeners();
    } catch (_) {}
  }

  //**************
  // Obdelava prijave sodnika iz mobilne aplikacije ZGS-Sodnik *
  // (POST /api/sodnik/prijava) *
  //**************
  // KLICATELJI: LocalServerManager (onJudgeLogin ob POST /api/sodnik/prijava)
  //             in obdelajPrejetiZapisnik (kadar zapisnik vsebuje objekt 'sodnik').
  // KAJ: Poišče sodnika po sodnikId ali imenu+priimku ter posodobi njegove
  //      podatke, dodeljene discipline, podpisBase64, ipNaslov in zadnjiPing
  //      ali pa doda novega SodnikZGS v aktivnoTekmovanje!.sodnikiZgs.
  // STRANSKI UČINKI: Pokliče posodobiPodatke() -> notifyListeners() + shranjevanje.
  void obdelajPrijavoSodnika(Map<String, dynamic> data, String clientIp) {
    if (aktivnoTekmovanje == null) return;
    final sid = (data['sodnikId'] ?? '').toString().trim();
    final ime = (data['ime'] ?? '').toString().trim();
    final priimek = (data['priimek'] ?? '').toString().trim();
    final enota = (data['enota'] ?? 'ZGS').toString().trim();
    final vloga = (data['vloga'] ?? 'Vodja discipline').toString().trim();
    final podpis = (data['podpisBase64'] ?? data['podpisSodnikaBase64'] ?? '').toString();
    final rawDisc = data['discipline'] ?? data['dodeljeneDiscipline'];
    final discList = (rawDisc is List)
        ? rawDisc.map((e) => normalizirajDisciplinaId(e.toString())).where((e) => e.isNotEmpty).toList()
        : <String>[];

    final sodniki = aktivnoTekmovanje!.sodnikiZgs;
    int idx = -1;
    if (sid.isNotEmpty) {
      idx = sodniki.indexWhere((s) => s.sodnikId == sid);
    }
    if (idx == -1 && (ime.isNotEmpty || priimek.isNotEmpty)) {
      idx = sodniki.indexWhere(
        (s) => s.ime.toLowerCase() == ime.toLowerCase() && s.priimek.toLowerCase() == priimek.toLowerCase(),
      );
    }

    if (idx != -1) {
      final obst = sodniki[idx];
      if (ime.isNotEmpty) obst.ime = ime;
      if (priimek.isNotEmpty) obst.priimek = priimek;
      if (enota.isNotEmpty) obst.enota = enota;
      if (vloga.isNotEmpty) obst.vloga = vloga;
      if (discList.isNotEmpty) obst.discipline = discList;
      if (podpis.isNotEmpty) obst.podpisBase64 = podpis;
      obst.ipNaslov = clientIp;
      obst.zadnjiPing = DateTime.now();
    } else {
      sodniki.add(
        SodnikZGS(
          sodnikId: sid.isNotEmpty ? sid : '${DateTime.now().microsecondsSinceEpoch}',
          ime: ime,
          priimek: priimek,
          enota: enota,
          vloga: vloga,
          discipline: discList,
          podpisBase64: podpis,
          ipNaslov: clientIp,
          zadnjiPing: DateTime.now(),
        ),
      );
    }
    posodobiPodatke();
  }

  // Varna sinhronizacija tekmovalca, dodanega na terenu brez povezave (POST /api/tekmovalec/offline).
  Map<String, dynamic> obdelajOfflineTekmovalca(Map<String, dynamic> data, String vir) {
    if (aktivnoTekmovanje == null) {
      return {'status': 'error', 'error': 'Ni aktivnega tekmovanja.'};
    }
    final localId = (data['localId'] ?? data['id'] ?? '').toString().trim();
    final ime = (data['ime'] ?? '').toString().trim();
    final priimek = (data['priimek'] ?? '').toString().trim();
    final ekipa = (data['ekipa'] ?? '').toString().trim();
    final reqSt = (data['startnaSt'] as num?)?.toInt() ?? 0;
    final steviloMatic = ((data['steviloMatic'] as num?)?.toInt() ?? 2).clamp(1, 2);
    final skupinaZage = ((data['skupinaZage'] as num?)?.toInt() ?? 2).clamp(1, 2);
    final imaPrvoPomoc = data['imaPrvoPomoc'] != false;
    final konfig = aktivnoTekmovanje!.konfiguracija;

    if (ime.isEmpty && priimek.isEmpty) {
      return {'status': 'error', 'error': 'Ime ali priimek tekmovalca sta obvezna.'};
    }

    // 1. Preveri, če tekmovalec z enakim imenom in priimkom že obstaja na tekmovanju
    final existingIdx = aktivnoTekmovanje!.tekmovalci.indexWhere(
      (tek) =>
          tek.ime.trim().toLowerCase() == ime.toLowerCase() &&
          tek.priimek.trim().toLowerCase() == priimek.toLowerCase(),
    );

    if (existingIdx != -1) {
      final obst = aktivnoTekmovanje!.tekmovalci[existingIdx];
      obst.tehnicniPregled.steviloMatic = steviloMatic;
      obst.tehnicniPregled.skupinaZage = skupinaZage;
      if (ekipa.isNotEmpty && obst.ekipa.trim().isEmpty) {
        obst.ekipa = ekipa;
      }
      posodobiPodatke();
      return {
        'status': 'ok',
        'matchedExisting': true,
        'localId': localId,
        'serverId': obst.id,
        'startnaSt': obst.startnaSt,
        'tekmovalec': obst.toApiJson(konfig),
      };
    }

    // 2. Dodaj novega tekmovalca z varno nekonfliktno štartno številko
    final zasedene = aktivnoTekmovanje!.tekmovalci.map((e) => e.startnaSt).toSet();
    final finalSt = (reqSt >= 1 && !zasedene.contains(reqSt))
        ? reqSt
        : naslednjaProstaStartnaStevilka();
    final newId = 'srv_${DateTime.now().microsecondsSinceEpoch}';
    final nov = Tekmovalec(
      id: newId,
      startnaSt: finalSt,
      ime: ime,
      priimek: priimek,
      ekipa: ekipa,
      izjavaPodpisana: false,
      tehnicniPregled: TehnicniPregledZage(
        skupinaZage: skupinaZage,
        steviloMatic: steviloMatic,
        imaPrvoPomoc: imaPrvoPomoc,
      ),
    );
    aktivnoTekmovanje!.tekmovalci.add(nov);
    aktivnoTekmovanje!.dnevnikSpremembe.insert(
      0,
      DnevnikVnosa(
        cas: DateTime.now(),
        sporocilo:
            'Dodan iz terena ($vir): #${nov.startnaSt} ${nov.ime} ${nov.priimek} — preveri podpis izjave o odgovornosti!',
        isWarning: true,
      ),
    );
    posodobiPodatke();
    return {
      'status': 'ok',
      'matchedExisting': false,
      'localId': localId,
      'serverId': nov.id,
      'startnaSt': nov.startnaSt,
      'tekmovalec': nov.toApiJson(konfig),
    };
  }

  // Posodobitev tehničnih podatkov žage s terena (POST /api/tekmovalec/tehnika).
  bool obdelajTehnikoTekmovalca(Map<String, dynamic> data, String vir) {
    if (aktivnoTekmovanje == null) return false;
    final id = (data['id'] ?? data['tekmovalecId'] ?? '').toString().trim();
    final st = (data['startnaSt'] as num?)?.toInt();
    Tekmovalec? t;
    if (id.isNotEmpty) {
      final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((tek) => tek.id == id);
      if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
    }
    if (t == null && st != null && !id.startsWith('lok_')) {
      final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((tek) => tek.startnaSt == st);
      if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
    }
    if (t == null) return false;

    if (data['steviloMatic'] is num) {
      t.tehnicniPregled.steviloMatic = (data['steviloMatic'] as num).toInt().clamp(1, 2);
    }
    if (data['skupinaZage'] is num) {
      t.tehnicniPregled.skupinaZage = (data['skupinaZage'] as num).toInt().clamp(1, 2);
    }
    posodobiPodatke();
    return true;
  }

  //**************
  // Obdelava elektronskega zapisnika iz POST /api/rezultat *
  // Vključuje samodejno ponastavitev točk obračanja letve na 0 ob *
  // izgubi matice/verige/pokrova pri Kombiniranem ali Preciznem rezu *
  //**************
  // KLICATELJ: LocalServerManager.onScoreUpdate ob POST /api/rezultat iz ZGS-Sodnik
  //            (PovezavaProvider.shraniInPosljiZapisnik / posljiRezultatDiscipline).
  // KAJ:
  //   1. Poišče tekmovalca po 'tekmovalecId'|'id' ali po 'startnaSt'.
  //   2. Posodobi točke/čas bodisi preko strukturiranega 'disciplinaId' + 'tocke'/'cas'
  //      bodisi preko neposrednih ključev ('obrLetve', 'kombRez', ...).
  //   3. Zgradi in shrani polni ZapisnikDiscipline.fromJson v t.zapisniki[discId].
  //   4. Če zapisnik vsebuje objekt 'sodnik', osveži evidenco prek obdelajPrijavoSodnika.
  //   5. PRAVILO PRAVILNIKA: Če je data['izgubaObracanjaLetve'] == true pri
  //      'komb_rez' ali 'prec_rez', ponastavi t.obrLetve = 0, nastavi
  //      t.izgubljenoObracanjeLetve = true in doda opozorilo (isWarning: true)
  //      v aktivnoTekmovanje!.dnevnikSpremembe.
  //   6. Vstavi nov ZadnjiLiveRezultat na začetek zadnjiRezultatiFeed (omejen na
  //      največ 15 zadnjih dogodkov) za toast pasico v LiveTvPogled / LiveTvWindowApp.
  // STRANSKI UČINKI: Pokliče posodobiPodatke() -> notifyListeners(), SharedPreferences
  //                  in zapis v sk_evidenca_live_sync.json.
  Future<RezultatObdelave> obdelajPrejetiZapisnik(Map<String, dynamic> data, String vir) async {
    if (aktivnoTekmovanje == null) {
      return RezultatObdelave(uspeh: false, sporocilo: 'Napaka: Ni aktivnega tekmovanja.');
    }

    try {
      // Idempotentnost: če client_uuid že obstaja v SQLite WAL ali pomnilniku,
      // ne ustvarimo dvojnika in takoj vrnemo 200 OK za praznjenje čakalne vrste.
      final clientUuid = (data['client_uuid'] ?? data['clientUuid'] ?? '').toString().trim();
      if (clientUuid.isNotEmpty) {
        final alreadyInMem = _obdelaniClientUuids.contains(clientUuid);
        final alreadyInDb = !alreadyInMem && await _db.hasClientUuid(clientUuid);
        if (alreadyInMem || alreadyInDb) {
          _obdelaniClientUuids.add(clientUuid);
          return RezultatObdelave(
            uspeh: true,
            duplikat: true,
            tekmovalecId: (data['tekmovalecId'] ?? data['id'] ?? '').toString().trim(),
            sporocilo: 'Zapisnik ($clientUuid) je že shranjen.',
          );
        }
      }
      Tekmovalec? t;
      final id = (data['tekmovalecId'] ?? data['id'] ?? '').toString().trim();
      final bool jeTerenskiLokId = id.startsWith('lok_');
      if (id.isNotEmpty) {
        final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((tek) => tek.id == id);
        if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
      }
      // Zaščita pred trkom štartnih številk za terenske (lok_*) tekmovalce:
      // Če ID začne z lok_ in ni najden na strežniku, nikoli slepo ne prepišemo
      // drugega tekmovalca po startnaSt, temveč ujemamo le po točnem imenu in priimku.
      if (t == null && jeTerenskiLokId) {
        final ime = (data['tekmovalecIme'] ?? '').toString().trim().toLowerCase();
        final priimek = (data['tekmovalecPriimek'] ?? '').toString().trim().toLowerCase();
        if (ime.isNotEmpty || priimek.isNotEmpty) {
          final idx = aktivnoTekmovanje!.tekmovalci.indexWhere(
            (tek) => tek.ime.trim().toLowerCase() == ime && tek.priimek.trim().toLowerCase() == priimek,
          );
          if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
        }
        if (t == null) {
          return RezultatObdelave(
            uspeh: false,
            sporocilo: 'Terenski tekmovalec ($id) še ni sinhroniziran prek /api/tekmovalec/offline.',
          );
        }
      } else if (t == null && data.containsKey('startnaSt')) {
        final st = (data['startnaSt'] as num?)?.toInt();
        if (st != null) {
          final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((tek) => tek.startnaSt == st);
          if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
        }
      }
      if (t == null) {
        return RezultatObdelave(
          uspeh: false,
          sporocilo: 'Napaka: Tekmovalec (ID: $id, št: ${data['startnaSt']}) ne obstaja.',
        );
      }

      String discId = normalizirajDisciplinaId((data['disciplinaId'] ?? data['kljucTocke'] ?? '').toString());
      final int? tockeVal = ((data['tocke'] ?? data['skupajTock']) as num?)?.toInt();
      final double? casVal = ((data['cas'] ?? data['koncniCas']) as num?)?.toDouble();

      // Posodobitev glede na strukturiran zapisnik ene discipline ali neposredna polja
      final List<String> spremenjeno = [];
      if (discId.isNotEmpty && tockeVal != null && !_vsebujeNeposredneKljucneTocke(data)) {
        _nastaviDisciplino(t, discId, tockeVal, casVal ?? 0.0);
        spremenjeno.add('${kDisciplineNazivi[discId] ?? discId}: $tockeVal t (${(casVal ?? 0.0).toStringAsFixed(2)}s)');
      } else {
        if (data.containsKey('obrLetve')) {
          t.obrLetve = (data['obrLetve'] as num).toInt();
          discId = discId.isEmpty ? 'obr_letve' : discId;
          spremenjeno.add('Obračanje letve: ${t.obrLetve}t');
        }
        if (data.containsKey('casObrLetve')) t.casObrLetve = (data['casObrLetve'] as num).toDouble();
        if (data.containsKey('kombRez')) {
          t.kombRez = (data['kombRez'] as num).toInt();
          discId = discId.isEmpty ? 'komb_rez' : discId;
          spremenjeno.add('Kombinirani rez: ${t.kombRez}t');
        }
        if (data.containsKey('casKombRez')) t.casKombRez = (data['casKombRez'] as num).toDouble();
        if (data.containsKey('precRez')) {
          t.precRez = (data['precRez'] as num).toInt();
          discId = discId.isEmpty ? 'prec_rez' : discId;
          spremenjeno.add('Precizni rez: ${t.precRez}t');
        }
        if (data.containsKey('casPrecRez')) t.casPrecRez = (data['casPrecRez'] as num).toDouble();
        if (data.containsKey('zasek')) {
          t.zasek = (data['zasek'] as num).toInt();
          discId = discId.isEmpty ? 'zasek' : discId;
          spremenjeno.add('Zasek: ${t.zasek}t');
        }
        if (data.containsKey('casZasek')) t.casZasek = (data['casZasek'] as num).toDouble();
        if (data.containsKey('klescenje')) {
          t.klescenje = (data['klescenje'] as num).toInt();
          discId = discId.isEmpty ? 'klescenje' : discId;
          spremenjeno.add('Kleščenje: ${t.klescenje}t');
        }
        if (data.containsKey('casKlescenje')) t.casKlescenje = (data['casKlescenje'] as num).toDouble();
        if (data.containsKey('balon')) {
          t.balon = (data['balon'] as num).toInt();
          discId = discId.isEmpty ? 'balon' : discId;
          spremenjeno.add('Balon: ${t.balon}t');
        }
        if (data.containsKey('casBalon')) t.casBalon = (data['casBalon'] as num).toDouble();
        if (data.containsKey('ocenaTezeHlodaKg')) {
          t.ocenaTezeHlodaKg = (data['ocenaTezeHlodaKg'] as num?)?.toDouble();
          discId = discId.isEmpty ? 'ocena_teze' : discId;
          spremenjeno.add('Ocena teže hloda: ${t.ocenaTezeHlodaKg} kg');
        }
        if (spremenjeno.isEmpty && discId.isNotEmpty && tockeVal != null) {
          _nastaviDisciplino(t, discId, tockeVal, casVal ?? 0.0);
          spremenjeno.add('${kDisciplineNazivi[discId] ?? discId}: $tockeVal t (${(casVal ?? 0.0).toStringAsFixed(2)}s)');
        }
      }

      // Shranimo celoten elektronski zapisnik, če vsebuje podrobnosti
      if (discId.isNotEmpty) {
        final zap = ZapisnikDiscipline.fromJson({
          ...data,
          if (clientUuid.isNotEmpty) 'client_uuid': clientUuid,
          'disciplinaId': discId,
          'tocke': tockeVal ?? t.tockeZaDisciplino(discId),
          'cas': casVal ?? t.casZaDisciplino(discId),
        });
        t.zapisniki[discId] = zap;
      }

      // Posodobimo ali dodamo sodnika v evidenco, če je poslan v zapisniku
      if (data['sodnik'] is Map) {
        final sMap = Map<String, dynamic>.from(data['sodnik'] as Map);
        if ((sMap['ime'] ?? '').toString().trim().isNotEmpty) {
          obdelajPrijavoSodnika({
            ...sMap,
            'discipline': [if (discId.isNotEmpty) discId],
          }, vir);
        }
      }

      // Pravilo Pravilnika: izpad matice/verige/pokrova pri Komb. ali Prec. rezu izniči Obračanje letve
      bool izgubaObr = false;
      if (data['izgubaObracanjaLetve'] == true &&
          (discId == 'komb_rez' || discId == 'prec_rez' || discId.isEmpty)) {
        izgubaObr = true;
        final prejsnjeTocke = t.obrLetve;
        t.obrLetve = 0;
        t.izgubljenoObracanjeLetve = true;
        final discNaziv = kDisciplineNazivi[discId] ?? discId;
        t.razlogIzgubeObrLetve =
            'Ponastavitev Obračanja letve na 0 t (prej $prejsnjeTocke t) zaradi izgube matice/verige/pokrova pri disciplini $discNaziv ($vir).';
        aktivnoTekmovanje!.dnevnikSpremembe.insert(
          0,
          DnevnikVnosa(
            cas: DateTime.now(),
            sporocilo: '#${t.startnaSt} ${t.ime} ${t.priimek}: ${t.razlogIzgubeObrLetve}',
            isWarning: true,
          ),
        );
        spremenjeno.add('OPOZORILO: OBR.LET. = 0t!');
      }

      // Posodobimo objekt za Live TV obvestilo in zgodovino rezultatov v živo
      final finalTocke = tockeVal ?? t.tockeZaDisciplino(discId);
      final finalCas = casVal ?? t.casZaDisciplino(discId);
      final novLive = ZadnjiLiveRezultat(
        dogodekId: '${DateTime.now().microsecondsSinceEpoch}',
        tekmovalecId: t.id,
        startnaSt: t.startnaSt,
        tekmovalecIme: '${t.ime} ${t.priimek}',
        ekipa: t.ekipa,
        disciplinaId: discId,
        disciplinaNaziv: kDisciplineNazivi[discId] ?? discId,
        tocke: finalTocke,
        cas: finalCas,
        sodnikIme: vir,
        opozoriloIzgubaLetve: izgubaObr,
        prejetoOb: DateTime.now(),
      );
      // Zgornja meja 15 zadnjih vnosov za prikaz traku obvestil v živo (LiveTvPogled / LiveTvWindowApp).
      zadnjiLiveRezultat = novLive;
      zadnjiRezultatiFeed.insert(0, novLive);
      if (zadnjiRezultatiFeed.length > 15) {
        zadnjiRezultatiFeed.removeRange(15, zadnjiRezultatiFeed.length);
      }

      if (_db.isOpen) {
        await shraniPodatkeZnotraj();
        if (clientUuid.isNotEmpty) {
          _obdelaniClientUuids.add(clientUuid);
          await _db.recordClientUuid(
            clientUuid: clientUuid,
            tekmovanjeId: aktivnoTekmovanje!.id,
            tekmovalecId: t.id,
            disciplinaId: discId,
          );
        }
        notifyListeners();
      } else {
        if (clientUuid.isNotEmpty) {
          _obdelaniClientUuids.add(clientUuid);
        }
        posodobiPodatke();
      }
      return RezultatObdelave(
        uspeh: true,
        sporocilo: '[$vir] -> #${t.startnaSt} ${t.ime} ${t.priimek} (${spremenjeno.join(", ")})',
        izgubaObracanjaLetveUveljavljena: izgubaObr,
        tekmovalecId: t.id,
      );
    } catch (e) {
      return RezultatObdelave(uspeh: false, sporocilo: 'Napaka pri obdelavi zapisnika: $e');
    }
  }

  //************************************************************************
  // Obdelava oddaje spletne forme Prva pomoč (POST /api/prva-pomoc)     *
  // z zaščito client_uuid idempotence ter zapisom v SQLite WAL.          *
  //************************************************************************
  Future<Map<String, dynamic>> obdelajPrvoPomoc(
    Map<String, dynamic> data,
    String vir,
  ) async {
    if (aktivnoTekmovanje == null) {
      return {'status': 'error', 'error': 'Ni aktivnega tekmovanja.'};
    }

    final clientUuid = (data['client_uuid'] ?? data['clientUuid'] ?? '').toString().trim();
    if (clientUuid.isNotEmpty) {
      final seen = _obdelaniPrvaPomocUuids.contains(clientUuid) ||
          await _db.hasPrvaPomocClientUuid(clientUuid);
      if (seen) {
        _obdelaniPrvaPomocUuids.add(clientUuid);
        return {
          'status': 'ok',
          'idempotent': true,
          'duplicate': true,
          'client_uuid': clientUuid,
          'info': 'Zapisnik Prve pomoči je že shranjen.',
        };
      }
    }

    Tekmovalec? t;
    final tid = (data['tekmovalecId'] ?? data['id'] ?? '').toString().trim();
    if (tid.isNotEmpty) {
      final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((tek) => tek.id == tid);
      if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
    }
    if (t == null && data['startnaSt'] is num) {
      final st = (data['startnaSt'] as num).toInt();
      final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((tek) => tek.startnaSt == st);
      if (idx != -1) t = aktivnoTekmovanje!.tekmovalci[idx];
    }
    if (t == null) {
      return {'status': 'error', 'error': 'Tekmovalec ni najden.'};
    }

    final zapisnik = PrvaPomocZapisnik(
      id: (data['id'] ?? '').toString().isNotEmpty
          ? data['id'].toString()
          : 'pp_${t.id}_${DateTime.now().microsecondsSinceEpoch}',
      clientUuid: clientUuid.isEmpty ? null : clientUuid,
      tekmovalecId: t.id,
      startnaSt: t.startnaSt,
      tekmovalecIme: '${t.ime} ${t.priimek}'.trim(),
      imaOsebnoPrvoPomoc: data['imaOsebnoPrvoPomoc'] != false,
      opravil: data['opravil'] != false,
      tocke: (data['tocke'] as num?)?.toInt() ?? 0,
      opomba: (data['opomba'] ?? '').toString().trim(),
      ocenjevalecIme: (data['ocenjevalecIme'] ?? vir).toString().trim(),
      ocenjevalecEnota: (data['ocenjevalecEnota'] ?? '').toString().trim(),
      podpisTekmovalca: (data['podpisTekmovalca'] ?? '').toString(),
      podpisOcenjevalca: (data['podpisOcenjevalca'] ?? '').toString(),
      casVpisa: DateTime.tryParse((data['casVpisa'] ?? '').toString()) ?? DateTime.now(),
    );

    // Posodobimo ali dodamo zapisnik prve pomoči za tekmovalca ter flag osebne 1. pomoči
    final existingIdx = aktivnoTekmovanje!.prvaPomocZapisniki
        .indexWhere((p) => p.tekmovalecId == t!.id);
    if (existingIdx != -1) {
      aktivnoTekmovanje!.prvaPomocZapisniki[existingIdx] = zapisnik;
    } else {
      aktivnoTekmovanje!.prvaPomocZapisniki.add(zapisnik);
    }
    t.tehnicniPregled.imaPrvoPomoc = zapisnik.imaOsebnoPrvoPomoc;

    aktivnoTekmovanje!.dnevnikSpremembe.insert(
      0,
      DnevnikVnosa(
        cas: DateTime.now(),
        sporocilo:
            'Prva pomoč (#${t.startnaSt} ${t.ime} ${t.priimek}): ${zapisnik.opravil ? 'OPRAVIL' : 'NI OPRAVIL'} (${zapisnik.tocke} t) • ${zapisnik.ocenjevalecIme}',
      ),
    );

    if (clientUuid.isNotEmpty) {
      _obdelaniPrvaPomocUuids.add(clientUuid);
    }
    if (_db.isOpen) {
      await shraniPodatkeZnotraj();
      await _db.savePrvaPomocZapisnik(aktivnoTekmovanje!.id, zapisnik);
      notifyListeners();
    } else {
      posodobiPodatke();
    }

    return {
      'status': 'ok',
      'idempotent': false,
      'duplicate': false,
      'tekmovalecId': t.id,
      'startnaSt': t.startnaSt,
      'tekmovalecIme': '${t.ime} ${t.priimek}',
      'opravil': zapisnik.opravil,
    };
  }

  bool _vsebujeNeposredneKljucneTocke(Map<String, dynamic> data) {
    return data.containsKey('obrLetve') ||
        data.containsKey('kombRez') ||
        data.containsKey('precRez') ||
        data.containsKey('zasek') ||
        data.containsKey('klescenje') ||
        data.containsKey('balon') ||
        data.containsKey('ocenaTezeHlodaKg');
  }

  void _nastaviDisciplino(Tekmovalec t, String discId, int tocke, double cas) {
    switch (discId) {
      case 'obr_letve':
        t.obrLetve = tocke;
        if (cas > 0) t.casObrLetve = cas;
        break;
      case 'komb_rez':
        t.kombRez = tocke;
        if (cas > 0) t.casKombRez = cas;
        break;
      case 'prec_rez':
        t.precRez = tocke;
        if (cas > 0) t.casPrecRez = cas;
        break;
      case 'zasek':
        t.zasek = tocke;
        if (cas > 0) t.casZasek = cas;
        break;
      case 'klescenje':
        t.klescenje = tocke;
        if (cas > 0) t.casKlescenje = cas;
        break;
      case 'balon':
        t.balon = tocke;
        if (cas > 0) t.casBalon = cas;
        break;
      case 'ocena_teze':
        t.ocenaTezeHlodaKg = cas > 0 ? cas : tocke.toDouble();
        break;
    }
  }

  // Upravljanje konfiguracije in predlog pravil z inkrementiranjem verzije za sinhronizacijo:
  // ZGS-Sodnik prek /api/ping ('konfigVerzija') zazna povečano verzijaKonfiguracije
  // in samodejno prenese nova pravila z GET /api/konfiguracija.
  void posodobiKonfiguracijo(KonfiguracijaTekmovanja novaKonfig) {
    if (aktivnoTekmovanje == null) return;
    final prejsnjaVerzija = aktivnoTekmovanje!.konfiguracija.verzijaKonfiguracije;
    if (novaKonfig.tip == TipTekmovanja.drzavno) {
      novaKonfig.uveljaviDrzavnaPravila();
    }
    novaKonfig.verzijaKonfiguracije = prejsnjaVerzija + 1;
    novaKonfig.posodobljenoOb = DateTime.now();
    aktivnoTekmovanje!.konfiguracija = novaKonfig;
    posodobiPodatke();
  }

  void shraniPredlogoPravil(String imePredloge, KonfiguracijaTekmovanja konfig) {
    predlogePravil.add(
      PredlogaPravil(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        imePredloge: imePredloge.trim(),
        konfiguracija: konfig.copyWith(),
      ),
    );
    posodobiPodatke();
  }

  void izbrisiPredlogoPravil(String id) {
    predlogePravil.removeWhere((p) => p.id == id);
    posodobiPodatke();
  }

  // Ustvarjanje novega tekmovanja (z možnostjo ohranitve že dodeljenih štartnih številk)
  void ustvariNovoTekmovanje(
    DateTime datum,
    List<SodnikZGS> sodniki,
    List<Oseba> delavci,
    List<Tekmovalec> zacasni, {
    KonfiguracijaTekmovanja? konfiguracija,
    bool izzrebajStartneStevilke = true,
  }) {
    if (izzrebajStartneStevilke) {
      zacasni.shuffle();
      for (int i = 0; i < zacasni.length; i++) {
        zacasni[i].startnaSt = i + 1;
      }
    } else {
      int maxSt = 0;
      for (final t in zacasni) {
        if (t.startnaSt > maxSt) maxSt = t.startnaSt;
      }
      for (final t in zacasni) {
        if (t.startnaSt <= 0) {
          maxSt++;
          t.startnaSt = maxSt;
        }
      }
    }

    aktivnoTekmovanje = Tekmovanje(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      datum: datum,
      konfiguracija: konfiguracija ?? KonfiguracijaTekmovanja.lokalno(),
      sodnikiZgs: sodniki,
      delavci: delavci,
      tekmovalci: zacasni,
    );
    zgodovina.insert(0, aktivnoTekmovanje!);
    shraniPodatke();
  }

  void odpriTekmovanje(Tekmovanje t) {
    aktivnoTekmovanje = t;
    zadnjiLiveRezultat = null;
    zadnjiRezultatiFeed.clear();
    notifyListeners();
    zapisiLiveSyncDatoteko();
    if (_autoStartServer && !isStandaloneTvMode && !server.isRunning) {
      unawaited(server.zazeniVseSamodejno());
    }
  }

  void izbrisiTekmovanje(Tekmovanje t) {
    zgodovina.remove(t);
    if (aktivnoTekmovanje == t) {
      aktivnoTekmovanje = null;
    }
    shraniPodatke();
  }

  void spremeniStatusArhiva(Tekmovanje t, bool arhiviraj) {
    t.isArchived = arhiviraj;
    shraniPodatke();
  }

  // Menjava štartnih številk med dvema tekmovalcema
  void zamenjajStartneStevilke(String id1, int novaSt) {
    if (aktivnoTekmovanje == null) return;
    final t1 = aktivnoTekmovanje!.tekmovalci.firstWhere((t) => t.id == id1);
    final t2Index = aktivnoTekmovanje!.tekmovalci.indexWhere((t) => t.startnaSt == novaSt && t.id != id1);
    if (t2Index != -1) {
      aktivnoTekmovanje!.tekmovalci[t2Index].startnaSt = t1.startnaSt;
    }
    t1.startnaSt = novaSt;
    shraniPodatke();
  }

  // Dodajanje popolnega digitalno prijavljenega tekmovalca
  void dodajTekmovalca(Tekmovalec novi) {
    if (aktivnoTekmovanje == null) return;
    if (novi.startnaSt <= 0) {
      novi.startnaSt = naslednjaProstaStartnaStevilka();
    }
    aktivnoTekmovanje!.tekmovalci.add(novi);
    shraniPodatke();
  }

  // Posodobitev tekmovalca po ureditvi v digitalnem registracijskem dialogu
  void posodobiTekmovalca(Tekmovalec posodobljen) {
    if (aktivnoTekmovanje == null) return;
    final idx = aktivnoTekmovanje!.tekmovalci.indexWhere((t) => t.id == posodobljen.id);
    if (idx != -1) {
      aktivnoTekmovanje!.tekmovalci[idx] = posodobljen;
      shraniPodatke();
    }
  }

  void odstraniTekmovalcaIzTekme(String id) {
    if (aktivnoTekmovanje == null) return;
    aktivnoTekmovanje!.tekmovalci.removeWhere((t) => t.id == id);
    shraniPodatke();
  }

  int naslednjaProstaStartnaStevilka([List<Tekmovalec>? opcijskiSeznam]) {
    final seznam = opcijskiSeznam ?? aktivnoTekmovanje?.tekmovalci ?? [];
    if (seznam.isEmpty) return 1;
    final zasedene = seznam.map((t) => t.startnaSt).toSet();
    int st = 1;
    while (zasedene.contains(st)) {
      st++;
    }
    return st;
  }

  // Upravljanje sodnikov ZGS in delavcev/redarjev
  void dodajAliPosodobiSodnika(SodnikZGS sodnik) {
    if (aktivnoTekmovanje == null) return;
    final idx = aktivnoTekmovanje!.sodnikiZgs.indexWhere((s) => s.sodnikId == sodnik.sodnikId);
    if (idx != -1) {
      aktivnoTekmovanje!.sodnikiZgs[idx] = sodnik;
    } else {
      aktivnoTekmovanje!.sodnikiZgs.add(sodnik);
    }
    shraniPodatke();
  }

  void odstraniSodnika(SodnikZGS sodnik) {
    aktivnoTekmovanje?.sodnikiZgs.removeWhere((s) => s.sodnikId == sodnik.sodnikId);
    shraniPodatke();
  }

  void dodajDelavca(Oseba oseba) {
    aktivnoTekmovanje?.delavci.add(oseba);
    shraniPodatke();
  }

  void posodobiDelavca(Oseba oseba) {
    if (aktivnoTekmovanje == null) return;
    final idx = aktivnoTekmovanje!.delavci.indexWhere((d) => d.id == oseba.id);
    if (idx != -1) {
      aktivnoTekmovanje!.delavci[idx] = oseba;
      shraniPodatke();
    }
  }

  void odstraniDelavca(Oseba oseba) {
    aktivnoTekmovanje?.delavci.removeWhere((d) => d.id == oseba.id);
    shraniPodatke();
  }

  // Izvoz rezultatov v Excel in PDF
  Future<String?> izvoziVExcel() async {
    if (aktivnoTekmovanje == null) return null;
    return ExcelExporter.izvoziVDatoteko(aktivnoTekmovanje!);
  }

  Future<String?> izvoziPDFZaTekmovalca(Tekmovalec t) async {
    if (aktivnoTekmovanje == null) return null;
    return PdfExporter.izvoziOsebniKartonPDF(t, aktivnoTekmovanje!);
  }

  Future<String?> izvoziZapisnikPDF(Tekmovalec t, {String? disciplinaId}) async {
    if (aktivnoTekmovanje == null) return null;
    return PdfExporter.izvoziUradniZapisnikPDF(t, aktivnoTekmovanje!, disciplinaId: disciplinaId);
  }
}
