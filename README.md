# LogScore — Sistem za vodenje gozdarskih tekmovanj

**LogScore** je celovit, 100 % offline ekosistem za organizacijo, terensko sojenje in spremljanje rezultatov gozdarskih tekmovanj sekačev po uradnem pravilniku **ZGS / IALC 2022** ter lokalnih pravilih strojnih krožkov.

---

## Struktura monorepa

| Podprojekt | Pot | Platforma | Vloga |
| :--- | :--- | :--- | :--- |
| **SK-Evidenca** | [`SK-Evidenca/sk_evidenca`](SK-Evidenca/sk_evidenca) | Windows / Linux | Namizno tajništvo tekmovanja (SQLite WAL baza), vgrajeni lokalni HTTP strežnik in enotni QR izvoz, spletna forma `/prva-pomoc`, Live TV prikazovalnik (`--live-tv` in `/live`), izvozi v Excel (`.xlsx`) in PDF. |
| **ZGS-Sodnik** | [`ZGS-Sodnik/zgs_sodnik`](ZGS-Sodnik/zgs_sodnik) | Android | Terenska mobilna aplikacija za sodnike vseh 6 gozdarskih disciplin (I–VI), enotna QR prijava, **Wi-Fi Burst** kratkočasovni prenos mimo omejitve 8 naprav na Windows Hotspotu, digitalni vektorski podpisi in offline vrsta. |
| **LogScore (Web)** | [`LogScore/log_score`](LogScore/log_score) | Web | Predstavitvena in prenosna spletna stran sistema LogScore z interaktivnima predogledoma aplikacij, simulatorjem Wi-Fi Burst, temnim/svetlim načinom, QR kodo za APK in povezavami do izdaj. |

Dodatna dokumentacija v korenski mapi:
- [`LogScore_System_Documentation.docx`](LogScore_System_Documentation.docx) — tehnična dokumentacija sistema
- [`ANTIGRAVITY_TEST_REPORT_NALOGA9.md`](ANTIGRAVITY_TEST_REPORT_NALOGA9.md) — poročilo o QA analizi in testiranju

---

## Kako sistem deluje skupaj

1. **Priprava na računalniku (`SK-Evidenca`):** Tajništvo vnese tekmovalce, opravi 20-točkovni tehnični pregled motorne žage, vklopi lokalni strežnik (SQLite `WAL`) in prikaže **enotno povezovalno QR kodo** (IP, vrata, PIN, Wi-Fi Hotspot in podatki sodnika) ter povezavo do lokalne spletne forme `/prva-pomoc`.
2. **Sodniško ocenjevanje in Wi-Fi Burst (`ZGS-Sodnik`):** Sodnik s telefonom enkrat skenira enotno QR kodo, vključno z osebnim podpisom (ki se samodejno uporablja na vseh zapisnikih, medtem ko se podpis tekmovalca vedno zbriše za vsak nastop). Rezultati z unikatnim `client_uuid` se shranijo v offline vrsto in ob kliku na **Pošlji zdaj** prenesejo prek kratkega cikla **Poveži → Sinhroniziraj → Takoj odklopi** (`WifiNetworkSpecifier`), s čimer se sprosti reža na Windows Hotspotu.
3. **Rezultati v živo, Prva pomoč in uradni izvozi:** Oddani podpisani zapisniki posodobijo skupno in ekipno lestvico na projektorju (`Live TV` / `/live`) ter podatke Prve pomoči, tajništvo pa z enim klikom ustvari večzavihekni Excel (`.xlsx`) s formulami in uradne PDF zapisnike z vektorskimi podpisi.

---

## Zagon in gradnja

### 1. Predstavitvena spletna stran (`LogScore/log_score`)
```bash
cd LogScore/log_score
flutter pub get
flutter analyze
flutter test
flutter build web
```

### 2. Namizni strežnik (`SK-Evidenca/sk_evidenca`)
```bash
cd SK-Evidenca/sk_evidenca
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

### 3. Sodniška aplikacija (`ZGS-Sodnik/zgs_sodnik`)
```bash
cd ZGS-Sodnik/zgs_sodnik
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

---

## Avtor in kontakt

- **Avtor:** Miha Plajnšek
- **GitHub:** [@MPHalozan1](https://github.com/MPHalozan1)
- **E-pošta (Gmail):** `miha.plajnsek7a@gmail.com`
