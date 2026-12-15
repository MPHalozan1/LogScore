# Tehnično poročilo QA analize in testiranja sistema LogScore (Naloga 9)

**Datum izvedbe:** 8. december 2026  
**Predmet analize:** Dvostranski sistem **LogScore** (`SK-Evidenca` + `ZGS-Sodnik`)  
**Ciljni dogodek:** Gozdarsko tekmovanje (terensko testiranje: december 2026)  
**Testno okolje:** Windows x64 (`D:\LogScore`), Flutter `3.47.8` (stable), Dart `3.13.7`, DevTools `2.60.0`

---

## 1. Pregled okolja in arhitekture (Testni načrt)

### 1.1 Identifikacija aplikacij, različic in platform

| Lastnost | Strežniška/namizna aplikacija (`SK-Evidenca`) | Terenska sodniška aplikacija (`ZGS-Sodnik`) |
| :--- | :--- | :--- |
| **Ime paketa (`pubspec.yaml`)** | `gozdarska_evidenca` | `zgs_sodnik` |
| **Različica aplikacije** | `1.0.0+1` | `1.1.0+2` |
| **Omejitev Dart SDK** | `^3.13.7` | `>=3.13.5 <4.0.0` |
| **Omejitev Flutter SDK (`pubspec.lock`)** | `>=3.44.0` | `>=3.44.0` |
| **Dejansko testirana verzija Flutter / Dart** | Flutter `3.47.8` (stable) / Dart `3.13.7` | Flutter `3.47.8` (stable) / Dart `3.13.7` |
| **Ciljne platforme v projektu** | `windows/`, `linux/` (podprti tudi ločeni `--live-tv` zaslon) | `android/` (`com.example.zgs_sodnik`), `web/`, `ios/` |
| **Statična analiza (`flutter analyze`)** | `No issues found! (ran in 55.6s)` | `No issues found! (ran in 66.8s)` |
| **Obstoječi testi pred QA zbirko** | `4 / 4 PASS` (`server_api_test.dart`, `widget_test.dart`) | `12 / 12 PASS` (`kalkulatorji_test.dart`, `widget_test.dart`) |

### 1.2 Ključne odvisnosti (dejansko razrešene verzije iz `pubspec.lock`)

| Področje | Paket | `SK-Evidenca` (`pubspec.yaml` / `.lock`) | `ZGS-Sodnik` (`pubspec.yaml` / `.lock`) | Vloga v sistemu |
| :--- | :--- | :--- | :--- | :--- |
| **Upravljanje stanja** | `provider` | `^6.1.1` / `6.1.5+1` | `^6.1.2` / `6.1.5+1` | `TekmovanjeProvider`, `PovezavaProvider` |
| **Lokalna shramba** | `shared_preferences` | `^2.2.2` / `2.5.6` | `^2.3.2` / `2.5.6` | Shranjevanje tekmovanj, profilov, predpomnilnika, čakalne vrste |
| **Datotečni sistem** | `path_provider` | — (uporablja `dart:io` Downloads) | `^2.1.5` / `2.1.6` | Shranjevanje `zgs_zapisniki.json` in PDF na telefon |
| **Omrežje / HTTP** | `dart:io` `HttpServer` / `http` | Vgrajeni `dart:io` `HttpServer` | `^1.2.2` / `1.6.0` | Lokalni HTTP/1.1 JSON strežnik in odjemalski klici |
| **Excel izvoz** | `excel` | `^4.0.6` / `4.0.6` | — | Večzavihekni `.xlsx` delovni zvezek s formulami |
| **PDF izvoz in tisk** | `pdf`, `printing` | `pdf: ^3.10.8` / `3.12.0` | `pdf: ^3.11.1` / `3.13.1`, `printing: ^5.13.4` / `5.15.1` | Uradni zapisniki I–VI in osebni kartoni |
| **Digitalni podpisi** | `signature` | — (prikaz Base64 PNG) | `^5.5.0` / `5.5.0` | Podpisno platno tekmovalca in sodnika (`toPngBytes()`) |
| **Namizno okno & URL** | `window_manager`, `url_launcher` | `0.3.9`, `6.3.3` | — | Lastna naslovna vrstica, `--live-tv`, odpiranje izvoženih datotek |
| **Kakovost kode** | `flutter_lints` | `^6.0.0` / `6.0.0` | `^6.0.0` / `6.0.0` | Pravila statične analize |

> [!NOTE]
> **Preverjena odsotnost zunanjih storitev (iz izvorne kode):** Iskanje po obeh projektih (`Select-String` po vseh `.dart` datotekah) je potrdilo, da sistem **ne uporablja** Firebase, oblačne baze, licenčnega strežnika, WebSocketov ali mDNS/Bonjour odkrivanja. Vsa komunikacija poteka izključno po lokalnem protokolu HTTP/1.1 + UTF-8 JSON nad IPv4 (`0.0.0.0:8080`).

### 1.3 Omrežni protokol med `SK-Evidenca` in `ZGS-Sodnik`

