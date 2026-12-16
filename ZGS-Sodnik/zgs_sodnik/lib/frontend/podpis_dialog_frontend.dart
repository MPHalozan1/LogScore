// ============================================================================
// FILE: zgs_sodnik/lib/frontend/podpis_dialog_frontend.dart
// ROLE: Reusable touch signature canvas (with scroll-lock pointer listener) and
//       final Zapisnik review, competitor/judge digital sign-off, 5-minute Pravilnik
//       appeal (pritožba) capture, and server submission screen.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/povezava_frontend.dart (embeds PodpisnoPlatnoWidget for judge profile signature)
//   - All 6 discipline screens push ZakljuciZapisnikZaslon:
//     * lib/frontend/obracanje_letve_frontend.dart
//     * lib/frontend/kombiniran_rez_frontend.dart
//     * lib/frontend/precizni_rez_frontend.dart
//     * lib/frontend/zasek_frontend.dart
//     * lib/frontend/klescenje_frontend.dart
//     * lib/frontend/balon_frontend.dart
// OUTBOUND CONNECTIONS:
//   - lib/backend/povezava_backend.dart (PovezavaProvider.shraniProfilSodnika, shraniInPosljiZapisnik)
//   - lib/backend/models.dart (MeritveniZapisnik, TekmovalecModel)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
//   - lib/frontend/editorial_theme.dart (EditorialMobileTheme.tabular)
//   - package:signature/signature.dart (Signature, SignatureController)
// CROSS-APP LINKS:
//   - PovezavaProvider.shraniInPosljiZapisnik -> HTTP POST /api/rezultat on SK-Evidenca
//     (transmits podpisSodnikaBase64, podpisTekmovalcaBase64, pritozba, razlogPritozbe, meritve)
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:signature/signature.dart';

import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import '../backend/signature_vector.dart';
import 'editorial_theme.dart';
import 'pdf_porocila_frontend.dart';

// Reusable touch signature pad shared with PovezavaZaslon and ZakljuciZapisnikZaslon.
// Wraps Signature in a Listener so onPointerDown/Up/Cancel notifies parent scrollables
// via onPodpisAktivnost(bool) to switch to NeverScrollableScrollPhysics while signing.
class PodpisnoPlatnoWidget extends StatelessWidget {
  final SignatureController controller;
  final String naslov;
  final double visina;
  final ValueChanged<bool> onPodpisAktivnost;
  final VoidCallback? onPocisti;

