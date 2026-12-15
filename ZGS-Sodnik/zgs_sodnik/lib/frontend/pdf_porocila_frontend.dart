// ============================================================================
// FILE: zgs_sodnik/lib/frontend/pdf_porocila_frontend.dart
// ROLE: Interactive PDF preview, share sheet, and local device export screen for
//       individual discipline Zapisniki (I-VI) and combined competitor Karton.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/domov_frontend.dart (PDF Karton button & grid tile PDF icon)
//   - lib/frontend/podpis_dialog_frontend.dart (post-submission dialog 'Odpri PDF zapisnik')
//   - lib/frontend/obracanje_letve_frontend.dart (ZakljuciSpodnjaVrstica.onOdpriPdf)
//   - lib/frontend/kombiniran_rez_frontend.dart (ZakljuciSpodnjaVrstica.onOdpriPdf)
//   - lib/frontend/precizni_rez_frontend.dart (ZakljuciSpodnjaVrstica.onOdpriPdf)
//   - lib/frontend/zasek_frontend.dart (ZakljuciSpodnjaVrstica.onOdpriPdf)
//   - lib/frontend/klescenje_frontend.dart (ZakljuciSpodnjaVrstica.onOdpriPdf)
//   - lib/frontend/balon_frontend.dart (ZakljuciSpodnjaVrstica.onOdpriPdf)
// OUTBOUND CONNECTIONS:
//   - lib/backend/pdf_izvoz_backend.dart (PdfIzvozBackend.generirajSkupniPdfKartonTekmovalca,
//       generirajPdfZapisnikDiscipline, shraniPdfNaTelefon)
//   - lib/backend/povezava_backend.dart (PovezavaProvider.zapisnikiZaTekmovalca, pridobiZapisnik,
//       konfiguracija, sodnik)
//   - lib/backend/models.dart (TekmovalecModel, DisciplinaInfo)
//   - package:printing/printing.dart (PdfPreview, Printing.sharePdf)
// CROSS-APP LINKS: None (generates local mobile ZGS PDF documents matching official Zapisnik forms)
// ============================================================================

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../backend/models.dart';
import '../backend/pdf_izvoz_backend.dart';
import '../backend/povezava_backend.dart';

//**************
// Zaslon PDF Poročila in Zapisniki *
//**************
// Stateful screen displaying a ChoiceChip selector ('Skupni karton' + completed disciplines)
// above a Printing.PdfPreview and bottom Save/Share action bar.
class PdfPorocilaZaslon extends StatefulWidget {
  final TekmovalecModel tekmovalec;
  // Optional initial discipline ID ('obr_letve', etc.); defaults to 'skupno' (combined card).
  final String? zacetnaDisciplinaId;

  const PdfPorocilaZaslon({
    super.key,
    required this.tekmovalec,
    this.zacetnaDisciplinaId,
  });

  @override
  State<PdfPorocilaZaslon> createState() => _PdfPorocilaZaslonState();
}

// Holds selected report mode (_izbraniNacin), cached PDF bytes (_zadnjiPdfBytes) to avoid
// regenerating on Save/Share, and save-in-progress guard (_shranjujem).
class _PdfPorocilaZaslonState extends State<PdfPorocilaZaslon> {
  // 'skupno' pomeni skupni karton vseh disciplin, sicer ID discipline
  late String _izbraniNacin;
  Uint8List? _zadnjiPdfBytes;
  bool _shranjujem = false;

  @override
  void initState() {
    super.initState();
    _izbraniNacin = widget.zacetnaDisciplinaId ?? 'skupno';
  }

  static String _varnoIme(String v) => v
      .replaceAll('č', 'c')
      .replaceAll('š', 's')
      .replaceAll('ž', 'z')
      .replaceAll('Č', 'C')
      .replaceAll('Š', 'S')
      .replaceAll('Ž', 'Z')
      .replaceAll(RegExp(r'\s+'), '_');

  // Builds deterministic ASCII-safe filename for share sheet and local storage.
  String _imePdfDatoteke([String? nacin]) {
    final t = widget.tekmovalec;
    final priimek = _varnoIme(t.priimek);
    final izbr = nacin ?? _izbraniNacin;
    if (izbr == 'skupno') {
      return 'ZGS_Karton_${t.startnaSt}_$priimek.pdf';
    }
    return 'ZGS_Zapisnik_${izbr}_${t.startnaSt}_$priimek.pdf';
  }