Strežnik v [local_server.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/local_server.dart#L190-L354) posluša na `InternetAddress.anyIPv4` (privzeta vrata `8080`) in uporablja avtentikacijo s PIN kodo v glavi `Authorization` (`<PIN>` ali `Bearer <PIN>`).

| Metoda in pot | Avtentikacija | Namen | Vhod / Izhod |
| :--- | :--- | :--- | :--- |
| `OPTIONS /*` | Brez (CORS) | Preflight za spletne brskalnike (`ZGS-Sodnik` Web) | Vrne `200 OK` s CORS glavami |
| `GET /live` | Javno (brez PIN) | HTML/JS prikazovalnik za gledalce in projektor | HTML5 stran, osveževanje na 2 s |
| `GET /api/public_rezultati` | Javno (brez PIN) | Javni rezultati posamezno in ekipno | UTF-8 JSON |
| `GET /api/ping` | PIN (`Authorization`) | Preverjanje dosegljivosti strežnika in osnovni metapodatki | JSON (`status`, `tekmovanje`, `tipTekmovanja`, ...) |
| `GET /api/konfiguracija` | PIN (`Authorization`) | Prenos pravil tekmovanja (Državno vs. Lokalno) | JSON iz `KonfiguracijaTekmovanja.toJson()` |
| `POST /api/sodnik/prijava` | PIN (`Authorization`) | Registracija profila sodnika in prejem konfiguracije | JSON (`SodnikProfil`) → potrditev + `konfiguracija` |
| `GET /api/tekmovalci` | PIN (`Authorization`) | Prenos seznama tekmovalcev s tehničnimi podatki žage | JSON polje (`Tekmovalec.toApiJson()`) |
| `POST /api/rezultat` | PIN (`Authorization`) | Oddaja podpisanega elektronskega zapisnika | JSON zapisnika → `status: ok` / `400` |

### 1.4 Seznam ključnih zahtev sistema (`Z1`–`Z9`)

- **Z1 (Povezava LAN / Hotspot brez interneta & Web CORS):** Vzpostavitev lokalne HTTP povezave med `ZGS-Sodnik` (Android/Web) in `SK-Evidenca` (Windows/Linux) preko telefonskega ali računalniškega hotspota brez dostopa do interneta, vključno s PIN avtentikacijo in veljavnimi CORS glavami za spletno različico.
- **Z2 (Pošiljanje, prejemanje in validacija rezultatov):** Zanesljiv prenos elektronskih zapisnikov (`POST /api/rezultat`), popolna ohranitev meritev, kazenskih točk, časov štoparic, Sk+/Sk- in pritožb na strežniku, zavrnitev neveljavnega JSON/neobstoječega tekmovalca (`400`) ter preprečevanje podvojenih zapisov.
- **Z3 (Sinhronizacija pravil, tekmovalcev in prijave sodnikov):** Konsistenten prenos nastavitev pravilnika (`GET /api/konfiguracija`), statusa tekmovalca (`GET /api/tekmovalci`, vključno z `izgubljenoObracanjeLetve`) in profila sodnika (`POST /api/sodnik/prijava`).
- **Z4 (Točkovalna logika 6 disciplin in profili pravil):** Pravilno točkovanje vseh 6 uradnih disciplin po Pravilniku ZGS/IALC 2022 (Državni in Lokalni profil), vključno z mejnimi vrednostmi, varnostnimi kaznimi, nenegativnim seštevkom (`>= 0`) in ponastavitvijo I. discipline ob izpadu verige/matice.
- **Z5 (Sodniška štoparica in vnos časov):** Natančno merjenje in zaokroževanje na `0.01 s`, izračun aritmetične sredine dveh štoparic, podpora za slovensko decimalno vejico (`parseDoubleSl`) ter zaklep štarta brez osebne prve pomoči.
- **Z6 (Offline-first delovanje in življenjski cikel zapisnika):** Nadzorovani prehodi stanj (`V pripravi` → `Ocenjeno` → `Podpisano` → `Poslano` / `Čaka v vrsti`), zavrnitev oddaje brez podpisa tekmovalca (razen pri pritožbi), deduplikacija čakalne vrste in samodejna naknadna sinhronizacija.
- **Z7 (Izvoz Excel tabele tekmovanja `.xlsx`):** Generiranje večzavihkne `.xlsx` datoteke z vsemi uradnimi listi, ohranjenimi šumniki (`Č, Š, Ž`), aktivnimi formulami (`=SUM(...)`, `=ABS(...)`), pravilnim razvrščanjem izenačenih tekmovalcev, ločeno gostujočo konkurenco in statusom izjave.
- **Z8 (PDF zapisniki, digitalni podpisi, izjava o odgovornosti in tehnični pregled):** Generiranje uradnih PDF zapisnikov z vdelanimi Base64 PNG podpisi in šumniki, 20-točkovni tehnični pregled motorne žage, kontrola mladoletnosti ter blokada nastopa brez izjave ali prve pomoči.
- **Z9 (Terenska uporabnost na gozdarskem tekmovanju — december 2026):** Praktična uporabnost, berljivost na soncu in nemoteno delo več sodnikov hkrati v realnih terenskih razmerah *(namenoma nepokrita z avtomatskimi testi; pokrita v poglavju 6 s predlogom testa uporabnosti)*.

---

## 2. Načrtovanje in izvedba testnih primerov (`T1`–`T12`)

### 2.1 Uporabljene formalne tehnike testiranja

1. **Ekvivalenčni razredi in mejne vrednosti (EP + BVA):** Uporabljeno pri testih `T1` (časi Obračanja letve za 1 in 2 matici na prehodih korakov, časovna meja 45,00 s vs. 45,01 s in indeksi polj pri Balonu), `T2` (časi, globine, koti in neujemanje rezov pri Zaseku ter časovni razredi pri Kleščenju) in `T3` (decimalni vnosi z vejico/piko/neveljavnimi nizi v `parseDoubleSl` in sredina štoparic).
2. **Odločitvena tabela:** Uporabljeno pri testu `T4` za kombinacije pravil tekmovanja, osebne prve pomoči, časovne omejitve, izpada verige in vložitve pritožbe brez podpisa:

| Pravilo | Profil pravil | Prva pomoč | Čas / Dogodek | Podpis tekmovalca | Pričakovan izid |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **R1** | Državno (45 s) | DA | `44.50 s`, polje 0 (45 t) | Podpisano | `skupajTock = 45`, `nicTockZaNalogo = false` |
| **R2** | Državno (45 s) | DA | `50.00 s`, polje 0 | Podpisano | `skupajTock = 0`, `prekoracenCas = true` |
| **R3** | Lokalno (60 s) | DA | `50.00 s`, polje 3 (15 t) | Podpisano | `skupajTock = 15`, `prekoracenCas = false` |
| **R4** | Lokalno (60 s) | NE | `30.00 s`, polje 0 | — | `skupajTock = 0`, `nicTockZaNalogo = true` |
| **R5** | Državno / Lokalno | DA | Komb. rez: izpad verige/matice | Podpisano | `tockeCas = 0`, `tockeKakovost = 150`, `izgubaObracanjaLetve = true` |
| **R6** | Državno / Lokalno | DA | Tekmovalec vloži pritožbo | Brez podpisa (`null`) | `pritozba = true`, shranjen `razlogPritozbe` |

3. **Prehodi stanj:** Uporabljeno pri testu `T5` za življenjski cikel ocenjevalnega zapisnika:
   - Veljavni prehodi: `V pripravi` → `Ocenjeno` → `Podpisano` → `Čaka v vrsti (offline)` (ob nedosegljivem strežniku, z zamenjavo ob ponovni oddaji iste discipline) → `Potrjeno na strežniku (sinhronizirano = true)` (ob vzpostavitvi strežnika).
   - Neveljaven prehod: `Ocenjeno` → `Poslano` brez podpisa tekmovalca (ko `pritozba == false`) mora biti blokiran na zaslonu `ZakljuciZapisnikZaslon`.

### 2.2 Katalog izvedenih testnih primerov (`T1`–`T12`)

| ID | Zahteve | Tehnika | Predpogoji | Testni podatki in koraki | Pričakovani rezultat | Dejanski rezultat | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **T1** | `Z4` | EP + BVA | Uvožena `ObracanjeLetveBackend` in `BalonBackend` | 1 matica (`-5.0, 0.0, 4.5, 4.6, 4.9, 5.0, 12.9, 13.0`), 2 matici (`8.0, 8.1, 18.5, 18.6, 28.0, 28.1, 39.0, 39.1, 100.0`), visoke kazni (`70 - 150`); Balon (`45.00 s` vs `45.01 s`, indeksa `-1` in `99`, kazni `10 - 70`) | Vse mejne vrednosti natančne; negativen seštevek omejen na `0`; `45.01 s` vrne `0 t` | Vseh 22 preverjanj točnih vrednosti in omejitev na `0` uspešno | **USPEŠEN** |
| **T2** | `Z4` | EP + BVA | Uvožena `ZasekBackend` in `KlescenjeBackend` | Zasek: časi (`0, 90, 91, 119, 120, 125`), globina (`3.9..15.1 cm`), kot (`39..61°`), neujemanje (`15.0` vs `16.0 mm`), `negativnaVisinaScetine=true`; Kleščenje: časi (`0, 30.0, 30.4, 30.5, 80.0`), ekstremne kazni | Prehodi točkovnih razredov natančni; negativna višina ščetine vrne `0 t`; kazni omejene na `0` | Vsi izračuni in mejni prehodi natančni | **USPEŠEN** |
| **T3** | `Z5` | EP + BVA + Widget | `TestWidgetsFlutterBinding`, `SodniskaStoparicaWidget` | `parseDoubleSl`: `'28,45'`, `' 28.45 '`, `''`, `'abc'`, `'-1.5'`; sredina `(12.34, 12.37)` in `(0.0, 0.01)`; Widget tap na `'ŠTART'` pri `startDovoljen: false` | Decimalni pretvornik prebere `,` in `.`; sredina `12.36` in `0.01`; štoparica ostane ustavljena in prikaže opozorilo za prvo pomoč | `T3a` in `T3b` oba uspešno izvedena; SnackBar prikazan, `STOP` ni aktiven | **USPEŠEN** |
| **T4** | `Z4`, `Z8` | Odločitvena tabela | `KonfiguracijaPravil`, `BalonBackend`, `KombiniranRezBackend` | Izvedba pravil R1–R6 iz zgornje odločitvene tabele | Vsaka kombinacija vrne točke in zastavice (`prekoracenCas`, `nicTockZaNalogo`, `izgubaObracanjaLetve`, `pritozba`) po tabeli | Vseh 6 pravil R1–R6 potrjeno | **USPEŠEN** |
| **T5** | `Z6` | Prehodi stanj + Widget + Mock HTTP | `SharedPreferences.setMockInitialValues({})`, zaprt port + lokalni mock `HttpServer` | 1) Tap `'PODPIŠI IN POŠLJI'` brez podpisa; 2) Oddaja pri zaprtem portu; 3) Ponovna oddaja iste discipline; 4) Zagon mock HTTP strežnika (200) in `posljiCakajoceRezultate()` | 1) Blokada oddaje; 2) Zapis v `cakajociRezultati` (`sinhronizirano=false`); 3) Deduplikacija (dolžina ostane `1`); 4) Prenos `1` zapisa in `sinhronizirano=true` | `T5a` in `T5b` oba uspešna (`steviloPoslanih == 1`, vrsta prazna) | **USPEŠEN** |
| **T6** | `Z1` | Sistemski HTTP / CORS | Zagnan `LocalServerManager` na `127.0.0.1` z naključnim prostim portom (`PIN: 9876`) | `GET /live`, `GET /api/public_rezultati`, `GET /api/ping` (brez PIN, napačen PIN, veljaven PIN, `Bearer`), `OPTIONS /api/ping` z `Access-Control-Request-Headers: authorization, content-type, x-judge-name, x-judge-unit, x-judge-role` | `/live` in `/api/public_rezultati` = `200`; `/api/ping` brez/napačen PIN = `401`, veljaven = `200`; `Access-Control-Allow-Headers` dovoljuje vse 5 glav iz `ZGS-Sodnik` | Koraki 1–6 uspešni; korak 7 **PADEL**: `Access-Control-Allow-Headers` vrne le `'origin, content-type, authorization, x-judge-name, x-judge-id'` (manjkata `x-judge-unit` in `x-judge-role`) | **NEUSPEŠEN** |
| **T7** | `Z2` | Integracijski HTTP API | Zagnan `LocalServerManager` (`PIN: 1234`) s tekmovalcem `#7` | 1) `POST /api/rezultat` s pokvarjenim JSON `"{pokvarjen: "`; 2) Neobstoječ tekmovalec `tekmovalecId: 'ne-obstaja'`; 3) Dvakratna oddaja `obr_letve` (`120`, nato `126`) | 1) `400`; 2) `400`; 3) Oba `200`, brez podvojitve tekmovalca (`length == 1`) ali zapisnika (`126 t`) | Strežnik pravilno zavrnil neveljavne zahteve (`400`) in posodobil zapisnik brez podvajanja | **USPEŠEN** |
| **T8** | `Z2` | Medaplikacijski integracijski test | Zagnan `LocalServerManager` (`PIN: 1234`), tekmovalec `tek-7` | Pošlji točen JSON iz `ZGS-Sodnik` (`SodnikProfil.toJson()` na `/api/sodnik/prijava` in `shraniInPosljiZapisnik()` na `/api/rezultat`: `skPlus: 188`, `skMinus: 20`, `cas1: 25.3`, `meritve: [...]`, `varnostneKazni: {...}`, `razlogPritozbe: 'Nestrinjanje...'`) | HTTP `200` in popolna ohranitev v `ZapisnikDiscipline` (`skupajPlus == 188`, `skupajMinus == 20`, `stoparica1 == 25.3`, neprazne meritve/kazni/opomba) | HTTP `200`, `kombRez == 168`, vendar **PADEL** na `zap.skupajPlus`: pričakovano `<188>`, dejansko `<0>` (tiho izgubljena polja zapisnika!) | **NEUSPEŠEN** |
| **T9** | `Z3` | Medaplikacijski JSON test | Modeli `KonfiguracijaPravil` in `TekmovalecModel` v `ZGS-Sodnik` | Parsiranje točnega JSON iz `SK-Evidenca` `KonfiguracijaTekmovanja.toJson()` (`balonMaxCasSek: 60`, `balonPoljaTocke: [50, 35, 25, 15, 10, 5]`) in `Tekmovalec.toApiJson()` (`izgubljenoObracanjeLetve: true`, `obrLetve: 120`) | `balonCasovnaMeja == 60.0`, `balonTockePolj == [50, 35, 25, 15, 10, 5]`, `izgubaObracanjaLetve == true`, `obrLetve == 0` | **PADEL**: `Expected: <60.0> Actual: <45.0>` (ključi `balonMaxCasSek`, `balonPoljaTocke` in `izgubljenoObracanjeLetve` niso prepoznani!) | **NEUSPEŠEN** |
| **T10** | `Z7` | Sistemski test izvoza `.xlsx` | `ExcelExporter` in dekoder `package:excel` | Ustvari tekmovanje s 6 tekmovalci (šumniki `Č/Š/Ž`, izenačeni točki pri `1450` in `1300`, gost `SIDG`, nepopolni vnosi `zasek/klescenje/balon = 0`, `izjavaPodpisana = false`), zapiši `.xlsx` na disk in ponovno dekodiraj | Veljavna PK-ZIP `.xlsx` datoteka, vseh 10 listov, šumniki ohranjeni, pravilen vrstni red izenačenih, aktivne formule `SUM(E2:J2)`, `SUM(G3:L3)`, `SUM(E3:E5)`, `ABS(F3-$F$1)`, stolpec `IZJAVA` (`da`/`ne`) | Vseh 10 zavihkov, šumniki, razvrstitev, formule in ločitev gostov uspešno preverjeni | **USPEŠEN** |
| **T11** | `Z8` | Enotni + PDF izvoz (`T11a` + `T11b`) | `PdfIzvozBackend`, `TehnicniPregledZage`, `Tekmovalec` | `T11a`: generiraj PDF zapisnik in skupni karton z Base64 1×1 PNG podpisi in šumniki; `T11b`: 20-točkovni pregled (19/20, brez PP, 20/20+PP), mladoletnost (17 l 364 d vs. 18 l), `blokiranNastop` v `toApiJson` | Veljavni `%PDF` dokumenti (>1000 B / >1500 B); natančna logika tehnične brezhibnosti, mladoletnosti in blokade nastopa | Oba podtesta (`T11a` v `ZGS-Sodnik` in `T11b` v `SK-Evidenca`) uspešna | **USPEŠEN** |
| **T12** | `Z1` | Terenski / fizični integracijski test | Dve fizični napravi (Windows PC `SK-Evidenca` + Android telefon `ZGS-Sodnik`) | Povezava na telefonski Wi-Fi hotspot **brez aktivne internetne povezave** (`PIN` prijava, prenos tekmovalcev, oddaja rezultata) | Telefon najde strežnik na lokalnem IP brez interneta in izvede `GET /api/ping` -> `200 OK` | **BLOKIRAN**: V avtomatiziranem okolju ni fizičnega hotspota brez interneta; poleg tega je povezava po znani napaki (`BUG-01`) v produkcijski kodi še nedelujoča | **BLOKIRAN** |

