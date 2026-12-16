// ============================================================================
// FILE: lib/backend/pdf_exporter.dart
// ROLE: Izvoznik uradnih PDF dokumentov za tekmovalce in sodniške zapisnike:
//       (1) izvoziOsebniKartonPDF — osebni rezultatski karton tekmovalca z
//       opremo, ekipnim rezultatom in podpisom izjave o odgovornosti;
//       (2) izvoziUradniZapisnikPDF — uradni sodniški zapisnik posamezne
//       discipline (ali vseh disciplin) z meritvami, kaznimi in obema podpisoma.
// LAYER & APP: SK-Evidenca, Backend (Reporting / PDF Export)
// INBOUND CONNECTIONS:
//   - lib/backend.dart (re-export PdfExporter)
//   - lib/backend/tekmovanje_provider.dart
//     (izvoziPDFZaTekmovalca -> izvoziOsebniKartonPDF;
//      izvoziZapisnikPDF -> izvoziUradniZapisnikPDF)
//   - Posredno prek TekmovanjeProvider: lib/frontend/screens/vnos_tab.dart
//     (ZavihekVnos) in lib/frontend/dialogs/zapisnik_detail_dialog.dart
//     (ZapisnikDetailDialog)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovalec, Tekmovanje, ZapisnikDiscipline)
//   - lib/backend/pravilnik_presets.dart (kategorijaNaziv, kDisciplineNazivi,
//     normalizirajDisciplinaId)
//   - package:pdf/pdf.dart & package:pdf/widgets.dart (PdfDocument, Page,
//     TableHelper, pw.Font.ttf, pw.MemoryImage)
//   - dart:io (branje sistemskih TTF pisav in zapis v mapo Prenosi/Downloads)
//   - dart:convert (base64Decode za digitalne PNG podpise)
// CROSS-APP LINKS: Izpisuje ZapisnikDiscipline podatke (meritve, kazenskeTocke,
//   stoparica1/2, izgubaObracanjaLetve, podpisTekmovalcaBase64, podpisSodnikaBase64),
//   ki jih je prek POST /api/rezultat poslala aplikacija ZGS-Sodnik
//   (PovezavaProvider.shraniInPosljiZapisnik).
// ============================================================================
//**************
// lib/backend/pdf_exporter.dart *
// Izvoz uradnega osebnega kartona tekmovalca in uradnih sodniških *
// zapisnikov posameznih disciplin v PDF (s podporo šumnikom in podpisom) *
//**************

import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'models.dart';
import 'pravilnik_presets.dart';
import 'signature_vector_codec.dart';

// Izvoznik PDF dokumentov v mapo Prenosi (Downloads).
class PdfExporter {
  // Poskuša naložiti sistemsko Unicode TrueType pisavo za pravilen izpis
  // slovenskih šumnikov (č, š, ž, ć, đ):
  // - Windows: Segoe UI (segoeui.ttf/segoeuib.ttf) ali Arial (arial.ttf/arialbd.ttf)
  // - Linux: DejaVuSans (DejaVuSans.ttf/DejaVuSans-Bold.ttf) ali LiberationSans
  // Vrne trojico (redna, krepka, imaUnicode). Če nobena TTF ni najdena,
  // _varnoBesedilo() samodejno pretvori šumnike v ASCII, da vgrajena PDF
  // pisava Helvetica ne sproži izjeme ali izpusti znakov.
  static Future<(pw.Font?, pw.Font?, bool)> _naloziPisave() async {
    final rednePoti = [
      'C:\\Windows\\Fonts\\segoeui.ttf',
      'C:\\Windows\\Fonts\\arial.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    ];
    final krepkePoti = [
      'C:\\Windows\\Fonts\\segoeuib.ttf',
      'C:\\Windows\\Fonts\\arialbd.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
      '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',
    ];

    pw.Font? redna;
    pw.Font? krepka;

    for (final pot in rednePoti) {
      final f = File(pot);
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        redna = pw.Font.ttf(ByteData.sublistView(bytes));
        break;
      }
    }
    for (final pot in krepkePoti) {
      final f = File(pot);
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        krepka = pw.Font.ttf(ByteData.sublistView(bytes));
        break;
      }
    }

