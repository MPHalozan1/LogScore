// ============================================================================
// FILE: zgs_sodnik/lib/backend/povezava_backend.dart
// ROLE: Central ChangeNotifier state store & offline-first sync engine for
//       ZGS-Sodnik: manages Hotspot HTTP communication with SK-Evidenca,
//       QR pairing parsing, judge profile, rules configuration, competitor
//       merging, local JSON persistence, and background retry queue.
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - main.dart: MultiProvider instantiates PovezavaProvider; _ZacetniUsmerjevalnik
//     watches jeNalozeno, sodnik.jeVeljaven, preskocenaPrijava.
//   - frontend/povezava_frontend.dart (PovezavaZaslon): saves settings, calls
//     poveziInOsvezi(), shraniKonfiguracijo(), shraniProfilSodnika().
//   - frontend/qr_scanner_screen.dart (QrScannerScreen): calls
//     PovezavaProvider.parsirajQrKodo(raw).
//   - frontend/domov_frontend.dart (DomovZaslon): calls poveziInOsvezi(),
//     posljiCakajoceRezultate(), izberiTekmovalca(), togglePrikaziVseDiscipline(),
//     dodajAliUrediTekmovalcaLokalno(), posodobiTehnikoTekmovalca().
//   - frontend/podpis_dialog_frontend.dart (PodpisZakljucekDialog): calls
//     shraniInPosljiZapisnik(koncniZapisnik).
//   - All 6 discipline screens & PdfPorocilaZaslon: read konfiguracija,
//     izbranTekmovalec, pridobiZapisnik(), zapisnikiZaTekmovalca().
// OUTBOUND CONNECTIONS:
//   - package:http (HTTP REST calls to SK-Evidenca LocalServerManager)
//   - SharedPreferences keys:
//       'srv_ip', 'srv_port', 'srv_pin', 'srv_sodnik', 'sodnik_profil_json',
//       'konfiguracija_pravil_json', 'cached_tekmovalci', 'cached_queue',
//       'cached_zapisniki_json', 'ui_dark_mode', 'ui_seed_color'
//   - File backup: '<getApplicationDocumentsDirectory()>/zgs_zapisniki.json'
// CROSS-APP LINKS:
//   - SK-Evidenca LocalServerManager (SK-Evidenca/lib/backend/local_server.dart):
//       QR payload <- judgeQrPayload
//       POST /api/sodnik/prijava, GET /api/ping, GET /api/konfiguracija,
//       GET /api/tekmovalci, POST /api/rezultat.
//   - SK-Evidenca TekmovanjeProvider.obdelajPrejetiZapisnik +
//       ZapisnikDiscipline.fromJson (consumes POST /api/rezultat payload).
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'wifi_auto_connector.dart';

// Central application state provider for connection, judge profile, rules,
// competitors, signed digital sheets (lokalniZapisniki), and offline sync queue.
class PovezavaProvider extends ChangeNotifier {
  // Nastavitve za povezavo na računalnikov Hotspot
  String ipNaslov = '192.168.137.1';
  String port = '8080';
  String pin = '1234';
  String wifiSsid = '';
  String wifiPassword = '';

  // Profil sodnika in konfiguracija pravil tekmovanja
  SodnikProfil sodnik = const SodnikProfil();
  KonfiguracijaPravil konfiguracija = const KonfiguracijaPravil();
  bool prikaziVseDiscipline = false;

  // Stanje povezave in uporabniškega vmesnika
  bool jePovezano = false;
  bool jeNalozeno = false;
  bool preskocenaPrijava = false;
  bool seNalaga = false;
  String zadnjaNapaka = '';
  DateTime? zadnjaSinhronizacija;
  int _zadnjaVerzijaKonfig = 0;
  int _zadnjeSteviloTekmovalcev = -1;
  bool isDarkMode = false;
  Color seedColor = const Color(0xFF2D6A4F);

  // Seznam tekmovalcev in trenutno izbrani tekmovalec
  List<TekmovalecModel> tekmovalci = <TekmovalecModel>[];
  TekmovalecModel? izbranTekmovalec;

  // Lokalni shranjeni zapisniki po ključu '${tekmovalecId}_${disciplinaId}'
  Map<String, MeritveniZapisnik> lokalniZapisniki =
      <String, MeritveniZapisnik>{};

  // Čakalna vrsta za rezultate, če v gozdu za trenutek pade Wi-Fi povezava
  List<Map<String, dynamic>> cakajociRezultati = <Map<String, dynamic>>[];

  final bool _avtoSyncOmogocen;
  bool _rocnoPosodobljeneNastavitve = false;
  Timer? _syncTimer;
  Timer? _heartbeatTimer;

  PovezavaProvider({bool avtoSync = true, bool initAsync = true})
      : _avtoSyncOmogocen = avtoSync {
    if (initAsync) {
      naloziNastavitve();
    } else {
      jeNalozeno = true;
    }
  }

  // Povratno združljiv getter za prikaz imena sodnika
  String get imeSodnika => sodnik.polnoIme;

  // Vrne seznam disciplin glede na dodelitev sodnika, aktivnost v konfiguraciji in preklop za vse
  List<DisciplinaInfo> get aktivneDiscipline {
    if (prikaziVseDiscipline) {
      return DisciplinaInfo.vseDiscipline;
    }
    final omogocene = DisciplinaInfo.vseDiscipline
        .where((d) => konfiguracija.jeDisciplinaAktivna(d.id))
        .toList();
    final osnova = omogocene.isEmpty ? DisciplinaInfo.vseDiscipline : omogocene;
    if (sodnik.dodeljeneDiscipline.isEmpty) {
      return osnova;
    }
    final filtrirane = osnova
        .where((d) => sodnik.dodeljeneDiscipline.contains(d.id))
        .toList();
    return filtrirane.isEmpty ? osnova : filtrirane;
  }

  void preskociPrvoPrijavo() {
    preskocenaPrijava = true;
    notifyListeners();
  }

  // Parses the JSON QR payload generated by SK-Evidenca's
  // LocalServerManager.judgeQrPayload ({"ip", "port", "pin", "ssid", "wifiPass"}).
  // Called by QrScannerScreen (frontend/qr_scanner_screen.dart).
  // Returns null if JSON is malformed or 'ip' is empty.
  static ({String ip, String port, String pin, String ssid, String wifiPass})?
      parsirajQrKodo(String raw) {
    try {
      final dec = jsonDecode(raw.trim());
      if (dec is! Map) return null;
      final ip = (dec['ip'] ?? '').toString().trim();
      final port = (dec['port'] ?? '8080').toString().trim();
      final pin = (dec['pin'] ?? '').toString().trim();
      final ssid = (dec['ssid'] ?? '').toString().trim();
      final wifiPass =
          (dec['wifiPass'] ?? dec['password'] ?? '').toString().trim();
      if (ip.isEmpty) return null;
      return (
        ip: ip,
        port: port.isEmpty ? '8080' : port,
        pin: pin,
        ssid: ssid,
        wifiPass: wifiPass,
      );
    } catch (_) {
      return null;
    }
  }