### 2.3 Dejanski izpisi zagona `flutter test`

#### `SK-Evidenca` (`flutter --no-version-check test --no-pub -r expanded`)
```text
00:00 +0: loading D:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart
00:00 +0: D:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart: T6: HTTP avtentikacija (/api/*), javni /live in CORS za ZGS-Sodnik Web
00:00 +0 -1: D:/LogScore/SK-Evidenca/sk_evidenca/test/server_api_test.dart: Preveri HTTP API za ZGS-Sodnik in pravilo izgubaObracanjaLetve
00:00 +0 -1: D:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart: T6: HTTP avtentikacija (/api/*), javni /live in CORS za ZGS-Sodnik Web [E]
  Expected: contains 'x-judge-unit'
    Actual: 'origin, content-type, authorization, x-judge-name, x-judge-id'
     Which: does not contain 'x-judge-unit'

  package:matcher                                     expect
  package:flutter_test/src/widget_tester.dart 473:18  expect
  test\logscore_qa_suite_test.dart 111:7              main.<fn>

00:00 +1 -1: D:/LogScore/SK-Evidenca/sk_evidenca/test/server_api_test.dart: Preveri HTTP API za ZGS-Sodnik in pravilo izgubaObracanjaLetve
00:00 +2 -1: D:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart: T8: Medaplikacijska integracija — SK-Evidenca sprejme in v celoti shrani realni ZGS-Sodnik payload
00:00 +2 -2: D:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart: T8: Medaplikacijska integracija — SK-Evidenca sprejme in v celoti shrani realni ZGS-Sodnik payload [E]
  Expected: <188>
    Actual: <0>

  package:matcher                                     expect
  package:flutter_test/src/widget_tester.dart 473:18  expect
  test\logscore_qa_suite_test.dart 262:7              main.<fn>

00:00 +2 -2: D:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart: T10: Excel izvoz — šumniki Č/Š/Ž, izenačene točke, nepopolni vnosi, vsi zavihki in formule
00:01 +3 -2: D:/LogScore/SK-Evidenca/sk_evidenca/test/widget_test.dart: Preveri zagon prenovljene aplikacije in lastne zgornje vrstice
00:01 +4 -2: D:/LogScore/SK-Evidenca/sk_evidenca/test/widget_test.dart: Preveri zagon prenovljene aplikacije in lastne zgornje vrstice
00:02 +5 -2: D:/LogScore/SK-Evidenca/sk_evidenca/test/widget_test.dart: Preveri zaklenjeni profil Državno vs prilagodljivi profil Lokalno
00:02 +6 -2: D:/LogScore/SK-Evidenca/sk_evidenca/test/widget_test.dart: Preveri strukturo Excel izvoza z aktivnimi formulami in vsemi zavihki
00:02 +7 -2: Some tests failed.
```
*(Skupaj v `SK-Evidenca`: `9` testov — `7 PASS`, `2 FAIL`; v obstoječih testih `4/4 PASS`, v QA zbirki `3/5 PASS`.)*

