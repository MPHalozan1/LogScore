// ============================================================================
// FILE: zgs_sodnik/lib/backend/pdf_izvoz_backend.dart
// ROLE: Offline PDF report generator for ZGS-Sodnik, producing official A4
//       single-discipline score sheets (Zapisnik I–VI) and combined multi-page
//       competitor dossiers (Zbirni karton tekmovalca + signed Zapisniki) with
//       embedded PNG signatures and full Slovenian diacritic support.
// LAYER & APP: ZGS-Sodnik, Backend
// INBOUND CONNECTIONS:
//   - frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon): calls
//       generirajPdfZapisnikDiscipline(), generirajSkupniPdfKartonTekmovalca(),
//       and shraniPdfNaTelefon().
// OUTBOUND CONNECTIONS:
//   - backend/models.dart: MeritveniZapisnik, KonfiguracijaPravil,
//     TekmovalecModel, SodnikProfil, DisciplinaInfo, MeritevPostavka,
//     VarnostneKazniModel.vPostavkeZapisnika().
//   - Flutter rootBundle assets:
//       'assets/fonts/roboto-regular.ttf'
//       'assets/fonts/roboto-bold.ttf'
//       'assets/fonts/roboto-italic.ttf'
//   - path_provider: getExternalStorageDirectory() (Android) /
//     getApplicationDocumentsDirectory() (fallback & non-Android).
//   - package:pdf (pw.Document, pw.MultiPage, pw.MemoryImage, pw.ThemeData).
// CROSS-APP LINKS:
//   - Mobile counterpart of SK-Evidenca's desktop PDF exporter
//     (SK-Evidenca/lib/backend/pdf_exporter.dart), rendering matching official
//     ZGS/IALC 2022 Zapisnik I–VI structure from MeritveniZapisnik data.
// ============================================================================

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';
import 'signature_vector.dart';

// Stateless PDF generation utility with in-memory font theme caching.
// Bundled Roboto TTF assets guarantee 100% offline operation in forest venues
// with full Unicode support for Slovenian characters (č, š, ž, Č, Š, Ž).
class PdfIzvozBackend {
  static pw.ThemeData? _cachedTheme;

  // Loads and caches bundled Roboto TTF fonts (regular, bold, italic) from
  // assets/fonts/ via rootBundle so PDF generation never requires network access.
  static Future<pw.ThemeData> _naloziPdfTemo() async {
    if (_cachedTheme != null) return _cachedTheme!;

    final regData = await rootBundle.load('assets/fonts/roboto-regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/roboto-bold.ttf');
    final italicData = await rootBundle.load('assets/fonts/roboto-italic.ttf');

    final tema = pw.ThemeData.withFont(
      base: pw.Font.ttf(regData),
      bold: pw.Font.ttf(boldData),
      italic: pw.Font.ttf(italicData),
    );
    _cachedTheme = tema;
    return tema;
  }