  const PodpisnoPlatnoWidget({
    super.key,
    required this.controller,
    required this.naslov,
    this.visina = 160,
    required this.onPodpisAktivnost,
    this.onPocisti,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              naslov,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () {
                controller.clear();
                onPocisti?.call();
              },
              icon: const Icon(Icons.cleaning_services_outlined, size: 16),
              label: const Text('Počisti podpis'),
            ),
          ],
        ),
        // Pointer-lock wrapper prevents SingleChildScrollView from hijacking vertical pen strokes.
        Listener(
          onPointerDown: (_) => onPodpisAktivnost(true),
          onPointerUp: (_) => onPodpisAktivnost(false),
          onPointerCancel: (_) => onPodpisAktivnost(false),
          child: Container(
            height: visina,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.6),
                width: 1.8,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  const Center(
                    child: Text(
                      'Podpišite se s prstom tukaj',
                      style: TextStyle(
                        color: Color(0xFFBDBDBD),
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                  Signature(
                    controller: controller,
                    backgroundColor: Colors.transparent,
                    width: double.infinity,
                    height: visina,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Final score confirmation and sign-off screen for a draft MeritveniZapisnik.
// Enforces competitor signature unless pritozba == true, lazily captures and persists
// the judge's profile signature if missing, submits to SK-Evidenca (or offline queue),
// and offers immediate PDF preview via PdfPorocilaZaslon.
class ZakljuciZapisnikZaslon extends StatefulWidget {
  final MeritveniZapisnik osnutekZapisnika;

  const ZakljuciZapisnikZaslon({
    super.key,
    required this.osnutekZapisnika,
  });

  @override
  State<ZakljuciZapisnikZaslon> createState() =>
      _ZakljuciZapisnikZaslonState();
}

// Owns SignatureControllers for competitor & fallback/edit judge pads,
// scroll-lock flag (_podpisuje), judge-signature edit toggle, and spinner.
class _ZakljuciZapisnikZaslonState extends State<ZakljuciZapisnikZaslon> {
  late SignatureController _tekmovalecPodpisCtrl;
  late SignatureController _sodnikPodpisCtrl;
  bool _podpisuje = false;
  bool _shranjujem = false;
  bool _urejaPodpisSodnika = false;

  @override
  void initState() {
    super.initState();
    _tekmovalecPodpisCtrl = SignatureController(
      penStrokeWidth: 3.0,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
      exportPenColor: Colors.black,
    );
    _sodnikPodpisCtrl = SignatureController(
      penStrokeWidth: 3.0,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
      exportPenColor: Colors.black,
    );
  }

  @override
  void dispose() {
    _tekmovalecPodpisCtrl.dispose();
    _sodnikPodpisCtrl.dispose();
    super.dispose();
  }

  // Exports a SignatureController canvas to compact vector stroke JSON, or null if empty.
  String? _izvoziVektorskiPodpis(SignatureController ctrl) {
    return SignatureVectorCodec.encodeFromController(ctrl);
  }

  //****************************************************************************
  // Enforces strict signature rules:                                         *
  // - Competitor signature MUST be captured fresh on this screen (unless     *
  //   pritozba == true).                                                     *
  // - Judge signature is automatically reused once captured; re-signing is   *
  //   only triggered if missing or if judge explicitly clicked "Spremeni".   *
  //****************************************************************************
  Future<void> _potrdiInPoslji({
    required bool pritozba,
    String razlog = '',
    bool posljiTakoj = true,
  }) async {
    final provider = context.read<PovezavaProvider>();
    String? podpisTekmovalca;
    if (!pritozba) {
      podpisTekmovalca = _izvoziVektorskiPodpis(_tekmovalecPodpisCtrl);
      if (podpisTekmovalca == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tekmovalec se mora najprej podpisati na platno!'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
    }

    // Reuse saved judge signature unless absent or explicitly being changed.
    String? podpisSodnika = provider.sodnik.podpisSodnikaBase64;
    final bool imaVeljavenPodpisSodnika =
        SignatureVectorCodec.hasValidSignature(podpisSodnika);

    if (_urejaPodpisSodnika || !imaVeljavenPodpisSodnika) {
      final novPodpis = _izvoziVektorskiPodpis(_sodnikPodpisCtrl);
      if (novPodpis == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Najprej se podpišite kot sodnik (podpis se shrani za nadaljnje zapisnike).',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      podpisSodnika = novPodpis;
      await provider.shraniProfilSodnika(
        provider.sodnik.copyWith(podpisSodnikaBase64: podpisSodnika),
      );
      if (mounted) {
        setState(() => _urejaPodpisSodnika = false);
      }
    }

    setState(() => _shranjujem = true);
    HapticFeedback.mediumImpact();

    final koncniZapisnik = widget.osnutekZapisnika.copyWith(
      pritozba: pritozba,
      razlogPritozbe: razlog.trim(),
      podpisSodnikaBase64: podpisSodnika,
      podpisTekmovalcaBase64: podpisTekmovalca,
      sodnikIme: provider.sodnik.ime,
      sodnikPriimek: provider.sodnik.priimek,
      sodnikEnota: provider.sodnik.enota,
      sodnikVloga: provider.sodnik.vloga,
      casovniZigIso: DateTime.now().toIso8601String(),
    );

    final poslano = await provider.shraniInPosljiZapisnik(
      koncniZapisnik,
      posljiTakoj: posljiTakoj,
    );
    if (!mounted) return;
    setState(() => _shranjujem = false);

    final tekmovalec = provider.tekmovalci.firstWhere(
      (t) => t.id == koncniZapisnik.tekmovalecId,
      orElse: () => TekmovalecModel(
        id: koncniZapisnik.tekmovalecId,
        startnaSt: koncniZapisnik.startnaSt,
        ime: koncniZapisnik.imeTekmovalca,
        priimek: koncniZapisnik.priimekTekmovalca,
        ekipa: koncniZapisnik.ekipa,
      ),
    );

    // Ponudi takojšnji predogled PDF zapisnika ali vrnitev na seznam disciplin
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          poslano ? Icons.cloud_done_rounded : Icons.save_rounded,
          size: 42,
          color: poslano ? Colors.green : Colors.orange,
        ),
        title: Text(
          pritozba
              ? 'Zapisnik zabeležen s PRITOŽBO'
              : (poslano
                  ? 'Zapisnik podpisan in poslan!'
                  : 'Shranjeno v offline vrsto'),
        ),
        content: Text(
          poslano
              ? 'Rezultat (${koncniZapisnik.skupajTock} t) je uspešno sinhroniziran prek Wi-Fi Burst.'
              : 'Zapisnik (${koncniZapisnik.skupajTock} t) je varno shranjen na telefonu in čaka na pošiljanje (Wi-Fi Burst).',
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Odpri PDF zapisnik'),
            onPressed: () async {
              Navigator.pop(ctx);
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => PdfPorocilaZaslon(
                    tekmovalec: tekmovalec,
                    zacetnaDisciplinaId: koncniZapisnik.disciplinaId,
                  ),
                ),
              );
              if (mounted) {
                Navigator.pop(context, true);
              }
            },
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context, true);
            },
            child: const Text('Končano'),
          ),
        ],
      ),
    );
  }

  // Opens appeal dialog when competitor refuses to sign: reminds judge of the 5-minute
  // Pravilnik deadline for team leaders and submits via _potrdiInPoslji(pritozba: true).
  Future<void> _odpriDialogPritozbe() async {
    final ctrl = TextEditingController();
    final String? razlog = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tekmovalec ne podpiše (Pritožba)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber),
              ),
              child: const Text(
                'Opomnik po Pravilniku: Vodja ekipe mora pritožbo vložiti pri vodji sodnikov na disciplini v roku 5 minut po zaključenem merjenju.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Razlog / opomba pritožbe',
                hintText: 'Kratko opiši nestrinjanje tekmovalca...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () {
              final text = ctrl.text.trim().isEmpty
                  ? 'Tekmovalec zavrnil podpis — vložena pritožba.'
                  : ctrl.text.trim();
              Navigator.pop(ctx, text);
            },
            child: const Text('Zabeleži pritožbo'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (razlog != null) {
      await _potrdiInPoslji(pritozba: true, razlog: razlog);
    }
  }

  @override
  Widget build(BuildContext context) {
    final z = widget.osnutekZapisnika;
    final provider = context.watch<PovezavaProvider>();
    final theme = Theme.of(context);
    final bool sodnikImaPodpis =
        SignatureVectorCodec.hasValidSignature(provider.sodnik.podpisSodnikaBase64);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Podpis — ${z.zapisnikOznaka}',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: _podpisuje
              ? const NeverScrollableScrollPhysics()
              : const ClampingScrollPhysics(),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Kartica povzetka rezultata
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: theme.colorScheme.primary.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: Colors.white,
                            child: Text(
                              '${z.startnaSt}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  z.polnoImeTekmovalca,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${z.disciplinaNaziv} • ${z.ekipa.isEmpty ? 'Brez ekipe' : z.ekipa}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20),

                      // Veliki končni seštevek in Sk+/Sk-
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Čas: ${z.koncniCas.toStringAsFixed(2)} s',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              if (z.uporabljenaSredina && z.cas2 != null)
                                Text(
                                  'Sredina: ${z.cas1.toStringAsFixed(2)} s & ${z.cas2!.toStringAsFixed(2)} s',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  _MajhnaZnacka(
                                    'Sk+ ${z.skPlus}',
                                    Colors.green.shade700,
                                  ),
                                  const SizedBox(width: 6),
                                  _MajhnaZnacka(
                                    'Sk- ${z.skMinus}',
                                    Colors.red.shade700,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: z.nicTockZaNalogo
                                  ? Colors.red.shade800
                                  : theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'SKUPAJ TOČK',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white70,
                                  ),
                                ),
                                Text(
                                  '${z.skupajTock}',
                                  style: EditorialMobileTheme.tabular(
                                    const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      if (z.razlogNicTock.isNotEmpty ||
                          z.izgubaObracanjaLetve) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.redAccent),
                          ),
                          child: Text(
                            [
                              if (z.razlogNicTock.isNotEmpty) z.razlogNicTock,
                              if (z.izgubaObracanjaLetve)
                                'POZOR: Izpad verige/matice -> izguba vseh točk v I. disciplini!',
                            ].join('\n'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.redAccent,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),

                      // Strnjen pregled ključnih meritev
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text(
                          'Pregled vseh izmerjenih postavk',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        children: [
                          ...z.postavkeMeritev.map((p) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: Text(
                                      '${p.zaporednaSt} ${p.naziv}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      p.rezultatOpis,
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 48,
                                    child: Text(
                                      p.tockePlus != null
                                          ? '+${p.tockePlus}'
                                          : (p.tockeMinus != null &&
                                                  p.tockeMinus! > 0
                                              ? '-${p.tockeMinus}'
                                              : ''),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: p.tockePlus != null
                                            ? Colors.green
                                            : Colors.redAccent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                          ...() {
                            final varnostPostavke = z.varnostneKazni
                                .vPostavkeZapisnika(
                                  jePrvaDisciplina:
                                      z.disciplinaId == 'obr_letve',
                                )
                                .where((p) => (p.tockeMinus ?? 0) > 0)
                                .toList();
                            if (z.osebnaPrvaPomoc && varnostPostavke.isEmpty) {
                              return const <Widget>[];
                            }
                            return <Widget>[
                              const Divider(height: 14),
                              const Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Varnostni predpisi (Preglednica 1)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              ),
                              if (!z.osebnaPrvaPomoc)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Osebna prva pomoč: NI PRISOTNA -> 0 točk za nalogo',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ...varnostPostavke.map(
                                (vp) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 5,
                                        child: Text(
                                          '${vp.zaporednaSt} ${vp.naziv}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: Text(
                                          vp.rezultatOpis,
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 48,
                                        child: Text(
                                          '-${vp.tockeMinus}',
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ];
                          }(),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Status podpisa sodnika (samodejna ponovna uporaba ali možnost spremembe)
              if (sodnikImaPodpis && !_urejaPodpisSodnika)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 78,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.green.withValues(alpha: 0.35)),
                        ),
                        child: SignaturePreviewWidget(
                          rawSignature: provider.sodnik.podpisSodnikaBase64!,
                          penColor: const Color(0xFF141B17),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Shranjen podpis sodnika priložen',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.green,
                              ),
                            ),
                            Text(
                              '${provider.sodnik.polnoIme} (${provider.sodnik.enota})',
                              style: const TextStyle(fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () {
                          _sodnikPodpisCtrl.clear();
                          setState(() => _urejaPodpisSodnika = true);
                        },
                        child: const Text('Spremeni podpis sodnika'),
                      ),
                    ],
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              sodnikImaPodpis
                                  ? 'Vnesite nov podpis sodnika za vse nadaljnje zapisnike:'
                                  : 'Sodnik še nima shranjenega podpisa. Podpišite se enkrat spodaj (shrani se samodejno):',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (sodnikImaPodpis)
                            TextButton(
                              onPressed: () {
                                _sodnikPodpisCtrl.clear();
                                setState(() => _urejaPodpisSodnika = false);
                              },
                              child: const Text('Prekliči'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      PodpisnoPlatnoWidget(
                        controller: _sodnikPodpisCtrl,
                        naslov: 'Podpis sodnika (${provider.sodnik.polnoIme})',
                        visina: 110,
                        onPodpisAktivnost: (aktivno) =>
                            setState(() => _podpisuje = aktivno),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Podpisno platno tekmovalca (vedno prazno za novega tekmovalca)
              PodpisnoPlatnoWidget(
                controller: _tekmovalecPodpisCtrl,
                naslov: 'PODPIS TEKMOVALCA (#${z.startnaSt} ${z.polnoImeTekmovalca})',
                visina: 170,
                onPodpisAktivnost: (aktivno) =>
                    setState(() => _podpisuje = aktivno),
              ),
              const SizedBox(height: 16),

              // Potrditveni gumbi
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _shranjujem
                      ? null
                      : () => _potrdiInPoslji(pritozba: false, posljiTakoj: true),
                  icon: _shranjujem
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.bolt_rounded),
                  label: const Text(
                    'PODPIŠI IN POŠLJI',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _shranjujem
                      ? null
                      : () => _potrdiInPoslji(pritozba: false, posljiTakoj: false),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text(
                    'SHRANI OFFLINE (V ČAKALNO VRSTO)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                  ),
                  onPressed: _shranjujem ? null : _odpriDialogPritozbe,
                  icon: const Icon(Icons.report_problem_outlined),
                  label: const Text(
                    'TEKMOVALEC NE PODPIŠE (PRITOŽBA)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

// Compact rounded status pill for Sk+ and Sk- totals on the summary card.
class _MajhnaZnacka extends StatelessWidget {
  final String tekst;
  final Color barva;

  const _MajhnaZnacka(this.tekst, this.barva);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: barva.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: barva.withValues(alpha: 0.5)),
      ),
      child: Text(
        tekst,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: barva,
        ),
      ),
    );
  }
}