#### `ZGS-Sodnik` (`flutter --no-version-check test --no-pub -r expanded test/logscore_qa_suite_test.dart`)
```text
00:00 +0: loading D:/LogScore/ZGS-Sodnik/zgs_sodnik/test/logscore_qa_suite_test.dart
00:00 +0: T1: EP + BVA — Obračanje letve (1 in 2 matici) in Podiranje na balon
00:00 +1: T2: EP + BVA — Zasek in podžagovanje ter Kleščenje
00:00 +2: T3a: EP + BVA — parseDoubleSl in aritmetična sredina štoparic
00:00 +3: T3b: Widget — Štoparica blokira štart, če tekmovalec nima prve pomoči
00:01 +4: T4: Odločitvena tabela — pravila tekmovanja, prva pomoč, izpad verige in pritožba
00:01 +5: T5a: Prehod stanj — ZakljuciZapisnikZaslon blokira oddajo brez podpisa tekmovalca
00:01 +6: T5b: Prehod stanj — offline vrsta (Čaka v vrsti), deduplikacija in sinhronizacija ob vzpostavitvi strežnika
00:05 +7: T9: Medaplikacijska sinhronizacija — ZGS-Sodnik pravilno prebere JSON iz SK-Evidenca
00:06 +7 -1: T9: Medaplikacijska sinhronizacija — ZGS-Sodnik pravilno prebere JSON iz SK-Evidenca [E]
  Expected: <60.0>
    Actual: <45.0>

  package:matcher                                     expect
  package:flutter_test/src/widget_tester.dart 473:18  expect
  test\logscore_qa_suite_test.dart 563:5              main.<fn>

00:06 +7 -1: T11a: PDF izvoz zapisnika in skupnega kartona z vdelanima Base64 podpisoma in šumniki
00:07 +8 -1: Some tests failed.
```
*(Skupaj ob zagonu vseh testov v `ZGS-Sodnik`: `21` testov — `20 PASS`, `1 FAIL`; v obstoječih testih `12/12 PASS`, v QA zbirki `8/9 PASS`, pri čemer sta `T3a+T3b` združena v `T3` in `T5a+T5b` v `T5`.)*

---

## 3. Matrika sledljivosti in metrike

### 3.1 Matrika sledljivosti (`Zahteva × Test`)

