// ============================================================================
// FILE: lib/backend/excel_exporter.dart
// ROLE: Profesionalni večzavihekni izvoz rezultatov tekmovanja v Excel (.xlsx)
//       z aktivnimi formulami (=SUM(...), =ABS(...)), ločevanjem domače in
//       gostujoče konkurence, ekipnim seštevkom najboljših N članov ter
//       varnim shranjevanjem v mapo Prenosi (Downloads).
// LAYER & APP: SK-Evidenca, Backend (Reporting / Spreadsheet Export)
// INBOUND CONNECTIONS:
//   - lib/backend.dart (re-export ExcelExporter)
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider.izvoziVExcel()
//     -> ExcelExporter.izvoziVDatoteko())
//   - test/logscore_qa_suite_test.dart (ExcelExporter.ustvariExcelBajte())
//   - test/widget_test.dart (ExcelExporter.ustvariExcelBajte())
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovanje, Tekmovalec, KonfiguracijaTekmovanja,
//     SodnikZGS, Oseba)
//   - lib/backend/pravilnik_presets.dart (primerjajTekmovalcaSkupno,
//     primerjajTekmovalcaPoDisciplini, primerjajCasNarascajoce,
//     jeTekmovalecGost, kategorijaNaziv, kDisciplineKratkiNazivi)
//   - package:excel/excel.dart (Excel, Sheet, CellStyle, FormulaCellValue)
//   - dart:io (Directory, File za Windows %USERPROFILE%\Downloads ali
//     Linux $HOME/Downloads)
// CROSS-APP LINKS: Izpisuje rezultate in sodnike ZGS, ki so prispeli iz
//   ZGS-Sodnik prek LocalServerManager -> TekmovanjeProvider.
// ============================================================================
//**************
// lib/backend/excel_exporter.dart *
// Profesionalni večzavihekni izvoz rezultatov v Excel (.xlsx) *
// z aktivnimi formulami (=SUM(...)), barvnimi poudarki, obrobami *
// in postavitvijo po uradni predlogi gozdarskega tekmovanja *
//**************

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:excel/excel.dart' as ex;
import 'models.dart';
import 'pravilnik_presets.dart';

// Interna podatkovna struktura za preračunano ekipo pri izvozu v zavihka
// REZULTATI in REZULTATI EKIPNO (hrani le upoštevanih top N članov ter obe
// uvrstitvi: mestoSkupno in mestoDomaci za ločeno domačo konkurenco).
class _EkipaIzvoz {
  final String naziv;
  final List<Tekmovalec> clani;
  final int skupajTocke;
  final double skupajCas;
  final bool jeGost;
  int mestoDomaci = 0;
  int mestoSkupno = 0;

  _EkipaIzvoz({
    required this.naziv,
    required this.clani,
    required this.skupajTocke,
    required this.skupajCas,
    required this.jeGost,
  });
}

//**************
// Razred ExcelExporter ustvari celoten delovni zvezek .xlsx *
// za tekmovanje ter omogoča tudi izvoz v bajte za enotske teste *
//**************
class ExcelExporter {
  static final ex.Border _tankaObroba = ex.Border(
    borderStyle: ex.BorderStyle.Thin,
    borderColorHex: ex.ExcelColor.fromHexString('#BFBFBF'),
  );

  static final ex.Border _srednjaObroba = ex.Border(
    borderStyle: ex.BorderStyle.Medium,
    borderColorHex: ex.ExcelColor.fromHexString('#404040'),
  );

  static ex.CellStyle _stilGlava({
    String bgHex = '#C6E0B4',
    String fgHex = '#000000',
    int fontSize = 10,
    ex.HorizontalAlign align = ex.HorizontalAlign.Center,
  }) {
    return ex.CellStyle(
      bold: true,
      fontSize: fontSize,
      fontColorHex: ex.ExcelColor.fromHexString(fgHex),
      backgroundColorHex: ex.ExcelColor.fromHexString(bgHex),
      horizontalAlign: align,
      verticalAlign: ex.VerticalAlign.Center,
      leftBorder: _tankaObroba,
      rightBorder: _tankaObroba,
      topBorder: _srednjaObroba,
      bottomBorder: _srednjaObroba,
    );
  }

  static ex.CellStyle _stilCelica({
    bool bold = false,
    String? bgHex,
    String fgHex = '#000000',
    ex.HorizontalAlign align = ex.HorizontalAlign.Center,
    ex.NumFormat? numFormat,
  }) {
    return ex.CellStyle(
      bold: bold,
      fontSize: 10,
      fontColorHex: ex.ExcelColor.fromHexString(fgHex),
      backgroundColorHex: bgHex != null ? ex.ExcelColor.fromHexString(bgHex) : ex.ExcelColor.none,
      horizontalAlign: align,
      verticalAlign: ex.VerticalAlign.Center,
      leftBorder: _tankaObroba,
      rightBorder: _tankaObroba,
      topBorder: _tankaObroba,
      bottomBorder: _tankaObroba,
      numberFormat: numFormat ?? ex.NumFormat.standard_0,
    );
  }

  // Pretvorba indeksa stolpca (0-based) v Excel črko (A, B, ..., Z, AA)
  static String _colLetter(int index) {
    int n = index;
    String res = '';
    while (n >= 0) {
      res = String.fromCharCode((n % 26) + 65) + res;
      n = (n ~/ 26) - 1;
    }
    return res;
  }

