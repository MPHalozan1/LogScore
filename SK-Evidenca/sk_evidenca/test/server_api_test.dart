//**************
// test/server_api_test.dart *
// Integracijski test lokalnega HTTP strežnika (ZGS-Sodnik API) *
// v ločenem izolatu brez TestWidgetsFlutterBinding *
//**************

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gozdarska_evidenca/backend.dart';

void main() {
  test('Preveri HTTP API za ZGS-Sodnik in pravilo izgubaObracanjaLetve', () async {
    final provider = TekmovanjeProvider(initAsync: false);
    final t1 = Tekmovalec(
      id: 'tek-11',
      startnaSt: 11,
      ime: 'Matjaž',
      priimek: 'Butolen',
      ekipa: 'KLINCI',
      izjavaPodpisana: true,
      obrLetve: 128,
      casObrLetve: 11.4,
      tehnicniPregled: TehnicniPregledZage(
        skupinaZage: 2,
        steviloMatic: 2,
        imaPrvoPomoc: true,
        tockePregleda: List<bool>.filled(20, true),
      ),
    );
    provider.ustvariNovoTekmovanje(
      DateTime(2026, 4, 26),
      [],
      [],
      [t1],
      konfiguracija: KonfiguracijaTekmovanja.drzavno(),
      izzrebajStartneStevilke: false,
    );

    await provider.server.start('4321', customPort: 0, skipInterfaceScan: true);
    final port = provider.server.port;
    final client = HttpClient();

    try {
      // 1. Ping brez PIN-a vrne 401
      var req = await client.get('127.0.0.1', port, '/api/ping');
      var res = await req.close();
      expect(res.statusCode, HttpStatus.unauthorized);
      await res.drain<void>();

      // 2. Ping s PIN-om vrne 200 in konfiguracijo tekme
      req = await client.get('127.0.0.1', port, '/api/ping');
      req.headers.set('Authorization', '4321');
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final pingJson = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      expect(pingJson['status'], 'ok');
      expect(pingJson['tipTekmovanja'], 'drzavno');

      // 3. Prijava sodnika ZGS s poljubno organizacijo in takojšen prejem tekmovalcev + pravil
      req = await client.post('127.0.0.1', port, '/api/sodnik/prijava');
      req.headers.set('Authorization', 'Bearer 4321');
      req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      req.add(utf8.encode(jsonEncode({
        'sodnikId': 'sod-1',
        'ime': 'Anton',
        'priimek': 'Bedenik',
        'enota': 'Gozdarsko društvo Haloze',
        'vloga': 'Vodja discipline',
        'discipline': ['komb_rez'],
        'podpisBase64': '',
      })));
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final prijavaJson = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      expect(prijavaJson['status'], 'ok');
      expect(prijavaJson['konfiguracija'], isA<Map>());
      expect((prijavaJson['tekmovalci'] as List).length, 1);
      expect(provider.aktivnoTekmovanje!.sodnikiZgs.length, 1);
      expect(provider.aktivnoTekmovanje!.sodnikiZgs.first.enota, 'Gozdarsko društvo Haloze');

      // 3b. Preveri QR JSON payload za priklop sodnikov
      final qr = jsonDecode(provider.server.judgeQrPayload) as Map<String, dynamic>;
      expect(qr['port'], port);
      expect(qr['pin'], '4321');

      // 4. Pridobitev konfiguracije
      req = await client.get('127.0.0.1', port, '/api/konfiguracija');
      req.headers.set('Authorization', '4321');
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final konfigJson = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      expect(konfigJson['balonMaxCasSek'], 45);

      // 5. Pridobitev seznama tekmovalcev s tehničnimi podatki
      req = await client.get('127.0.0.1', port, '/api/tekmovalci');
      req.headers.set('Authorization', '4321');
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final tekList = jsonDecode(await utf8.decoder.bind(res).join()) as List;
      expect(tekList.length, 1);
      expect(tekList.first['skupinaZage'], 2);
      expect(tekList.first['steviloMatic'], 2);
      expect(tekList.first['imaPrvoPomoc'], true);
      expect(tekList.first['izjavaPodpisana'], true);

      // 6. Oddaja zapisnika Kombiniranega reza z izgubaObracanjaLetve = true -> obrLetve se ponastavi na 0
      req = await client.post('127.0.0.1', port, '/api/rezultat');
      req.headers.set('Authorization', '4321');
      req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      req.add(utf8.encode(jsonEncode({
        'tekmovalecId': 'tek-11',
        'startnaSt': 11,
        'disciplinaId': 'komb_rez',
        'tocke': 152,
        'cas': 24.5,
        'casSredinaPodrobnosti': {'stoparica1': 24.4, 'stoparica2': 24.6},
        'meritve': {'kotReza': 1.2},
        'kazenskeTocke': [
          {'opis': 'Izpad matice pokrova'}
        ],
        'skupajPlus': 152,
        'skupajMinus': 0,
        'izgubaObracanjaLetve': true,
        'pritozba': false,
        'opomba': 'Izguba matice med rezom',
        'sodnik': {'ime': 'Anton', 'priimek': 'Bedenik', 'enota': 'ZGS KE Ptuj', 'vloga': 'Vodja discipline'},
        'casZakljucka': '2026-04-26T10:42:15',
      })));
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final rezResp = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      expect(rezResp['izgubaObracanjaLetveUveljavljena'], true);

      final posodobljen = provider.aktivnoTekmovanje!.tekmovalci.first;
      expect(posodobljen.kombRez, 152);
      expect(posodobljen.obrLetve, 0);
      expect(posodobljen.izgubljenoObracanjeLetve, true);
      expect(posodobljen.zapisniki.containsKey('komb_rez'), true);
    } finally {
      client.close(force: true);
      await provider.server.stop();
    }
  });

  test('Preveri pametno razvrščanje omrežnih vmesnikov za offline Hotspot', () {
    final ranked = LocalServerManager.rankNetworkInterfaces([
      (name: 'vEthernet (WSL)', ip: '172.24.16.1'),
      (name: 'DockerNAT', ip: '10.0.75.1'),
      (name: 'VMware Network Adapter VMnet8', ip: '192.168.180.1'),
      (name: 'Local Area Connection* 10', ip: '192.168.137.1'),
      (name: 'Wi-Fi', ip: '192.168.1.55'),
      (name: 'Loopback Pseudo-Interface', ip: '127.0.0.1'),
      (name: 'ZeroTier One', ip: '10.147.17.2'),
    ]);

    expect(ranked.any((e) => e.ip == '127.0.0.1'), false);
    expect(ranked.first.ip, '192.168.137.1');
    expect(ranked.first.isPreferredHotspot, true);
    expect(ranked.first.isVirtual, false);

    final fizicni = ranked.where((e) => !e.isVirtual).map((e) => e.ip).toList();
    expect(fizicni, ['192.168.137.1', '192.168.1.55']);

    final virtualni = ranked.where((e) => e.isVirtual).map((e) => e.ip).toList();
    expect(virtualni.length, 4);

    // Microsoft Wi-Fi Direct Virtual Adapter mora biti prepoznan kot strojni Hotspot, NE kot navidezni VPN!
    final rankedDirect = LocalServerManager.rankNetworkInterfaces([
      (name: 'vEthernet (WSL)', ip: '172.24.16.1'),
      (name: 'Wi-Fi', ip: '192.168.1.55'),
      (name: 'Microsoft Wi-Fi Direct Virtual Adapter #2', ip: '192.168.173.1'),
    ]);
    expect(rankedDirect.first.ip, '192.168.173.1');
    expect(rankedDirect.first.isPreferredHotspot, true);
    expect(rankedDirect.first.isVirtual, false);
  });

  test('Preveri POST /api/tekmovalec/offline, /api/tekmovalec/tehnika, Wi-Fi QR in izracunajEkipnoLestvico', () async {
    final provider = TekmovanjeProvider(initAsync: false);
    final t1 = Tekmovalec(
      id: 'tek-1',
      startnaSt: 1,
      ime: 'Janez',
      priimek: 'Novak',
      ekipa: 'EKIPA A',
      izjavaPodpisana: true,
      obrLetve: 120,
      zasek: 600,
    );
    final t2 = Tekmovalec(
      id: 'tek-2',
      startnaSt: 2,
      ime: 'Marko',
      priimek: 'Krajnc',
      ekipa: 'EKIPA A',
      izjavaPodpisana: true,
      obrLetve: 110,
      zasek: 580,
    );
    final t3 = Tekmovalec(
      id: 'tek-3',
      startnaSt: 3,
      ime: 'Gost',
      priimek: 'Hrvaška',
      ekipa: 'CRO',
      kategorija: KategorijaTekmovalca.gostIzvenKonkurence,
      izjavaPodpisana: true,
      obrLetve: 140,
      zasek: 650,
    );
    final konfig = KonfiguracijaTekmovanja.drzavno()
      ..steviloClanovEkipe = 2
      ..locenaGostujocaKonkurenca = true;

    provider.ustvariNovoTekmovanje(
      DateTime(2026, 4, 26),
      [],
      [],
      [t1, t2, t3],
      konfiguracija: konfig,
      izzrebajStartneStevilke: false,
    );

    await provider.server.start('9988', customPort: 0, skipInterfaceScan: true);
    final port = provider.server.port;
    final client = HttpClient();

    try {
      // QR koda za sodnika vključuje tudi ssid in wifiPass za samodejni Wi-Fi priklop
      final qr = jsonDecode(provider.server.judgeQrPayload) as Map<String, dynamic>;
      expect(qr.containsKey('ssid'), true);
      expect(qr.containsKey('wifiPass'), true);
      expect(qr['pin'], '9988');

      // Brez PIN-a /api/tekmovalec/offline vrne 401
      var req = await client.post('127.0.0.1', port, '/api/tekmovalec/offline');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({'ime': 'Test', 'priimek': 'Brez'})));
      var res = await req.close();
      expect(res.statusCode, HttpStatus.unauthorized);
      await res.drain<void>();

      // Dodajanje terenskega tekmovalca s trkom štartne številke 1 -> strežnik sam dodeli prosto štartno št. (4)
      req = await client.post('127.0.0.1', port, '/api/tekmovalec/offline');
      req.headers.set('Authorization', 'Bearer 9988');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({
        'localId': 'lok_1_12345',
        'startnaSt': 1,
        'ime': 'Luka',
        'priimek': 'Terenski',
        'ekipa': 'EKIPA B',
        'skupinaZage': 1,
        'steviloMatic': 1,
        'imaPrvoPomoc': true,
      })));
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      final offJson = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      expect(offJson['matchedExisting'], false);
      expect(offJson['startnaSt'], 4);
      final newServerId = offJson['serverId'] as String;
      expect(newServerId.startsWith('srv_'), true);

      // Posodobitev tehničnih podatkov žage prek /api/tekmovalec/tehnika
      req = await client.post('127.0.0.1', port, '/api/tekmovalec/tehnika');
      req.headers.set('Authorization', '9988');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({
        'id': newServerId,
        'startnaSt': 4,
        'skupinaZage': 2,
        'steviloMatic': 2,
      })));
      res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      await res.drain<void>();

      final posodobljen = provider.aktivnoTekmovanje!.tekmovalci.firstWhere((e) => e.id == newServerId);
      expect(posodobljen.tehnicniPregled.skupinaZage, 2);
      expect(posodobljen.tehnicniPregled.steviloMatic, 2);

      // Skupna in ločena domača ekipna lestvica
      final vsiEkipno = izracunajEkipnoLestvico(provider.aktivnoTekmovanje!.tekmovalci, konfig);
      expect(vsiEkipno.first.ekipa, 'EKIPA A');
      expect(vsiEkipno.first.skupajTocke, 720 + 690);
      final cro = vsiEkipno.firstWhere((e) => e.ekipa == 'CRO');
      expect(cro.jeGost, true);
      expect(cro.mestoDomaci, isNull);
    } finally {
      client.close(force: true);
      await provider.server.stop();
    }
  });
}