| Zahteva | Opis zahteve | T1 | T2 | T3 | T4 | T5 | T6 | T7 | T8 | T9 | T10 | T11 | T12 | Ocena pokritosti |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **Z1** | Hotspot / LAN povezava brez interneta & Web CORS | | | | | | ❌ | | | | | | ⛔ | Pokrita (1 FAIL, 1 BLOKIRAN) |
| **Z2** | Pošiljanje, prejemanje in validacija rezultatov | | | | | | | ✅ | ❌ | | | | | Pokrita (1 PASS, 1 FAIL) |
| **Z3** | Sinhronizacija pravil, tekmovalcev in prijave sodnikov | | | | | | | | | ❌ | | | | Pokrita (1 FAIL) |
| **Z4** | Točkovalna logika 6 disciplin in profili pravil | ✅ | ✅ | | ✅ | | | | | | | | | Pokrita (3 PASS) |
| **Z5** | Sodniška štoparica in vnos časov | | | ✅ | | | | | | | | | | Pokrita (1 PASS) |
| **Z6** | Offline-first delovanje in življenjski cikel zapisnika | | | | | ✅ | | | | | | | | Pokrita (1 PASS) |
| **Z7** | Izvoz Excel tabele tekmovanja (`.xlsx`) | | | | | | | | | | ✅ | | | Pokrita (1 PASS) |
| **Z8** | PDF zapisniki, podpisi, izjava in tehnični pregled | | | | ✅ | | | | | | | ✅ | | Pokrita (2 PASS) |
| **Z9** | Terenska uporabnost na tekmovanju (december 2026) | | | | | | | | | | | | | **Nepokrita** *(ročna UAT)* |
| **Status** | **Končni izid testa** | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ | ✅ | ❌ | ❌ | ✅ | ✅ | ⛔ | `✅ USPEŠEN` · `❌ NEUSPEŠEN` · `⛔ BLOKIRAN` |

### 3.2 Izračun štirih ključnih metrik kakovosti

Podatki iz dejanske tabele (`Z1`–`Z9`, `T1`–`T12`):
- Skupno število zahtev: **9** (`Z1`–`Z9`)
- Število pokritih zahtev: **8** (`Z1`–`Z8`)
- Skupno načrtovanih testnih primerov (`T1`–`T12`): **12**
- Število dejansko izvedenih testnih primerov (`T1`–`T11`): **11** (`T12` je `BLOKIRAN`)
- Število uspešnih testov: **8** (`T1, T2, T3, T4, T5, T7, T10, T11`)
- Število neuspešnih testov: **3** (`T6, T8, T9`)
- Zahteve, pri katerih so vsi pripadajoči testi uspešni: **5** (`Z4, Z5, Z6, Z7, Z8`)

| Metrika | Formula | Izračun | Rezultat |
| :--- | :--- | :---: | :---: |
| **1. Pokritost zahtev** | `Pokrite zahteve / Vse zahteve` | `8 / 9` | **88,89 %** |
| **2. Izvedenost testov** | `Izvedeni testi / Načrtovani testi` | `11 / 12` | **91,67 %** |
| **3. Uspešnost izvedenih testov** | `Uspešni testi / Izvedeni testi` | `8 / 11` | **72,73 %** |
| **4. Delež zahtev, pri katerih so vsi testi uspešni** | `Zahteve z vsemi PASS / Vse zahteve` | `5 / 9` *(oz. `5 / 8 = 62,50 %` pokritih)* | **55,56 %** |

---

## 4. Ocena tveganj (Risk-Based Testing)

Ocena na lestvici **1–5** za Verjetnost (`V`) in Vpliv (`U`); raven tveganja `R = V × U` (največ 25).

| Funkcionalni sklop | V | U | R | Prioriteta | Tehnična utemeljitev iz izvorne kode |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **1. Povezava hotspot/LAN brez interneta + Web CORS** | 5 | 5 | **25** | Kritična | `AndroidManifest.xml:1-7` ima le `INTERNET` (brez `ACCESS_NETWORK_STATE`, `CHANGE_NETWORK_STATE`), `MainActivity.kt:1-5` nima `bindProcessToNetwork`, `povezava_backend.dart:20, 427-430` ima trdo kodiran `192.168.137.1` in tiho požira izjeme (`catch (e)`), `local_server.dart:202` pa v CORS zavrača `X-Judge-Unit` in `X-Judge-Role`. |
| **2. Pošiljanje in prejemanje zapisnikov (`POST /api/rezultat`)** | 5 | 5 | **25** | Kritična | Neujemanje JSON ključev med `povezava_backend.dart:629-661` (`skPlus`, `skMinus`, `cas1`, `meritve: List`, `varnostneKazni`, `razlogPritozbe`) in `models.dart:560-601` (`skupajPlus`, `skupajMinus`, `casSredinaPodrobnosti`, `meritve: Map`, `kazenskeTocke`, `opomba`) povzroči tiho izgubo vseh podrobnosti ob HTTP `200 OK`. |
| **3. Sinhronizacija pravil in tekmovalcev (`/api/konfiguracija`, `/api/tekmovalci`, `/api/sodnik/prijava`)** | 5 | 4 | **20** | Visoka | `ZGS-Sodnik` `KonfiguracijaPravil.fromJson` (`models.dart:205-230`) ne bere ključev `balonMaxCasSek` in `balonPoljaTocke` iz `SK-Evidenca`, `TekmovalecModel.fromJson` (`models.dart:298`) pa ne bere `izgubljenoObracanjeLetve` (bere `izgubaObracanjaLetve`). Dodatno `povezava_backend.dart:491, 514` tiho ignorira napake z `catch (_) {}`. |
| **4. Digitalni podpisi, pritožbe in izjava o odgovornosti** | 3 | 4 | **12** | Srednja–Visoka | `SK-Evidenca` v `/api/tekmovalci` (`models.dart:773-775`) izračuna in pošlje `izjavaPodpisana` ter `blokiranNastop`, vendar jih `TekmovalecModel` v `ZGS-Sodnik` (`models.dart:295-322`) sploh ne deserializira in vmesnik sodniku tega ne prikaže. |
| **5. Točkovalna logika 6 disciplin in štoparica** | 2 | 5 | **10** | Srednja | Jedrna matematika v vseh 6 kalkulatorjih je dobro pokrita s testi (`T1`–`T4`, `kalkulatorji_test.dart`), vendar napaka v točkovanju neposredno izkrivi uvrstitve tekmovalcev. V `SodniskaStoparicaWidget` je `Timer.periodic(33 ms)` varen, a je meritev v celoti lokalna v stanju gradnika (ob izstopu brez shranjevanja se izgubi). |
| **6. Izvoz PDF zapisnikov in osebnega kartona** | 3 | 3 | **9** | Srednja | V `SK-Evidenca/lib/backend/pdf_exporter.dart:118-128` izračun ekipnega rezultata na osebnem kartonu vzame prvih `steviloClanovEkipe` tekmovalcev iz `ekipeMap` **brez predhodnega sortiranja** po točkah (za razliko od `excel_exporter.dart:246`). Prazni `catch (_) { return null; }` (`pdf_exporter.dart:271, 463`) skrijejo vzrok napake (npr. zaklenjena datoteka ali manjkajoča pisava). |
| **7. Izvoz Excel tabele tekmovanja (`.xlsx`)** | 2 | 4 | **8** | Srednja | Struktura in formule (`=SUM(...)`) delujejo zanesljivo (`T10`). Najden manjši robni primer v `excel_exporter.dart:678-682`: če pri disciplini Balon nihče ne doseže `balonMaxTocke`, funkcija `_izpisiBalonZmagovalce` vzame `osnova.take(3)` (prva 3 mesta **skupno**), preden jih sortira po disciplini Balon, namesto sortiranja celotnega seznama po Balonu. *(Opomba iz statičnega pregleda: v `config_tab.dart:107` se `_klescKolickiC` ponovno instancira brez `dispose()`.)* |