  // Safely decodes a base64-encoded PNG signature (podpisSodnikaBase64 or
  // podpisTekmovalcaBase64 captured in PodpisZakljucekDialog) into a PDF
  // MemoryImage. Returns null on empty or malformed base64 strings.
  static pw.MemoryImage? _slikaIzBase64(String? base64Str) {
    if (base64Str == null || base64Str.trim().isEmpty) return null;
    try {
      final bytes = base64Decode(base64Str.trim());
      if (bytes.isEmpty) return null;
      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  // Izriše vektorski JSON podpis preko pw.CustomPaint ali PNG Base64 sliko.
  static pw.Widget? _zgradiPodpisPdf(String? raw, {double width = 175, double height = 42}) {
    final vec = SignatureVectorCodec.decode(raw);
    if (vec != null) {
      return pw.CustomPaint(
        size: PdfPoint(width, height),
        painter: (canvas, size) {
          final sx = size.x / vec.width;
          final sy = size.y / vec.height;
          final scale = sx < sy ? sx : sy;
          final dx = (size.x - vec.width * scale) / 2;
          final dy = (size.y - vec.height * scale) / 2;
          canvas
            ..setStrokeColor(PdfColors.black)
            ..setLineWidth(1.5)
            ..setLineCap(PdfLineCap.round)
            ..setLineJoin(PdfLineJoin.round);
          for (final stroke in vec.strokes) {
            if (stroke.isEmpty) continue;
            final x0 = dx + stroke.first.dx * scale;
            final y0 = size.y - (dy + stroke.first.dy * scale);
            canvas.moveTo(x0, y0);
            if (stroke.length == 1) {
              canvas.lineTo(x0 + 0.8, y0);
            } else {
              for (int i = 1; i < stroke.length; i++) {
                canvas.lineTo(
                  dx + stroke[i].dx * scale,
                  size.y - (dy + stroke[i].dy * scale),
                );
              }
            }
            canvas.strokePath();
          }
        },
      );
    }
    final img = _slikaIzBase64(raw);
    if (img != null) {
      return pw.Image(img, height: height, fit: pw.BoxFit.contain);
    }
    return null;
  }

  // Oblikuje ISO časovni žig v berljiv slovenski datum in uro
  static String _formatirajCasovniZig(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal() ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}.${two(dt.month)}.${dt.year}  ${two(dt.hour)}:${two(dt.minute)}';
  }

  // Generates an official A4 PDF score sheet (Zapisnik I–VI) for a single
  // MeritveniZapisnik and KonfiguracijaPravil, embedding both competitor and
  // judge PNG signatures (or the competitor's protest notice if pritozba == true).
  // Called by PdfPorocilaZaslon._ustvariPdfBajti().
  static Future<Uint8List> generirajPdfZapisnikDiscipline(
    MeritveniZapisnik z,
    KonfiguracijaPravil konf,
  ) async {
    final tema = await _naloziPdfTemo();
    final pdf = pw.Document(theme: tema);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => _zgradiVsebinoZapisnika(z, konf),
      ),
    );

