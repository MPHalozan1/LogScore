# LogScore — Sistem za vodenje gozdarskih tekmovanj

**LogScore** je celovit, 100 % offline ekosistem za organizacijo, terensko sojenje in spremljanje rezultatov gozdarskih tekmovanj sekačev po uradnem pravilniku **ZGS / IALC 2022** ter lokalnih pravilih strojnih krožkov.

---

## Struktura monorepa

| Podprojekt | Pot | Platforma | Vloga |
| :--- | :--- | :--- | :--- |
| **SK-Evidenca** | [`SK-Evidenca/sk_evidenca`](SK-Evidenca/sk_evidenca) | Windows / Linux | Namizno tajništvo tekmovanja, vgrajeni lokalni HTTP strežnik in Wi-Fi Hotspot nadzor, Live TV prikazovalnik (`--live-tv` in `/live`), izvozi v Excel (`.xlsx`) in PDF. |
| **ZGS-Sodnik** | [`ZGS-Sodnik/zgs_sodnik`](ZGS-Sodnik/zgs_sodnik) | Android | Terenska mobilna aplikacija za sodnike vseh 6 gozdarskih disciplin (I–VI), dvojna štoparica, varnostne kazni (Preglednica 1), digitalni podpisi in offline čakalna vrsta. |
| **LogScore (Web)** | [`LogScore/log_score`](LogScore/log_score) | Web | Predstavitvena in prenosna spletna stran sistema LogScore (opis ekosistema, vzporedni prikaz obeh aplikacij, QR koda za prenos Android APK in povezave do izdaj). |

Dodatna dokumentacija v korenski mapi:
- [`LogScore_System_Documentation.docx`](LogScore_System_Documentation.docx) — tehnična dokumentacija sistema
- [`ANTIGRAVITY_TEST_REPORT_NALOGA9.md`](ANTIGRAVITY_TEST_REPORT_NALOGA9.md) — poročilo o QA analizi in testiranju

---

## Kako sistem deluje skupaj

1. **Priprava na računalniku (`SK-Evidenca`):** Tajništvo vnese tekmovalce, opravi 20-točkovni tehnični pregled motorne žage, vklopi lokalni strežnik in prikaže povezovalno QR kodo.
2. **Sodniško ocenjevanje na deloviščih (`ZGS-Sodnik`):** Sodnik s telefonom enkrat skenira QR kodo, prejme seznam tekmovalcev in veljavna pravila ter meri čase in točke vseh 6 uradnih disciplin tudi brez mobilnega signala.
3. **Rezultati v živo in uradni izvozi:** Oddani podpisani zapisniki posodobijo skupno in ekipno lestvico na projektorju (`Live TV` / `/live`), tajništvo pa z enim klikom ustvari večzavihekni Excel (`.xlsx`) s formulami ter uradne PDF zapisnike.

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