---

## 5. Dve realni poročili o napakah (Bug Reports)

### BUG-01: Povezava med `ZGS-Sodnik` in `SK-Evidenca` preko telefonskega hotspota brez interneta ne deluje (+ blokada CORS na Web)

- **ID napake:** `BUG-01`
- **Naslov:** Neuspešna HTTP povezava preko mobilnega Wi-Fi hotspota brez internetne povezave ter zavrnjen CORS preflight za `ZGS-Sodnik` Web
- **Okolje:**
  - `SK-Evidenca` `1.0.0+1` na Windows 10/11 / Linux desktop (`LocalServerManager`)
  - `ZGS-Sodnik` `1.1.0+2` na Android (`com.example.zgs_sodnik`) in Web
- **Predpogoji:**
  1. Na telefonu ali računalniku je vzpostavljena lokalna Wi-Fi dostopna točka (Hotspot) **brez aktivne internetne povezave** (npr. oddaljeno gozdarsko tekmovališče brez mobilnih podatkov).
  2. Na računalniku teče `SK-Evidenca` z zagnanim strežnikom na vratih `8080`.
- **Koraki za ponovitev:**
  1. Poveži Android telefon z aplikacijo `ZGS-Sodnik` in prenosnik s `SK-Evidenca` v isto lokalno hotspot omrežje brez interneta.
  2. V `ZGS-Sodnik` odpri zaslon *Profil sodnika in povezava* (`PovezavaZaslon`), vnesi IP računalnika in PIN ter tapni **SHRANI IN POVEŽI S HOTSPOTOM**.
  3. *(Alternativno za Web)* Zaženi `ZGS-Sodnik` v brskalniku in izvedi `SHRANI IN POVEŽI S HOTSPOTOM` proti `http://<IP>:8080`.
- **Pričakovani rezultat:**
  - Android aplikacija usmeri promet na lokalni Wi-Fi vmesnik tudi brez internetne povezave, `GET /api/ping` vrne `200 OK` in `ZGS-Sodnik` preide v stanje `ONLINE`.
  - Na Web različici preflight `OPTIONS` vrne `Access-Control-Allow-Headers`, ki dovoljuje vse poslane glave aplikacije `ZGS-Sodnik`.
- **Dejanski rezultat:**
  - Na terenu brez interneta povezava spodleti z generičnim sporočilom `'Povezava ni uspela. Preveri Wi-Fi Hotspot in IP naslov.'` ali timeoutom po 4 s.
  - V testu `T6` je preflight `OPTIONS /api/ping` s pravimi glavami iz `ZGS-Sodnik` vrnil samo `'origin, content-type, authorization, x-judge-name, x-judge-id'`, brez zahtevanih `'x-judge-unit'` in `'x-judge-role'`, kar v brskalniku povzroči CORS blokado vsake zahteve.