  // Ključ za shranjevanje zapisnika v lokalni slovar
  String kljucZapisnika(String tekmovalecId, String disciplinaId) =>
      '${tekmovalecId}_$disciplinaId';

  // Vrne obstoječ zapisnik za tekmovalca in disciplino, če obstaja
  MeritveniZapisnik? pridobiZapisnik(
    String tekmovalecId,
    String disciplinaId,
  ) {
    return lokalniZapisniki[kljucZapisnika(tekmovalecId, disciplinaId)];
  }

  // Vrne vse shranjene zapisnike za posameznega tekmovalca
  List<MeritveniZapisnik> zapisnikiZaTekmovalca(String tekmovalecId) {
    final seznam = lokalniZapisniki.values
        .where((z) => z.tekmovalecId == tekmovalecId)
        .toList();
    seznam.sort((a, b) {
      final idxA = DisciplinaInfo.vseDiscipline
          .indexWhere((d) => d.id == a.disciplinaId);
      final idxB = DisciplinaInfo.vseDiscipline
          .indexWhere((d) => d.id == b.disciplinaId);
      return idxA.compareTo(idxB);
    });
    return seznam;
  }

  // Preklopi prikaz med dodeljenimi in vsemi 6 disciplinami
  void togglePrikaziVseDiscipline() {
    prikaziVseDiscipline = !prikaziVseDiscipline;
    notifyListeners();
  }