    return (redna, krepka ?? redna, redna != null);
  }

  // Rezervna pretvorba slovenskih/južnoslovanskih šumnikov v ASCII (č->c, š->s,
  // ž->z, ć->c, đ->d), kadar sistem nima najdene TTF Unicode pisave ali pri
  // tvorbi varnih imen PDF datotek za datotečni sistem.
  static String _varnoBesedilo(String text, bool imaUnicodePisavo) {
    if (imaUnicodePisavo) return text;
    return text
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

  static pw.MemoryImage? _slikaIzBase64(String b64) {
    final bytes = dekodirajBase64Sliko(b64);
    return bytes != null ? pw.MemoryImage(bytes) : null;
  }

  // Izriše podpis v PDF bodisi kot vektorski JSON (pw.CustomPaint) bodisi kot PNG base64.
  static pw.Widget? _zgradiPodpisPdfWidget(String raw, double width, double height) {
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
            ..setLineWidth(1.6)
            ..setLineCap(PdfLineCap.round)
            ..setLineJoin(PdfLineJoin.round);
          for (final stroke in vec.strokes) {
            if (stroke.isEmpty) continue;
            // PDF Canvas uses bottom-left origin; flip Y from top-left canvas coords
            final startX = dx + stroke.first.dx * scale;
            final startY = size.y - (dy + stroke.first.dy * scale);
            canvas.moveTo(startX, startY);
            if (stroke.length == 1) {
              canvas.lineTo(startX + 0.8, startY);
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
      return pw.Image(img, fit: pw.BoxFit.contain);
    }
    return null;
  }

  //**************
  // Izvoz osebnega rezultatskega kartona tekmovalca s tehničnimi *
  // podatki, rezultatom ekipe in podpisano izjavo o odgovornosti *
  //**************
  // KLICATELJ: TekmovanjeProvider.izvoziPDFZaTekmovalca() (iz ZavihekVnos ali
  //            kot nadomestek iz izvoziUradniZapisnikPDF, kadar še ni zapisnikov).
  // KAJ: Izračuna ekipni seštevek (top konfig.steviloClanovEkipe članov) in
  //      mesto ekipe za blok EKIPNI REZULTAT, vključi tabelo vseh 6 disciplin,
  //      morebitno rdeče opozorilo ob t.izgubljenoObracanjeLetve ter sliko
  //      podpisa t.podpisIzjaveBase64.
  // STRANSKI UČINKI: Zapiše 'Karton_<Ime>_<Priimek>_<YYYY-MM-DD>.pdf' v Prenose.
  static Future<String?> izvoziOsebniKartonPDF(Tekmovalec t, Tekmovanje tekma) async {
    final (fontRegular, fontBold, imaUnicode) = await _naloziPisave();
    String s(String txt) => _varnoBesedilo(txt, imaUnicode);

    // Blok ekipnega rezultata: izračun točk in uvrstitve tekmovalčeve ekipe
    // prek skupne sortirane funkcije izracunajEkipnoLestvico().
    int tockeEkipe = 0;
    int mestoEkipe = 0;
    if (t.ekipa.trim().isNotEmpty) {
      final ekipnoList = izracunajEkipnoLestvico(tekma.tekmovalci, tekma.konfiguracija);
      final idx = ekipnoList.indexWhere((e) => e.ekipa == t.ekipa.trim());
      if (idx != -1) {
        mestoEkipe = idx + 1;
        tockeEkipe = ekipnoList[idx].skupajTocke;
      }
    }

    final pdf = pw.Document();
    final theme = fontRegular != null
        ? pw.ThemeData.withFont(base: fontRegular, bold: fontBold ?? fontRegular)
        : null;
    final podpisWidget = _zgradiPodpisPdfWidget(t.podpisIzjaveBase64, 170, 55);
    final ppList = tekma.prvaPomocZapisniki
        .where((p) => p.tekmovalecId == t.id)
        .toList();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        theme: theme,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: PdfColors.green50,
                border: pw.Border.all(color: PdfColors.green800, width: 1.8),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        s(tekma.konfiguracija.nazivTekmovanja.toUpperCase()),
                        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.green900),
                      ),
                      pw.Text(
                        s('${tekma.konfiguracija.organizator} • ${tekma.konfiguracija.kraj}'),
                        style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                  pw.Text(
                    '${tekma.datum.day}.${tekma.datum.month}.${tekma.datum.year}',
                    style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.green900),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Text(s('OSEBNI KARTON TEKMOVALCA'), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            pw.Divider(color: PdfColors.green700),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(s('Tekmovalec: ${t.ime} ${t.priimek}'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    pw.Text(s('Ekipa / Društvo: ${t.ekipa.isEmpty ? '-' : t.ekipa}'), style: const pw.TextStyle(fontSize: 11)),
                    pw.Text(s('Kategorija: ${kategorijaNaziv(t.kategorija)}'), style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(s('Štartna številka: #${t.startnaSt}'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    pw.Text(
                      s('Žaga: Skupina ${t.skupinaZage == 1 ? 'I (≤55 cm³)' : 'II (≥56 cm³)'} • ${t.steviloMatic} ${t.steviloMatic == 1 ? 'matica' : 'matici'}'),
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      s('Izjava: ${t.izjavaPodpisana ? 'DA' : 'NE'}  |  1. pomoč: ${t.imaPrvoPomoc ? 'DA' : 'NE'}'),
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.TableHelper.fromTextArray(
              context: ctx,
              cellAlignment: pw.Alignment.center,
              headerDecoration: const pw.BoxDecoration(color: PdfColors.green800),
              headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
              cellHeight: 26,
              data: [
                [s('Disciplina'), s('Točke'), s('Čas (s)')],
                [s('Obračanje letve'), '${t.obrLetve}', t.casObrLetve.toStringAsFixed(2)],
                [s('Kombinirani rez'), '${t.kombRez}', t.casKombRez.toStringAsFixed(2)],
                [s('Precizni rez'), '${t.precRez}', t.casPrecRez.toStringAsFixed(2)],
                [s('Zasek in podžagovanje'), '${t.zasek}', t.casZasek.toStringAsFixed(2)],
                [s('Kleščenje'), '${t.klescenje}', t.casKlescenje.toStringAsFixed(2)],
                [s('Podiranje na balon'), '${t.balon}', t.casBalon.toStringAsFixed(2)],
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                s('SKUPAJ TOČK: ${t.skupajTocke}   |   SKUPNI ČAS: ${t.skupajCas.toStringAsFixed(2)} s'),
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.green900),
              ),
            ),
            if (t.izgubljenoObracanjeLetve) ...[
              pw.SizedBox(height: 8),
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(color: PdfColors.red50, border: pw.Border.all(color: PdfColors.red700)),
                child: pw.Text(s('OPOZORILO: ${t.razlogIzgubeObrLetve}'), style: const pw.TextStyle(fontSize: 10, color: PdfColors.red900)),
              ),
            ],
            if (t.ekipa.trim().isNotEmpty) ...[
              pw.SizedBox(height: 16),
              pw.Text(s('EKIPNI REZULTAT'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
              pw.Divider(color: PdfColors.green700),
              pw.Text(s('Ekipa ${t.ekipa} je zbrala $tockeEkipe točk (mesto: $mestoEkipe.).'), style: const pw.TextStyle(fontSize: 11)),
            ],
            if (ppList.isNotEmpty) ...[
              pw.SizedBox(height: 14),
              pw.Text(s('POSTAJA PRVA POMOČ (/prva-pomoc)'), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
              pw.Divider(color: PdfColors.green700),
              pw.Text(
                s(
                  'Status: ${ppList.last.opravil ? 'OPRAVIL' : 'NI OPRAVIL'} (${ppList.last.tocke} t) • '
                  'Ocenjevalec: ${ppList.last.ocenjevalecIme.isEmpty ? '-' : ppList.last.ocenjevalecIme}'
                  '${ppList.last.opomba.isNotEmpty ? ' • Opomba: ${ppList.last.opomba}' : ''}',
                ),
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
            if (podpisWidget != null) ...[
              pw.SizedBox(height: 18),
              pw.Text(s('Digitalni podpis izjave o odgovornosti:'), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              pw.SizedBox(height: 4),
              pw.Container(
                height: 55,
                width: 170,
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
                child: podpisWidget,
              ),
            ],
            pw.Spacer(),
            pw.Center(
              child: pw.Text(s('LogScore SK-Evidenca — Uradni izpis rezultatov'), style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
            ),
          ],
        ),
      ),
    );

    try {
      final dir = await razresiMapoPrenosi();
      final dStr = '${tekma.datum.year}-${tekma.datum.month.toString().padLeft(2, '0')}-${tekma.datum.day.toString().padLeft(2, '0')}';
      final varnoIme = _varnoBesedilo('${t.ime}_${t.priimek}_$dStr', false).replaceAll(' ', '_');
      final file = File('${dir.path}${Platform.pathSeparator}Karton_$varnoIme.pdf');
      await file.writeAsBytes(await pdf.save());
      return file.path;
    } catch (_) {
      return null;
    }
  }

  //**************
  // Izvoz uradnega sodniškega zapisnika (PDF) z vsemi meritvami, *
  // kazenskimi točkami, podatki sodnika ter podpisoma tekmovalca in sodnika *
  //**************
  // KLICATELJ: TekmovanjeProvider.izvoziZapisnikPDF() (iz ZapisnikDetailDialog).
  // KAJ: Če je podan disciplinaId, izvozi stran samo za to disciplino, sicer
  //      vse prejete zapisnike iz t.zapisniki (ena A4 stran na zapisnik).
  //      Če tekmovalec še nima nobenega elektronskega zapisnika, preusmeri na
  //      izvoziOsebniKartonPDF(). Na vsaki strani prikaže končne točke,
  //      plus/minus, štoparici (stoparica1/2), tabelo meritev, tabelo kazenskih
  //      točk, rdeči pas ob izgubaObracanjaLetve, pritožbo/opombo ter podpisa
  //      tekmovalca in sodnika (Base64 PNG).
  // STRANSKI UČINKI: Zapiše 'Zapisnik_<Ime>_<Priimek>_<disciplina|VSI>_<YYYY-MM-DD>.pdf'.
  static Future<String?> izvoziUradniZapisnikPDF(
    Tekmovalec t,
    Tekmovanje tekma, {
    String? disciplinaId,
  }) async {
    final (fontRegular, fontBold, imaUnicode) = await _naloziPisave();
    String s(String txt) => _varnoBesedilo(txt, imaUnicode);

    final izbraniZapisniki = disciplinaId != null
        ? [if (t.zapisniki[normalizirajDisciplinaId(disciplinaId)] != null) t.zapisniki[normalizirajDisciplinaId(disciplinaId)]!]
        : t.zapisniki.values.toList();

    if (izbraniZapisniki.isEmpty) {
      return izvoziOsebniKartonPDF(t, tekma);
    }

    final pdf = pw.Document();
    final theme = fontRegular != null
        ? pw.ThemeData.withFont(base: fontRegular, bold: fontBold ?? fontRegular)
        : null;

    for (final z in izbraniZapisniki) {
      final podpisTek = _zgradiPodpisPdfWidget(z.podpisTekmovalcaBase64, 190, 60);
      final podpisSod = _zgradiPodpisPdfWidget(z.podpisSodnikaBase64, 190, 60);

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(34),
          theme: theme,
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: PdfColors.green50,
                  border: pw.Border.all(color: PdfColors.green800, width: 1.5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          s('URADNI SODNIŠKI ZAPISNIK — ${kDisciplineNazivi[z.disciplinaId]?.toUpperCase() ?? z.disciplinaId}'),
                          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.green900),
                        ),
                        pw.Text(s(tekma.konfiguracija.nazivTekmovanja), style: const pw.TextStyle(fontSize: 10)),
                      ],
                    ),
                    pw.Text('#${t.startnaSt}', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),
              pw.Text(
                s('Tekmovalec: ${t.ime} ${t.priimek} (${t.ekipa.isEmpty ? '-' : t.ekipa})'),
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                s('Žaga: Skupina ${t.skupinaZage} • ${t.steviloMatic} ${t.steviloMatic == 1 ? 'matica' : 'matici'} • Prva pomoč: ${t.imaPrvoPomoc ? 'DA' : 'NE'}'),
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.SizedBox(height: 12),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                  children: [
                    pw.Text(s('Končne točke: ${z.tocke}'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    pw.Text(s('Čas: ${z.cas.toStringAsFixed(2)} s'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    pw.Text(s('Plus: +${z.skupajPlus}'), style: const pw.TextStyle(fontSize: 11)),
                    pw.Text(s('Minus: -${z.skupajMinus}'), style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
              ),
              if (z.stoparica1 != null || z.stoparica2 != null) ...[
                pw.SizedBox(height: 8),
                pw.Text(
                  s('Štoparici: 1) ${z.stoparica1?.toStringAsFixed(2) ?? '-'} s   |   2) ${z.stoparica2?.toStringAsFixed(2) ?? '-'} s'),
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ],
              if (z.meritve.isNotEmpty) ...[
                pw.SizedBox(height: 12),
                pw.Text(s('Meritve:'), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.TableHelper.fromTextArray(
                  context: ctx,
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  data: [
                    [s('Parameter'), s('Vrednost')],
                    ...z.meritve.entries.map((e) => [s(e.key), s('${e.value}')]),
                  ],
                ),
              ],
              if (z.kazenskeTocke.isNotEmpty) ...[
                pw.SizedBox(height: 12),
                pw.Text(s('Kazenske točke / Napake:'), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.TableHelper.fromTextArray(
                  context: ctx,
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.red50),
                  data: [
                    [s('Opis napake'), s('Podrobnosti')],
                    ...z.kazenskeTocke.map((k) => [
                          s((k['naziv'] ?? k['opis'] ?? k['koda'] ?? 'Kazen').toString()),
                          s(k.entries.map((e) => '${e.key}: ${e.value}').join(', ')),
                        ]),
                  ],
                ),
              ],
              if (z.izgubaObracanjaLetve) ...[
                pw.SizedBox(height: 10),
                pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(color: PdfColors.red50, border: pw.Border.all(color: PdfColors.red800)),
                  child: pw.Text(
                    s('PRAVILNIK: Izpad matice/verige/pokrova — točke Obračanja letve ponastavljene na 0!'),
                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.red900),
                  ),
                ),
              ],
              if (z.pritozba || z.opomba.isNotEmpty) ...[
                pw.SizedBox(height: 10),
                pw.Text(s('Pritožba: ${z.pritozba ? 'DA' : 'NE'}  |  Opomba: ${z.opomba}'), style: const pw.TextStyle(fontSize: 10)),
              ],
              pw.Spacer(),
              pw.Text(
                s('Sodnik: ${z.polnoImeSodnika.isEmpty ? '-' : z.polnoImeSodnika} (${z.sodnikEnota}) — ${z.sodnikVloga}'),
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.Text(
                s('Zaključeno: ${z.casZakljucka.toLocal()}'),
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
              ),
              pw.SizedBox(height: 10),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(s('Podpis tekmovalca:'), style: const pw.TextStyle(fontSize: 9)),
                      pw.Container(
                        width: 190,
                        height: 60,
                        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
                        child: podpisTek ?? pw.SizedBox(),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(s('Podpis sodnika:'), style: const pw.TextStyle(fontSize: 9)),
                      pw.Container(
                        width: 190,
                        height: 60,
                        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
                        child: podpisSod ?? pw.SizedBox(),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    try {
      final dir = await razresiMapoPrenosi();
      final dStr = '${tekma.datum.year}-${tekma.datum.month.toString().padLeft(2, '0')}-${tekma.datum.day.toString().padLeft(2, '0')}';
      final suffix = disciplinaId ?? 'VSI';
      final varnoIme = _varnoBesedilo('${t.ime}_${t.priimek}_${suffix}_$dStr', false).replaceAll(' ', '_');
      final file = File('${dir.path}${Platform.pathSeparator}Zapisnik_$varnoIme.pdf');
      await file.writeAsBytes(await pdf.save());
      return file.path;
    } catch (_) {
      return null;
    }
  }
}