  // Varni zapis vrednosti in stila v celico (vedno najprej vrednost, nato stil!)
  // ter sledenje najdaljši vsebini stolpca za samodejno širino v _uveljaviSirine().
  static void _nastaviCelico(
    ex.Sheet sheet,
    int col,
    int row,
    ex.CellValue? value,
    ex.CellStyle style,
    Map<int, double> sirine, {
    double? eksplicitnaSirina,
  }) {
    final idx = ex.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row);
    sheet.updateCell(idx, value, cellStyle: style);
    final dolzina = eksplicitnaSirina ?? _oceniSirino(value);
    final trenutna = sirine[col] ?? 6.0;
    if (dolzina > trenutna) {
      sirine[col] = dolzina;
    }
  }

  static double _oceniSirino(ex.CellValue? value) {
    if (value == null) return 6.0;
    if (value is ex.FormulaCellValue) return 11.0;
    final len = value.toString().length;
    return max(7.0, min(32.0, len + 3.5));
  }

  static void _uveljaviSirine(ex.Sheet sheet, Map<int, double> sirine) {
    sirine.forEach((col, w) {
      sheet.setColumnWidth(col, w);
    });
  }

  // Zgradi celoten delovni zvezek (9 standardnih + 1 pogojni = do 10 zavihkov)
  // in vrne surove bajte .xlsx datoteke:
  //   1. 'REZULTATI' (glavni pregled + vzporedni domači + ekipe + osebje + zmagovalci)
  //   2. 'REZULTATI POSAMEZNO' (čista lestvica vseh tekmovalcev)
  //   3. 'REZULTATI EKIPNO' (člani ekip z =SUM + končna lestvica I-K)
  //   4.-9. 'OBRAČANJE LETVE', 'KOMBINIRAN REZ', 'PRECIZNI REZ', 'ZASEK',
  //         'KLEŠČENJE', 'BALON' (sortirano po posamezni disciplini)
  //   10. 'OCENA TEŽE HLODA' (pogojno le, če je konfig.vklopiOcenoTezeHloda == true)
  static Uint8List? ustvariExcelBajte(Tekmovanje tekma) {
    final excel = ex.Excel.createExcel();
    final konfig = tekma.konfiguracija;

    final vsiSortirani = List<Tekmovalec>.from(tekma.tekmovalci)..sort(primerjajTekmovalcaSkupno);
    final domaciSortirani = vsiSortirani.where((t) => !jeTekmovalecGost(t, konfig)).toList();
    final obstajajoGostje = konfig.locenaGostujocaKonkurenca &&
        vsiSortirani.any((t) => jeTekmovalecGost(t, konfig));

    final ekipe = _pripraviEkipe(tekma);

    // 1. Glavni zbirni zavihek REZULTATI
    _zgradiZavihekRezultati(
      excel['REZULTATI'],
      tekma,
      vsiSortirani,
      domaciSortirani,
      obstajajoGostje,
      ekipe,
    );

    // 2. Zavihek REZULTATI POSAMEZNO za takojšen tisk
    _zgradiZavihekPosamezno(excel['REZULTATI POSAMEZNO'], tekma, vsiSortirani);

    // 3. Zavihek REZULTATI EKIPNO
    _zgradiZavihekEkipno(excel['REZULTATI EKIPNO'], tekma, ekipe);

    // 4. Posamezni zavihki za vseh 6 disciplin
    const discZavihki = [
      ('OBRAČANJE LETVE', 'obr_letve', 4),
      ('KOMBINIRAN REZ', 'komb_rez', 5),
      ('PRECIZNI REZ', 'prec_rez', 6),
      ('ZASEK', 'zasek', 7),
      ('KLEŠČENJE', 'klescenje', 8),
      ('BALON', 'balon', 9),
    ];
    for (final (sheetName, discId, highlightCol) in discZavihki) {
      _zgradiZavihekDiscipline(
        excel[sheetName],
        tekma,
        sheetName,
        discId,
        highlightCol,
      );
    }

    // 5. Opcijski revialni zavihek OCENA TEŽE HLODA
    if (konfig.vklopiOcenoTezeHloda) {
      _zgradiZavihekOcenaTeze(excel['OCENA TEŽE HLODA'], tekma);
    }

    // 6. Zavihek PRVA POMOČ (dodan pogojno le, če obstajajo zapisniki s postaje)
    if (tekma.prvaPomocZapisniki.isNotEmpty) {
      _zgradiZavihekPrvaPomoc(excel['PRVA POMOČ'], tekma);
    }

    // Odstranimo privzeti prazen list Sheet1 in nastavimo REZULTATI kot prvi list
    excel.delete('Sheet1');
    excel.setDefaultSheet('REZULTATI');

    final bytes = excel.save();
    return bytes != null ? Uint8List.fromList(bytes) : null;
  }

  // Izvoz in shranjevanje Excel datoteke v mapo Prenosi (Downloads):
  // - Windows: %USERPROFILE%\Downloads\GOZDARSKO_TEKMOVANJE_REZULTATI_<YYYY-MM-DD>.xlsx
  // - Linux: $HOME/Downloads (ali Directory.current, če mapa ne obstaja)
  // - REZERVNI ZAPIS OB ZAKLENJENI DATOTEKI: Če ima uporabnik osnovno .xlsx
  //   datoteko že odprto v Excelu (IOException/FileSystemException pri writeAsBytes),
  //   samodejno shrani različico s časovnim žigom (<baseName>_<ts>.xlsx), da se
  //   izvoz nikoli ne izgubi.
  static Future<String?> izvoziVDatoteko(Tekmovanje tekma) async {
    final fileBytes = ustvariExcelBajte(tekma);
    if (fileBytes == null) return null;

    try {
      final dir = await razresiMapoPrenosi();

      final d = tekma.datum;
      final dStr = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final baseName = 'GOZDARSKO_TEKMOVANJE_REZULTATI_$dStr';
      var file = File('${dir.path}${Platform.pathSeparator}$baseName.xlsx');
      try {
        await file.writeAsBytes(fileBytes, flush: true);
        return file.path;
      } catch (_) {
        // Če je datoteka odprta v Excelu, zapišemo različico s časovnim žigom
        final ts = DateTime.now().millisecondsSinceEpoch;
        file = File('${dir.path}${Platform.pathSeparator}${baseName}_$ts.xlsx');
        await file.writeAsBytes(fileBytes, flush: true);
        return file.path;
      }
    } catch (_) {
      return null;
    }
  }

  // Preračun ekip po pravilu števila članov ekipe (konfig.steviloClanovEkipe):
  // Člane vsake ekipe razvrsti po primerjajTekmovalcaSkupno in sešteje le
  // najboljših N članov (take(konfig.steviloClanovEkipe)). Ekipa je označena kot
  // gostujoča (jeGost == true), če so vsi upoštevani člani gosti po jeTekmovalecGost().
  // Določi tako mestoSkupno kot mestoDomaci (za stolpec Mesto v tabelah).
  static List<_EkipaIzvoz> _pripraviEkipe(Tekmovanje tekma) {
    final konfig = tekma.konfiguracija;
    final skupne = izracunajEkipnoLestvico(tekma.tekmovalci, konfig);
    return skupne.map((e) {
      final exEk = _EkipaIzvoz(
        naziv: e.ekipa,
        clani: e.upostevaniClani,
        skupajTocke: e.skupajTocke,
        skupajCas: e.skupajCas,
        jeGost: e.jeGost,
      );
      exEk.mestoSkupno = e.mestoSkupno;
      exEk.mestoDomaci = e.mestoDomaci ?? 0;
      return exEk;
    }).toList();
  }

  //**************
  // 1. Zavihek REZULTATI (Levo glavna tabela A-M, Desno domači P-Z, *
  // spodaj Ekipe, Delavci in redarji, Sodniki ZG RS in Zmagovalci disciplin) *
  //**************
  // Posebnosti:
  // - Stolpec K (indeks 10) uporablja aktivno Excel formulo =SUM(E<r>:J<r>),
  //   enako stolpec Y (indeks 24) pri vzporedni tabeli domačih (=SUM(S<r>:X<r>))
  //   kadar je obstajajoGostje == true (ločena domača vs. gostujoča konkurenca).
  // - Spodaj levo za vsako ekipo izpiše člane in vrstico SKUPAJ z =SUM(F...:F...)
  //   ter oznako 'GOST' ali mestoDomaci.
  // - Spodaj desno razvrsti Sodniki ZG RS po disciplinah 1-6 ter zmagovalce
  //   posameznih disciplin (domača konkurenca) in najhitrejše pri BALON-u.
  static void _zgradiZavihekRezultati(
    ex.Sheet sheet,
    Tekmovanje tekma,
    List<Tekmovalec> vsiSortirani,
    List<Tekmovalec> domaciSortirani,
    bool obstajajoGostje,
    List<_EkipaIzvoz> ekipe,
  ) {
    final konfig = tekma.konfiguracija;
    final sirine = <int, double>{};

    // Glava leve glavne tabele (A-M: stolpci 0-12)
    const glaveLevo = [
      'Mesto',
      'Št. št.',
      'IME',
      'PRIIMEK',
      'OBR.LET.',
      'KOMB.R',
      'PREC.R',
      'ZASEK',
      'KLEŠČ.',
      'BALON',
      'SKUPAJ',
      'čas - BALON',
      'IZJAVA',
    ];
    for (int c = 0; c < glaveLevo.length; c++) {
      _nastaviCelico(
        sheet,
        c,
        0,
        ex.TextCellValue(glaveLevo[c]),
        c == 10 ? _stilGlava(bgHex: '#FFFF00') : _stilGlava(bgHex: '#C6E0B4'),
        sirine,
      );
    }

    // Glava desne vzporedne tabele za domače/članske tekmovalce (O-Z: stolpci 14-25)
    if (obstajajoGostje) {
      const glaveDesno = [
        'Mesto (Domači)',
        'Št. št.',
        'IME',
        'PRIIMEK',
        'OBR.LET.',
        'KOMB.R',
        'PREC.R',
        'ZASEK',
        'KLEŠČ.',
        'BALON',
        'SKUPAJ',
        'čas - BALON',
      ];
      for (int c = 0; c < glaveDesno.length; c++) {
        final col = 14 + c;
        _nastaviCelico(
          sheet,
          col,
          0,
          ex.TextCellValue(glaveDesno[c]),
          col == 24 ? _stilGlava(bgHex: '#FFFF00') : _stilGlava(bgHex: '#DDEBF7'),
          sirine,
        );
      }
    }

    // Vrstice glavnih tabel (začetek v vrstici 1 -> Excel vrstica 2)
    final maxVrstic = max(vsiSortirani.length, obstajajoGostje ? domaciSortirani.length : 0);
    for (int i = 0; i < maxVrstic; i++) {
      final r = i + 1;
      final excelRow = r + 1;

      if (i < vsiSortirani.length) {
        final t = vsiSortirani[i];
        final rowBg = i < 3 ? '#E2EFDA' : null;
        _nastaviCelico(sheet, 0, r, ex.IntCellValue(i + 1), _stilCelica(bold: true, bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 1, r, ex.IntCellValue(t.startnaSt), _stilCelica(bold: true, bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 2, r, ex.TextCellValue(t.ime), _stilCelica(bgHex: rowBg, align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 3, r, ex.TextCellValue(t.priimek), _stilCelica(bgHex: rowBg, align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 4, r, ex.IntCellValue(t.obrLetve), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 5, r, ex.IntCellValue(t.kombRez), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 6, r, ex.IntCellValue(t.precRez), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 7, r, ex.IntCellValue(t.zasek), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 8, r, ex.IntCellValue(t.klescenje), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 9, r, ex.IntCellValue(t.balon), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(
          sheet,
          10,
          r,
          ex.FormulaCellValue('SUM(E$excelRow:J$excelRow)'),
          _stilCelica(bold: true, bgHex: '#FFFF00'),
          sirine,
        );
        _nastaviCelico(
          sheet,
          11,
          r,
          ex.DoubleCellValue(t.casBalon),
          _stilCelica(bgHex: rowBg, numFormat: ex.NumFormat.standard_2),
          sirine,
        );
        _nastaviCelico(
          sheet,
          12,
          r,
          ex.TextCellValue(t.izjavaPodpisana ? 'da' : 'ne'),
          _stilCelica(
            bold: true,
            bgHex: t.izjavaPodpisana ? '#E2EFDA' : '#FCE4D6',
            fgHex: t.izjavaPodpisana ? '#1B5E20' : '#B71C1C',
          ),
          sirine,
        );
      }

      if (obstajajoGostje && i < domaciSortirani.length) {
        final d = domaciSortirani[i];
        final rowBg = i < 3 ? '#E2EFDA' : null;
        _nastaviCelico(sheet, 14, r, ex.IntCellValue(i + 1), _stilCelica(bold: true, bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 15, r, ex.IntCellValue(d.startnaSt), _stilCelica(bold: true, bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 16, r, ex.TextCellValue(d.ime), _stilCelica(bgHex: rowBg, align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 17, r, ex.TextCellValue(d.priimek), _stilCelica(bgHex: rowBg, align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 18, r, ex.IntCellValue(d.obrLetve), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 19, r, ex.IntCellValue(d.kombRez), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 20, r, ex.IntCellValue(d.precRez), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 21, r, ex.IntCellValue(d.zasek), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 22, r, ex.IntCellValue(d.klescenje), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(sheet, 23, r, ex.IntCellValue(d.balon), _stilCelica(bgHex: rowBg), sirine);
        _nastaviCelico(
          sheet,
          24,
          r,
          ex.FormulaCellValue('SUM(S$excelRow:X$excelRow)'),
          _stilCelica(bold: true, bgHex: '#FFFF00'),
          sirine,
        );
        _nastaviCelico(
          sheet,
          25,
          r,
          ex.DoubleCellValue(d.casBalon),
          _stilCelica(bgHex: rowBg, numFormat: ex.NumFormat.standard_2),
          sirine,
        );
      }
    }

    // Vrstica z naslovom in datumom tekmovanja pod tabelo
    final bannerRow = maxVrstic + 2;
    final d = tekma.datum;
    final dIso = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    _nastaviCelico(
      sheet,
      2,
      bannerRow,
      ex.TextCellValue(dIso),
      _stilCelica(bold: true, bgHex: '#E2EFDA'),
      sirine,
    );
    _nastaviCelico(
      sheet,
      3,
      bannerRow,
      ex.TextCellValue('${konfig.nazivTekmovanja.toUpperCase()} — ${konfig.organizator} (${konfig.kraj})'),
      _stilCelica(bold: true, bgHex: '#E2EFDA', align: ex.HorizontalAlign.Left),
      sirine,
    );
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: bannerRow),
      ex.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: bannerRow),
    );
    _nastaviCelico(
      sheet,
      12,
      bannerRow,
      ex.TextCellValue('da/ne'),
      _stilCelica(bold: true, bgHex: '#F2F2F2'),
      sirine,
    );

    final startSpodaj = bannerRow + 2;

    // Spodaj levo (B-G: stolpci 1-6): Pregled ekip (po 3 tekmovalci z =SUM(...) in mestom)
    _nastaviCelico(sheet, 1, startSpodaj, ex.TextCellValue('štartna št.'), _stilGlava(), sirine);
    _nastaviCelico(sheet, 2, startSpodaj, ex.TextCellValue('IME'), _stilGlava(), sirine);
    _nastaviCelico(sheet, 3, startSpodaj, ex.TextCellValue('PRIIMEK'), _stilGlava(), sirine);
    _nastaviCelico(sheet, 4, startSpodaj, ex.TextCellValue('EKIPA'), _stilGlava(), sirine);
    _nastaviCelico(sheet, 5, startSpodaj, ex.TextCellValue('TOČKE'), _stilGlava(), sirine);
    _nastaviCelico(sheet, 6, startSpodaj, ex.TextCellValue('Mesto'), _stilGlava(), sirine);

    int ekRow = startSpodaj + 1;
    for (final ek in ekipe) {
      final firstMemberExcelRow = ekRow + 1;
      for (final m in ek.clani) {
        _nastaviCelico(sheet, 1, ekRow, ex.IntCellValue(m.startnaSt), _stilCelica(), sirine);
        _nastaviCelico(sheet, 2, ekRow, ex.TextCellValue(m.ime), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 3, ekRow, ex.TextCellValue(m.priimek), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 4, ekRow, ex.TextCellValue(ek.naziv), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 5, ekRow, ex.IntCellValue(m.skupajTocke), _stilCelica(), sirine);
        ekRow++;
      }
      final lastMemberExcelRow = ekRow;
      _nastaviCelico(
        sheet,
        4,
        ekRow,
        ex.TextCellValue('SKUPAJ ${ek.naziv}'),
        _stilCelica(bold: true, bgHex: '#F2F2F2', align: ex.HorizontalAlign.Right),
        sirine,
      );
      _nastaviCelico(
        sheet,
        5,
        ekRow,
        ex.FormulaCellValue('SUM(F$firstMemberExcelRow:F$lastMemberExcelRow)'),
        _stilCelica(bold: true, bgHex: '#FFFF00'),
        sirine,
      );
      _nastaviCelico(
        sheet,
        6,
        ekRow,
        ek.jeGost && konfig.locenaGostujocaKonkurenca
            ? ex.TextCellValue('GOST')
            : ex.IntCellValue(ek.mestoDomaci),
        _stilCelica(bold: true, bgHex: ek.mestoDomaci == 1 ? '#E2EFDA' : '#F2F2F2'),
        sirine,
      );
      ekRow += 2;
    }

    // Spodaj v sredini (I-J: stolpci 8-9): Oštevilčen seznam Delavci in redarji
    _nastaviCelico(sheet, 8, startSpodaj, ex.TextCellValue('Št.'), _stilGlava(), sirine);
    _nastaviCelico(
      sheet,
      9,
      startSpodaj,
      ex.TextCellValue('Delavci in redarji:'),
      _stilGlava(align: ex.HorizontalAlign.Left),
      sirine,
    );
    for (int i = 0; i < tekma.delavci.length; i++) {
      final r = startSpodaj + 1 + i;
      final dItem = tekma.delavci[i];
      final tekst = dItem.vlogaPripis.isEmpty ? dItem.ime : '${dItem.ime} (${dItem.vlogaPripis})';
      _nastaviCelico(sheet, 8, r, ex.IntCellValue(i + 1), _stilCelica(bold: true), sirine);
      _nastaviCelico(sheet, 9, r, ex.TextCellValue(tekst), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
    }

    // Spodaj desno zgoraj (N-S: stolpci 13-18): Strukturiran seznam Sodniki ZG RS po disciplinah 1-6
    _nastaviCelico(
      sheet,
      13,
      startSpodaj,
      ex.TextCellValue('Sodniki ZG RS:'),
      _stilGlava(bgHex: '#C6E0B4', align: ex.HorizontalAlign.Left),
      sirine,
    );
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: 13, rowIndex: startSpodaj),
      ex.CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: startSpodaj),
    );

    const discSekcije = [
      (1, 'MENJAVA VERIGE / OBRAČANJE LETVE', 'obr_letve'),
      (2, 'KOMBINIRANI REZ', 'komb_rez'),
      (3, 'PRECIZNI REZ', 'prec_rez'),
      (4, 'ZASEK in PODŽAGOVANJE', 'zasek'),
      (5, 'KLEŠČENJE', 'klescenje'),
      (6, 'PODIRANJE NA BALON', 'balon'),
    ];

    int sodRow = startSpodaj + 1;
    for (final (st, naziv, discId) in discSekcije) {
      _nastaviCelico(sheet, 13, sodRow, ex.IntCellValue(st), _stilGlava(bgHex: '#E2EFDA'), sirine);
      _nastaviCelico(
        sheet,
        14,
        sodRow,
        ex.TextCellValue(naziv),
        _stilGlava(bgHex: '#E2EFDA', align: ex.HorizontalAlign.Left),
        sirine,
      );
      sheet.merge(
        ex.CellIndex.indexByColumnRow(columnIndex: 14, rowIndex: sodRow),
        ex.CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: sodRow),
      );
      sodRow++;

      final dodeljeni = tekma.sodnikiZgs.where((s) => s.discipline.contains(discId)).toList();
      if (dodeljeni.isEmpty) {
        _nastaviCelico(
          sheet,
          14,
          sodRow,
          ex.TextCellValue('VODJA DISCIPLINE'),
          _stilCelica(align: ex.HorizontalAlign.Left),
          sirine,
        );
        _nastaviCelico(sheet, 15, sodRow, ex.TextCellValue('-'), _stilCelica(), sirine);
        sodRow++;
      } else {
        for (final s in dodeljeni) {
          _nastaviCelico(
            sheet,
            14,
            sodRow,
            ex.TextCellValue(s.vloga.toUpperCase()),
            _stilCelica(bold: true, align: ex.HorizontalAlign.Left),
            sirine,
          );
          _nastaviCelico(sheet, 15, sodRow, ex.TextCellValue(s.ime), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
          _nastaviCelico(sheet, 16, sodRow, ex.TextCellValue(s.priimek), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
          _nastaviCelico(sheet, 17, sodRow, ex.TextCellValue(s.enota), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
          sodRow++;
        }
      }
    }

    // Spodaj desno pod sodniki: Zmagovalci po posameznih disciplinah
    int zmagRow = sodRow + 2;
    const zmagBloki = [
      ('OBRAČANJE LETVE', 'obr_letve', 11),
      ('KOMBINIRANI REZ', 'komb_rez', 16),
      ('PRECIZNI REZ', 'prec_rez', 21),
    ];
    for (final (naslov, discId, startCol) in zmagBloki) {
      _izpisiZmagovalcaBlok(sheet, tekma, domaciSortirani, vsiSortirani, naslov, discId, startCol, zmagRow, sirine);
    }

    zmagRow += 4;
    _izpisiZmagovalcaBlok(sheet, tekma, domaciSortirani, vsiSortirani, 'ZASEK', 'zasek', 11, zmagRow, sirine);
    _izpisiZmagovalcaBlok(sheet, tekma, domaciSortirani, vsiSortirani, 'KLEŠČENJE', 'klescenje', 16, zmagRow, sirine);

    // Balon: vsi z maksimalnim številom točk (npr. 45), razvrščeni po najhitrejšem času
    _izpisiBalonZmagovalce(sheet, tekma, domaciSortirani, vsiSortirani, 21, zmagRow, sirine);

    _uveljaviSirine(sheet, sirine);
  }

  static void _izpisiZmagovalcaBlok(
    ex.Sheet sheet,
    Tekmovanje tekma,
    List<Tekmovalec> domaci,
    List<Tekmovalec> vsi,
    String naslov,
    String discId,
    int startCol,
    int startRow,
    Map<int, double> sirine,
  ) {
    final osnova = domaci.isNotEmpty ? List<Tekmovalec>.from(domaci) : List<Tekmovalec>.from(vsi);
    osnova.sort((a, b) => primerjajTekmovalcaPoDisciplini(a, b, discId));

    _nastaviCelico(sheet, startCol + 1, startRow, ex.TextCellValue(naslov), _stilGlava(bgHex: '#C6E0B4'), sirine);
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: startCol + 1, rowIndex: startRow),
      ex.CellIndex.indexByColumnRow(columnIndex: startCol + 3, rowIndex: startRow),
    );
    _nastaviCelico(sheet, startCol, startRow + 1, ex.TextCellValue('Št.'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, startCol + 1, startRow + 1, ex.TextCellValue('IME'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, startCol + 2, startRow + 1, ex.TextCellValue('PRIIMEK'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(
      sheet,
      startCol + 3,
      startRow + 1,
      ex.TextCellValue(kDisciplineKratkiNazivi[discId] ?? 'TOČKE'),
      _stilGlava(bgHex: '#FFFF00'),
      sirine,
    );

    if (osnova.isNotEmpty) {
      final w = osnova.first;
      _nastaviCelico(sheet, startCol, startRow + 2, ex.IntCellValue(w.startnaSt), _stilCelica(bold: true), sirine);
      _nastaviCelico(sheet, startCol + 1, startRow + 2, ex.TextCellValue(w.ime), _stilCelica(bold: true), sirine);
      _nastaviCelico(sheet, startCol + 2, startRow + 2, ex.TextCellValue(w.priimek), _stilCelica(bold: true), sirine);
      _nastaviCelico(
        sheet,
        startCol + 3,
        startRow + 2,
        ex.IntCellValue(w.tockeZaDisciplino(discId)),
        _stilCelica(bold: true, bgHex: '#FFFF00'),
        sirine,
      );
    }
  }

  static void _izpisiBalonZmagovalce(
    ex.Sheet sheet,
    Tekmovanje tekma,
    List<Tekmovalec> domaci,
    List<Tekmovalec> vsi,
    int startCol,
    int startRow,
    Map<int, double> sirine,
  ) {
    final maxBalon = tekma.konfiguracija.balonMaxTocke;
    final osnova = domaci.isNotEmpty ? List<Tekmovalec>.from(domaci) : List<Tekmovalec>.from(vsi);
    var vsiMax = osnova.where((t) => t.balon == maxBalon).toList();
    if (vsiMax.isEmpty) {
      vsiMax = osnova.take(3).toList();
    }
    vsiMax.sort((a, b) => primerjajTekmovalcaPoDisciplini(a, b, 'balon'));

    _nastaviCelico(sheet, startCol + 1, startRow, ex.TextCellValue('BALON (najhitrejši)'), _stilGlava(bgHex: '#C6E0B4'), sirine);
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: startCol + 1, rowIndex: startRow),
      ex.CellIndex.indexByColumnRow(columnIndex: startCol + 4, rowIndex: startRow),
    );
    _nastaviCelico(sheet, startCol, startRow + 1, ex.TextCellValue('Št.'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, startCol + 1, startRow + 1, ex.TextCellValue('IME'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, startCol + 2, startRow + 1, ex.TextCellValue('PRIIMEK'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, startCol + 3, startRow + 1, ex.TextCellValue('BALON'), _stilGlava(bgHex: '#FFFF00'), sirine);
    _nastaviCelico(sheet, startCol + 4, startRow + 1, ex.TextCellValue('čas - BALON'), _stilGlava(bgHex: '#E2EFDA'), sirine);

    for (int i = 0; i < vsiMax.length; i++) {
      final w = vsiMax[i];
      final r = startRow + 2 + i;
      _nastaviCelico(sheet, startCol, r, ex.IntCellValue(w.startnaSt), _stilCelica(bold: i == 0), sirine);
      _nastaviCelico(sheet, startCol + 1, r, ex.TextCellValue(w.ime), _stilCelica(bold: i == 0), sirine);
      _nastaviCelico(sheet, startCol + 2, r, ex.TextCellValue(w.priimek), _stilCelica(bold: i == 0), sirine);
      _nastaviCelico(sheet, startCol + 3, r, ex.IntCellValue(w.balon), _stilCelica(bold: true, bgHex: '#FFFF00'), sirine);
      _nastaviCelico(
        sheet,
        startCol + 4,
        r,
        ex.DoubleCellValue(w.casBalon),
        _stilCelica(bold: i == 0, numFormat: ex.NumFormat.standard_2),
        sirine,
      );
    }
  }

  //**************
  // 2. Zavihek REZULTATI POSAMEZNO (čista lestvica za takojšen tisk) *
  //**************
  static void _zgradiZavihekPosamezno(
    ex.Sheet sheet,
    Tekmovanje tekma,
    List<Tekmovalec> sortirani,
  ) {
    final sirine = <int, double>{};
    final d = tekma.datum;
    final naslov = '${tekma.konfiguracija.nazivTekmovanja.toUpperCase()} — REZULTATI POSAMEZNO (${d.day}.${d.month}.${d.year})';
    _nastaviCelico(sheet, 0, 0, ex.TextCellValue(naslov), _stilGlava(bgHex: '#C6E0B4', fontSize: 12), sirine);
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      ex.CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: 0),
    );

    const glave = [
      'Mesto',
      'Št. št.',
      'IME',
      'PRIIMEK',
      'EKIPA',
      'KATEGORIJA',
      'OBR.LET.',
      'KOMB.R',
      'PREC.R',
      'ZASEK',
      'KLEŠČ.',
      'BALON',
      'SKUPAJ',
      'čas - BALON',
      'SKUPNI ČAS',
      'IZJAVA',
    ];
    for (int c = 0; c < glave.length; c++) {
      _nastaviCelico(
        sheet,
        c,
        1,
        ex.TextCellValue(glave[c]),
        c == 12 ? _stilGlava(bgHex: '#FFFF00') : _stilGlava(bgHex: '#E2EFDA'),
        sirine,
      );
    }

    for (int i = 0; i < sortirani.length; i++) {
      final t = sortirani[i];
      final r = i + 2;
      final excelRow = r + 1;
      final bg = i < 3 ? '#E2EFDA' : null;
      _nastaviCelico(sheet, 0, r, ex.IntCellValue(i + 1), _stilCelica(bold: true, bgHex: bg), sirine);
      _nastaviCelico(sheet, 1, r, ex.IntCellValue(t.startnaSt), _stilCelica(bold: true, bgHex: bg), sirine);
      _nastaviCelico(sheet, 2, r, ex.TextCellValue(t.ime), _stilCelica(bgHex: bg, align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 3, r, ex.TextCellValue(t.priimek), _stilCelica(bgHex: bg, align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 4, r, ex.TextCellValue(t.ekipa), _stilCelica(bgHex: bg, align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 5, r, ex.TextCellValue(kategorijaNaziv(t.kategorija)), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 6, r, ex.IntCellValue(t.obrLetve), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 7, r, ex.IntCellValue(t.kombRez), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 8, r, ex.IntCellValue(t.precRez), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 9, r, ex.IntCellValue(t.zasek), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 10, r, ex.IntCellValue(t.klescenje), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 11, r, ex.IntCellValue(t.balon), _stilCelica(bgHex: bg), sirine);
      _nastaviCelico(sheet, 12, r, ex.FormulaCellValue('SUM(G$excelRow:L$excelRow)'), _stilCelica(bold: true, bgHex: '#FFFF00'), sirine);
      _nastaviCelico(sheet, 13, r, ex.DoubleCellValue(t.casBalon), _stilCelica(bgHex: bg, numFormat: ex.NumFormat.standard_2), sirine);
      _nastaviCelico(sheet, 14, r, ex.DoubleCellValue(t.skupajCas), _stilCelica(bgHex: bg, numFormat: ex.NumFormat.standard_2), sirine);
      _nastaviCelico(
        sheet,
        15,
        r,
        ex.TextCellValue(t.izjavaPodpisana ? 'DA' : 'NE'),
        _stilCelica(bold: true, bgHex: t.izjavaPodpisana ? '#E2EFDA' : '#FCE4D6'),
        sirine,
      );
    }

    _uveljaviSirine(sheet, sirine);
  }

  //**************
  // 3. Zavihek REZULTATI EKIPNO (levo posamezne ekipe z =SUM, desno I-K lestvica) *
  //**************
  static void _zgradiZavihekEkipno(
    ex.Sheet sheet,
    Tekmovanje tekma,
    List<_EkipaIzvoz> ekipe,
  ) {
    final sirine = <int, double>{};
    final konfig = tekma.konfiguracija;

    _nastaviCelico(sheet, 0, 0, ex.TextCellValue('REZULTATI EKIPNO'), _stilGlava(bgHex: '#C6E0B4', fontSize: 12), sirine);
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      ex.CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 0),
    );

    // Glava leve tabele ekip (A-F: stolpci 0-5)
    _nastaviCelico(sheet, 0, 1, ex.TextCellValue('štartna št.'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, 1, 1, ex.TextCellValue('IME'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, 2, 1, ex.TextCellValue('PRIIMEK'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, 3, 1, ex.TextCellValue('EKIPA'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, 4, 1, ex.TextCellValue('TOČKE'), _stilGlava(bgHex: '#E2EFDA'), sirine);
    _nastaviCelico(sheet, 5, 1, ex.TextCellValue('Mesto'), _stilGlava(bgHex: '#E2EFDA'), sirine);

    // Glava desne povzetne lestvice (I-K: stolpci 8-10)
    _nastaviCelico(sheet, 8, 1, ex.TextCellValue('Zap. Št'), _stilGlava(bgHex: '#C6E0B4'), sirine);
    _nastaviCelico(sheet, 9, 1, ex.TextCellValue('EKIPA'), _stilGlava(bgHex: '#C6E0B4'), sirine);
    _nastaviCelico(sheet, 10, 1, ex.TextCellValue('TOČKE'), _stilGlava(bgHex: '#FFFF00'), sirine);

    int r = 2;
    for (final ek in ekipe) {
      final firstExcelRow = r + 1;
      for (final m in ek.clani) {
        _nastaviCelico(sheet, 0, r, ex.IntCellValue(m.startnaSt), _stilCelica(), sirine);
        _nastaviCelico(sheet, 1, r, ex.TextCellValue(m.ime), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 2, r, ex.TextCellValue(m.priimek), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 3, r, ex.TextCellValue(ek.naziv), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
        _nastaviCelico(sheet, 4, r, ex.IntCellValue(m.skupajTocke), _stilCelica(), sirine);
        r++;
      }
      final lastExcelRow = r;
      _nastaviCelico(sheet, 3, r, ex.TextCellValue('SKUPAJ'), _stilCelica(bold: true, bgHex: '#F2F2F2'), sirine);
      _nastaviCelico(
        sheet,
        4,
        r,
        ex.FormulaCellValue('SUM(E$firstExcelRow:E$lastExcelRow)'),
        _stilCelica(bold: true, bgHex: '#FFFF00'),
        sirine,
      );
      _nastaviCelico(
        sheet,
        5,
        r,
        ek.jeGost && konfig.locenaGostujocaKonkurenca
            ? ex.TextCellValue('GOST')
            : ex.IntCellValue(ek.mestoDomaci),
        _stilCelica(bold: true, bgHex: ek.mestoDomaci == 1 ? '#E2EFDA' : '#F2F2F2'),
        sirine,
      );
      r += 2;
    }

    // Desna končna povzetna lestvica (I-K), razvrščena od 1. mesta navzdol
    final domaceEkipe = ekipe.where((e) => !(e.jeGost && konfig.locenaGostujocaKonkurenca)).toList();
    final zaDesno = domaceEkipe.isNotEmpty ? domaceEkipe : ekipe;
    for (int i = 0; i < zaDesno.length; i++) {
      final ek = zaDesno[i];
      final rr = i + 2;
      final bg = i < 3 ? '#E2EFDA' : null;
      _nastaviCelico(sheet, 8, rr, ex.IntCellValue(i + 1), _stilCelica(bold: true, bgHex: bg), sirine);
      _nastaviCelico(sheet, 9, rr, ex.TextCellValue(ek.naziv), _stilCelica(bold: i == 0, bgHex: bg, align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 10, rr, ex.IntCellValue(ek.skupajTocke), _stilCelica(bold: true, bgHex: '#FFFF00'), sirine);
    }

    _uveljaviSirine(sheet, sirine);
  }

  //**************
  // 4. Zavihek posamezne discipline (sortiran po točkah te discipline *
  // in sekundarnih pravilih razvrščanja, z aktivno formulo =SUM) *
  //**************
  // Pokliče se 6-krat za zavihke OBRAČANJE LETVE, KOMBINIRAN REZ, PRECIZNI REZ,
  // ZASEK, KLEŠČENJE in BALON. Aktivni stolpec discipline (highlightCol 4..9)
  // je rumeno poudarjen, stolpec SKUPAJ (10) pa vsebuje formulo =SUM(E<r>:J<r>).
  static void _zgradiZavihekDiscipline(
    ex.Sheet sheet,
    Tekmovanje tekma,
    String naslovZavihka,
    String discId,
    int highlightCol,
  ) {
    final sirine = <int, double>{};
    final sortirani = List<Tekmovalec>.from(tekma.tekmovalci)
      ..sort((a, b) => primerjajTekmovalcaPoDisciplini(a, b, discId));

    _nastaviCelico(sheet, 0, 0, ex.TextCellValue(naslovZavihka), _stilGlava(bgHex: '#C6E0B4', fontSize: 12), sirine);
    sheet.merge(
      ex.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      ex.CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: 0),
    );

    final glave = [
      'Mesto',
      'Št. št.',
      'IME',
      'PRIIMEK',
      'OBR.LET.',
      'KOMB.R',
      'PREC.R',
      'ZASEK',
      'KLEŠČ.',
      'BALON',
      'SKUPAJ',
      discId == 'balon' ? 'čas - BALON' : 'Čas discipline (s)',
    ];

    for (int c = 0; c < glave.length; c++) {
      final isH = c == highlightCol;
      _nastaviCelico(
        sheet,
        c,
        1,
        ex.TextCellValue(glave[c]),
        isH ? _stilGlava(bgHex: '#FFFF00') : _stilGlava(bgHex: '#E2EFDA'),
        sirine,
      );
    }

    for (int i = 0; i < sortirani.length; i++) {
      final t = sortirani[i];
      final r = i + 2;
      final excelRow = r + 1;
      final bg = i < 3 ? '#E2EFDA' : null;
      _nastaviCelico(sheet, 0, r, ex.IntCellValue(i + 1), _stilCelica(bold: true, bgHex: bg), sirine);
      _nastaviCelico(sheet, 1, r, ex.IntCellValue(t.startnaSt), _stilCelica(bold: true, bgHex: bg), sirine);
      _nastaviCelico(sheet, 2, r, ex.TextCellValue(t.ime), _stilCelica(bgHex: bg, align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 3, r, ex.TextCellValue(t.priimek), _stilCelica(bgHex: bg, align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 4, r, ex.IntCellValue(t.obrLetve), _stilCelica(bold: highlightCol == 4, bgHex: highlightCol == 4 ? '#FFFF00' : bg), sirine);
      _nastaviCelico(sheet, 5, r, ex.IntCellValue(t.kombRez), _stilCelica(bold: highlightCol == 5, bgHex: highlightCol == 5 ? '#FFFF00' : bg), sirine);
      _nastaviCelico(sheet, 6, r, ex.IntCellValue(t.precRez), _stilCelica(bold: highlightCol == 6, bgHex: highlightCol == 6 ? '#FFFF00' : bg), sirine);
      _nastaviCelico(sheet, 7, r, ex.IntCellValue(t.zasek), _stilCelica(bold: highlightCol == 7, bgHex: highlightCol == 7 ? '#FFFF00' : bg), sirine);
      _nastaviCelico(sheet, 8, r, ex.IntCellValue(t.klescenje), _stilCelica(bold: highlightCol == 8, bgHex: highlightCol == 8 ? '#FFFF00' : bg), sirine);
      _nastaviCelico(sheet, 9, r, ex.IntCellValue(t.balon), _stilCelica(bold: highlightCol == 9, bgHex: highlightCol == 9 ? '#FFFF00' : bg), sirine);
      _nastaviCelico(
        sheet,
        10,
        r,
        ex.FormulaCellValue('SUM(${_colLetter(4)}$excelRow:${_colLetter(9)}$excelRow)'),
        _stilCelica(bold: true, bgHex: '#F2F2F2'),
        sirine,
      );
      _nastaviCelico(
        sheet,
        11,
        r,
        ex.DoubleCellValue(t.casZaDisciplino(discId)),
        _stilCelica(bgHex: bg, numFormat: ex.NumFormat.standard_2),
        sirine,
      );
    }

    _uveljaviSirine(sheet, sirine);
  }

  //**************
  // 5. Opcijski revialni zavihek OCENA TEŽE HLODA *
  //**************
  // Ustvari se le, če je konfig.vklopiOcenoTezeHloda == true. V celici F1 zapiše
  // dejansko izmerjeno težo hloda (kg), udeležence razvrsti po najmanjšem
  // absolutnem odstopanju in v stolpec G zapiše aktivno formulo =ABS(F<r>-$F$1).
  static void _zgradiZavihekOcenaTeze(ex.Sheet sheet, Tekmovanje tekma) {
    final sirine = <int, double>{};
    final dejanska = tekma.konfiguracija.dejanskaTezaHlodaKg;

    _nastaviCelico(
      sheet,
      0,
      0,
      ex.TextCellValue('OCENA TEŽE HLODA (REVIALNA DISCIPLINA)'),
      _stilGlava(bgHex: '#C6E0B4', fontSize: 12),
      sirine,
    );
    _nastaviCelico(
      sheet,
      4,
      0,
      ex.TextCellValue('Dejanska teža (kg):'),
      _stilGlava(bgHex: '#E2EFDA'),
      sirine,
    );
    _nastaviCelico(
      sheet,
      5,
      0,
      ex.DoubleCellValue(dejanska),
      _stilCelica(bold: true, bgHex: '#FFFF00', numFormat: ex.NumFormat.standard_2),
      sirine,
    );

    const glave = ['Mesto', 'Št. št.', 'IME', 'PRIIMEK', 'EKIPA', 'Ocena (kg)', 'Odstopanje (kg)'];
    for (int c = 0; c < glave.length; c++) {
      _nastaviCelico(sheet, c, 1, ex.TextCellValue(glave[c]), _stilGlava(bgHex: '#E2EFDA'), sirine);
    }

    final udelezenci = tekma.tekmovalci.where((t) => t.ocenaTezeHlodaKg != null).toList()
      ..sort((a, b) => primerjajOcenoTezeHloda(a, b, dejanska));

    for (int i = 0; i < udelezenci.length; i++) {
      final t = udelezenci[i];
      final r = i + 2;
      final excelRow = r + 1;
      _nastaviCelico(sheet, 0, r, ex.IntCellValue(i + 1), _stilCelica(bold: true), sirine);
      _nastaviCelico(sheet, 1, r, ex.IntCellValue(t.startnaSt), _stilCelica(), sirine);
      _nastaviCelico(sheet, 2, r, ex.TextCellValue(t.ime), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 3, r, ex.TextCellValue(t.priimek), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 4, r, ex.TextCellValue(t.ekipa), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(
        sheet,
        5,
        r,
        ex.DoubleCellValue(t.ocenaTezeHlodaKg!),
        _stilCelica(numFormat: ex.NumFormat.standard_2),
        sirine,
      );
      _nastaviCelico(
        sheet,
        6,
        r,
        ex.FormulaCellValue('ABS(F$excelRow-\$F\$1)'),
        _stilCelica(bold: true, bgHex: '#FFFF00', numFormat: ex.NumFormat.standard_2),
        sirine,
      );
    }

    _uveljaviSirine(sheet, sirine);
  }

  //**************
  // 6. Pogojni zavihek PRVA POMOČ (iz spletne forme /prva-pomoc) *
  //**************
  static void _zgradiZavihekPrvaPomoc(ex.Sheet sheet, Tekmovanje tekma) {
    final sirine = <int, double>{};
    _nastaviCelico(
      sheet,
      0,
      0,
      ex.TextCellValue('EVIDENCA POSTAJE PRVA POMOČ (/prva-pomoc)'),
      _stilGlava(bgHex: '#C6E0B4', fontSize: 12),
      sirine,
    );

    const glave = [
      'Št. št.',
      'TEKMOVALEC',
      'Osebna 1. pomoč',
      'Postaja opravljena',
      'Točke',
      'Ocenjevalec',
      'Enota',
      'Opomba',
      'Čas vpisa',
    ];
    for (int c = 0; c < glave.length; c++) {
      _nastaviCelico(sheet, c, 1, ex.TextCellValue(glave[c]), _stilGlava(bgHex: '#E2EFDA'), sirine);
    }

    final sorted = List<PrvaPomocZapisnik>.from(tekma.prvaPomocZapisniki)
      ..sort((a, b) => a.startnaSt.compareTo(b.startnaSt));

    for (int i = 0; i < sorted.length; i++) {
      final p = sorted[i];
      final r = i + 2;
      _nastaviCelico(sheet, 0, r, ex.IntCellValue(p.startnaSt), _stilCelica(bold: true), sirine);
      _nastaviCelico(sheet, 1, r, ex.TextCellValue(p.tekmovalecIme), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 2, r, ex.TextCellValue(p.imaOsebnoPrvoPomoc ? 'DA' : 'NE'), _stilCelica(), sirine);
      _nastaviCelico(sheet, 3, r, ex.TextCellValue(p.opravil ? 'OPRAVIL' : 'NI OPRAVIL'), _stilCelica(bold: true), sirine);
      _nastaviCelico(sheet, 4, r, ex.IntCellValue(p.tocke), _stilCelica(), sirine);
      _nastaviCelico(sheet, 5, r, ex.TextCellValue(p.ocenjevalecIme), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 6, r, ex.TextCellValue(p.ocenjevalecEnota), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 7, r, ex.TextCellValue(p.opomba), _stilCelica(align: ex.HorizontalAlign.Left), sirine);
      _nastaviCelico(sheet, 8, r, ex.TextCellValue(p.casVpisa.toLocal().toString().substring(0, 19)), _stilCelica(), sirine);
    }

    _uveljaviSirine(sheet, sirine);
  }
}