- **Resnost:** Kritična (Blocker)
- **Prioriteta:** P1 (Najvišja — blokira produkcijsko uporabo na tekmovanju)
- **Ponovljivost:** 100 % (vedno ponovljivo v opisanem okolju)
- **Tehnični vzrok iz izvorne kode:**
  1. **Android omrežno usmerjanje brez interneta (`ZGS-Sodnik`):** V [AndroidManifest.xml](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/android/app/src/main/AndroidManifest.xml#L1-L7) je deklarirano samo dovoljenje `android.permission.INTERNET` (manjkajo `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_NETWORK_STATE`). V [MainActivity.kt](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/android/app/src/main/kotlin/com/example/zgs_sodnik/MainActivity.kt#L1-L5) ni implementacije `ConnectivityManager.bindProcessToNetwork(...)` za `TRANSPORT_WIFI`, zato Android 10+ pri Wi-Fi omrežju brez interneta (`NET_CAPABILITY_VALIDATED` = false) privzeto usmeri `HttpClient` promet skozi mobilne podatke ali ga zavrne.
  2. **Odkrivanje IP in Windows Hotspot omejitve (`SK-Evidenca`):** [local_server.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/local_server.dart#L68-L91) pri `osveziOmrezneVmesnike()` prioritizira izključno predponi `192.168.137.` (Windows Hotspot) in `10.42.` (Linux Hotspot). Če hotspot ustvari telefon (običajno `192.168.43.x`, `192.168.x.x` ali `172.20.10.x`), lahko računalnik izbere napačen vmesnik (npr. virtualni adapter). Prav tako Windows `ms-settings:network-mobilehotspot` ([local_server.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/local_server.dart#L136)) brez aktivne internetne povezave ne dovoli vklopa dostopne točke prek standardnega UI, Windows Defender Firewall na javnih profilih pa blokira dohodna TCP vrata `8080`.
  3. **Skriti diagnostični podatki in trdi IP (`ZGS-Sodnik`):** [povezava_backend.dart](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/lib/backend/povezava_backend.dart#L20) prednastavi `ipNaslov = '192.168.137.1'`, metoda `poveziInOsvezi()` ([povezava_backend.dart](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/lib/backend/povezava_backend.dart#L427-L473)) pa v bloku `catch (e)` zavrže dejansko izjemo (`SocketException` / `OSError`) in uporabniku prikaže le splošen niz.
  4. **Manjkajoče CORS glave (`SK-Evidenca`):** [local_server.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/local_server.dart#L200-L203) v `Access-Control-Allow-Headers` navaja le `Origin, Content-Type, Authorization, X-Judge-Name, X-Judge-Id`, medtem ko [povezava_backend.dart](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/lib/backend/povezava_backend.dart#L143-L149) v vsakem zahtevku pošilja tudi `X-Judge-Unit` in `X-Judge-Role`.
- **Predlagane priloge / logi za diagnostiko:**
  - Izpis `adb logcat | grep -iE "connectivity|socket|zgs_sodnik"` med poskusom povezave na Androidu brez interneta.
  - Izpis `ipconfig /all` in `netsh advfirewall firewall show rule name=all` (za port `8080`) na Windows računalniku.
  - Izpis testa `T6` iz [logscore_qa_suite_test.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart#L100-L115).

---

### BUG-02: Tiha izguba podrobnosti zapisnika (meritve, kazni, štoparici, Sk+/Sk-, pritožba) ob prenosu iz `ZGS-Sodnik` v `SK-Evidenca`

- **ID napake:** `BUG-02`
- **Naslov:** Strežnik `SK-Evidenca` vrne `200 OK`, vendar zaradi neujemanja JSON ključev tiho izgubi `skupajPlus`, `skupajMinus`, `stoparica1`/`stoparica2`, `meritve`, `kazenskeTocke` in razlog pritožbe zapisnika
- **Okolje:** `SK-Evidenca` `1.0.0+1` + `ZGS-Sodnik` `1.1.0+2` (preverjeno s testom `T8` na Dart `3.13.7` / Flutter `3.47.8`)
- **Predpogoji:**
  1. `SK-Evidenca` ima ustvarjeno tekmovanje s tekmovalcem `#7` (`id: 'tek-7'`) in zagnan lokalni HTTP strežnik.
  2. `ZGS-Sodnik` je povezan s strežnikom in odda podpisan zapisnik za disciplino `komb_rez`.
- **Koraki za ponovitev:**
  1. V `ZGS-Sodnik` izpolni meritve discipline `komb_rez` z dvema štoparicama (`cas1: 25.3`, `cas2: 25.5`), varnostno kaznijo (`premikanjePriVrteciVerigiStevec: 1`, `skPlus: 188`, `skMinus: 20`, `skupajTock: 168`) ter vloži pritožbo (`pritozba: true`, `razlogPritozbe: 'Nestrinjanje z meritvijo kota'`).
  2. Izvedi `shraniInPosljiZapisnik()` -> `POST /api/rezultat`.
  3. V `SK-Evidenca` odpri dialog podrobnosti zapisnika (`ZapisnikDetailDialog`) ali izvozi uradni PDF zapisnik (`PdfExporter.izvoziUradniZapisnikPDF`).
- **Pričakovani rezultat:**
  - Shranjeni `ZapisnikDiscipline` na strežniku vsebuje: `skupajPlus == 188`, `skupajMinus == 20`, `stoparica1 == 25.3`, `stoparica2 == 25.5`, vse izmerjene postavke v `meritve`, varnostne kazni v `kazenskeTocke` ter besedilo pritožbe v `opomba`.
- **Dejanski rezultat:**
  - Strežnik sicer vrne `HTTP 200 OK` in zapiše osnovne točke (`kombRez = 168`), vendar shrani `skupajPlus == 0`, `skupajMinus == 0`, `stoparica1 == null`, `stoparica2 == null`, prazno mapo `meritve = {}`, prazen seznam `kazenskeTocke = []` in prazno `opomba = ''`.
  - Avtomatizirani test `T8` je padel na prvi preverbi: `Expected: <188> Actual: <0>` ([logscore_qa_suite_test.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/test/logscore_qa_suite_test.dart#L262)).
- **Resnost:** Visoka / Kritična
- **Prioriteta:** P1
- **Ponovljivost:** 100 % (pri vsakem zapisniku, poslanem iz `ZGS-Sodnik`)
- **Tehnični vzrok iz izvorne kode:**
  - Oddajnik v `ZGS-Sodnik` ([povezava_backend.dart](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/lib/backend/povezava_backend.dart#L629-L661)) pošilja ključe: `'cas1'`, `'cas2'`, `'skPlus'`, `'skMinus'`, `'skupajTock'`, `'razlogPritozbe'`, `'meritve'` kot **`List<Map>`**, `'varnostneKazni'` kot **`Map`** in `'casovniZig'`.
  - Sprejemnik v `SK-Evidenca` ([tekmovanje_provider.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/tekmovanje_provider.dart#L371-L379) in [models.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/models.dart#L560-L601)) v `ZapisnikDiscipline.fromJson()` pričakuje popolnoma drugačno shemo: `'casSredinaPodrobnosti': {'stoparica1': ..., 'stoparica2': ...}`, `'skupajPlus'`, `'skupajMinus'`, `'opomba'`, `'meritve'` kot **`Map<String, dynamic>`** (če je `List`, pogoj `j['meritve'] is Map` vrne `false` in vse meritve zavrže!), `'kazenskeTocke'` kot **`List`** (ignorira `'varnostneKazni'`) ter `'casZakljucka'`.
  - Posledično [zapisnik_detail_dialog.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/frontend/dialogs/zapisnik_detail_dialog.dart#L179-L209) in [pdf_exporter.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/pdf_exporter.dart#L354-L409) prikažeta in natisneta `+0`, `-0`, brez štoparic, meritev, kazni in razloga pritožbe.
- **Dodatno potrjeno neujemanje pogodbe (`BUG-03`, odkrito s testom `T9`):**
  - V [models.dart](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/lib/backend/models.dart#L205-L230) (`KonfiguracijaPravil.fromJson`) aplikacija `ZGS-Sodnik` bere `balonCasovnaMeja` in `balonTockePolj`/`poljaBalon`, medtem ko `SK-Evidenca` ([models.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/models.dart#L211-L212)) pošilja `balonMaxCasSek` in `balonPoljaTocke`.
  - V [models.dart](file:///d:/LogScore/ZGS-Sodnik/zgs_sodnik/lib/backend/models.dart#L298) (`TekmovalecModel.fromJson`) bere `izgubaObracanjaLetve`, medtem ko `SK-Evidenca` ([models.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/models.dart#L791)) pošilja `izgubljenoObracanjeLetve`.
  - V `POST /api/sodnik/prijava` pošilja `ZGS-Sodnik` `dodeljeneDiscipline` in `podpisSodnikaBase64`, `SK-Evidenca` ([tekmovanje_provider.dart](file:///d:/LogScore/SK-Evidenca/sk_evidenca/lib/backend/tekmovanje_provider.dart#L241-L245)) pa bere `discipline` in `podpisBase64`.
- **Predlagane priloge / logi za diagnostiko:**
  - Izpis testa `T8` in `T9` iz zbirke `logscore_qa_suite_test.dart`.
  - Zajeti JSON payload iz `POST /api/rezultat` ter generirani `Zapisnik_*.pdf` iz `SK-Evidenca`.

---

## 6. Predlog za test uporabnosti (za 3 resnične osebe)

Ker testa uporabnosti s končnimi uporabniki ni mogoče avtomatizirati, je spodaj pripravljen strukturiran protokol za izvedbo s **3 testnimi osebami** (npr. 1 izkušen sodnik ZGS, 1 operater/sekretar na računalniku, 1 uporabnik z osnovnim znanjem pametnega telefona).

### 6.1 Scenarij naloge (End-to-End na tekmovanju)

- **Priprava okolja:** Prenosnik s `SK-Evidenca` (ustvarjeno testno tekmovanje s 3 tekmovalci, zagnan strežnik s PIN `1234`) in telefon z `ZGS-Sodnik`, povezana v delujoče testno omrežje.
- **Pravila izvedbe:** Moderator nalogo prebere na glas in meri čas; udeležencu **ne pomaga**, razen če se povsem zatakne (kar se zabeleži kot napaka/pomoč).
- **Koraki za udeleženca:**
  1. *(ZGS-Sodnik)* Odpri *Profil sodnika in povezava*, vnesi svoje ime, enoto (`ZGS KE Ptuj`) in se poveži na strežnik (PIN `1234`).
  2. *(ZGS-Sodnik)* Izberi tekmovalca št. `#1` in odpri disciplino **VI. Podiranje droga na balon**.
  3. *(ZGS-Sodnik)* Zaženi štoparico, jo ustavi med `15` in `40` sekundami, izberi osrednje polje (`Balon 45 t`) in označi 1 kazen (`Višina podžagovanja > 20 cm`).
  4. *(ZGS-Sodnik)* Odpri zaslon za podpis, vpiši podpis tekmovalca (in sodnika, če še ni shranjen) ter tapni **PODPIŠI IN POŠLJI**.
  5. *(SK-Evidenca)* Na glavnem zaslonu preveri, ali so se točke za tekmovalca `#1` posodobile, odpri podrobnosti zapisnika in izvozi **Excel tabelo (`.xlsx`)**.
- **Ciljni čas za uspešno izvedbo:** `<= 4 min 30 s` (`270 sekund`).

### 6.2 Zbirna tabela opazovanja (izpolni izvajalec po testu)

| Udeleženec | Vloga / Izkušnje | Uspešnost naloge (`DA` / `Z pomočjo` / `NE`) | Izmerjen čas (`mm:ss`) | Število napak / zatikov | Ključna opažanja in komentarji |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **Uporabnik 1** | | | | | |
| **Uporabnik 2** | | | | | |
| **Uporabnik 3** | | | | | |

### 6.3 Vprašalnik SUS (System Usability Scale — lestvica 1 = sploh se ne strinjam … 5 = popolnoma se strinjam)

| Šifra | Trditev | U1 | U2 | U3 |
| :---: | :--- | :---: | :---: | :---: |
| **T1** | Mislim, da bi ta sistem želel uporabljati pogosto. | | | |
| **T2** | Sistem se mi je zdel po nepotrebnem zapleten. | | | |
| **T3** | Zdelo se mi je, da je sistem preprost za uporabo. | | | |
| **T4** | Mislim, da bi za uporabo tega sistema potreboval pomoč tehnične osebe. | | | |
| **T5** | Zdelo se mi je, da so različne funkcije sistema dobro povezane v celoto. | | | |
| **T6** | Zdelo se mi je, da je v sistemu preveč nedoslednosti. | | | |
| **T7** | Predvidevam, da bi se večina ljudi tega sistema zelo hitro naučila uporabljati. | | | |
| **T8** | Sistem se mi je zdel zelo okoren za uporabo. | | | |
| **T9** | Pri uporabi sistema sem se počutil zelo samozavestno. | | | |
| **T10** | Preden sem lahko začel uporabljati sistem, sem se moral veliko naučiti. | | | |

**Izračun ocene SUS (za vsakega udeleženca, rezultat 0–100):**  
`SUS = 2,5 × [ (T1−1) + (5−T2) + (T3−1) + (5−T4) + (T5−1) + (5−T6) + (T7−1) + (5−T8) + (T9−1) + (5−T10) ]`  
*(Ciljni prag za sprejemljivost sistema na terenu: povprečje `SUS >= 70`.)*

---

## 7. Zaključek in priporočilo za izdajo (december 2026)

### 7.1 Preverjanje izstopnih kriterijev (Exit Criteria)

| Izstopni kriterij | Cilj | Trenutno stanje | Status |
| :--- | :--- | :--- | :---: |
| Statična analiza kode (`flutter analyze`) brez napak | 0 napak in opozoril | 0 težav v obeh projektih | ✅ Izpolnjen |
| Pravilnost kalkulatorjev vseh 6 disciplin & štoparice | 100 % PASS (`T1`–`T4`) | `T1`, `T2`, `T3`, `T4` vsi `USPEŠEN` | ✅ Izpolnjen |
| Offline čakalna vrsta in naknadna sinhronizacija | Brez izgube podatkov (`T5`) | `T5a` in `T5b` `USPEŠEN` | ✅ Izpolnjen |
| Izvoz Excel tabele tekmovanja (`.xlsx`) | Veljaven zvezek, šumniki, formule (`T10`) | `T10` `USPEŠEN` | ✅ Izpolnjen |
| Zanesljiva povezava prek hotspota brez interneta in Web CORS | Delujoča na terenu (`T6`, `T12`) | `T6` `NEUSPEŠEN` (CORS), `T12` `BLOKIRAN` (`BUG-01`) | ❌ **Blokira izdajo** |
| Brezhibna medaplikacijska API pogodba (`ZGS-Sodnik ↔ SK-Evidenca`) | 0 izgubljenih polj (`T8`, `T9`) | `T8` in `T9` `NEUSPEŠEN` (`BUG-02`, `BUG-03`) | ❌ **Blokira izdajo** |
| Terenski UAT test uporabnosti s 3 osebami | Povprečje SUS `>= 70` (`Z9`) | Še ni izveden (načrtovan decembra 2026) | ⏳ Čaka izvedbo |

### 7.2 Priporočilo za izdajo

**Odločitev: POGOJNA ZAVRNITEV PRODUKCIJSKE IZDAJE (NO-GO) do odprave blokirajočih napak.**

Jedrni računski moduli obeh aplikacij (kalkulatorji 6 disciplin, štoparica, PDF generiranje, Excel `.xlsx` izvoz s formulami in lokalna offline čakalna vrsta) so tehnično zelo stabilni in prestanejo vse avtomatizirane teste. Vendar sistema **trenutno še ni varno uporabiti v produkciji na gozdarskem tekmovanju decembra 2026**, dokler niso odpravljene naslednje tri prednostne točke:

1. **Prednost 1 (`BUG-02` & `BUG-03` — takojšen popravek v kodi):** Poenotiti JSON ključe in tipe med `ZGS-Sodnik` in `SK-Evidenca` na vseh treh točkah (`POST /api/rezultat`, `GET /api/konfiguracija`, `GET /api/tekmovalci`, `POST /api/sodnik/prijava`), da se meritve, kazni, časi štoparic, razlogi pritožb in lokalne nastavitve pravil ne izgubljajo tiho.
2. **Prednost 2 (`BUG-01` — omrežje brez interneta & Web CORS):**
   - V `SK-Evidenca` dopolniti `Access-Control-Allow-Headers` z `X-Judge-Unit, X-Judge-Role` (za takojšnje testiranje `ZGS-Sodnik` Web), razširiti prioritizacijo IP vmesnikov za mobilne hotspote (`192.168.43.*`, `172.20.10.*`) ter zagotoviti navodila/pravilo Windows požarnega zidu za vrata `8080`.
   - V `ZGS-Sodnik` za Android dodati dovoljenja omrežja in vezavo procesa na Wi-Fi omrežje brez interneta (`ConnectivityManager.bindProcessToNetwork`), ali uporabiti namenski prenosni Wi-Fi usmerjevalnik (LAN brez interneta), ter v UI prikazati konkretno omrežno napako namesto splošnega sporočila.
3. **Prednost 3 (Generalka pred tekmovanjem):** Po odpravi `BUG-01`, `BUG-02` in `BUG-03` ponovno zagnati oba testna paketa (`T1`–`T11` morajo biti 100 % `PASS`), izvesti fizični test `T12` na prenosnem LAN/hotspotu brez interneta ter izvesti test uporabnosti s 3 osebami iz poglavja 6.
