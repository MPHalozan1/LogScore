//**************************************************************************
// Offline-first state store and Wi-Fi Burst sync engine for ZGS-Sodnik.  *
// Keeps the phone disconnected during field judging, persists evaluations *
// immediately with RFC-4122 client_uuid idempotency, and executes short   *
// Connect -> Batch Send (5s timeout) -> Disconnect bursts with 2-5s jitter*
// when all Windows/Linux Mobile Hotspot slots are busy.                   *
//**************************************************************************

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'uuid_util.dart';
import 'wifi_burst_service.dart';

// Parsed payload from SK-Evidenca's unified single QR code.
typedef ParsedUnifiedQr = ({
  String ip,
  String port,
  String pin,
  String ssid,
  String wifiPass,
  String ime,
  String priimek,
  String oe,
  String vloga,
  List<String> discipline,
  String podpis,
});

// Central application state provider for connection, judge profile, rules,
// competitors, signed digital sheets (lokalniZapisniki), and offline Burst queue.
class PovezavaProvider extends ChangeNotifier {
  // Nastavitve za Wi-Fi Burst povezavo na računalnikov Hotspot
  String ipNaslov = '192.168.137.1';
  String port = '8080';
  String pin = '1234';
  String wifiSsid = '';
  String wifiPassword = '';

  // Profil sodnika in konfiguracija pravil tekmovanja
  SodnikProfil sodnik = const SodnikProfil();
  KonfiguracijaPravil konfiguracija = const KonfiguracijaPravil();
  bool prikaziVseDiscipline = false;

  // Stanje sinhronizacije, Wi-Fi Bursta in uporabniškega vmesnika
  bool jePovezano = false;
  bool jeNalozeno = false;
  bool preskocenaPrijava = false;
  bool seNalaga = false;
  bool isBurstSyncing = false;
  String burstStatusSporocilo = '';
  String zadnjaNapaka = '';
  DateTime? zadnjaSinhronizacija;
  bool isDarkMode = false;
  Color seedColor = const Color(0xFF2D6A4F);

  // Seznam tekmovalcev iz SK-Evidence in trenutno izbrani tekmovalec
  List<TekmovalecModel> tekmovalci = <TekmovalecModel>[];
  TekmovalecModel? izbranTekmovalec;

  // Lokalni shranjeni zapisniki po ključu '${tekmovalecId}_${disciplinaId}'
  Map<String, MeritveniZapisnik> lokalniZapisniki =
      <String, MeritveniZapisnik>{};

  // Offline čakalna vrsta za Wi-Fi Burst pošiljanje
  List<Map<String, dynamic>> cakajociRezultati = <Map<String, dynamic>>[];

  final bool _enableNetworkAndJitter;
  bool _rocnoPosodobljeneNastavitve = false;
  final Random _jitterRng = Random();

