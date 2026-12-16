// ============================================================================
// FILE: lib/backend/local_server.dart
// ROLE: Lokalni offline Hotspot HTTP strežnik aplikacije SK-Evidenca (vrata
//       privzeto 8080, vezava na 0.0.0.0). Skrbi za zaznavo in rangiranje
//       omrežnih vmesnikov (Hotspot vs. navidezni adapterji), generiranje QR
//       kode za sodnike, preverjanje PIN-a, obdelavo klicev iz mobilne
//       aplikacije ZGS-Sodnik ter streženje javnega HTML/JSON prikazovalnika
//       rezultatov v živo (/live in /api/public_rezultati).
// LAYER & APP: SK-Evidenca, Backend (Local HTTP Server & Network Discovery)
// INBOUND CONNECTIONS:
//   - lib/backend.dart (re-export LocalServerManager, RezultatObdelave)
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider ustvari in
//     poveže LocalServerManager v konstruktorju ter ga ustavi v shraniVsePredIzhodom)
//   - lib/frontend/screens/server_tab.dart (ZavihekServer: start, stop,
//     osveziOmrezneVmesnike, izberiIp, preveriDosegljivostStreznika,
//     judgeQrPayload, odpriHotspotNastavitve, povezaneNaprave, dnevnik)
//   - lib/frontend/widgets/custom_title_bar.dart (branje isRunning, currentIp,
//     port, securityPin, povezaneNaprave)
//   - test/server_api_test.dart & test/logscore_qa_suite_test.dart
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (KonfiguracijaTekmovanja, Tekmovalec.toApiJson,
//     ZadnjiLiveRezultat, DnevnikVnosa, NetworkInterfaceInfo, PovezanaNaprava)
//   - lib/backend/pravilnik_presets.dart (primerjajTekmovalcaSkupno,
//     primerjajCasNarascajoce, jeTekmovalecGost)
//   - dart:io (HttpServer, HttpClient, NetworkInterface, Process)
// CROSS-APP LINKS (ZGS-Sodnik/lib/backend/povezava_backend.dart -> PovezavaProvider):
//   - judgeQrPayload -> QrScannerScreen -> PovezavaProvider.parsirajQrKodo()
//   - GET /api/ping <- PovezavaProvider._izvediHeartbeat() & poveziInOsvezi()
//   - GET /api/konfiguracija <- PovezavaProvider._prenesiKonfiguracijo()
//   - POST /api/sodnik/prijava <- PovezavaProvider.poveziInOsvezi()
//   - GET /api/tekmovalci <- PovezavaProvider.naloziTekmovalceIzStreznika()
//   - POST /api/rezultat <- PovezavaProvider.shraniInPosljiZapisnik(),
//     posljiRezultatDiscipline(), posljiCakajoceRezultate()
//   - GET /live & GET /api/public_rezultati -> brskalnik gledalcev / projektor
// ============================================================================
//**************
// lib/backend/local_server.dart *
// Lokalni Hotspot HTTP strežnik za komunikacijo z aplikacijo ZGS-Sodnik *
// (strogo UTF-8 JSON, varne ASCII glave, PIN v Authorization) *
// ter javni HTML/JSON prikazovalnik za gledalce in projektor (/live) *
//**************

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'hotspot_manager.dart';
import 'models.dart';
import 'pravilnik_presets.dart';
import 'prva_pomoc_web_page.dart';
import 'signature_vector_codec.dart';

// Rezultat obdelave prejetega zapisnika s strani strežnika.
// Vrne ga TekmovanjeProvider.obdelajPrejetiZapisnik() v obravnavo POST /api/rezultat,
// da strežnik vrne HTTP 200 (uspeh == true) ali HTTP 400 z opisom napake,
// zabeleži dogodek v dnevnik in posodobi zadnjiPosodobljenId.
class RezultatObdelave {
  final bool uspeh;
  final String sporocilo;
  final bool izgubaObracanjaLetveUveljavljena;
  final String tekmovalecId;
  final bool duplikat;

  RezultatObdelave({
    required this.uspeh,
    required this.sporocilo,
    this.izgubaObracanjaLetveUveljavljena = false,
    this.tekmovalecId = '',
    this.duplikat = false,
  });
}

//**************
// Razred LocalServerManager upravlja lokalni HTTP strežnik, *
// sprejema prijave sodnikov, posreduje konfiguracijo in tekmovalce *
// ter beleži prejete elektronske zapisnike v živo *
//**************
// Lastništvo stanja: Edini primerek živi v TekmovanjeProvider.server.
// Ne drži neposrednega sklica na TekmovanjeProvider, temveč uporablja
// injicirane povratne klice iz konstruktorja TekmovanjeProvider().
class LocalServerManager {
  HttpServer? _server;
  HttpServer? _port80RedirectServer;
  Timer? _hotspotIpPollTimer;
  bool isRunning = false;
  String currentIp = 'Ni na voljo';
  List<NetworkInterfaceInfo> networkInterfaces = [];
  bool showVirtualInterfaces = false;
  bool manualIpLocked = false;
  bool? selfCheckPassed;
  String selfCheckMessage = '';
  int port = 8080;
  String securityPin = '1234';
  late final HotspotManager hotspot;

  // Seznam aktivnih naprav in dnevnik dogodkov (do 100 zadnjih vnosov za ZavihekServer)
  final List<PovezanaNaprava> povezaneNaprave = [];
  final List<DnevnikVnosa> dnevnik = [];

  // Povratni klici na TekmovanjeProvider (povezani v konstruktorju TekmovanjeProvider):
  final FutureOr<RezultatObdelave> Function(Map<String, dynamic> data, String vir) onScoreUpdate;
  final void Function(Map<String, dynamic> data, String clientIp) onJudgeLogin;
  final Map<String, dynamic> Function(Map<String, dynamic> data, String vir)? onOfflineCompetitorSync;
  final bool Function(Map<String, dynamic> data, String vir)? onCompetitorTechUpdate;
  final FutureOr<Map<String, dynamic>> Function(Map<String, dynamic> data, String vir)? onPrvaPomocSubmit;
  final List<Tekmovalec> Function() getTekmovalci;
  final List<PrvaPomocZapisnik> Function()? getPrvaPomocZapisniki;
  final KonfiguracijaTekmovanja Function() getKonfiguracija;
  final DateTime? Function() getDatumTekme;
  final ZadnjiLiveRezultat? Function() getZadnjiLiveRezultat;
  final VoidCallback onStateChange;

  String zadnjiPosodobljenId = '';

  LocalServerManager({
    required this.onScoreUpdate,
    required this.onJudgeLogin,
    this.onOfflineCompetitorSync,
    this.onCompetitorTechUpdate,
    this.onPrvaPomocSubmit,
    required this.getTekmovalci,
    this.getPrvaPomocZapisniki,
    required this.getKonfiguracija,
    required this.getDatumTekme,
    required this.getZadnjiLiveRezultat,
    required this.onStateChange,
  }) {
    hotspot = HotspotManager(onStateChange: onStateChange);
  }

  // Seznam vidnih omrežnih vmesnikov glede na filter navideznih adapterjev
  List<NetworkInterfaceInfo> get visibleInterfaces {
    if (showVirtualInterfaces) return networkInterfaces;
    final fizicni = networkInterfaces.where((n) => !n.isVirtual).toList();
    return fizicni.isNotEmpty ? fizicni : networkInterfaces;
  }

  //************************************************************************
  // Enotna QR JSON vsebina za neposreden priklop mobilne aplikacije        *
  // ZGS-Sodnik (podpira tako splošno QR kot osebno QR sodnika z imenom,   *
  // priimkom, OE in kompaktnim podpisom).                                 *
  //************************************************************************
  String buildJudgeQrPayload({SodnikZGS? sodnik}) {
    final map = <String, dynamic>{
      'server_url': 'http://$currentIp:$port',
      'ip': currentIp,
      'port': port,
      'pin': securityPin,
      'wifi_ssid': hotspot.ssid,
      'wifi_password': hotspot.passphrase,
      'ssid': hotspot.ssid,
      'wifiPass': hotspot.passphrase,
    };
    if (sodnik != null) {
      map['sodnikId'] = sodnik.sodnikId;
      map['ime'] = sodnik.ime;
      map['priimek'] = sodnik.priimek;
      map['oe'] = sodnik.enota;
      map['enota'] = sodnik.enota;
      map['vloga'] = sodnik.vloga;
      if (sodnik.discipline.isNotEmpty) {
        map['discipline'] = sodnik.discipline;
      }
      if (sodnik.podpisBase64.isNotEmpty &&
          SignatureVectorCodec.isVectorJson(sodnik.podpisBase64) &&
          sodnik.podpisBase64.length <= 900) {
        map['podpis'] = sodnik.podpisBase64;
      }
    }
    return jsonEncode(map);
  }

  String get judgeQrPayload => buildJudgeQrPayload();

  String get prvaPomocUrl => 'http://$currentIp:$port/prva-pomoc?pin=$securityPin';

  void nastaviPrikazNavideznihVmesnikov(bool prikazi) {
    showVirtualInterfaces = prikazi;
    onStateChange();
  }

  //**************
  // Pametno razvrščanje in zaznava omrežnih vmesnikov za offline Hotspot: *
  // da prednost Windows/Linux Hotspotu (192.168.137.1, 10.42.x) in Wi-Fi, *
  // navidezne adapterje (vEthernet, WSL, Docker, VMware, VPN) pa potisne na konec *
  //**************
  // KAJ: Izloči loopback (127.0.0.1), APIPA (169.254.*) in podvojene IP-je,
  //      označi navidezne vmesnike prek 24 ključnih besed ter vsakemu izračuna
  //      prioritetno oceno (priorityScore):
  //      +1000 fizični, +500 točno 192.168.137.1 (Windows Mobile Hotspot),
  //      +450 podomrežje 192.168.137.*, +420 10.42.* (Linux NetworkManager AP),
  //      +200 Wi-Fi/Hotspot ime vmesnika, +100 zasebni LAN (RFC1918).
  // ZAKAJ: Na prenosnikih z WSL/Docker/Hyper-V bi sicer naivni izbor prvega IP-ja
  //        izbral navidezni vEthernet adapter, na katerega se telefoni v gozdu
  //        ne morejo povezati.
  static List<NetworkInterfaceInfo> rankNetworkInterfaces(
    List<({String name, String ip})> raw,
  ) {
    const virtualKeywords = <String>[
      'vethernet',
      'wsl',
      'docker',
      'hyper-v',
      'virtualbox',
      'vbox',
      'vmware',
      'vmnet',
      'zerotier',
      'tailscale',
      'wireguard',
      'utun',
      'tun',
      'tap',
      'loopback',
      'npcap',
      'teredo',
      'isatap',
      'bluetooth',
      'nordlynx',
      'proton',
      'hamachi',
      'radmin',
      'virtual',
    ];
    const hotspotKeywords = <String>[
      'wi-fi',
      'wifi',
      'wlan',
      'hotspot',
      'local area connection*',
      'ap',
      'wireless',
    ];

    final list = <NetworkInterfaceInfo>[];
    final seenIps = <String>{};

    for (final item in raw) {
      final ip = item.ip.trim();
      final name = item.name.trim();
      if (ip.isEmpty || ip == '127.0.0.1' || ip.startsWith('169.254.')) {
        continue;
      }
      if (!seenIps.add(ip)) continue;

      final lowerName = name.toLowerCase();
      final isWinDirectAp = lowerName.contains('wi-fi direct') ||
          lowerName.contains('local area connection*');
      final isVirtual = !isWinDirectAp &&
          virtualKeywords.any((kw) => lowerName.contains(kw));
      final isWinHotspot = ip == '192.168.137.1' ||
          ip.startsWith('192.168.137.') ||
          ip.startsWith('192.168.173.');
      final isLinuxHotspot = ip.startsWith('10.42.');
      final isPrivateLan =
          ip.startsWith('192.168.') || ip.startsWith('10.') || _jePrivatni172(ip);
      final nameSuggestsWifi = hotspotKeywords.any((kw) => lowerName.contains(kw));
      final isPreferredHotspot =
          !isVirtual && (isWinDirectAp || isWinHotspot || isLinuxHotspot || (nameSuggestsWifi && isPrivateLan));

      int score = 0;
      if (!isVirtual) score += 1000;
      if (isWinDirectAp && !isVirtual) score += 600;
      if (ip == '192.168.137.1') {
        score += 500;
      } else if (isWinHotspot) {
        score += 450;
      } else if (isLinuxHotspot) {
        score += 420;
      }
      if (nameSuggestsWifi && !isVirtual) score += 200;
      if (isPrivateLan && !isVirtual) score += 100;

      list.add(
        NetworkInterfaceInfo(
          ip: ip,
          interfaceName: name,
          isPreferredHotspot: isPreferredHotspot,
          isVirtual: isVirtual,
          priorityScore: score,
        ),
      );
    }

    list.sort((a, b) => b.priorityScore.compareTo(a.priorityScore));
    return list;
  }

  static bool _jePrivatni172(String ip) {
    if (!ip.startsWith('172.')) return false;
    final deli = ip.split('.');
    if (deli.length < 2) return false;
    final drugi = int.tryParse(deli[1]) ?? -1;
    return drugi >= 16 && drugi <= 31;
  }

  // Prebere vse razpoložljive IPv4 naslove na računalniku in samodejno izbere
  // najvišje ocenjeni Hotspot/Wi-Fi vmesnik (razen če je uporabnik ročno zaklenil IP).
  Future<void> osveziOmrezneVmesnike() async {
    networkInterfaces.clear();
    try {
      final raw = <({String name, String ip})>[];
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4) {
            raw.add((name: interface.name, ip: addr.address));
          }
        }
      }

      networkInterfaces = rankNetworkInterfaces(raw);

      if (networkInterfaces.isNotEmpty) {
        final obstojeciVeljaven = networkInterfaces.any((n) => n.ip == currentIp && !n.isVirtual);
        if (!manualIpLocked || !obstojeciVeljaven) {
          final prvi = visibleInterfaces.isNotEmpty ? visibleInterfaces.first : networkInterfaces.first;
          currentIp = prvi.ip;
        }
      } else {
        currentIp = '127.0.0.1';
      }
    } catch (_) {
      currentIp = 'Napaka pri branju IP';
    }
    onStateChange();
  }

  void izberiIp(String novIp, {bool rocnazaklenitev = true}) {
    currentIp = novIp.split(' ').first.trim();
    manualIpLocked = rocnazaklenitev;
    onStateChange();
  }

  void dodajVDnevnik(String tekst, {bool err = false, bool warn = false}) {
    dnevnik.insert(
      0,
      DnevnikVnosa(cas: DateTime.now(), sporocilo: tekst, isError: err, isWarning: warn),
    );
    if (dnevnik.length > 100) {
      dnevnik.removeLast();
    }
    onStateChange();
  }

  // Registracija ali osvežitev časa aktivnosti sodniške naprave
  void registrirajNapravo(String ip, String imeSodnika, {String sodnikId = '', String enota = ''}) {
    final idx = povezaneNaprave.indexWhere((d) => d.ip == ip);
    if (idx != -1) {
      povezaneNaprave[idx].zadnjaAktivnost = DateTime.now();
      if (imeSodnika.isNotEmpty) povezaneNaprave[idx].imeSodnika = imeSodnika;
      if (sodnikId.isNotEmpty) povezaneNaprave[idx].sodnikId = sodnikId;
      if (enota.isNotEmpty) povezaneNaprave[idx].enota = enota;
    } else {
      povezaneNaprave.add(
        PovezanaNaprava(
          ip: ip,
          sodnikId: sodnikId,
          imeSodnika: imeSodnika.isEmpty ? 'Sodnik ($ip)' : imeSodnika,
          enota: enota,
          zadnjaAktivnost: DateTime.now(),
        ),
      );
      dodajVDnevnik('Nova naprava povezana: ${imeSodnika.isEmpty ? ip : imeSodnika}');
    }
    onStateChange();
  }

  // Odpre sistemske nastavitve za mobilno dostopno točko (Hotspot)
  Future<void> odpriHotspotNastavitve() async {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', 'ms-settings:network-mobilehotspot']);
      } else if (Platform.isLinux) {
        await Process.run('nm-connection-editor', []);
      }
    } catch (_) {
      dodajVDnevnik('Ni mogoče samodejno odpreti nastavitev dostopne točke.', err: true);
    }
  }

  // Varen zapis UTF-8 JSON odgovora brez šumnikov v HTTP glavah
  Future<void> _posljiJson(HttpRequest request, Object body, {int status = HttpStatus.ok}) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    request.response.add(utf8.encode(jsonEncode(body)));
    await request.response.close();
  }

  // Preveri PIN v glavi Authorization: sprejme surov '<pin>' ali 'Bearer <pin>',
  // kot ga pošilja ZGS-Sodnik PovezavaProvider._headers ('Authorization: Bearer ...').
  bool _jePinVeljaven(String? authHeader) {
    if (authHeader == null) return false;
    final trimmed = authHeader.trim();
    if (trimmed == securityPin) return true;
    if (trimmed.toLowerCase().startsWith('bearer ')) {
      return trimmed.substring(7).trim() == securityPin;
    }
    return false;
  }

  // Odstrani ne-ASCII znake iz vhodnih HTTP glav za varno beleženje;
  // ZGS-Sodnik v PovezavaProvider._varnoImeZaHeader šumnike predhodno pretvori v ASCII.
  String _varniHeader(String? val) {
    if (val == null || val.isEmpty) return '';
    try {
      return utf8.decode(latin1.encode(val), allowMalformed: true).trim();
    } catch (_) {
      return val.trim();
    }
  }

  //**************
  // Zagon lokalnega HTTP strežnika (privzeto 0.0.0.0:8080, ali port 0 za test) *
  //**************
  // KAJ: Počisti morebiten prejšnji strežnik, opcijsko osveži IPv4 vmesnike,
  //      veže HttpServer na InternetAddress.anyIPv4, nastavi usmerjevalnik vseh
  //      javnih (/live, /api/public_rezultati) in z PIN-om zaščitenih poti (/api/*)
  //      ter na koncu izvede lokalno samopreverjanje (preveriDosegljivostStreznika).
  // STRANSKI UČINKI: Odpre TCP vtičnico, posodobi isRunning/port/securityPin,
  //                  zapiše v dnevnik in sproži onStateChange() -> notifyListeners().
  // Samodejni zagon celotnega sistema:
  // 1) Po potrebi vklopi PC-jevo Wi-Fi dostopno točko brez interneta (Wi-Fi Direct SoftAP)
  // 2) Počaka na IPv4 vmesnik dostopne točke in ga samodejno izbere
  // 3) Zažene HTTP strežnik na 0.0.0.0:port + opcijsko preusmeritev na vratih 80
  // 4) Preveri Windows Požarni zid za TCP vrata
  static bool _jeNamenskiHotspotVmesnik(NetworkInterfaceInfo n) {
    final lowerName = n.interfaceName.toLowerCase();
    return n.ip.startsWith('192.168.137.') ||
        n.ip.startsWith('192.168.173.') ||
        n.ip.startsWith('10.42.') ||
        lowerName.contains('wi-fi direct') ||
        lowerName.contains('local area connection*');
  }

  Future<void> zazeniVseSamodejno({bool startHotspotAntenna = true}) async {
    await hotspot.naloziNastavitve();
    port = hotspot.savedPort;
    securityPin = hotspot.savedPin;
    manualIpLocked = false;
    _hotspotIpPollTimer?.cancel();
    _hotspotIpPollTimer = null;

    bool imaNamenskiHotspotIp = false;
    if (startHotspotAntenna && (Platform.isWindows || Platform.isLinux)) {
      final ok = await hotspot.startHotspot();
      if (ok) {
        dodajVDnevnik('Wi-Fi dostopna točka "${hotspot.ssid}" vklopljena (brez interneta).');
        for (int i = 0; i < 8; i++) {
          await osveziOmrezneVmesnike();
          imaNamenskiHotspotIp = networkInterfaces.any(_jeNamenskiHotspotVmesnik);
          if (imaNamenskiHotspotIp) break;
          await Future.delayed(const Duration(milliseconds: 500));
        }
        if (!imaNamenskiHotspotIp) {
          int ticks = 0;
          _hotspotIpPollTimer = Timer.periodic(const Duration(seconds: 4), (t) async {
            ticks++;
            await osveziOmrezneVmesnike();
            if (networkInterfaces.any(_jeNamenskiHotspotVmesnik) || ticks >= 15) {
              t.cancel();
              if (_hotspotIpPollTimer == t) {
                _hotspotIpPollTimer = null;
              }
            }
          });
        }
      } else if (hotspot.lastError.isNotEmpty) {
        dodajVDnevnik(hotspot.lastError, warn: true);
      }
    }

    await start(securityPin, customPort: port);
    await _zazeniPort80Preusmeritev();
    await hotspot.checkFirewallRule(port);
  }

  Future<void> _zazeniPort80Preusmeritev() async {
    await _port80RedirectServer?.close(force: true);
    _port80RedirectServer = null;
    if (port == 80) return;
    try {
      _port80RedirectServer = await HttpServer.bind(InternetAddress.anyIPv4, 80, shared: true);
      _port80RedirectServer!.listen((req) async {
        try {
          final host = (currentIp.isNotEmpty && !currentIp.contains(' ')) ? currentIp : '192.168.137.1';
          req.response.statusCode = HttpStatus.found;
          req.response.headers.set('Location', 'http://$host:$port/live');
          await req.response.close();
        } catch (_) {}
      });
      dodajVDnevnik('Opcijska preusmeritev vrat 80 -> http://$currentIp:$port/live aktivna.');
    } catch (_) {
      // Vrata 80 niso prosta ali zahtevajo povišane pravice — /live na vratih 8080 dela normalno
    }
  }

  Future<void> start(String pin, {int? customPort, bool skipInterfaceScan = false}) async {
    if (isRunning) {
      await stop(stopHotspot: false);
    }
    securityPin = pin.trim().isEmpty ? '1234' : pin.trim();
    if (customPort != null) {
      port = customPort;
    }
    selfCheckPassed = null;
    selfCheckMessage = '';
    if (!skipInterfaceScan) {
      await osveziOmrezneVmesnike();
    }

    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
      port = _server!.port;
      isRunning = true;
      dodajVDnevnik('Strežnik zagnan na 0.0.0.0:$port (priporočen IP: $currentIp, PIN: $securityPin)');
      onStateChange();

      _server!.listen((HttpRequest request) async {
        try {
          // Izključno ASCII CORS glave brez šumnikov (vključujejo sodniške glave
          // X-Judge-Name, X-Judge-Id, X-Judge-Unit, X-Judge-Role iz ZGS-Sodnik
          // PovezavaProvider._headers za morebitne spletne ali pred-zahtevke OPTIONS).
          request.response.headers.set('Access-Control-Allow-Origin', '*');
          request.response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
          request.response.headers.set(
            'Access-Control-Allow-Headers',
            'Origin, Content-Type, Authorization, X-Pin, X-Judge-Name, X-Judge-Id, X-Judge-Unit, X-Judge-Role',
          );

          if (request.method == 'OPTIONS') {
            request.response.statusCode = HttpStatus.ok;
            await request.response.close();
            return;
          }

          final path = request.uri.path;
          final clientIp = request.connectionInfo?.remoteAddress.address ?? 'Neznan IP';

          // 1. GET /live (brez PIN-a): javna spletna stran za gledalce / projektor,
          //    ki vsaki 2 sekundi kliče /api/public_rezultati (QR koda v ZavihekServer).
          if (path == '/live' && request.method == 'GET') {
            request.response.statusCode = HttpStatus.ok;
            request.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
            request.response.add(utf8.encode(_getHtmlProjector()));
            await request.response.close();
            return;
          }

          // 2. GET /api/public_rezultati (brez PIN-a): javni JSON s posamezno,
          //    domačo in ekipno lestvico ter zadnjim dogodkom za /live brskalnik.
          if (path == '/api/public_rezultati' && request.method == 'GET') {
            await _obdelajJavneRezultate(request);
            return;
          }

          // 2b. GET /prva-pomoc: samostojna 100 % offline spletna forma za postajo Prve pomoči.
          if (path == '/prva-pomoc' && request.method == 'GET') {
            final konfig = getKonfiguracija();
            request.response.statusCode = HttpStatus.ok;
            request.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
            request.response.add(
              utf8.encode(buildPrvaPomocHtml(competitionName: konfig.nazivTekmovanja)),
            );
            await request.response.close();
            return;
          }

          // 2c. GET /api/prva-pomoc/tekmovalci & /api/prva-pomoc/zapisniki (PIN prek glave ali ?pin=).
          if (path == '/api/prva-pomoc/tekmovalci' && request.method == 'GET') {
            final pinCandidate = request.headers.value('Authorization') ??
                request.headers.value('X-Pin') ??
                request.uri.queryParameters['pin'];
            if (!_jePinVeljaven(pinCandidate)) {
              await _posljiJson(request, {'error': 'Neveljaven PIN.'}, status: HttpStatus.unauthorized);
              return;
            }
            final seznam = List<Tekmovalec>.from(getTekmovalci())
              ..sort((a, b) => a.startnaSt.compareTo(b.startnaSt));
            final ppList = getPrvaPomocZapisniki?.call() ?? <PrvaPomocZapisnik>[];
            await _posljiJson(request, {
              'status': 'ok',
              'tekmovalci': seznam.map((t) {
                final zadnjiPp = ppList.where((p) => p.tekmovalecId == t.id).lastOrNull;
                return {
                  'id': t.id,
                  'startnaSt': t.startnaSt,
                  'ime': t.ime,
                  'priimek': t.priimek,
                  'ekipa': t.ekipa,
                  'imaPrvoPomoc': t.imaPrvoPomoc,
                  'prvaPomocOpravljena': zadnjiPp?.opravil == true,
                  'prvaPomocTocke': zadnjiPp?.tocke ?? 0,
                };
              }).toList(),
            });
            return;
          }

          if (path == '/api/prva-pomoc/zapisniki' && request.method == 'GET') {
            final pinCandidate = request.headers.value('Authorization') ??
                request.headers.value('X-Pin') ??
                request.uri.queryParameters['pin'];
            if (!_jePinVeljaven(pinCandidate)) {
              await _posljiJson(request, {'error': 'Neveljaven PIN.'}, status: HttpStatus.unauthorized);
              return;
            }
            final ppList = getPrvaPomocZapisniki?.call() ?? <PrvaPomocZapisnik>[];
            await _posljiJson(request, {
              'status': 'ok',
              'zapisniki': ppList.map((e) => e.toJson()).toList(),
            });
            return;
          }

          // 2d. POST /api/prva-pomoc: idempotentno shranjevanje pregleda Prve pomoči s podpisoma.
          if (path == '/api/prva-pomoc' && request.method == 'POST') {
            final content = await utf8.decoder.bind(request).join();
            try {
              final data = jsonDecode(content) as Map<String, dynamic>;
              final pinCandidate = request.headers.value('Authorization') ??
                  request.headers.value('X-Pin') ??
                  request.uri.queryParameters['pin'] ??
                  data['pin']?.toString();
              if (!_jePinVeljaven(pinCandidate)) {
                await _posljiJson(request, {'error': 'Neveljaven PIN.'}, status: HttpStatus.unauthorized);
                return;
              }
              final handler = onPrvaPomocSubmit;
              if (handler == null) {
                await _posljiJson(request, {'error': 'Ni aktivnega tekmovanja.'}, status: HttpStatus.badRequest);
                return;
              }
              final vir = (data['ocenjevalecIme'] ?? '').toString().trim().isNotEmpty
                  ? data['ocenjevalecIme'].toString().trim()
                  : clientIp;
              final res = await handler(data, vir);
              if (res['status'] != 'ok') {
                await _posljiJson(request, res, status: HttpStatus.badRequest);
                return;
              }
              if (res['duplicate'] != true) {
                dodajVDnevnik('Prva pomoč ($vir): #${res['startnaSt'] ?? ''} ${res['tekmovalecIme'] ?? ''}');
              }
              await _posljiJson(request, res);
            } catch (e) {
              await _posljiJson(
                request,
                {'error': 'Neveljavni podatki Prve pomoči ($e).'},
                status: HttpStatus.badRequest,
              );
            }
            return;
          }

          // 3. Preverjanje PIN-a za vse zaščitene poti /api/* (401 Unauthorized ob napaki)
          final authHeader = request.headers.value('Authorization');
          final judgeName = _varniHeader(request.headers.value('X-Judge-Name'));
          final judgeId = _varniHeader(request.headers.value('X-Judge-Id'));
          final judgeUnit = _varniHeader(request.headers.value('X-Judge-Unit'));

          if (!_jePinVeljaven(authHeader)) {
            dodajVDnevnik('Zavrnjen dostop z $clientIp (Neveljaven PIN)', err: true);
            await _posljiJson(
              request,
              {'error': 'Neveljaven PIN.'},
              status: HttpStatus.unauthorized,
            );
            return;
          }

          // Vsak avtoriziran klic osveži čas zadnje aktivnosti naprave v povezaneNaprave.
          registrirajNapravo(clientIp, judgeName, sodnikId: judgeId, enota: judgeUnit);

          // 4. GET /api/ping: srčni utrip (heartbeat) iz ZGS-Sodnik
          //    PovezavaProvider._izvediHeartbeat() (vsakih 18s) in rezervni test v
          //    poveziInOsvezi(). Vrača 'konfigVerzija' in 'steviloTekmovalcev', da
          //    telefon samodejno zazna spremembe pravilnika ali naknadne tekmovalce.
          if (path == '/api/ping' && request.method == 'GET') {
            final konfig = getKonfiguracija();
            final datum = getDatumTekme();
            await _posljiJson(request, {
              'status': 'ok',
              'tekmovanje': konfig.nazivTekmovanja,
              'organizator': konfig.organizator,
              'kraj': konfig.kraj,
              'tipTekmovanja': konfig.tip.name,
              'konfigVerzija': konfig.verzijaKonfiguracije,
              'posodobljenoOb': konfig.posodobljenoOb?.toIso8601String() ?? '',
              'datum': datum?.toIso8601String() ?? '',
              'steviloTekmovalcev': getTekmovalci().length,
              'message': 'Povezava s strežnikom SK-Evidenca (LogScore) uspešna.',
            });
            return;
          }

          // 5. GET /api/konfiguracija: prenese polni KonfiguracijaTekmovanja.toJson()
          //    v ZGS-Sodnik PovezavaProvider._prenesiKonfiguracijo() -> KonfiguracijaPravil.fromJson().
          if (path == '/api/konfiguracija' && request.method == 'GET') {
            final konfig = getKonfiguracija();
            await _posljiJson(request, konfig.toJson());
            return;
          }

          // 6. POST /api/sodnik/prijava: prvi stik iz ZGS-Sodnik
          //    PovezavaProvider.poveziInOsvezi(). Pokliče onJudgeLogin (TekmovanjeProvider.obdelajPrijavoSodnika)
          //    za registracijo sodnika in takoj vrne tako 'konfiguracija' kot sortirane 'tekmovalci'.
          if (path == '/api/sodnik/prijava' && request.method == 'POST') {
            final content = await utf8.decoder.bind(request).join();
            try {
              final data = jsonDecode(content) as Map<String, dynamic>;
              final sIme = '${data['ime'] ?? ''} ${data['priimek'] ?? ''}'.trim();
              final sEnota = (data['enota'] ?? '').toString();
              final sId = (data['sodnikId'] ?? '').toString();
              registrirajNapravo(
                clientIp,
                sIme.isEmpty ? judgeName : sIme,
                sodnikId: sId,
                enota: sEnota,
              );
              onJudgeLogin(data, clientIp);
              dodajVDnevnik('Sodnik prijavljen: ${sIme.isEmpty ? clientIp : sIme} ($sEnota)');
              final konfig = getKonfiguracija();
              final seznam = List<Tekmovalec>.from(getTekmovalci())
                ..sort((a, b) => a.startnaSt.compareTo(b.startnaSt));
              await _posljiJson(request, {
                'status': 'ok',
                'message': 'Prijava sodnika uspešna.',
                'konfiguracija': konfig.toJson(),
                'tekmovalci': seznam.map((t) => t.toApiJson(konfig)).toList(),
              });
            } catch (e) {
              dodajVDnevnik('Napaka pri prijavi sodnika z $clientIp: $e', err: true);
              await _posljiJson(
                request,
                {'error': 'Neveljavni podatki prijave sodnika.'},
                status: HttpStatus.badRequest,
              );
            }
            return;
          }

          // 7. GET /api/tekmovalci: vrne seznam tekmovalcev sortiran po štartni št.
          //    prek Tekmovalec.toApiJson(konfig) za ZGS-Sodnik
          //    PovezavaProvider.naloziTekmovalceIzStreznika() -> TekmovalecModel.fromJson().
          if (path == '/api/tekmovalci' && request.method == 'GET') {
            final konfig = getKonfiguracija();
            final seznam = List<Tekmovalec>.from(getTekmovalci())
              ..sort((a, b) => a.startnaSt.compareTo(b.startnaSt));
            await _posljiJson(request, seznam.map((t) => t.toApiJson(konfig)).toList());
            return;
          }

          // 8. POST /api/rezultat: sprejem elektronskega zapisnika iz ZGS-Sodnik
          //    (PovezavaProvider.shraniInPosljiZapisnik, posljiRezultatDiscipline ali
          //     posljiCakajoceRezultate). Posreduje v TekmovanjeProvider.obdelajPrejetiZapisnik
          //    in vrne 'izgubaObracanjaLetveUveljavljena', če je prišlo do izničenja I. discipline.
          if (path == '/api/rezultat' && request.method == 'POST') {
            final content = await utf8.decoder.bind(request).join();
            try {
              final data = jsonDecode(content) as Map<String, dynamic>;
              final sodnikObj = data['sodnik'] is Map ? data['sodnik'] as Map : null;
              final sodnikPolno = sodnikObj != null
                  ? '${sodnikObj['ime'] ?? ''} ${sodnikObj['priimek'] ?? ''}'.trim()
                  : '';
              final vir = sodnikPolno.isNotEmpty
                  ? sodnikPolno
                  : (judgeName.isNotEmpty ? judgeName : clientIp);

              final res = await onScoreUpdate(data, vir);
              if (!res.uspeh) {
                dodajVDnevnik(res.sporocilo, err: true);
                await _posljiJson(
                  request,
                  {'error': res.sporocilo},
                  status: HttpStatus.badRequest,
                );
                return;
              }
              if (res.tekmovalecId.isNotEmpty) {
                zadnjiPosodobljenId = res.tekmovalecId;
              }
              if (!res.duplikat) {
                dodajVDnevnik(res.sporocilo, warn: res.izgubaObracanjaLetveUveljavljena);
              }
              await _posljiJson(request, {
                'status': 'ok',
                'info': res.sporocilo,
                'idempotent': res.duplikat,
                'duplicate': res.duplikat,
                'izgubaObracanjaLetveUveljavljena': res.izgubaObracanjaLetveUveljavljena,
              });
            } catch (e) {
              dodajVDnevnik('Napaka pri branju zapisnika z $clientIp: $e', err: true);
              await _posljiJson(
                request,
                {'error': 'Neveljaven format JSON zapisnika.'},
                status: HttpStatus.badRequest,
              );
            }
            return;
          }

          // 9. POST /api/tekmovalec/offline: varna sinhronizacija tekmovalcev,
          //    dodanih na terenu v ZGS-Sodnik brez povezave.
          if (path == '/api/tekmovalec/offline' && request.method == 'POST') {
            final content = await utf8.decoder.bind(request).join();
            try {
              final data = jsonDecode(content) as Map<String, dynamic>;
              final vir = judgeName.isNotEmpty ? judgeName : clientIp;
              final handler = onOfflineCompetitorSync;
              if (handler == null) {
                await _posljiJson(request, {'error': 'Ni aktivnega tekmovanja.'}, status: HttpStatus.badRequest);
                return;
              }
              final res = handler(data, vir);
              if (res['status'] != 'ok') {
                await _posljiJson(request, res, status: HttpStatus.badRequest);
                return;
              }
              dodajVDnevnik(
                'Terenski tekmovalec sinhroniziran ($vir): #${res['startnaSt']}',
                warn: res['matchedExisting'] != true,
              );
              await _posljiJson(request, res);
            } catch (e) {
              await _posljiJson(
                request,
                {'error': 'Neveljavni podatki tekmovalca ($e).'},
                status: HttpStatus.badRequest,
              );
            }
            return;
          }

          // 10. POST /api/tekmovalec/tehnika: posodobitev št. matic / skupine žage s terena.
          if (path == '/api/tekmovalec/tehnika' && request.method == 'POST') {
            final content = await utf8.decoder.bind(request).join();
            try {
              final data = jsonDecode(content) as Map<String, dynamic>;
              final vir = judgeName.isNotEmpty ? judgeName : clientIp;
              final ok = onCompetitorTechUpdate?.call(data, vir) ?? false;
              if (!ok) {
                await _posljiJson(request, {'error': 'Tekmovalec ni najden.'}, status: HttpStatus.badRequest);
                return;
              }
              await _posljiJson(request, {'status': 'ok'});
            } catch (e) {
              await _posljiJson(request, {'error': 'Neveljavni tehnični podatki ($e).'}, status: HttpStatus.badRequest);
            }
            return;
          }

          await _posljiJson(
            request,
            {'error': 'Pot ne obstaja.'},
            status: HttpStatus.notFound,
          );
        } catch (e) {
          dodajVDnevnik('Sistemska napaka pri obdelavi zahtevka: $e', err: true);
          try {
            await _posljiJson(
              request,
              {'error': 'Notranja napaka strežnika.'},
              status: HttpStatus.internalServerError,
            );
          } catch (_) {}
        }
      });

      if (!skipInterfaceScan) {
        await preveriDosegljivostStreznika();
      }
    } catch (e) {
      currentIp = 'Napaka (Port $port zaseden?)';
      isRunning = false;
      selfCheckPassed = false;
      selfCheckMessage = 'Zagon na vratih $port ni uspel.';
      dodajVDnevnik('Napaka pri zagonu strežnika: $e', err: true);
      onStateChange();
    }
  }

  // Samodejni ponovni zagon strežnika brez osirotelih vtičnic
  Future<void> restart({String? newPin, int? customPort, bool restartHotspot = false}) async {
    await stop(stopHotspot: restartHotspot);
    if (restartHotspot) {
      await zazeniVseSamodejno();
      return;
    }
    await start(
      newPin ?? securityPin,
      customPort: customPort ?? port,
    );
    await _zazeniPort80Preusmeritev();
    await hotspot.checkFirewallRule(port);
  }

  // Lokalni preizkus dosegljivosti strežnika na izbranem IP-ju
  Future<bool> preveriDosegljivostStreznika() async {
    if (!isRunning) {
      selfCheckPassed = false;
      selfCheckMessage = 'Strežnik ni zagnan.';
      onStateChange();
      return false;
    }
    final targetIp = (currentIp.isEmpty || currentIp.contains(' ')) ? '127.0.0.1' : currentIp;
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await client.get(targetIp, port, '/api/ping');
      req.headers.set('Authorization', 'Bearer $securityPin');
      final res = await req.close().timeout(const Duration(seconds: 3));
      await res.drain<void>();
      final ok = res.statusCode == HttpStatus.ok;
      selfCheckPassed = ok;
      selfCheckMessage = ok
          ? 'Strežnik je dosegljiv na $targetIp:$port'
          : 'Strežnik vrnil kodo ${res.statusCode} na $targetIp:$port';
      if (ok) {
        dodajVDnevnik('Samopreverjanje OK: http://$targetIp:$port/api/ping');
      } else {
        dodajVDnevnik(selfCheckMessage, warn: true);
      }
      onStateChange();
      return ok;
    } catch (e) {
      selfCheckPassed = false;
      selfCheckMessage = 'Lokalni test na $targetIp:$port ni uspel ($e).';
      dodajVDnevnik(selfCheckMessage, warn: true);
      onStateChange();
      return false;
    } finally {
      client.close(force: true);
    }
  }

  // Zgradi javni JSON odziv za GET /api/public_rezultati (uporablja ga HTML
  // stran /live vsaki 2s). Razvrsti posameznike po primerjajTekmovalcaSkupno,
  // loči domačo konkurenco prek jeTekmovalecGost in sešteje najboljših
  // konfig.steviloClanovEkipe članov vsake ekipe.
  Future<void> _obdelajJavneRezultate(HttpRequest request) async {
    final konfig = getKonfiguracija();
    final vsi = List<Tekmovalec>.from(getTekmovalci());
    final sortiraniPosamezno = List<Tekmovalec>.from(vsi)..sort(primerjajTekmovalcaSkupno);
    final sortiraniDomaci = sortiraniPosamezno.where((t) => !jeTekmovalecGost(t, konfig)).toList();

    final ekipe = izracunajEkipnoLestvico(vsi, konfig);
    final ekipnoList = ekipe
        .map((e) => {
              'ekipa': e.ekipa,
              'tocke': e.skupajTocke,
              'cas': e.skupajCas,
              'jeGost': e.jeGost,
              'clani': e.vsiClani.length,
              'tekmovalci': e.vsiClani.map((m) => '${m.ime} ${m.priimek} (${m.skupajTocke})').toList(),
            })
        .toList();

    final d = getDatumTekme();
    final datumStr = d != null ? '${d.day}.${d.month}.${d.year}' : '';

    await _posljiJson(request, {
      'naziv': konfig.nazivTekmovanja,
      'organizator': konfig.organizator,
      'kraj': konfig.kraj,
      'tipTekmovanja': konfig.tip.name,
      'datum': datumStr,
      'zadnjiId': zadnjiPosodobljenId,
      'zadnjiRezultat': getZadnjiLiveRezultat()?.toJson(),
      'posamezno': sortiraniPosamezno.map((t) => t.toApiJson(konfig)).toList(),
      'posameznoDomaci': sortiraniDomaci.map((t) => t.toApiJson(konfig)).toList(),
      'ekipno': ekipnoList,
    });
  }

  Future<void> stop({bool stopHotspot = false}) async {
    _hotspotIpPollTimer?.cancel();
    _hotspotIpPollTimer = null;
    await _server?.close(force: true);
    _server = null;
    await _port80RedirectServer?.close(force: true);
    _port80RedirectServer = null;
    isRunning = false;
    selfCheckPassed = null;
    selfCheckMessage = '';
    povezaneNaprave.clear();
    if (stopHotspot) {
      await hotspot.stopHotspot();
    }
    dodajVDnevnik('Strežnik ustavljen.');
    onStateChange();
  }

  //**************
  // Čist editorial zelen HTML/CSS/JS prikazovalnik za gledalce preko /live QR kode *
  //**************
  String _getHtmlProjector() {
    return '''
<!DOCTYPE html>
<html lang="sl">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>LogScore SK-Evidenca — Rezultati v živo</title>
  <style>
    * { box-sizing: border-box; }
    body {
      background: #FAF9F5;
      color: #1A1D1B;
      font-family: 'Segoe UI', system-ui, -apple-system, Roboto, sans-serif;
      margin: 0;
      padding: 16px 22px;
      height: 100vh;
      display: flex;
      flex-direction: column;
      overflow: hidden;
      font-variant-numeric: tabular-nums;
    }
    header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      background: #FFFFFF;
      border: 1px solid #E4E6E1;
      border-radius: 12px;
      padding: 12px 20px;
      margin-bottom: 12px;
    }
    .brand { display: flex; align-items: center; gap: 14px; }
    .brand-icon {
      background: #2D6A4F;
      color: #FFFFFF;
      width: 42px; height: 42px; border-radius: 10px;
      display: flex; align-items: center; justify-content: center; font-size: 1.3rem;
    }
    .title-box h1 { margin: 0; color: #1A1D1B; font-size: 1.25rem; font-weight: 700; }
    .title-box span { font-size: 0.85rem; color: #5F6B64; }
    .controls-bar { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
    .btn-ctrl {
      background: #F4F3EE;
      color: #1A1D1B;
      border: 1px solid #E4E6E1;
      padding: 7px 13px; border-radius: 8px; cursor: pointer; font-weight: 600; font-size: 0.82rem;
    }
    .btn-ctrl.active, .btn-ctrl:hover { background: #2D6A4F; border-color: #2D6A4F; color: #FFFFFF; }
    .clock-box {
      font-size: 1.05rem; font-weight: 700; color: #1A1D1B;
      background: #F4F3EE; border: 1px solid #E4E6E1; padding: 6px 12px; border-radius: 8px;
    }
    .live-badge {
      display: flex; align-items: center; gap: 7px;
      background: rgba(45, 106, 79, 0.1); border: 1px solid rgba(45, 106, 79, 0.35);
      padding: 6px 12px; border-radius: 20px; font-weight: 700; font-size: 0.82rem; color: #2D6A4F;
    }
    .dot { width: 8px; height: 8px; background-color: #2D6A4F; border-radius: 50%; animation: pulse 1.6s infinite; }
    @keyframes pulse { 0% { opacity: 0.5; transform: scale(0.9); } 50% { opacity: 1; transform: scale(1.2); } 100% { opacity: 0.5; transform: scale(0.9); } }
    .toast-banner {
      display: none; align-items: center; justify-content: space-between;
      background: #FFFFFF;
      border: 1px solid #2D6A4F; border-left: 4px solid #2D6A4F; border-radius: 10px;
      padding: 10px 18px; margin-bottom: 10px; color: #1A1D1B;
    }
    .toast-banner.show { display: flex; }
    .podium-bar { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px; margin-bottom: 12px; }
    .podium-card {
      background: #FFFFFF; border-radius: 12px; padding: 12px 16px;
      display: flex; align-items: center; justify-content: space-between; border: 1px solid #E4E6E1;
    }
    .podium-card.gold { border-left: 4px solid #C99A2E; }
    .podium-card.silver { border-left: 4px solid #7A8694; }
    .podium-card.bronze { border-left: 4px solid #A86434; }
    .podium-name { font-weight: 700; font-size: 1.02rem; }
    .podium-team { color: #5F6B64; font-size: 0.82rem; }
    .podium-pts { color: #2D6A4F; font-weight: 800; font-size: 1.25rem; text-align: right; }
    .grid-container { display: grid; grid-template-columns: 2.35fr 1fr; gap: 14px; flex: 1; min-height: 0; }
    .panel {
      background: #FFFFFF; border: 1px solid #E4E6E1;
      border-radius: 12px; padding: 14px 16px; display: flex; flex-direction: column; overflow: hidden;
    }
    .panel-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 8px; padding-bottom: 8px; border-bottom: 1px solid #E4E6E1; }
    .panel h2 { margin: 0; color: #1A1D1B; font-size: 1.02rem; font-weight: 700; }
    .panel-header span { font-size: 0.85rem; color: #5F6B64; font-weight: 600; }
    .table-wrap { overflow-y: auto; flex: 1; }
    table { width: 100%; border-collapse: collapse; }
    th, td { padding: 9px 7px; text-align: center; border-bottom: 1px solid #ECEEE9; font-size: 0.94rem; }
    th { background-color: #F4F3EE; color: #5F6B64; position: sticky; top: 0; font-size: 0.76rem; text-transform: uppercase; letter-spacing: 0.5px; }
    .left { text-align: left; }
    .total-pts { color: #2D6A4F; font-weight: 800; font-size: 1.05rem; }
    .team-members { color: #5F6B64; font-size: 0.78rem; margin-top: 2px; }
    @media (max-width: 960px) {
      body { height: auto; min-height: 100vh; overflow-y: auto; }
      .grid-container { grid-template-columns: 1fr; }
      .panel { overflow: visible; }
      .table-wrap { overflow-y: visible; }
      .podium-bar { grid-template-columns: 1fr; }
    }
  </style>
  <script>
    let autoScroll = false;
    let scrollDir = 1;
    let onlyDomestic = false;
    let lastToastId = '';
    let toastTimeout = null;

    function esc(s) {
      return String(s == null ? '' : s)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#39;');
    }

    function toggleAutoScroll() {
      autoScroll = !autoScroll;
      document.getElementById('btn-scroll').classList.toggle('active', autoScroll);
    }
    function toggleFilter() {
      onlyDomestic = !onlyDomestic;
      document.getElementById('btn-filter').classList.toggle('active', onlyDomestic);
      document.getElementById('btn-filter').innerText = onlyDomestic ? 'Filter: Samo domači' : 'Filter: Vsi';
      osveziPodatke();
    }
    function toggleFullScreen() {
      if (!document.fullscreenElement) document.documentElement.requestFullscreen();
      else document.exitFullscreen();
    }
    function posodobiUro() {
      document.getElementById('clock').innerText = new Date().toLocaleTimeString('sl-SI');
    }
    setInterval(posodobiUro, 1000);
    setInterval(() => {
      if (!autoScroll) return;
      const wrap = document.getElementById('pos-wrap');
      if (!wrap) return;
      wrap.scrollTop += scrollDir * 1.5;
      if (wrap.scrollTop + wrap.clientHeight >= wrap.scrollHeight - 2) scrollDir = -1;
      if (wrap.scrollTop <= 0) scrollDir = 1;
    }, 40);

    async function osveziPodatke() {
      try {
        const res = await fetch('/api/public_rezultati');
        const data = await res.json();
        document.getElementById('naslov-tekme').innerText = data.naziv || 'Gozdarsko tekmovanje';
        document.getElementById('datum-tekme').innerText = (data.organizator || '') + ' • ' + (data.datum || '');

        const toast = document.getElementById('toast');
        if (data.zadnjiRezultat && data.zadnjiRezultat.dogodekId && data.zadnjiRezultat.dogodekId !== lastToastId) {
          lastToastId = data.zadnjiRezultat.dogodekId;
          toast.classList.add('show');
          document.getElementById('toast-text').innerText =
            'ZADNJI REZULTAT: #' + data.zadnjiRezultat.startnaSt + ' ' + data.zadnjiRezultat.tekmovalecIme +
            ' — ' + data.zadnjiRezultat.disciplinaNaziv + ': ' + data.zadnjiRezultat.tocke + ' t (' +
            Number(data.zadnjiRezultat.cas || 0).toFixed(2) + 's)';
          if (toastTimeout) clearTimeout(toastTimeout);
          toastTimeout = setTimeout(() => toast.classList.remove('show'), 6000);
        }

        const seznam = onlyDomestic ? (data.posameznoDomaci || []) : (data.posamezno || []);
        const ekipe = onlyDomestic ? (data.ekipno || []).filter(e => !e.jeGost) : (data.ekipno || []);
        document.getElementById('pos-count').innerText = seznam.length + ' tekmovalcev';
        document.getElementById('ek-count').innerText = ekipe.length + ' ekip';

        const podium = document.getElementById('podium-bar');
        const medals = ['🥇', '🥈', '🥉'];
        const classes = ['gold', 'silver', 'bronze'];
        podium.innerHTML = '';
        for (let i = 0; i < 3; i++) {
          const t = seznam[i];
          if (t) {
            podium.innerHTML += '<div class="podium-card ' + classes[i] + '">' +
              '<div><div class="podium-name">' + medals[i] + ' #' + esc(t.startnaSt) + ' ' + esc(t.ime) + ' ' + esc(t.priimek) + '</div>' +
              '<div class="podium-team">' + esc(t.ekipa || 'Samostojni') + '</div></div>' +
              '<div><div class="podium-pts">' + esc(t.skupajTocke) + ' t</div>' +
              '<div class="podium-team">' + Number(t.skupajCas || 0).toFixed(2) + 's</div></div></div>';
          }
        }

        const tbody = document.getElementById('posamezno-body');
        tbody.innerHTML = '';
        seznam.forEach((t, i) => {
          const tr = document.createElement('tr');
          tr.innerHTML = '<td>' + (i + 1) + '.</td>' +
            '<td><strong>' + esc(t.startnaSt) + '</strong></td>' +
            '<td class="left"><strong>' + esc(t.ime) + ' ' + esc(t.priimek) + '</strong> <span style="color:#8da191;font-size:0.82em;">(' + esc(t.ekipa || '-') + ')</span></td>' +
            '<td>' + esc(t.obrLetve) + '</td><td>' + esc(t.kombRez) + '</td><td>' + esc(t.precRez) + '</td>' +
            '<td>' + esc(t.zasek) + '</td><td>' + esc(t.klescenje) + '</td><td>' + esc(t.balon) + '</td>' +
            '<td class="total-pts">' + esc(t.skupajTocke) + '</td>' +
            '<td>' + Number(t.skupajCas || 0).toFixed(2) + 's</td>';
          tbody.appendChild(tr);
        });

        const ekBody = document.getElementById('ekipno-body');
        ekBody.innerHTML = '';
        ekipe.forEach((e, i) => {
          const tr = document.createElement('tr');
          tr.innerHTML = '<td>' + (i + 1) + '.</td>' +
            '<td class="left"><strong>' + esc(e.ekipa) + '</strong>' +
            '<div class="team-members">' + (e.tekmovalci || []).map(esc).join(' • ') + '</div></td>' +
            '<td class="total-pts">' + esc(e.tocke) + '</td>';
          ekBody.appendChild(tr);
        });
      } catch (err) {
        console.error(err);
      }
    }
    setInterval(osveziPodatke, 2000);
    window.onload = () => { posodobiUro(); osveziPodatke(); };
  </script>
</head>
<body>
  <header>
    <div class="brand">
      <div class="brand-icon">🌲</div>
      <div class="title-box">
        <h1 id="naslov-tekme">LogScore SK-Evidenca — Rezultati v živo</h1>
        <span id="datum-tekme">Gozdarsko tekmovanje</span>
      </div>
    </div>
    <div class="controls-bar">
      <button id="btn-filter" class="btn-ctrl" onclick="toggleFilter()">Filter: Vsi</button>
      <button id="btn-scroll" class="btn-ctrl" onclick="toggleAutoScroll()">⇅ Samodejno drsenje</button>
      <button class="btn-ctrl" onclick="toggleFullScreen()">⛶ Celoten zaslon</button>
      <div id="clock" class="clock-box">00:00:00</div>
      <div class="live-badge"><div class="dot"></div><span>V ŽIVO</span></div>
    </div>
  </header>
  <div id="toast" class="toast-banner"><strong id="toast-text"></strong><span>Posodobljeno v živo</span></div>
  <div id="podium-bar" class="podium-bar"></div>
  <div class="grid-container">
    <div class="panel">
      <div class="panel-header"><h2>POSAMEZNA RAZVRSTITEV</h2><span id="pos-count">0</span></div>
      <div id="pos-wrap" class="table-wrap">
        <table>
          <thead><tr><th>Mesto</th><th>Št.</th><th class="left">Tekmovalec</th><th>Obr.</th><th>Komb.</th><th>Prec.</th><th>Zasek</th><th>Klešč.</th><th>Balon</th><th>Skupaj</th><th>Skupni čas</th></tr></thead>
          <tbody id="posamezno-body"></tbody>
        </table>
      </div>
    </div>
    <div class="panel">
      <div class="panel-header"><h2>EKIPNA RAZVRSTITEV</h2><span id="ek-count">0</span></div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>Mesto</th><th class="left">Ekipa / Člani</th><th>Točke</th></tr></thead>
          <tbody id="ekipno-body"></tbody>
        </table>
      </div>
    </div>
  </div>
</body>
</html>
''';
  }
}