  // Preklop med temnim in svetlim načinom ter shranjevanje izbire
  Future<void> toggleTheme() async {
    isDarkMode = !isDarkMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ui_dark_mode', isDarkMode);
    } catch (_) {}
  }

  // Sprememba barvne teme ter shranjevanje izbire
  Future<void> spremeniBarvo(Color c) async {
    seedColor = c;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('ui_seed_color', c.toARGB32());
    } catch (_) {}
  }

  // Izbira aktivnega tekmovalca za ocenjevanje
  void izberiTekmovalca(TekmovalecModel? t) {
    izbranTekmovalec = t;
    notifyListeners();
  }

  // Transliterates Slovenian/Croatian diacritics (č,š,ž,ć,đ) to plain ASCII
  // so Dart's HttpClient never throws FormatException on non-ISO-8859-1 HTTP header values.
  // Matches SK-Evidenca LocalServerManager._varniHeader decoding.
  String _varnoImeZaHeader(String tekst) {
    return tekst
        .replaceAll('č', 'c')
        .replaceAll('š', 's')
        .replaceAll('ž', 'z')
        .replaceAll('ć', 'c')
        .replaceAll('đ', 'd')
        .replaceAll('Č', 'C')
        .replaceAll('Š', 'S')
        .replaceAll('Ž', 'Z')
        .replaceAll('Ć', 'C')
        .replaceAll('Đ', 'D');
  }

  // Standard HTTP headers sent to every protected SK-Evidenca /api/* endpoint:
  // - Authorization: Bearer <pin> (validated by LocalServerManager._jePinVeljaven)
  // - X-Judge-Id / X-Judge-Name / X-Judge-Unit / X-Judge-Role (ASCII-safe metadata
  //   logged in LocalServerManager.registrirajNapravo for live device monitoring).
  Map<String, String> get _headers => <String, String>{
        'Content-Type': 'application/json; charset=utf-8',
        'Authorization': 'Bearer ${pin.trim()}',
        'X-Judge-Id': _varnoImeZaHeader(sodnik.sodnikId.trim()),
        'X-Judge-Name': _varnoImeZaHeader(imeSodnika.trim()),
        'X-Judge-Unit': _varnoImeZaHeader(sodnik.enota.trim()),
        'X-Judge-Role': _varnoImeZaHeader(sodnik.vloga.trim()),
      };

  // Osnovni URL strežnika
  String get _baseUrl => 'http://${ipNaslov.trim()}:${port.trim()}';

  // Starts or stops the 20-second periodic auto-sync timer (_syncTimer)
  // that drains cakajociRezultati via posljiCakajoceRezultate() whenever
  // offline submissions are queued and _avtoSyncOmogocen is true.
  void _osveziAvtoSyncCasovnik() {
    if (!_avtoSyncOmogocen || cakajociRezultati.isEmpty) {
      _syncTimer?.cancel();
      _syncTimer = null;
      return;
    }
    _syncTimer ??= Timer.periodic(const Duration(seconds: 20), (_) {
      if (cakajociRezultati.isNotEmpty && !seNalaga) {
        posljiCakajoceRezultate();
      }
    });
  }

  // Starts/restarts the 18-second heartbeat timer (_heartbeatTimer) after a
  // successful poveziInOsvezi() connection.
  void _zazeniHeartbeat() {
    if (!_avtoSyncOmogocen) return;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 18), (_) {
      if (!seNalaga) {
        _izvediHeartbeat();
      }
    });
  }

  // Periodic 18-second background poll against SK-Evidenca GET /api/ping
  // (4 s timeout). Checks 'konfigVerzija' and 'steviloTekmovalcev':
  // - If device was offline or konfigVerzija changed -> calls _prenesiKonfiguracijo().
  // - If device was offline or steviloTekmovalcev changed -> calls naloziTekmovalceIzStreznika().
  // - If cakajociRezultati is non-empty -> flushes queue via posljiCakajoceRezultate().
  // - On HTTP 401 or network error -> marks jePovezano = false and notifies UI.
  Future<void> _izvediHeartbeat() async {
    try {
      final uri = Uri.parse('$_baseUrl/api/ping');
      final res = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final wasOffline = !jePovezano;
        jePovezano = true;
        zadnjaNapaka = '';
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          final novaVerzija = (decoded['konfigVerzija'] as num?)?.toInt() ?? 0;
          final novoStTekm = (decoded['steviloTekmovalcev'] as num?)?.toInt() ?? -1;
          if (wasOffline || novaVerzija != _zadnjaVerzijaKonfig) {
            _zadnjaVerzijaKonfig = novaVerzija;
            await _prenesiKonfiguracijo();
          }
          if (wasOffline || novoStTekm != _zadnjeSteviloTekmovalcev) {
            _zadnjeSteviloTekmovalcev = novoStTekm;
            await naloziTekmovalceIzStreznika();
          }
        }
        if (cakajociRezultati.isNotEmpty) {
          await posljiCakajoceRezultate();
        }
        zadnjaSinhronizacija = DateTime.now();
        notifyListeners();
      } else if (res.statusCode == 401) {
        jePovezano = false;
        notifyListeners();
      }
    } catch (_) {
      if (jePovezano) {
        jePovezano = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _syncTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    super.dispose();
  }

  // Loads all persisted local state on startup from SharedPreferences and
  // <appDocs>/zgs_zapisniki.json, then activates _syncTimer if needed.
  // SIDE EFFECTS:
  // - Reads SharedPreferences keys: 'srv_ip', 'srv_port', 'srv_pin',
  //   'ui_dark_mode', 'ui_seed_color', 'sodnik_profil_json' (with legacy
  //   'srv_sodnik' fallback), 'konfiguracija_pravil_json', 'cached_tekmovalci',
  //   'cached_queue', and delegates 'cached_zapisniki_json' / file backup to
  //   _naloziLokalneZapisnike(prefs).
  // - Generates sodnikId if empty; skips overwriting if _rocnoPosodobljeneNastavitve.
  // - Sets jeNalozeno = true and calls notifyListeners() so _ZacetniUsmerjevalnik
  //   in main.dart leaves the loading spinner.
  Future<void> naloziNastavitve() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_rocnoPosodobljeneNastavitve) {
        jeNalozeno = true;
        notifyListeners();
        return;
      }
      ipNaslov = prefs.getString('srv_ip') ?? '192.168.137.1';
      port = prefs.getString('srv_port') ?? '8080';
      pin = prefs.getString('srv_pin') ?? '1234';
      wifiSsid = prefs.getString('srv_wifi_ssid') ?? '';
      wifiPassword = prefs.getString('srv_wifi_pass') ?? '';
      isDarkMode = prefs.getBool('ui_dark_mode') ?? false;
      final savedColor = prefs.getInt('ui_seed_color');
      if (savedColor != null) {
        seedColor = Color(savedColor);
      }

      // Naloži profil sodnika (ali pretvori staro ime sodnika)
      final profilJson = prefs.getString('sodnik_profil_json');
      if (profilJson != null && profilJson.isNotEmpty) {
        try {
          sodnik = SodnikProfil.fromJson(
            Map<String, dynamic>.from(jsonDecode(profilJson) as Map),
          );
        } catch (_) {}
      } else {
        final staroIme = prefs.getString('srv_sodnik');
        if (staroIme != null && staroIme.trim().isNotEmpty) {
          final deli = staroIme.trim().split(RegExp(r'\s+'));
          sodnik = SodnikProfil(
            sodnikId: SodnikProfil.generirajId(),
            ime: deli.first,
            priimek: deli.length > 1 ? deli.sublist(1).join(' ') : '',
          );
        }
      }
      if (sodnik.sodnikId.isEmpty) {
        sodnik = sodnik.copyWith(sodnikId: SodnikProfil.generirajId());
      }

      // Naloži shranjeno konfiguracijo pravil tekmovanja
      final konfJson = prefs.getString('konfiguracija_pravil_json');
      if (konfJson != null && konfJson.isNotEmpty) {
        try {
          konfiguracija = KonfiguracijaPravil.fromJson(
            Map<String, dynamic>.from(jsonDecode(konfJson) as Map),
          );
        } catch (_) {}
      }

      // Naloži predpomnjene tekmovalce
      final cachedTekmovalci = prefs.getString('cached_tekmovalci');
      if (cachedTekmovalci != null) {
        try {
          final decoded = jsonDecode(cachedTekmovalci) as List<dynamic>;
          tekmovalci = decoded
              .map(
                (e) => TekmovalecModel.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList();
          if (tekmovalci.isNotEmpty) {
            izbranTekmovalec = tekmovalci.first;
          }
        } catch (_) {}
      }

      // Naloži čakajoče rezultate
      final cachedQueue = prefs.getString('cached_queue');
      if (cachedQueue != null) {
        try {
          final decodedQueue = jsonDecode(cachedQueue) as List<dynamic>;
          cakajociRezultati = decodedQueue
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        } catch (_) {}
      }

      // Naloži lokalne podpisane zapisnike (datoteka ali SharedPreferences)
      await _naloziLokalneZapisnike(prefs);
      _osveziAvtoSyncCasovnik();
      jeNalozeno = true;
      notifyListeners();
      if (_avtoSyncOmogocen && ipNaslov.trim().isNotEmpty) {
        unawaited(_samodejnaPovezavaObZagonu());
      }
    } catch (_) {
      jeNalozeno = true;
      notifyListeners();
    }
  }

  Future<void> _samodejnaPovezavaObZagonu() async {
    await WifiAutoConnector.bindExistingWifi();
    if (!jePovezano && !seNalaga && sodnik.jeVeljaven) {
      await _izvediHeartbeat();
      if (jePovezano) {
        _zazeniHeartbeat();
      }
    }
  }

  // Restores signed MeritveniZapisnik map preferring the dedicated file backup
  // '<getApplicationDocumentsDirectory()>/zgs_zapisniki.json' (survives larger
  // base64 signatures reliably), falling back to SharedPreferences
  // 'cached_zapisniki_json' if the file does not exist.
  Future<void> _naloziLokalneZapisnike(SharedPreferences prefs) async {
    String? rawJson;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final datoteka = File('${dir.path}/zgs_zapisniki.json');
      if (await datoteka.exists()) {
        rawJson = await datoteka.readAsString();
      }
    } catch (_) {}

    rawJson ??= prefs.getString('cached_zapisniki_json');
    if (rawJson == null || rawJson.isEmpty) return;

    try {
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final mapa = <String, MeritveniZapisnik>{};
      decoded.forEach((k, v) {
        if (v is Map) {
          mapa[k] = MeritveniZapisnik.fromJson(Map<String, dynamic>.from(v));
        }
      });
      lokalniZapisniki = mapa;
    } catch (_) {}
  }

  // Dual-persists all signed MeritveniZapisnik entries to BOTH:
  // 1) SharedPreferences key 'cached_zapisniki_json'
  // 2) '<getApplicationDocumentsDirectory()>/zgs_zapisniki.json' file backup.
  Future<void> _shraniLokalneZapisnike() async {
    final encoded = jsonEncode(
      lokalniZapisniki.map((k, v) => MapEntry(k, v.toJson())),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_zapisniki_json', encoded);
    } catch (_) {}
    try {
      final dir = await getApplicationDocumentsDirectory();
      final datoteka = File('${dir.path}/zgs_zapisniki.json');
      await datoteka.writeAsString(encoded);
    } catch (_) {}
  }

  // Shrani profil sodnika v lokalni pomnilnik
  Future<void> shraniProfilSodnika(SodnikProfil novProfil) async {
    sodnik = novProfil;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('sodnik_profil_json', jsonEncode(sodnik.toJson()));
      await prefs.setString('srv_sodnik', sodnik.polnoIme);
    } catch (_) {}
  }

  // Shrani lokalno konfiguracijo pravil tekmovanja
  Future<void> shraniKonfiguracijo(KonfiguracijaPravil novaKonf) async {
    konfiguracija = novaKonf;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'konfiguracija_pravil_json',
        jsonEncode(konfiguracija.toJson()),
      );
    } catch (_) {}
  }

  // Shrani nastavitve povezave in profil sodnika na telefon
  Future<void> shraniNastavitve({
    required String novIp,
    required String novPort,
    required String novPin,
    String? novWifiSsid,
    String? novWifiPass,
    String? novoImeSodnika,
    SodnikProfil? novProfil,
    KonfiguracijaPravil? novaKonfiguracija,
  }) async {
    _rocnoPosodobljeneNastavitve = true;
    ipNaslov = novIp.trim();
    port = novPort.trim();
    pin = novPin.trim();
    if (novWifiSsid != null) wifiSsid = novWifiSsid.trim();
    if (novWifiPass != null) wifiPassword = novWifiPass.trim();
    if (novProfil != null) {
      sodnik = novProfil;
    } else if (novoImeSodnika != null && novoImeSodnika.trim().isNotEmpty) {
      final deli = novoImeSodnika.trim().split(RegExp(r'\s+'));
      sodnik = sodnik.copyWith(
        ime: deli.first,
        priimek: deli.length > 1 ? deli.sublist(1).join(' ') : '',
      );
    }
    if (novaKonfiguracija != null) {
      konfiguracija = novaKonfiguracija;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('srv_ip', ipNaslov);
      await prefs.setString('srv_port', port);
      await prefs.setString('srv_pin', pin);
      await prefs.setString('srv_wifi_ssid', wifiSsid);
      await prefs.setString('srv_wifi_pass', wifiPassword);
      await prefs.setString('srv_sodnik', sodnik.polnoIme);
      await prefs.setString('sodnik_profil_json', jsonEncode(sodnik.toJson()));
      await prefs.setString(
        'konfiguracija_pravil_json',
        jsonEncode(konfiguracija.toJson()),
      );
    } catch (_) {}
    notifyListeners();
  }

  // Samodejni priklop iz QR kode SK-Evidence:
  // 1) Shrani IP/vrata/PIN + Wi-Fi SSID/geslo,
  // 2) Samodejno poveže telefon na PC Wi-Fi Hotspot (WifiNetworkSpecifier + bindProcessToNetwork),
  // 3) Izvede prijavo sodnika in prenos tekmovalcev/pravil (poveziInOsvezi).
  Future<bool> samodejnoPoveziIzQr({
    required String ip,
    required String port,
    required String pin,
    String ssid = '',
    String wifiPass = '',
  }) async {
    seNalaga = true;
    zadnjaNapaka = '';
    notifyListeners();

    await shraniNastavitve(
      novIp: ip,
      novPort: port,
      novPin: pin,
      novWifiSsid: ssid,
      novWifiPass: wifiPass,
    );

    if (ssid.trim().isNotEmpty) {
      final wifiRes = await WifiAutoConnector.connectToHotspot(
        ssid: ssid,
        password: wifiPass,
      );
      if (!wifiRes.connected && wifiRes.message.isNotEmpty) {
        await WifiAutoConnector.bindExistingWifi();
      }
    } else {
      await WifiAutoConnector.bindExistingWifi();
    }

    return poveziInOsvezi();
  }

  Future<void> _predpomniTekmovalce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'cached_tekmovalci',
        jsonEncode(tekmovalci.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  // Posodobi tehnične podatke žage pri aktivnem tekmovalcu (1/2 matici, skupina I/II)
  // in spremembo posreduje SK-Evidenci (/api/tekmovalec/tehnika), če je povezava aktivna.
  Future<void> posodobiTehnikoTekmovalca(
    TekmovalecModel t, {
    int? steviloMatic,
    int? skupinaZage,
  }) async {
    if (steviloMatic != null) t.steviloMatic = steviloMatic;
    if (skupinaZage != null) t.skupinaZage = skupinaZage;
    notifyListeners();
    await _predpomniTekmovalce();

    if (!t.id.startsWith('lok_')) {
      try {
        final uri = Uri.parse('$_baseUrl/api/tekmovalec/tehnika');
        await http
            .post(
              uri,
              headers: _headers,
              body: jsonEncode(<String, dynamic>{
                'id': t.id,
                'startnaSt': t.startnaSt,
                'steviloMatic': t.steviloMatic,
                'skupinaZage': t.skupinaZage,
              }),
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
  }

  // Omogoča lokalni vnos ali urejanje tekmovalca brez povezave s strežnikom,
  // prepreči podvojene štartne številke in ob aktivni povezavi sproži takojšen sync.
  Future<TekmovalecModel> dodajAliUrediTekmovalcaLokalno({
    String? obstojeciId,
    required int startnaSt,
    required String ime,
    required String priimek,
    String ekipa = '',
    int steviloMatic = 2,
    int skupinaZage = 2,
    bool imaPrvoPomoc = true,
  }) async {
    final cIme = ime.trim();
    final cPriimek = priimek.trim();
    final cEkipa = ekipa.trim();
    if (cIme.isEmpty || cPriimek.isEmpty) {
      throw ArgumentError('Ime in priimek tekmovalca sta obvezna.');
    }
    if (startnaSt <= 0) {
      throw ArgumentError('Štartna številka mora biti večja od 0.');
    }
    final podvojena = tekmovalci.any(
      (t) => t.startnaSt == startnaSt && t.id != obstojeciId,
    );
    if (podvojena) {
      throw ArgumentError('Štartna številka $startnaSt je že zasedena.');
    }

    late TekmovalecModel rezultat;
    if (obstojeciId != null && obstojeciId.isNotEmpty) {
      final idx = tekmovalci.indexWhere((t) => t.id == obstojeciId);
      if (idx == -1) {
        throw ArgumentError('Izbrani tekmovalec ne obstaja.');
      }
      final stari = tekmovalci[idx];
      rezultat = TekmovalecModel(
        id: stari.id,
        startnaSt: startnaSt,
        ime: cIme,
        priimek: cPriimek,
        ekipa: cEkipa,
        kategorija: stari.kategorija,
        steviloMatic: steviloMatic,
        skupinaZage: skupinaZage,
        imaPrvoPomoc: imaPrvoPomoc,
        izjavaPodpisana: stari.izjavaPodpisana,
        tehnicnoBrezhiben: stari.tehnicnoBrezhiben,
        blokiranNastop: stari.blokiranNastop,
        izgubaObracanjaLetve: stari.izgubaObracanjaLetve,
        obrLetve: stari.obrLetve,
        kombRez: stari.kombRez,
        precRez: stari.precRez,
        zasek: stari.zasek,
        klescenje: stari.klescenje,
        balon: stari.balon,
        casObrLetve: stari.casObrLetve,
        casKombRez: stari.casKombRez,
        casPrecRez: stari.casPrecRez,
        casZasek: stari.casZasek,
        casKlescenje: stari.casKlescenje,
        casBalon: stari.casBalon,
      );
      tekmovalci[idx] = rezultat;

      // Posodobi ime/številko tudi v že shranjenih zapisnikih in čakalni vrsti
      bool posodobljeniZap = false;
      lokalniZapisniki.forEach((k, z) {
        if (z.tekmovalecId == obstojeciId) {
          lokalniZapisniki[k] = z.copyWith(
            startnaSt: startnaSt,
            imeTekmovalca: cIme,
            priimekTekmovalca: cPriimek,
          );
          posodobljeniZap = true;
        }
      });
      if (posodobljeniZap) {
        await _shraniLokalneZapisnike();
      }
      bool posodobljenaVrsta = false;
      for (final item in cakajociRezultati) {
        if ((item['tekmovalecId'] ?? item['id']) == obstojeciId) {
          item['startnaSt'] = startnaSt;
          item['tekmovalecIme'] = cIme;
          item['tekmovalecPriimek'] = cPriimek;
          posodobljenaVrsta = true;
        }
      }
      if (posodobljenaVrsta) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_queue', jsonEncode(cakajociRezultati));
        } catch (_) {}
      }
    } else {
      final novId = 'lok_${startnaSt}_${DateTime.now().microsecondsSinceEpoch}';
      rezultat = TekmovalecModel(
        id: novId,
        startnaSt: startnaSt,
        ime: cIme,
        priimek: cPriimek,
        ekipa: cEkipa,
        steviloMatic: steviloMatic,
        skupinaZage: skupinaZage,
        imaPrvoPomoc: imaPrvoPomoc,
      );
      tekmovalci.add(rezultat);
    }

    tekmovalci.sort((a, b) => a.startnaSt.compareTo(b.startnaSt));
    izbranTekmovalec = rezultat;
    notifyListeners();
    await _predpomniTekmovalce();

    if (jePovezano) {
      await sinhronizirajLokalneTekmovalce();
      await posljiCakajoceRezultate();
    }
    return izbranTekmovalec ?? rezultat;
  }

  // Izbriše lokalno ustvarjenega terenskega tekmovalca (lok_*) ter počisti njegove zapisnike.
  Future<bool> izbrisiLokalnegaTekmovalca(String id) async {
    if (!id.startsWith('lok_')) return false;
    final predLen = tekmovalci.length;
    tekmovalci.removeWhere((t) => t.id == id);
    if (tekmovalci.length == predLen) return false;

    lokalniZapisniki.removeWhere((_, z) => z.tekmovalecId == id);
    cakajociRezultati.removeWhere(
      (item) => item['id'] == id || item['tekmovalecId'] == id,
    );

    if (izbranTekmovalec?.id == id) {
      izbranTekmovalec = tekmovalci.isNotEmpty ? tekmovalci.first : null;
    }

    await _predpomniTekmovalce();
    await _shraniLokalneZapisnike();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_queue', jsonEncode(cakajociRezultati));
    } catch (_) {}
    _osveziAvtoSyncCasovnik();
    notifyListeners();
    return true;
  }

  // Sinhronizira vse lokalno dodane tekmovalce (lok_*) z SK-Evidenca POST /api/tekmovalec/offline
  // in preslika ID-je ter štartne številke v lokalniZapisniki in cakajociRezultati.
  Future<int> sinhronizirajLokalneTekmovalce() async {
    final lokalni = tekmovalci.where((t) => t.id.startsWith('lok_')).toList();
    if (lokalni.isEmpty) return 0;

    int uspesno = 0;
    bool spremenjeniZap = false;
    bool spremenjenaVrsta = false;

    for (final lok in lokalni) {
      try {
        final uri = Uri.parse('$_baseUrl/api/tekmovalec/offline');
        final res = await http
            .post(
              uri,
              headers: _headers,
              body: jsonEncode(<String, dynamic>{
                'localId': lok.id,
                'startnaSt': lok.startnaSt,
                'ime': lok.ime,
                'priimek': lok.priimek,
                'ekipa': lok.ekipa,
                'steviloMatic': lok.steviloMatic,
                'skupinaZage': lok.skupinaZage,
                'imaPrvoPomoc': lok.imaPrvoPomoc,
              }),
            )
            .timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final dec = jsonDecode(utf8.decode(res.bodyBytes));
          if (dec is Map) {
            final serverId = (dec['serverId'] ?? '').toString().trim();
            final newSt = (dec['startnaSt'] as num?)?.toInt() ?? lok.startnaSt;
            if (serverId.isNotEmpty) {
              final oldId = lok.id;
              final idx = tekmovalci.indexWhere((t) => t.id == oldId);
              if (idx != -1) {
                final old = tekmovalci[idx];
                final serverJson = dec['tekmovalec'];
                final updated = (serverJson is Map)
                    ? TekmovalecModel.fromJson(Map<String, dynamic>.from(serverJson))
                    : TekmovalecModel(
                        id: serverId,
                        startnaSt: newSt,
                        ime: old.ime,
                        priimek: old.priimek,
                        ekipa: old.ekipa,
                        steviloMatic: old.steviloMatic,
                        skupinaZage: old.skupinaZage,
                        imaPrvoPomoc: old.imaPrvoPomoc,
                        obrLetve: old.obrLetve,
                        kombRez: old.kombRez,
                        precRez: old.precRez,
                        zasek: old.zasek,
                        klescenje: old.klescenje,
                        balon: old.balon,
                        casObrLetve: old.casObrLetve,
                        casKombRez: old.casKombRez,
                        casPrecRez: old.casPrecRez,
                        casZasek: old.casZasek,
                        casKlescenje: old.casKlescenje,
                        casBalon: old.casBalon,
                      );
                tekmovalci[idx] = updated;
                if (izbranTekmovalec?.id == oldId) {
                  izbranTekmovalec = updated;
                }
              }

              // Preslikaj ključe zapisnikov oldId_discId -> serverId_discId
              final zaPreslikavo = lokalniZapisniki.entries
                  .where((e) => e.value.tekmovalecId == oldId)
                  .toList();
              for (final entry in zaPreslikavo) {
                lokalniZapisniki.remove(entry.key);
                final novZap = entry.value.copyWith(
                  tekmovalecId: serverId,
                  startnaSt: newSt,
                );
                lokalniZapisniki[kljucZapisnika(serverId, novZap.disciplinaId)] =
                    novZap;
                spremenjeniZap = true;
              }

              // Preslikaj čakalno vrsto rezultatov
              for (final item in cakajociRezultati) {
                if (item['id'] == oldId || item['tekmovalecId'] == oldId) {
                  item['id'] = serverId;
                  item['tekmovalecId'] = serverId;
                  item['startnaSt'] = newSt;
                  spremenjenaVrsta = true;
                }
              }
              uspesno++;
            }
          }
        }
      } catch (_) {}
    }

    if (uspesno > 0) {
      tekmovalci.sort((a, b) => a.startnaSt.compareTo(b.startnaSt));
      await _predpomniTekmovalce();
      if (spremenjeniZap) await _shraniLokalneZapisnike();
      if (spremenjenaVrsta) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_queue', jsonEncode(cakajociRezultati));
        } catch (_) {}
      }
      notifyListeners();
    }
    return uspesno;
  }

  // Full bidirectional handshake with SK-Evidenca LocalServerManager
  // (called by PovezavaZaslon and DomovZaslon).
  // Steps:
  // 1) Ensures sodnik.sodnikId is populated, then sends POST /api/sodnik/prijava
  //    with sodnik.toJson() (6 s timeout). HTTP 401 aborts with PIN error.
  //    HTTP 200 may immediately return 'konfiguracija' and 'tekmovalci'.
  // 2) Fallback for older servers returning 404/non-200 on /prijava: calls
  //    GET /api/ping to verify connectivity and PIN.
  // 3) Calls _prenesiKonfiguracijo() (GET /api/konfiguracija) and
  //    naloziTekmovalceIzStreznika() (GET /api/tekmovalci) to confirm fresh data.
  // 4) Flushes any queued offline results via posljiCakajoceRezultate().
  // 5) Marks jePovezano = true, sets zadnjaSinhronizacija, starts 18s heartbeat
  //    (_zazeniHeartbeat()), and notifies listeners.
  Future<bool> poveziInOsvezi() async {
    seNalaga = true;
    zadnjaNapaka = '';
    notifyListeners();

    if (sodnik.sodnikId.isEmpty) {
      sodnik = sodnik.copyWith(sodnikId: SodnikProfil.generirajId());
    }

    await WifiAutoConnector.bindExistingWifi();

    Future<http.Response> izvediPrijavo() async {
      final prijavaUri = Uri.parse('$_baseUrl/api/sodnik/prijava');
      return http
          .post(
            prijavaUri,
            headers: _headers,
            body: jsonEncode(sodnik.toJson()),
          )
          .timeout(const Duration(seconds: 6));
    }

    try {
      late http.Response prijavaRes;
      try {
        prijavaRes = await izvediPrijavo();
      } catch (e) {
        if ((e is SocketException || e is TimeoutException) &&
            wifiSsid.trim().isNotEmpty) {
          final w = await WifiAutoConnector.connectToHotspot(
            ssid: wifiSsid,
            password: wifiPassword,
          );
          if (w.connected) {
            prijavaRes = await izvediPrijavo();
          } else {
            rethrow;
          }
        } else {
          rethrow;
        }
      }

      if (prijavaRes.statusCode == 401) {
        jePovezano = false;
        zadnjaNapaka =
            'Napačna PIN koda! Preverite PIN na glavnem računalniku (SK-Evidenca).';
        seNalaga = false;
        notifyListeners();
        return false;
      }

      bool prejeliIzPrijave = false;
      if (prijavaRes.statusCode == 200) {
        try {
          final decoded = jsonDecode(utf8.decode(prijavaRes.bodyBytes));
          if (decoded is Map) {
            if (decoded['konfiguracija'] is Map) {
              konfiguracija = KonfiguracijaPravil.fromJson(
                Map<String, dynamic>.from(decoded['konfiguracija'] as Map),
              );
              _zadnjaVerzijaKonfig = konfiguracija.verzijaKonfiguracije;
              await _shraniPredpomnjenoKonfiguracijo();
            }
            if (decoded['tekmovalci'] is List) {
              await _uveljaviPrejeteTekmovalce(decoded['tekmovalci'] as List);
              prejeliIzPrijave = true;
            }
          }
        } catch (_) {}
      } else if (prijavaRes.statusCode != 404) {
        // Za starejše strežnike z 404 na /prijava nadaljujemo na /api/ping
        final pingUri = Uri.parse('$_baseUrl/api/ping');
        final pingRes = await http
            .get(pingUri, headers: _headers)
            .timeout(const Duration(seconds: 6));
        if (pingRes.statusCode == 401) {
          jePovezano = false;
          zadnjaNapaka =
              'Napačna PIN koda! Preverite PIN na glavnem računalniku.';
          seNalaga = false;
          notifyListeners();
          return false;
        } else if (pingRes.statusCode != 200) {
          jePovezano = false;
          zadnjaNapaka =
              'Strežnik je vrnil napako (${pingRes.statusCode}). Preverite naslov in vrata.';
          seNalaga = false;
          notifyListeners();
          return false;
        }
      }

      // Osveži konfiguracijo in seznam tekmovalcev prek namenskih endpointov
      await _prenesiKonfiguracijo();
      if (!prejeliIzPrijave) {
        await naloziTekmovalceIzStreznika();
      } else {
        // V ozadju vseeno potrdimo svež seznam
        await naloziTekmovalceIzStreznika();
      }

      // Najprej sinhroniziraj lokalno dodane terenske tekmovalce (lok_* -> srv_*),
      // nato pošlji morebitne čakajoče zapisnike
      await sinhronizirajLokalneTekmovalce();
      if (cakajociRezultati.isNotEmpty) {
        await posljiCakajoceRezultate();
      }

      jePovezano = true;
      zadnjaSinhronizacija = DateTime.now();
      _zazeniHeartbeat();
      seNalaga = false;
      notifyListeners();
      return true;
    } on TimeoutException {
      jePovezano = false;
      zadnjaNapaka =
          'Strežnik na $ipNaslov:$port se ne odziva (časovna omejitev).\n'
          '• Preverite povezavo na Wi-Fi Hotspot in IP naslov.\n'
          '• Na računalniku preverite Windows Požarni zid (TCP vrata $port).\n'
          '• Na telefonu začasno izklopite Mobilne podatke, če Android ne usmerja lokalnega Wi-Fi prometa brez interneta.';
    } on SocketException catch (e) {
      jePovezano = false;
      zadnjaNapaka =
          'Doseg strežnika $ipNaslov:$port ni mogoč (${e.osError?.message ?? e.message}).\n'
          '• Preverite, ali ste povezani na Wi-Fi Hotspot.\n'
          '• V Windows Požarnem zidu dovolite vrata $port.\n'
          '• Če ima telefon vklopljene Mobilne podatke, jih med tekmovanjem izklopite.';
    } catch (e) {
      jePovezano = false;
      zadnjaNapaka =
          'Povezava ni uspela ($e). Preverite Wi-Fi Hotspot, IP ($ipNaslov:$port), požarni zid in mobilne podatke.';
    }

    seNalaga = false;
    notifyListeners();
    return false;
  }

  Future<void> _shraniPredpomnjenoKonfiguracijo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'konfiguracija_pravil_json',
        jsonEncode(konfiguracija.toJson()),
      );
    } catch (_) {}
  }

  // Prenese konfiguracijo pravil tekmovanja z /api/konfiguracija
  Future<void> _prenesiKonfiguracijo() async {
    try {
      final uri = Uri.parse('$_baseUrl/api/konfiguracija');
      final res = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          konfiguracija = KonfiguracijaPravil.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          _zadnjaVerzijaKonfig = konfiguracija.verzijaKonfiguracije;
          await _shraniPredpomnjenoKonfiguracijo();
        }
      }
    } catch (_) {}
  }

  // Offline-first competitor list merge:
  // Parses server list via TekmovalecModel.fromJson, sorts by startnaSt, then
  // checks lokalniZapisniki for any sheet with !lokalni.sinhronizirano and
  // re-applies its local score/time/izgubaObracanjaLetve onto the freshly
  // received TekmovalecModel so unsynced field edits are NEVER overwritten by
  // stale server snapshots. Rebinds izbranTekmovalec and caches 'cached_tekmovalci'.
  Future<void> _uveljaviPrejeteTekmovalce(List<dynamic> decoded) async {
    final preostaliLokalni =
        tekmovalci.where((t) => t.id.startsWith('lok_')).toList();
    final novSeznam = decoded
        .map(
          (e) => TekmovalecModel.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();

    for (final lok in preostaliLokalni) {
      final zeObstaja = novSeznam.any(
        (s) =>
            s.ime.trim().toLowerCase() == lok.ime.trim().toLowerCase() &&
            s.priimek.trim().toLowerCase() == lok.priimek.trim().toLowerCase(),
      );
      if (!zeObstaja) {
        novSeznam.add(lok);
      }
    }
    novSeznam.sort((a, b) => a.startnaSt.compareTo(b.startnaSt));

    // Ohrani še neposlane lokalne vnose iz čakalne vrste, da se ne prepišejo pred sinhronizacijo
    for (final t in novSeznam) {
      for (final disc in DisciplinaInfo.vseDiscipline) {
        final lokalni = pridobiZapisnik(t.id, disc.id);
        if (lokalni != null && !lokalni.sinhronizirano) {
          t.posodobiLokalno(
            disc.kljucTocke,
            lokalni.skupajTock,
            disc.kljucCas,
            lokalni.koncniCas,
          );
          if (lokalni.izgubaObracanjaLetve) {
            t.izgubaObracanjaLetve = true;
            t.obrLetve = 0;
          }
        }
      }
    }

    tekmovalci = novSeznam;
    _zadnjeSteviloTekmovalcev = novSeznam.length;

    if (izbranTekmovalec != null) {
      try {
        izbranTekmovalec = tekmovalci.firstWhere(
          (t) => t.id == izbranTekmovalec!.id,
        );
      } catch (_) {
        izbranTekmovalec = tekmovalci.isNotEmpty ? tekmovalci.first : null;
      }
    } else if (tekmovalci.isNotEmpty) {
      izbranTekmovalec = tekmovalci.first;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'cached_tekmovalci',
      jsonEncode(tekmovalci.map((e) => e.toJson()).toList()),
    );
  }

  // Prenese seznam tekmovalcev s strežnika in ga shrani v lokalni predpomnilnik
  Future<void> naloziTekmovalceIzStreznika() async {
    final uri = Uri.parse('$_baseUrl/api/tekmovalci');
    final res = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));

    if (res.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
      await _uveljaviPrejeteTekmovalce(decoded);
      jePovezano = true;
      zadnjaNapaka = '';
      notifyListeners();
    } else if (res.statusCode == 401) {
      throw Exception('Napačen PIN');
    }
  }

  // Saves a signed MeritveniZapisnik locally and attempts immediate submission
  // to SK-Evidenca POST /api/rezultat (called by PodpisZakljucekDialog).
  // DOMAIN CASCADE:
  // - If zapisnik.izgubaObracanjaLetve == true (chain/nut/cover drop in
  //   Discipline II or III), zeroes t.obrLetve = 0, sets t.izgubaObracanjaLetve = true,
  //   and rewrites any existing local 'obr_letve' MeritveniZapisnik to 0 pts
  //   (matching SK-Evidenca TekmovanjeProvider.obdelajPrejetiZapisnik).
  // SIDE EFFECTS:
  // - Updates TekmovalecModel in memory + SharedPreferences 'cached_tekmovalci'.
  // - Stores zapisnik in lokalniZapisniki['${tekmovalecId}_${disciplinaId}']
  //   and persists via _shraniLokalneZapisnike().
  // - Builds POST /api/rezultat JSON payload compatible with SK-Evidenca's
  //   TekmovanjeProvider.obdelajPrejetiZapisnik & ZapisnikDiscipline.fromJson
  //   (including alias keys 'tocke'/'skupajTock', 'cas', 'skPlus'/'skupajPlus',
  //   'skMinus'/'skupajMinus', 'casSredinaPodrobnosti', 'meritve',
  //   'varnostneKazni', 'sodnik', base64 signatures, and timestamps).
  // - On HTTP 200: marks zapisnik.sinhronizirano = true and re-persists.
  // - On failure/offline: deduplicates cakajociRezultati by (id, disciplinaId),
  //   appends payload, saves SharedPreferences 'cached_queue', and starts the
  //   20s _syncTimer via _osveziAvtoSyncCasovnik().
  Future<bool> shraniInPosljiZapisnik(MeritveniZapisnik zapisnik) async {
    final disc = DisciplinaInfo.poId(zapisnik.disciplinaId);
    final idxTekm = tekmovalci.indexWhere((t) => t.id == zapisnik.tekmovalecId);

    if (idxTekm != -1) {
      final t = tekmovalci[idxTekm];
      if (zapisnik.izgubaObracanjaLetve) {
        t.izgubaObracanjaLetve = true;
        t.obrLetve = 0;
        final kljucObr = kljucZapisnika(t.id, 'obr_letve');
        final obstojeciObr = lokalniZapisniki[kljucObr];
        if (obstojeciObr != null) {
          lokalniZapisniki[kljucObr] = obstojeciObr.copyWith(
            skPlus: 0,
            skupajTock: 0,
            tockeCas: 0,
            nicTockZaNalogo: true,
            razlogNicTock:
                'Izguba vseh točk zaradi izpada verige/matice v ${disc.rimskaStevilka}. disciplini',
          );
        }
      }
      t.posodobiLokalno(
        disc.kljucTocke,
        zapisnik.skupajTock,
        disc.kljucCas,
        zapisnik.koncniCas,
      );
    }

    final kljuc = kljucZapisnika(zapisnik.tekmovalecId, zapisnik.disciplinaId);
    lokalniZapisniki[kljuc] = zapisnik;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'cached_tekmovalci',
        jsonEncode(tekmovalci.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
    await _shraniLokalneZapisnike();
    notifyListeners();

    final Map<String, dynamic> payload = <String, dynamic>{
      'id': zapisnik.tekmovalecId,
      'tekmovalecId': zapisnik.tekmovalecId,
      'tekmovalecIme': zapisnik.imeTekmovalca,
      'tekmovalecPriimek': zapisnik.priimekTekmovalca,
      'startnaSt': zapisnik.startnaSt,
      'disciplinaId': zapisnik.disciplinaId,
      'tocke': zapisnik.skupajTock,
      'cas': double.parse(zapisnik.koncniCas.toStringAsFixed(2)),
      disc.kljucTocke: zapisnik.skupajTock,
      disc.kljucCas: double.parse(zapisnik.koncniCas.toStringAsFixed(2)),
      if (zapisnik.ostanekOdstopanjeMm != null)
        'ostanekOdstopanjeMm': zapisnik.ostanekOdstopanjeMm,
      if (zapisnik.izgubaObracanjaLetve) ...<String, dynamic>{
        'obrLetve': 0,
        'izgubaObracanjaLetve': true,
      },
      'cas1': double.parse(zapisnik.cas1.toStringAsFixed(2)),
      'cas2': zapisnik.cas2 == null
          ? null
          : double.parse(zapisnik.cas2!.toStringAsFixed(2)),
      'casSredinaPodrobnosti': <String, dynamic>{
        'stoparica1': double.parse(zapisnik.cas1.toStringAsFixed(2)),
        if (zapisnik.cas2 != null)
          'stoparica2': double.parse(zapisnik.cas2!.toStringAsFixed(2)),
      },
      'uporabljenaSredina': zapisnik.uporabljenaSredina,
      'skPlus': zapisnik.skPlus,
      'skMinus': zapisnik.skMinus,
      'skupajPlus': zapisnik.skPlus,
      'skupajMinus': zapisnik.skMinus,
      'skupajTock': zapisnik.skupajTock,
      'osebnaPrvaPomoc': zapisnik.osebnaPrvaPomoc,
      'pritozba': zapisnik.pritozba,
      'razlogPritozbe': zapisnik.razlogPritozbe,
      'opomba': zapisnik.razlogPritozbe,
      'meritve': zapisnik.postavkeMeritev.map((e) => e.toJson()).toList(),
      'varnostneKazni': zapisnik.varnostneKazni.toJson(),
      'sodnik': <String, dynamic>{
        'sodnikId': sodnik.sodnikId,
        'ime': zapisnik.sodnikIme,
        'priimek': zapisnik.sodnikPriimek,
        'enota': zapisnik.sodnikEnota,
        'vloga': zapisnik.sodnikVloga,
      },
      'podpisSodnikaBase64': zapisnik.podpisSodnikaBase64,
      'podpisTekmovalcaBase64': zapisnik.podpisTekmovalcaBase64,
      'casovniZig': zapisnik.casovniZigIso,
      'casZakljucka': zapisnik.casovniZigIso,
    };

    try {
      final uri = Uri.parse('$_baseUrl/api/rezultat');
      final res = await http
          .post(uri, headers: _headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        zapisnik.sinhronizirano = true;
        lokalniZapisniki[kljuc] = zapisnik;
        await _shraniLokalneZapisnike();
        jePovezano = true;
        zadnjaNapaka = '';
        notifyListeners();
        return true;
      }
    } catch (_) {}

    jePovezano = false;
    // Zamenjaj morebiten starejši zapis v čakalni vrsti za istega tekmovalca in disciplino
    cakajociRezultati.removeWhere(
      (item) =>
          item['id'] == zapisnik.tekmovalecId &&
          item['disciplinaId'] == zapisnik.disciplinaId,
    );
    cakajociRezultati.add(payload);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_queue', jsonEncode(cakajociRezultati));
    } catch (_) {}
    _osveziAvtoSyncCasovnik();
    notifyListeners();
    return false;
  }

  // Flushes cakajociRezultati sequentially to SK-Evidenca POST /api/rezultat
  // (3 s timeout per item). Called manually from DomovZaslon, on reconnect
  // in poveziInOsvezi(), on 18s _izvediHeartbeat(), and on 20s _syncTimer.
  // Items acknowledged with HTTP 200 mark their corresponding lokalniZapisniki
  // entry sinhronizirano = true; failed items remain in 'cached_queue'.
  Future<int> posljiCakajoceRezultate() async {
    if (tekmovalci.any((t) => t.id.startsWith('lok_'))) {
      await sinhronizirajLokalneTekmovalce();
    }
    if (cakajociRezultati.isEmpty) return 0;
    int uspesnoPoslano = 0;
    final List<Map<String, dynamic>> neuspesni = <Map<String, dynamic>>[];

    for (final item in List<Map<String, dynamic>>.from(cakajociRezultati)) {
      try {
        final uri = Uri.parse('$_baseUrl/api/rezultat');
        final res = await http
            .post(uri, headers: _headers, body: jsonEncode(item))
            .timeout(const Duration(seconds: 3));
        if (res.statusCode == 200) {
          uspesnoPoslano++;
          final tekId = (item['id'] ?? '').toString();
          final discId = (item['disciplinaId'] ?? '').toString();
          if (tekId.isNotEmpty && discId.isNotEmpty) {
            final kljuc = kljucZapisnika(tekId, discId);
            final z = lokalniZapisniki[kljuc];
            if (z != null) {
              z.sinhronizirano = true;
            }
          }
        } else {
          neuspesni.add(item);
        }
      } catch (_) {
        neuspesni.add(item);
      }
    }

    cakajociRezultati = neuspesni;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_queue', jsonEncode(cakajociRezultati));
    } catch (_) {}
    await _shraniLokalneZapisnike();

    if (cakajociRezultati.isEmpty) {
      jePovezano = true;
    }
    _osveziAvtoSyncCasovnik();
    notifyListeners();
    return uspesnoPoslano;
  }
}