  // Generates PDF bytes via PdfIzvozBackend for either the combined competitor Karton
  // or the selected discipline's MeritveniZapisnik, caching result in _zadnjiPdfBytes.
  Future<Uint8List> _ustvariPdfBajti(
    PovezavaProvider provider, [
    String? nacinOverride,
  ]) async {
    final nacin = nacinOverride ?? _izbraniNacin;
    final zapisniki = provider.zapisnikiZaTekmovalca(widget.tekmovalec.id);
    Uint8List bytes;
    if (nacin == 'skupno') {
      bytes = await PdfIzvozBackend.generirajSkupniPdfKartonTekmovalca(
        tekmovalec: widget.tekmovalec,
        zapisnikiTekmovalca: zapisniki,
        konf: provider.konfiguracija,
        sodnik: provider.sodnik,
      );
    } else {
      final izbran = provider.pridobiZapisnik(
        widget.tekmovalec.id,
        nacin,
      );
      if (izbran != null) {
        bytes = await PdfIzvozBackend.generirajPdfZapisnikDiscipline(
          izbran,
          provider.konfiguracija,
        );
      } else {
        bytes = await PdfIzvozBackend.generirajSkupniPdfKartonTekmovalca(
          tekmovalec: widget.tekmovalec,
          zapisnikiTekmovalca: zapisniki,
          konf: provider.konfiguracija,
          sodnik: provider.sodnik,
        );
      }
    }
    _zadnjiPdfBytes = bytes;
    return bytes;
  }

  // Opens OS share dialog using cached or freshly rendered PDF bytes.
  Future<void> _deliPdf(PovezavaProvider provider) async {
    final bytes = _zadnjiPdfBytes ?? await _ustvariPdfBajti(provider);
    await Printing.sharePdf(bytes: bytes, filename: _imePdfDatoteke());
  }

  // Persists the PDF file onto device storage via PdfIzvozBackend.shraniPdfNaTelefon
  // (file I/O side effect) and reports the saved path or error in a SnackBar.
  Future<void> _shraniPdf(PovezavaProvider provider) async {
    setState(() => _shranjujem = true);
    try {
      final bytes = _zadnjiPdfBytes ?? await _ustvariPdfBajti(provider);
      final pot = await PdfIzvozBackend.shraniPdfNaTelefon(
        bytes,
        _imePdfDatoteke(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF shranjen na telefon:\n$pot'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Napaka pri shranjevanju PDF: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _shranjujem = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PovezavaProvider>();
    final zapisniki = provider.zapisnikiZaTekmovalca(widget.tekmovalec.id);

    final String aktivniNacin = (_izbraniNacin != 'skupno' &&
            !zapisniki.any((z) => z.disciplinaId == _izbraniNacin))
        ? 'skupno'
        : _izbraniNacin;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'PDF — #${widget.tekmovalec.startnaSt} ${widget.tekmovalec.ime} ${widget.tekmovalec.priimek}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Izbirnik dokumenta (Skupni karton vs. posamezni Zapisniki I–VI)
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                children: [
                  ChoiceChip(
                    label: const Text('Skupni karton (vse)'),
                    selected: aktivniNacin == 'skupno',
                    onSelected: (_) => setState(() {
                      _izbraniNacin = 'skupno';
                      _zadnjiPdfBytes = null;
                    }),
                  ),
                  ...zapisniki.map((z) {
                    final disc = DisciplinaInfo.poId(z.disciplinaId);
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(
                          '${disc.rimskaStevilka}. ${disc.kratkiNaziv}',
                        ),
                        selected: aktivniNacin == z.disciplinaId,
                        onSelected: (_) => setState(() {
                          _izbraniNacin = z.disciplinaId;
                          _zadnjiPdfBytes = null;
                        }),
                      ),
                    );
                  }),
                ],
              ),
            ),

            // Vgrajeni predogled PDF dokumenta
            Expanded(
              child: PdfPreview(
                key: ValueKey<String>(aktivniNacin),
                build: (_) => _ustvariPdfBajti(provider, aktivniNacin),
                useActions: false,
                canChangeOrientation: false,
                canChangePageFormat: false,
                canDebug: false,
                loadingWidget: const Center(
                  child: CircularProgressIndicator(),
                ),
              ),
            ),

            // Spodnji gumbi za deljenje in shranjevanje na telefon
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                border: Border(
                  top: BorderSide(
                    color:
                        Theme.of(context).dividerColor.withValues(alpha: 0.25),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed:
                            _shranjujem ? null : () => _shraniPdf(provider),
                        icon: _shranjujem
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.download_rounded),
                        label: const Text('Shrani PDF'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: () => _deliPdf(provider),
                        icon: const Icon(Icons.share_rounded),
                        label: const Text(
                          'Deli PDF',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
