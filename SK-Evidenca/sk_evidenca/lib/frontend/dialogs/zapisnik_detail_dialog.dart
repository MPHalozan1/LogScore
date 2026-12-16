// ============================================================================
// FILE: lib/frontend/dialogs/zapisnik_detail_dialog.dart
// ROLE: Modalni pregledovalnik prejetih elektronskih sodniških zapisnikov
//       (Tekmovalec.zapisniki) z meritvami, štoparicama 1 in 2, plus/minus
//       točkami, kazenskimi točkami, statusoma izgube obračanja letve in
//       pritožbe, dekodiranima Base64 podpisoma ter izvozom uradnega PDF.
// LAYER & APP: SK-Evidenca, Frontend (Dialog)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/vnos_tab.dart (ZavihekVnos: klik na značko zapisnikov ali gumb 'Zapisniki (N)')
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovalec, ZapisnikDiscipline)
//   - lib/backend/pravilnik_presets.dart (kDisciplineNazivi)
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider.izvoziZapisnikPDF)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge)
// CROSS-APP LINKS:
//   - Prikazuje strukturo ZapisnikDiscipline, ki jo SK-Evidenca prejme preko
//     HTTP POST /api/rezultat iz aplikacije ZGS-Sodnik (polja meritve,
//     kazenskeTocke/varnostneKazni, stoparica1/2, skupajPlus/skupajMinus,
//     izgubaObracanjaLetve, pritozba, podpisTekmovalcaBase64, podpisSodnikaBase64).
// ============================================================================
//**************
// lib/frontend/dialogs/zapisnik_detail_dialog.dart *
// Pregled prejetih elektronskih sodniških zapisnikov iz ZGS-Sodnik *
// (meritve, štoparici, kazenske točke, oba podpisa, izvoz uradnega PDF) *
//**************

import 'package:flutter/material.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../widgets/tactical_widgets.dart';

// Dialog brez lastnega stanja za prikaz vseh zapisnikov discipline izbranega tekmovalca.
// Omogoča tako skupni PDF izvoz vseh disciplin kot posamični PDF izvoz ene discipline.
class ZapisnikDetailDialog extends StatelessWidget {
  final Tekmovalec tekmovalec;
  final TekmovanjeProvider provider;

  const ZapisnikDetailDialog({
    super.key,
    required this.tekmovalec,
    required this.provider,
  });