    return pdf.save();
  }

  // Generates a multi-page combined competitor PDF dossier:
  // - Page 1: Zbirni karton tekmovalca (summary table across all 6 disciplines
  //   I–VI with time, Sk+, Sk-, total points, status/protest/Obr.letve loss,
  //   grand total, and judge metadata).
  // - Subsequent pages: full detailed signed Zapisnik I–VI for each sheet in
  //   zapisnikiTekmovalca via _zgradiVsebinoZapisnika().
  // Called by PdfPorocilaZaslon._ustvariPdfBajti().
  static Future<Uint8List> generirajSkupniPdfKartonTekmovalca({
    required TekmovalecModel tekmovalec,
    required List<MeritveniZapisnik> zapisnikiTekmovalca,
    required KonfiguracijaPravil konf,
    required SodnikProfil sodnik,
  }) async {
    final tema = await _naloziPdfTemo();
    final pdf = pw.Document(theme: tema);

    // 1. stran: Zbirni karton tekmovalca za vseh 6 disciplin
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => <pw.Widget>[
          _zgradiGlavoDokumenta(
            naslov: 'ZBIRNI KARTON TEKMOVALCA',
            konf: konf,
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey800, width: 1),
            ),
            padding: const pw.EdgeInsets.all(10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Text(
                      'Tekmovalec: ${tekmovalec.ime} ${tekmovalec.priimek}',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Ekipa / Društvo: ${tekmovalec.ekipa.isEmpty ? '-' : tekmovalec.ekipa}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: <pw.Widget>[
                    pw.Text(
                      'Štartna št.: #${tekmovalec.startnaSt}',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Žaga: ${tekmovalec.steviloMatic} ${tekmovalec.steviloMatic == 1 ? 'matica' : 'matici'} | Skupina ${tekmovalec.skupinaZage == 1 ? 'I (≤55 cm³)' : 'II (≥56 cm³)'}',
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey700, width: 0.7),
            columnWidths: const <int, pw.TableColumnWidth>{
              0: pw.FixedColumnWidth(34),
              1: pw.FlexColumnWidth(3.2),
              2: pw.FlexColumnWidth(1.3),
              3: pw.FlexColumnWidth(1.0),
              4: pw.FlexColumnWidth(1.0),
              5: pw.FlexColumnWidth(1.2),
              6: pw.FlexColumnWidth(1.5),
            },
            children: <pw.TableRow>[
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: <pw.Widget>[
                  _celica('Št.', bold: true, align: pw.TextAlign.center),
                  _celica('Disciplina', bold: true),
                  _celica('Čas (s)', bold: true, align: pw.TextAlign.right),
                  _celica('Sk+', bold: true, align: pw.TextAlign.right),
                  _celica('Sk-', bold: true, align: pw.TextAlign.right),
                  _celica('Skupaj t.', bold: true, align: pw.TextAlign.right),
                  _celica('Status', bold: true, align: pw.TextAlign.center),
                ],
              ),
              ...DisciplinaInfo.vseDiscipline.map((disc) {
                MeritveniZapisnik? najden;
                for (final zap in zapisnikiTekmovalca) {
                  if (zap.disciplinaId == disc.id) {
                    najden = zap;
                    break;
                  }
                }
                final int tocke = tekmovalec.getTockeZaDisciplino(disc.kljucTocke);
                final double cas = tekmovalec.getCasZaDisciplino(disc.kljucCas);
                final bool imaVnos = najden != null || tocke > 0 || cas > 0.0;

                String status = 'Brez vnosa';
                if (disc.id == 'obr_letve' && tekmovalec.izgubaObracanjaLetve) {
                  status = 'Izguba (0 t)';
                } else if (najden != null && najden.pritozba) {
                  status = 'PRITOŽBA';
                } else if (imaVnos) {
                  status = 'Opravljeno';
                }

                return pw.TableRow(
                  children: <pw.Widget>[
                    _celica(
                      disc.rimskaStevilka,
                      bold: true,
                      align: pw.TextAlign.center,
                    ),
                    _celica(disc.naziv),
                    _celica(
                      cas > 0 ? cas.toStringAsFixed(2) : '-',
                      align: pw.TextAlign.right,
                    ),
                    _celica(
                      najden != null ? '${najden.skPlus}' : '-',
                      align: pw.TextAlign.right,
                    ),
                    _celica(
                      najden != null ? '${najden.skMinus}' : '-',
                      align: pw.TextAlign.right,
                    ),
                    _celica(
                      imaVnos ? '$tocke' : '-',
                      bold: true,
                      align: pw.TextAlign.right,
                    ),
                    _celica(status, align: pw.TextAlign.center),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            decoration: pw.BoxDecoration(
              color: PdfColors.green50,
              border: pw.Border.all(color: PdfColors.green800, width: 1.2),
            ),
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Text(
                  'SKUPNI SEŠTEVEK VSEH DISCIPLIN',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  '${tekmovalec.skupajTockVsehDisciplin} točk  (${tekmovalec.skupajCasVsehDisciplin.toStringAsFixed(2)} s)',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.green900,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Izpis pripravil sodnik: ${sodnik.polnoIme} (${sodnik.enota}, ${sodnik.vloga})',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.Text(
            'Datum in ura izpisa: ${_formatirajCasovniZig(DateTime.now().toIso8601String())}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    // Nadaljnje strani: podrobni podpisani zapisniki vseh opravljenih disciplin
    for (final zap in zapisnikiTekmovalca) {
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (context) => _zgradiVsebinoZapisnika(zap, konf),
        ),
      );
    }

    return pdf.save();
  }

  // Builds the shared document header banner showing ZGS • LOGSCORE,
  // competition title, document subtitle, and rule profile (Državno vs Lokalno).
  static pw.Widget _zgradiGlavoDokumenta({
    required String naslov,
    required KonfiguracijaPravil konf,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text(
              'ZAVOD ZA GOZDOVE SLOVENIJE • LOGSCORE',
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.green800,
              ),
            ),
            pw.Text(
              konf.nazivTekmovanja,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: <pw.Widget>[
            pw.Text(
              naslov,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey800,
              ),
            ),
            pw.Text(
              konf.opisProfila,
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
            ),
          ],
        ),
      ],
    );
  }

  // Builds the full widget list for one official Zapisnik I–VI page:
  // 1) Header banner + competitor identification box (name, team, start #)
  // 2) Personal first-aid gate banner (osebnaPrvaPomoc) + saw class/nuts info
  // 3) Optional 2-stopwatch arithmetic mean note (cas1, cas2 -> koncniCas)
  // 4) Main measurement table (postavkeMeritev) + Preglednica 1 safety rows
  //    from VarnostneKazniModel.vPostavkeZapisnika(jePrvaDisciplina: z.disciplinaId == 'obr_letve')
  // 5) Sk+, Sk-, Skupaj točk summary + red alert box for 0-pt / Disc. I loss
  // 6) Signature footer with competitor PNG (or PRITOŽBA box), timestamp, and judge PNG.
  static List<pw.Widget> _zgradiVsebinoZapisnika(
    MeritveniZapisnik z,
    KonfiguracijaPravil konf,
  ) {
    final bool jePrva = z.disciplinaId == 'obr_letve';
    final varnostnePostavke =
        z.varnostneKazni.vPostavkeZapisnika(jePrvaDisciplina: jePrva);
    final slikaSodnika = _zgradiPodpisPdf(z.podpisSodnikaBase64, width: 175, height: 42);
    final slikaTekmovalca = _zgradiPodpisPdf(z.podpisTekmovalcaBase64, width: 175, height: 42);

    return <pw.Widget>[
      _zgradiGlavoDokumenta(
        naslov: '${z.zapisnikOznaka}: ${z.disciplinaNaziv}',
        konf: konf,
      ),
      pw.SizedBox(height: 8),

      // Glavni okvir z identifikacijo tekmovalca (po vzoru str. 40–45 Pravilnika)
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.black, width: 0.9),
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FlexColumnWidth(1.15),
          1: pw.FlexColumnWidth(1.0),
        },
        children: <pw.TableRow>[
          pw.TableRow(
            children: <pw.Widget>[
              pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Text(
                      z.zapisnikOznaka,
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                    pw.Text(
                      z.disciplinaNaziv,
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      'Ime in priimek tekmovalca: ${z.polnoImeTekmovalca}',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: <pw.Widget>[
                  pw.Container(
                    padding: const pw.EdgeInsets.all(6),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        bottom: pw.BorderSide(color: PdfColors.black, width: 0.7),
                      ),
                    ),
                    child: pw.Text(
                      'Ekipa: ${z.ekipa.isEmpty ? '-' : z.ekipa}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text(
                      'Štartna št. tekmovalca: #${z.startnaSt}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      pw.SizedBox(height: 6),

      // Vrstica prve pomoči in tehničnih podatkov žage
      pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.black, width: 0.8),
          color: z.osebnaPrvaPomoc ? PdfColors.grey100 : PdfColors.red50,
        ),
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(
              z.osebnaPrvaPomoc
                  ? 'Osebna prva pomoč: DA (štart dovoljen)'
                  : 'Osebna prva pomoč: NE — ŠTART NI DOVOLJEN',
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: z.osebnaPrvaPomoc ? PdfColors.black : PdfColors.red900,
              ),
            ),
            pw.Text(
              z.skupinaZageAliMaticOpis,
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),

      // Opomba o uporabljeni aritmetični sredini dveh štoparic
      if (z.uporabljenaSredina && z.cas2 != null) ...<pw.Widget>[
        pw.SizedBox(height: 4),
        pw.Text(
          'Merjenje z 2 štoparicama (Pravilnik): 1. štoparica = ${z.cas1.toStringAsFixed(2)} s, 2. štoparica = ${z.cas2!.toStringAsFixed(2)} s -> Sredina = ${z.koncniCas.toStringAsFixed(2)} s',
          style: pw.TextStyle(
            fontSize: 8.5,
            fontStyle: pw.FontStyle.italic,
            color: PdfColors.grey800,
          ),
        ),
      ],
      pw.SizedBox(height: 6),

      // Glavna tabela meritev in kazenskih točk Preglednice 1
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.black, width: 0.65),
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FixedColumnWidth(26),
          1: pw.FlexColumnWidth(3.3),
          2: pw.FlexColumnWidth(1.2),
          3: pw.FlexColumnWidth(1.35),
          4: pw.FixedColumnWidth(38),
          5: pw.FixedColumnWidth(38),
          6: pw.FlexColumnWidth(1.1),
        },
        children: <pw.TableRow>[
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey300),
            children: <pw.Widget>[
              _celica('Št.', bold: true, align: pw.TextAlign.center),
              _celica('Točkovanje', bold: true),
              _celica('Enota', bold: true, align: pw.TextAlign.center),
              _celica('Rezultat', bold: true, align: pw.TextAlign.center),
              _celica('+', bold: true, align: pw.TextAlign.center),
              _celica('-', bold: true, align: pw.TextAlign.center),
              _celica('Op.', bold: true, align: pw.TextAlign.center),
            ],
          ),
          ...z.postavkeMeritev.map(_vrsticaPostavke),
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: <pw.Widget>[
              _celica('', bold: true),
              _celica('Kazenske točke (Pravilnik, Preglednica 1)', bold: true),
              _celica('', bold: true),
              _celica('', bold: true),
              _celica('', bold: true),
              _celica('', bold: true),
              _celica('', bold: true),
            ],
          ),
          ...varnostnePostavke.map(_vrsticaPostavke),
        ],
      ),

      // Seštevek Sk+, Sk- in Skupaj točk
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.black, width: 0.8),
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FlexColumnWidth(5.85),
          1: pw.FixedColumnWidth(52),
          2: pw.FixedColumnWidth(52),
        },
        children: <pw.TableRow>[
          pw.TableRow(
            children: <pw.Widget>[
              _celica(
                'Skupaj + / - točke',
                bold: true,
                align: pw.TextAlign.right,
              ),
              _celica(
                'Sk+ ${z.skPlus}',
                bold: true,
                align: pw.TextAlign.center,
              ),
              _celica(
                'Sk- ${z.skMinus}',
                bold: true,
                align: pw.TextAlign.center,
              ),
            ],
          ),
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey100),
            children: <pw.Widget>[
              _celica(
                'Skupaj točk',
                bold: true,
                fontSize: 10.5,
                align: pw.TextAlign.right,
              ),
              _celica(
                '${z.skupajTock}',
                bold: true,
                fontSize: 12,
                align: pw.TextAlign.center,
              ),
              _celica(
                z.nicTockZaNalogo ? '0 t' : '',
                bold: true,
                align: pw.TextAlign.center,
              ),
            ],
          ),
        ],
      ),

      if (z.razlogNicTock.isNotEmpty || z.izgubaObracanjaLetve) ...<pw.Widget>[
        pw.SizedBox(height: 5),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(
            color: PdfColors.red50,
            border: pw.Border.all(color: PdfColors.red700, width: 0.8),
          ),
          child: pw.Text(
            [
              if (z.razlogNicTock.isNotEmpty) z.razlogNicTock,
              if (z.izgubaObracanjaLetve)
                'POSEBNA KAZEN: Izguba vseh točk v I. disciplini (Menjava verige in obračanje letve)!',
            ].join(' • '),
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.red900,
            ),
          ),
        ),
      ],

      pw.SizedBox(height: 8),

      // Noga z digitalnima podpisoma tekmovalca in sodnika ter časom zaključka
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.black, width: 0.8),
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FlexColumnWidth(1.2),
          1: pw.FlexColumnWidth(0.9),
          2: pw.FlexColumnWidth(1.2),
        },
        children: <pw.TableRow>[
          pw.TableRow(
            children: <pw.Widget>[
              pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: <pw.Widget>[
                    pw.Container(
                      height: 44,
                      alignment: pw.Alignment.center,
                      child: z.pritozba
                          ? pw.Container(
                              padding: const pw.EdgeInsets.all(4),
                              decoration: pw.BoxDecoration(
                                color: PdfColors.red50,
                                border: pw.Border.all(color: PdfColors.red800),
                              ),
                              child: pw.Text(
                                'NE PODPIŠE — PRITOŽBA\n${z.razlogPritozbe}',
                                textAlign: pw.TextAlign.center,
                                style: pw.TextStyle(
                                  fontSize: 7.5,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.red900,
                                ),
                              ),
                            )
                          : (slikaTekmovalca ??
                              pw.Text(
                                '(brez podpisa)',
                                style: const pw.TextStyle(
                                  fontSize: 8,
                                  color: PdfColors.grey600,
                                ),
                              )),
                    ),
                    pw.Divider(height: 4, thickness: 0.6),
                    pw.Text(
                      'Podpis tekmovalca',
                      style: const pw.TextStyle(fontSize: 8),
                    ),
                  ],
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: <pw.Widget>[
                    pw.SizedBox(height: 16),
                    pw.Text(
                      _formatirajCasovniZig(z.casovniZigIso),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 14),
                    pw.Divider(height: 4, thickness: 0.6),
                    pw.Text(
                      'Čas (datum, ura)',
                      style: const pw.TextStyle(fontSize: 8),
                    ),
                  ],
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: <pw.Widget>[
                    pw.Container(
                      height: 44,
                      alignment: pw.Alignment.center,
                      child: slikaSodnika ??
                          pw.Text(
                            '(brez podpisa)',
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey600,
                            ),
                          ),
                    ),
                    pw.Divider(height: 4, thickness: 0.6),
                    pw.Text(
                      'Podpis sodnika: ${z.polnoImeSodnika}',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      '${z.sodnikEnota} • ${z.sodnikVloga}',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(
                        fontSize: 7.2,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ];
  }

  // Renders a single MeritevPostavka row in the Zapisnik measurement/penalty table.
  static pw.TableRow _vrsticaPostavke(MeritevPostavka p) {
    final plusTekst = p.tockePlus != null ? '${p.tockePlus}' : 'X';
    final minusTekst = p.tockeMinus != null
        ? (p.tockeMinus == 0 ? '0' : '-${p.tockeMinus}')
        : 'X';
    return pw.TableRow(
      children: <pw.Widget>[
        _celica(p.zaporednaSt, align: pw.TextAlign.center),
        _celica(p.naziv),
        _celica(p.enota, align: pw.TextAlign.center),
        _celica(p.rezultatOpis, align: pw.TextAlign.center),
        _celica(
          plusTekst,
          bold: p.tockePlus != null && p.tockePlus! > 0,
          align: pw.TextAlign.center,
        ),
        _celica(
          minusTekst,
          bold: p.tockeMinus != null && p.tockeMinus! > 0,
          align: pw.TextAlign.center,
        ),
        _celica(p.opomba, fontSize: 7.5),
      ],
    );
  }

  // Helper for padded table cells with consistent font sizing and alignment.
  static pw.Widget _celica(
    String tekst, {
    bool bold = false,
    double fontSize = 8.2,
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        tekst,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  // Saves generated PDF bytes to local device storage and returns the file path
  // (called by PdfPorocilaZaslon._shraniPdf).
  // SIDE EFFECTS:
  // - On Android, tries getExternalStorageDirectory() first for user-accessible
  //   app external files; falls back to getApplicationDocumentsDirectory() on
  //   other platforms or error.
  // - Sanitizes imeDatoteke (non-[a-zA-Z0-9._-] replaced with '_') and flushes
  //   bytes to disk.
  static Future<String> shraniPdfNaTelefon(
    Uint8List bytes,
    String imeDatoteke,
  ) async {
    Directory? ciljnaMapa;
    try {
      if (Platform.isAndroid) {
        ciljnaMapa = await getExternalStorageDirectory();
      }
    } catch (_) {}
    ciljnaMapa ??= await getApplicationDocumentsDirectory();

    final varnoIme = imeDatoteke.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final datoteka = File('${ciljnaMapa.path}/$varnoIme');
    await datoteka.writeAsBytes(bytes, flush: true);
    return datoteka.path;
  }
}