  PovezavaProvider({bool avtoSync = true, bool initAsync = true})
      : _enableNetworkAndJitter = avtoSync {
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
    final omogocene = DisciplinaInfo.vseDiscipline
        .where((d) => konfiguracija.jeDisciplinaAktivna(d.id))
        .toList();
    final osnova = omogocene.isEmpty ? DisciplinaInfo.vseDiscipline : omogocene;
    if (prikaziVseDiscipline || sodnik.dodeljeneDiscipline.isEmpty) {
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

  //************************************************************************
  // Parses SK-Evidenca's unified single QR JSON supporting both canonical  *
  // keys (server_url, wifi_ssid, wifi_password, ime, priimek, oe, podpis) *
  // and legacy keys (ip, port, ssid, wifiPass, enota).                    *
  //************************************************************************
  static ParsedUnifiedQr? parsirajQrKodo(String raw) {
    try {
      final dec = jsonDecode(raw.trim());
      if (dec is! Map) return null;

      String ip = (dec['ip'] ?? '').toString().trim();
      String parsedPort = (dec['port'] ?? '').toString().trim();
      final serverUrl = (dec['server_url'] ?? '').toString().trim();

      if (serverUrl.isNotEmpty) {
        final uri = Uri.tryParse(serverUrl);
        if (uri != null && uri.host.isNotEmpty) {
          if (ip.isEmpty) ip = uri.host;
          if (parsedPort.isEmpty && uri.hasPort) {
            parsedPort = '${uri.port}';
          }
        }
      }

      if (ip.isEmpty) return null;
      final portNum = int.tryParse(parsedPort.isEmpty ? '8080' : parsedPort);
      if (portNum == null || portNum < 1 || portNum > 65535) return null;

      final pinVal = (dec['pin'] ?? '').toString().trim();
      final ssidVal =
          (dec['wifi_ssid'] ?? dec['ssid'] ?? '').toString().trim();
      final passVal = (dec['wifi_password'] ??
              dec['wifiPass'] ??
              dec['password'] ??
              '')
          .toString()
          .trim();

      final rawDisc = dec['discipline'] ?? dec['dodeljeneDiscipline'];
      final discList = rawDisc is List
          ? rawDisc.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
          : const <String>[];

      final rawPodpis = (dec['podpis'] ??
              dec['podpis_sodnika'] ??
              dec['podpisSodnikaBase64'] ??
              dec['podpisBase64'] ??
              '')
          .toString()
          .trim();

      return (
        ip: ip,
        port: '$portNum',
        pin: pinVal,
        ssid: ssidVal,
        wifiPass: passVal,
        ime: (dec['ime'] ?? '').toString().trim(),
        priimek: (dec['priimek'] ?? '').toString().trim(),
        oe: (dec['oe'] ?? dec['enota'] ?? '').toString().trim(),
        vloga: (dec['vloga'] ?? '').toString().trim(),
        discipline: discList,
        podpis: rawPodpis,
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

  // Preklopi prikaz med dodeljenimi in vsemi aktivnimi disciplinami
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

  // Transliterates Slovenian diacritics (č,š,ž,ć,đ) to plain ASCII for HTTP headers.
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

  Map<String, String> get _headers => <String, String>{
        'Content-Type': 'application/json; charset=utf-8',
        'Authorization': 'Bearer ${pin.trim()}',
        'X-Judge-Id': _varnoImeZaHeader(sodnik.sodnikId.trim()),
        'X-Judge-Name': _varnoImeZaHeader(imeSodnika.trim()),
        'X-Judge-Unit': _varnoImeZaHeader(sodnik.enota.trim()),
        'X-Judge-Role': _varnoImeZaHeader(sodnik.vloga.trim()),
      };

  String get _baseUrl => 'http://${ipNaslov.trim()}:${port.trim()}';

  // Loads persisted local state on startup without holding any background Wi-Fi connection.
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

      final konfJson = prefs.getString('konfiguracija_pravil_json');
      if (konfJson != null && konfJson.isNotEmpty) {
        try {
          konfiguracija = KonfiguracijaPravil.fromJson(
            Map<String, dynamic>.from(jsonDecode(konfJson) as Map),
          );
        } catch (_) {}
      }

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

      final cachedQueue = prefs.getString('cached_queue');
      if (cachedQueue != null) {
        try {
          final decodedQueue = jsonDecode(cachedQueue) as List<dynamic>;
          cakajociRezultati = decodedQueue
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        } catch (_) {}
      }

      await _naloziLokalneZapisnike(prefs);
      jeNalozeno = true;
      notifyListeners();
    } catch (_) {
      jeNalozeno = true;
      notifyListeners();
    }
  }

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

  Future<void> _shraniCakalnoVrsto() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_queue', jsonEncode(cakajociRezultati));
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

  //************************************************************************
  // Unified Single QR onboarding: persists connection, hotspot Wi-Fi, and *
  // judge profile (ime, priimek, oe, vloga, discipline, podpis), then runs *
  // one Wi-Fi Burst handshake (Connect -> Sync -> Disconnect).            *
  //************************************************************************
  Future<bool> samodejnoPoveziIzQr({
    required String ip,
    required String port,
    required String pin,
    String ssid = '',
    String wifiPass = '',
    String ime = '',
    String priimek = '',
    String oe = '',
    String vloga = '',
    List<String> discipline = const <String>[],
    String podpis = '',
  }) async {
    final posodobljenProfil = sodnik.copyWith(
      sodnikId: sodnik.sodnikId.isEmpty ? SodnikProfil.generirajId() : sodnik.sodnikId,
      ime: ime.isNotEmpty ? ime : null,
      priimek: priimek.isNotEmpty ? priimek : null,
      enota: oe.isNotEmpty ? oe : null,
      vloga: vloga.isNotEmpty ? vloga : null,
      dodeljeneDiscipline: discipline.isNotEmpty ? discipline : null,
      podpisSodnikaBase64: podpis.isNotEmpty ? podpis : null,
    );

    await shraniNastavitve(
      novIp: ip,
      novPort: port,
      novPin: pin,
      novWifiSsid: ssid,
      novWifiPass: wifiPass,
      novProfil: posodobljenProfil,
    );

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

  // Posodobi tehnične podatke žage pri aktivnem tekmovalcu in po želji pošlje v Burst seji
  Future<void> posodobiTehnikoTekmovalca(
    TekmovalecModel t, {
    int? steviloMatic,
    int? skupinaZage,
  }) async {
    if (steviloMatic != null) t.steviloMatic = steviloMatic;
    if (skupinaZage != null) t.skupinaZage = skupinaZage;
    notifyListeners();
    await _predpomniTekmovalce();

    await WifiBurstService.runBurst<void>(
      ssid: wifiSsid,
      password: wifiPassword,
      action: (conn) async {
        if (!conn.connected) return;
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
              .timeout(const Duration(seconds: 5));
        } catch (_) {}
      },
    );
  }

  //************************************************************************
  // Wi-Fi Burst handshake: connects briefly to SK-Evidenca, sends         *
  // POST /api/sodnik/prijava (5s timeout), consumes inline rules &        *
  // competitors, flushes any queued evaluations, then IMMEDIATELY         *
  // disconnects in finally so the Hotspot slot is freed.                  *
  //************************************************************************
  Future<bool> poveziInOsvezi() async {
    seNalaga = true;
    zadnjaNapaka = '';
    burstStatusSporocilo = 'Vzpostavljam Wi-Fi Burst povezavo …';
    notifyListeners();

    if (sodnik.sodnikId.isEmpty) {
      sodnik = sodnik.copyWith(sodnikId: SodnikProfil.generirajId());
    }

    try {
      return await WifiBurstService.runBurst<bool>(
        ssid: wifiSsid,
        password: wifiPassword,
        action: (conn) async {
          if (!conn.connected) {
            jePovezano = false;
            zadnjaNapaka = conn.message.isNotEmpty
                ? conn.message
                : 'Wi-Fi Hotspot $wifiSsid ni dosegljiv.';
            burstStatusSporocilo = zadnjaNapaka;
            return false;
          }

          burstStatusSporocilo = 'Prenašam tekmovalce in pravilnik …';
          notifyListeners();

          final prijavaUri = Uri.parse('$_baseUrl/api/sodnik/prijava');
          final prijavaRes = await http
              .post(
                prijavaUri,
                headers: _headers,
                body: jsonEncode(sodnik.toJson()),
              )
              .timeout(const Duration(seconds: 5));

          if (prijavaRes.statusCode == 401) {
            jePovezano = false;
            zadnjaNapaka =
                'Napačna PIN koda! Preverite PIN na glavnem računalniku (SK-Evidenca).';
            burstStatusSporocilo = zadnjaNapaka;
            return false;
          }

          bool prejeliKonfig = false;
          bool prejeliTekmovalce = false;
          if (prijavaRes.statusCode == 200) {
            try {
              final decoded = jsonDecode(utf8.decode(prijavaRes.bodyBytes));
              if (decoded is Map) {
                if (decoded['konfiguracija'] is Map) {
                  konfiguracija = KonfiguracijaPravil.fromJson(
                    Map<String, dynamic>.from(decoded['konfiguracija'] as Map),
                  );
                  await _shraniPredpomnjenoKonfiguracijo();
                  prejeliKonfig = true;
                }
                if (decoded['tekmovalci'] is List) {
                  await _uveljaviPrejeteTekmovalce(decoded['tekmovalci'] as List);
                  prejeliTekmovalce = true;
                }
              }
            } catch (_) {}
          } else if (prijavaRes.statusCode != 404) {
            zadnjaNapaka = 'Strežnik je vrnil napako (${prijavaRes.statusCode}).';
            jePovezano = false;
            burstStatusSporocilo = zadnjaNapaka;
            return false;
          }

          if (!prejeliKonfig) {
            await _prenesiKonfiguracijo();
          }
          if (!prejeliTekmovalce) {
            await naloziTekmovalceIzStreznika();
          }

          // Če so v vrsti čakajoči rezultati, jih pošljemo znotraj iste Burst seje
          if (cakajociRezultati.isNotEmpty) {
            await _posljiVrstoZnotrajPovezave();
          }

          jePovezano = true;
          zadnjaSinhronizacija = DateTime.now();
          zadnjaNapaka = '';
          burstStatusSporocilo =
              'Sinhronizirano (${tekmovalci.length} tekmovalcev) • Wi-Fi sproščen.';
          return true;
        },
      );
    } on TimeoutException {
      jePovezano = false;
      zadnjaNapaka =
          'Strežnik na $ipNaslov:$port se ne odziva (časovna omejitev 5 s).';
      burstStatusSporocilo = zadnjaNapaka;
      return false;
    } on SocketException catch (e) {
      jePovezano = false;
      zadnjaNapaka =
          'Doseg strežnika $ipNaslov:$port ni mogoč (${e.osError?.message ?? e.message}).';
      burstStatusSporocilo = zadnjaNapaka;
      return false;
    } catch (e) {
      jePovezano = false;
      zadnjaNapaka = 'Povezava ni uspela ($e).';
      burstStatusSporocilo = zadnjaNapaka;
      return false;
    } finally {
      seNalaga = false;
      notifyListeners();
    }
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

  Future<void> _prenesiKonfiguracijo() async {
    try {
      final uri = Uri.parse('$_baseUrl/api/konfiguracija');
      final res = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          konfiguracija = KonfiguracijaPravil.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          await _shraniPredpomnjenoKonfiguracijo();
        }
      }
    } catch (_) {}
  }

  Future<void> _uveljaviPrejeteTekmovalce(List<dynamic> decoded) async {
    final novSeznam = decoded
        .map(
          (e) => TekmovalecModel.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList()
      ..sort((a, b) => a.startnaSt.compareTo(b.startnaSt));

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

    await _predpomniTekmovalce();
  }

  Future<void> naloziTekmovalceIzStreznika() async {
    final uri = Uri.parse('$_baseUrl/api/tekmovalci');
    final res = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 5));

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

  //************************************************************************
  // Persists the signed evaluation immediately into the offline queue     *
  // with a fresh RFC-4122 client_uuid. When [posljiTakoj] is true, runs a *
  // Wi-Fi Burst upload immediately; otherwise leaves safely queued offline.*
  //************************************************************************
  Future<bool> shraniInPosljiZapisnik(
    MeritveniZapisnik zapisnik, {
    bool posljiTakoj = true,
  }) async {
    final uuid = (zapisnik.clientUuid != null && zapisnik.clientUuid!.isNotEmpty)
        ? zapisnik.clientUuid!
        : UuidUtil.v4();
    final zapisZUuid = zapisnik.copyWith(clientUuid: uuid, sinhronizirano: false);

    final disc = DisciplinaInfo.poId(zapisZUuid.disciplinaId);
    final idxTekm = tekmovalci.indexWhere((t) => t.id == zapisZUuid.tekmovalecId);

    if (idxTekm != -1) {
      final t = tekmovalci[idxTekm];
      if (zapisZUuid.izgubaObracanjaLetve) {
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
        zapisZUuid.skupajTock,
        disc.kljucCas,
        zapisZUuid.koncniCas,
      );
    }

    final kljuc = kljucZapisnika(zapisZUuid.tekmovalecId, zapisZUuid.disciplinaId);
    lokalniZapisniki[kljuc] = zapisZUuid;

    final Map<String, dynamic> payload = <String, dynamic>{
      'client_uuid': uuid,
      'id': zapisZUuid.tekmovalecId,
      'tekmovalecId': zapisZUuid.tekmovalecId,
      'tekmovalecIme': zapisZUuid.imeTekmovalca,
      'tekmovalecPriimek': zapisZUuid.priimekTekmovalca,
      'startnaSt': zapisZUuid.startnaSt,
      'disciplinaId': zapisZUuid.disciplinaId,
      'tocke': zapisZUuid.skupajTock,
      'cas': double.parse(zapisZUuid.koncniCas.toStringAsFixed(2)),
      disc.kljucTocke: zapisZUuid.skupajTock,
      disc.kljucCas: double.parse(zapisZUuid.koncniCas.toStringAsFixed(2)),
      if (zapisZUuid.ostanekOdstopanjeMm != null)
        'ostanekOdstopanjeMm': zapisZUuid.ostanekOdstopanjeMm,
      if (zapisZUuid.izgubaObracanjaLetve) ...<String, dynamic>{
        'obrLetve': 0,
        'izgubaObracanjaLetve': true,
      },
      'cas1': double.parse(zapisZUuid.cas1.toStringAsFixed(2)),
      'cas2': zapisZUuid.cas2 == null
          ? null
          : double.parse(zapisZUuid.cas2!.toStringAsFixed(2)),
      'casSredinaPodrobnosti': <String, dynamic>{
        'stoparica1': double.parse(zapisZUuid.cas1.toStringAsFixed(2)),
        if (zapisZUuid.cas2 != null)
          'stoparica2': double.parse(zapisZUuid.cas2!.toStringAsFixed(2)),
      },
      'uporabljenaSredina': zapisZUuid.uporabljenaSredina,
      'skPlus': zapisZUuid.skPlus,
      'skMinus': zapisZUuid.skMinus,
      'skupajPlus': zapisZUuid.skPlus,
      'skupajMinus': zapisZUuid.skMinus,
      'skupajTock': zapisZUuid.skupajTock,
      'osebnaPrvaPomoc': zapisZUuid.osebnaPrvaPomoc,
      'pritozba': zapisZUuid.pritozba,
      'razlogPritozbe': zapisZUuid.razlogPritozbe,
      'opomba': zapisZUuid.razlogPritozbe,
      'meritve': zapisZUuid.postavkeMeritev.map((e) => e.toJson()).toList(),
      'varnostneKazni': zapisZUuid.varnostneKazni.toJson(),
      'sodnik': <String, dynamic>{
        'sodnikId': sodnik.sodnikId,
        'ime': zapisZUuid.sodnikIme,
        'priimek': zapisZUuid.sodnikPriimek,
        'enota': zapisZUuid.sodnikEnota,
        'vloga': zapisZUuid.sodnikVloga,
      },
      'podpisSodnikaBase64': zapisZUuid.podpisSodnikaBase64,
      'podpisTekmovalcaBase64': zapisZUuid.podpisTekmovalcaBase64,
      'casovniZig': zapisZUuid.casovniZigIso,
      'casZakljucka': zapisZUuid.casovniZigIso,
    };

    // Najprej varno zapišemo v offline čakalno vrsto (zamenjamo starejšo za isto disciplino)
    cakajociRezultati.removeWhere(
      (item) =>
          item['id'] == zapisZUuid.tekmovalecId &&
          item['disciplinaId'] == zapisZUuid.disciplinaId,
    );
    cakajociRezultati.add(payload);

    await _predpomniTekmovalce();
    await _shraniLokalneZapisnike();
    await _shraniCakalnoVrsto();
    notifyListeners();

    if (!posljiTakoj) {
      burstStatusSporocilo =
          'Zapisnik shranjen v offline vrsto (${cakajociRezultati.length} čaka).';
      notifyListeners();
      return false;
    }

    await posljiCakajoceRezultate();
    final seCaka = cakajociRezultati.any((i) => i['client_uuid'] == uuid);
    return !seCaka;
  }

  Future<int> _posljiVrstoZnotrajPovezave() async {
    int uspesnoPoslano = 0;
    final List<Map<String, dynamic>> neuspesni = <Map<String, dynamic>>[];

    for (final item in List<Map<String, dynamic>>.from(cakajociRezultati)) {
      if ((item['client_uuid'] ?? '').toString().isEmpty) {
        item['client_uuid'] = UuidUtil.v4();
      }
      try {
        final uri = Uri.parse('$_baseUrl/api/rezultat');
        final res = await http
            .post(uri, headers: _headers, body: jsonEncode(item))
            .timeout(const Duration(seconds: 5));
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
    await _shraniCakalnoVrsto();
    await _shraniLokalneZapisnike();
    return uspesnoPoslano;
  }

  //************************************************************************
  // Batch Wi-Fi Burst upload: Connect -> Send queue (5s timeout, check    *
  // 200 OK per client_uuid) -> Disconnect IMMEDIATELY in finally.         *
  // Implements randomized 2-5s retry jitter (up to 3 attempts) if all 8   *
  // Windows/Linux hotspot slots are momentarily occupied.                 *
  //************************************************************************
  Future<int> posljiCakajoceRezultate({bool omogociJitter = true}) async {
    if (cakajociRezultati.isEmpty || isBurstSyncing) return 0;
    isBurstSyncing = true;
    int skupnoPoslanih = 0;

    final int maxPoskusov =
        (_enableNetworkAndJitter && omogociJitter) ? 3 : 1;

    try {
      for (int poskus = 1; poskus <= maxPoskusov; poskus++) {
        if (cakajociRezultati.isEmpty) break;
        burstStatusSporocilo = wifiSsid.trim().isNotEmpty
            ? 'Wi-Fi Burst ($poskus/$maxPoskusov): povezujem na $wifiSsid …'
            : 'Pošiljam čakajočo vrsto (${cakajociRezultati.length}) …';
        notifyListeners();

        bool hotspotZasedenAliNapaka = false;
        final poslanoVPoskusu = await WifiBurstService.runBurst<int>(
          ssid: wifiSsid,
          password: wifiPassword,
          action: (conn) async {
            if (!conn.connected) {
              hotspotZasedenAliNapaka = true;
              return 0;
            }
            burstStatusSporocilo =
                'Prenašam zapisnike (${cakajociRezultati.length}) …';
            notifyListeners();
            final count = await _posljiVrstoZnotrajPovezave();
            if (cakajociRezultati.isNotEmpty) {
              hotspotZasedenAliNapaka = true;
            }
            return count;
          },
        );

        skupnoPoslanih += poslanoVPoskusu;
        if (cakajociRezultati.isEmpty) {
          jePovezano = true;
          zadnjaSinhronizacija = DateTime.now();
          zadnjaNapaka = '';
          burstStatusSporocilo =
              'Wi-Fi Burst uspešen ($skupnoPoslanih oddanih) • Wi-Fi sproščen.';
          break;
        }

        if (hotspotZasedenAliNapaka && poskus < maxPoskusov) {
          final delayMs = 2000 + _jitterRng.nextInt(3001); // 2.0 - 5.0 s jitter
          final secLabel = (delayMs / 1000).toStringAsFixed(1);
          burstStatusSporocilo =
              'Dostopna točka zasedena (8/8 mest) — nov poskus ($poskus/$maxPoskusov) čez $secLabel s …';
          notifyListeners();
          await Future<void>.delayed(Duration(milliseconds: delayMs));
        } else {
          jePovezano = false;
          burstStatusSporocilo =
              'V čakalni vrsti ostaja ${cakajociRezultati.length} zapisnik(ov). Poskusite znova čez nekaj sekund.';
        }
      }
    } finally {
      isBurstSyncing = false;
      notifyListeners();
    }
    return skupnoPoslanih;
  }
}