  @override
  Widget build(BuildContext context) {
    final zapList = tekmovalec.zapisniki.values.toList();
    final ppList = (provider.aktivnoTekmovanje?.prvaPomocZapisniki ?? [])
        .where((p) => p.tekmovalecId == tekmovalec.id)
        .toList();
    final cs = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 720),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: cs.primary,
                    foregroundColor: Colors.white,
                    child: Text('${tekmovalec.startnaSt}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sodniški zapisniki: ${tekmovalec.ime} ${tekmovalec.priimek}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Skupina žage ${tekmovalec.skupinaZage} • ${tekmovalec.steviloMatic} ${tekmovalec.steviloMatic == 1 ? 'matica' : 'matici'} • Prva pomoč: ${tekmovalec.imaPrvoPomoc ? 'DA' : 'NE'}',
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  // Skupni izvoz vseh prejetih zapisnikov tekmovalca preko TekmovanjeProvider.izvoziZapisnikPDF.
                  if (zapList.isNotEmpty)
                    FilledButton.icon(
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Izvozi vse zapisnike (PDF)'),
                      onPressed: () async {
                        final pot = await provider.izvoziZapisnikPDF(tekmovalec);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(pot != null ? 'Uradni PDF zapisnik shranjen:\n$pot' : 'Napaka pri izvozu PDF.'),
                            backgroundColor: pot != null ? Colors.green : Colors.red,
                          ),
                        );
                      },
                    ),
                  const SizedBox(width: 8),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),

            Expanded(
              child: (zapList.isEmpty && ppList.isEmpty)
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Za tega tekmovalca še ni prispel noben elektronski zapisnik iz mobilne aplikacije ZGS-Sodnik.',
                          style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  // Seznam kartic zapisnikov; ob izgubi obračanja letve (pravilnik ZGS) je rob kartice rdeč.
                  : ListView.separated(
                      padding: const EdgeInsets.all(18),
                      itemCount: zapList.length + ppList.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (ctx, i) {
                        if (i >= zapList.length) {
                          final pp = ppList[i - zapList.length];
                          final hasTek = SignatureDisplayWidget.hasValidSignature(pp.podpisTekmovalca);
                          final hasOcn = SignatureDisplayWidget.hasValidSignature(pp.podpisOcenjevalca);
                          return TacticalCard(
                            padding: const EdgeInsets.all(16),
                            borderColor: pp.opravil ? Colors.green.withValues(alpha: 0.6) : Colors.orange,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Icon(Icons.medical_services_outlined, size: 20, color: Colors.teal),
                                    const Text(
                                      'Postaja: Prva pomoč (/prva-pomoc)',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                    TacticalStatusBadge(
                                      label: pp.opravil ? 'OPRAVIL (${pp.tocke} t)' : 'NI OPRAVIL',
                                      color: pp.opravil ? Colors.green : Colors.redAccent,
                                      filled: true,
                                    ),
                                    TacticalStatusBadge(
                                      label: pp.imaOsebnoPrvoPomoc ? 'Osebna 1. pomoč: DA' : 'Osebna 1. pomoč: NE',
                                      color: pp.imaOsebnoPrvoPomoc ? cs.primary : Colors.orange,
                                    ),
                                  ],
                                ),
                                const Divider(height: 16),
                                Text(
                                  'Ocenjevalec: ${pp.ocenjevalecIme.isEmpty ? '-' : pp.ocenjevalecIme}'
                                  '${pp.ocenjevalecEnota.isNotEmpty ? ' (${pp.ocenjevalecEnota})' : ''}',
                                ),
                                if (pp.opomba.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text('Opomba: ${pp.opomba}', style: const TextStyle(fontStyle: FontStyle.italic)),
                                ],
                                if (hasTek || hasOcn) ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      if (hasTek)
                                        Expanded(
                                          child: _PodpisPredogled(
                                            naslov: 'Podpis tekmovalca',
                                            rawSignature: pp.podpisTekmovalca,
                                          ),
                                        ),
                                      if (hasTek && hasOcn) const SizedBox(width: 12),
                                      if (hasOcn)
                                        Expanded(
                                          child: _PodpisPredogled(
                                            naslov: 'Podpis ocenjevalca',
                                            rawSignature: pp.podpisOcenjevalca,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          );
                        }
                        final z = zapList[i];
                        final hasTek = SignatureDisplayWidget.hasValidSignature(z.podpisTekmovalcaBase64);
                        final hasSod = SignatureDisplayWidget.hasValidSignature(z.podpisSodnikaBase64);
                        return TacticalCard(
                          padding: const EdgeInsets.all(16),
                          borderColor: z.izgubaObracanjaLetve ? Colors.redAccent : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          kDisciplineNazivi[z.disciplinaId] ?? z.disciplinaId,
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                        ),
                                        TacticalStatusBadge(
                                          label: '${z.tocke} t • ${z.cas.toStringAsFixed(2)} s',
                                          color: cs.primary,
                                          filled: true,
                                        ),
                                        if (z.izgubaObracanjaLetve)
                                          const TacticalStatusBadge(
                                            label: 'IZGUBA OBR. LETVE',
                                            color: Colors.redAccent,
                                            icon: Icons.warning,
                                          ),
                                        if (z.pritozba)
                                          const TacticalStatusBadge(
                                            label: 'PRITOŽBA',
                                            color: Colors.orange,
                                            icon: Icons.flag,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  // Posamični PDF izvoz samo za to disciplino (podan parameter disciplinaId).
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.picture_as_pdf, size: 16),
                                    label: const Text('PDF zapisnik'),
                                    onPressed: () async {
                                      final pot = await provider.izvoziZapisnikPDF(
                                        tekmovalec,
                                        disciplinaId: z.disciplinaId,
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(pot != null ? 'PDF shranjen:\n$pot' : 'Napaka pri izvozu PDF.'),
                                          backgroundColor: pot != null ? Colors.green : Colors.red,
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const Divider(height: 18),
                              // Štoparica 1 & 2, Sk+/Sk- seštevek in podpisani sodnik ZGS.
                              Wrap(
                                spacing: 16,
                                runSpacing: 8,
                                children: [
                                  Text('Plus točke: +${z.skupajPlus}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
                                  Text('Minus točke: -${z.skupajMinus}', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)),
                                  if (z.stoparica1 != null) Text('Štoparica 1: ${z.stoparica1!.toStringAsFixed(2)} s'),
                                  if (z.stoparica2 != null) Text('Štoparica 2: ${z.stoparica2!.toStringAsFixed(2)} s'),
                                  Text('Sodnik: ${z.polnoImeSodnika.isEmpty ? '-' : z.polnoImeSodnika} (${z.sodnikEnota})'),
                                ],
                              ),
                              if (z.meritve.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                const Text('Meritve:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: z.meritve.entries
                                      .map((e) => Chip(label: Text('${e.key}: ${e.value}'), visualDensity: VisualDensity.compact))
                                      .toList(),
                                ),
                              ],
                              if (z.kazenskeTocke.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                const Text('Kazenske točke:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                const SizedBox(height: 4),
                                ...z.kazenskeTocke.map(
                                  (k) => Text('• ${k.entries.map((e) => '${e.key}: ${e.value}').join(' | ')}', style: const TextStyle(fontSize: 12)),
                                ),
                              ],
                              if (z.opomba.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text('Opomba: ${z.opomba}', style: const TextStyle(fontStyle: FontStyle.italic)),
                              ],
                              // Prikaz dekodiranih podpisov (vektorski JSON ali PNG Base64) iz ZGS-Sodnik.
                              if (hasTek || hasSod) ...[
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    if (hasTek)
                                      Expanded(
                                        child: _PodpisPredogled(
                                          naslov: 'Podpis tekmovalca',
                                          rawSignature: z.podpisTekmovalcaBase64,
                                        ),
                                      ),
                                    if (hasTek && hasSod) const SizedBox(width: 12),
                                    if (hasSod)
                                      Expanded(
                                        child: _PodpisPredogled(
                                          naslov: 'Podpis sodnika',
                                          rawSignature: z.podpisSodnikaBase64,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// Pomožna kartica za prikaz vektorskega ali Base64 PNG podpisa na beli podlagi.
class _PodpisPredogled extends StatelessWidget {
  final String naslov;
  final String rawSignature;

  const _PodpisPredogled({required this.naslov, required this.rawSignature});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(naslov, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 4),
        Container(
          height: 75,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade400),
          ),
          child: SignatureDisplayWidget(rawSignature: rawSignature),
        ),
      ],
    );
  }
}
