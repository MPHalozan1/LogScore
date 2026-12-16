// ============================================================================
// FILE: lib/frontend/screens/staff_tab.dart
// ROLE: Zavihek za upravljanje osebja aktivnega tekmovanja:
//       1. Uradna evidenca Sodniki ZGS (SodnikZGS): samodejno sinhronizirani
//          iz mobilne aplikacije ZGS-Sodnik ali ročni CRUD (enota, vloga,
//          dodeljene discipline, PNG base64 podpis prek SignaturePadWidget,
//          status povezave zadnjiPing).
//       2. Seznam Delavci in redarji (Oseba) z oštevilčenjem za izvoz v Excel.
// LAYER & APP: SK-Evidenca, Frontend (Tab Screen)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca, NavigationRail indeks 4)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovanje, SodnikZGS, Oseba)
//   - lib/backend/pravilnik_presets.dart (kDisciplineIds, kDisciplineNazivi, kDisciplineKratkiNazivi)
//   - lib/backend/tekmovanje_provider.dart (dodajAliPosodobiSodnika, odstraniSodnika, dodajDelavca, posodobiDelavca, odstraniDelavca)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge, SignaturePadWidget)
//   - lib/frontend/theme.dart (EditorialPalette.of)
// CROSS-APP LINKS:
//   - Tabela Sodniki ZGS se samodejno polni in posodablja ob prijavah in
//     heartbeat pingih iz ZGS-Sodnik preko POST /api/sodnik/prijava ->
//     TekmovanjeProvider.obdelajPrijavoSodnika; podatki sodnikov in delavcev
//     se izvozijo tudi v Excel (excel_exporter.dart).
// ============================================================================
//**************
// lib/frontend/screens/staff_tab.dart *
// Evidenca osebja: Sodniki ZGS (samodejno iz prijavljenih telefonov *
// ali ročni vnos z enoto, vlogo, dodeljenimi disciplinami, podpisom *
// in stanjem povezave) ter seznam Delavci in redarji za Excel izvoz *
//**************

import 'package:flutter/material.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';
import '../widgets/tactical_widgets.dart';

// Zavihek brez lastnega stanja za urejanje sodnikov ZGS in delavcev/redarjev.
class ZavihekOsebje extends StatelessWidget {
  final Tekmovanje tekma;
  final TekmovanjeProvider provider;

  const ZavihekOsebje({
    super.key,
    required this.tekma,
    required this.provider,
  });

  // Dialog za dodajanje ali urejanje sodnika ZGS (ime, priimek, enota, vloga, dodeljene discipline,
  // podpis preko SignaturePadWidget); ob potrditvi pokliče provider.dodajAliPosodobiSodnika.
  // Pri obstoječem sodniku ohrani obstoječi ipNaslov in zadnjiPing.
  Future<void> _pokaziDialogSodnik(BuildContext context, {SodnikZGS? obstojeci}) async {
    final imeC = TextEditingController(text: obstojeci?.ime ?? '');
    final priimekC = TextEditingController(text: obstojeci?.priimek ?? '');
    final enotaC = TextEditingController(text: obstojeci?.enota ?? 'ZGS');
    String vloga = obstojeci?.vloga ?? 'Vodja discipline';
    final izbraneDisc = Set<String>.from(obstojeci?.discipline ?? []);
    String podpis = obstojeci?.podpisBase64 ?? '';

    final rezultat = await showDialog<SodnikZGS>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(obstojeci == null ? 'Dodaj sodnika ZGS' : 'Uredi sodnika ZGS'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: imeC,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Ime *', prefixIcon: Icon(Icons.person)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: priimekC,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Priimek *', prefixIcon: Icon(Icons.person_outline)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: enotaC,
                          decoration: const InputDecoration(
                            labelText: 'Enota / Zastopa (npr. ZGS KE Ptuj)',
                            prefixIcon: Icon(Icons.apartment),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: vloga,
                          decoration: const InputDecoration(labelText: 'Vloga'),
                          items: const [
                            DropdownMenuItem(value: 'Vodja discipline', child: Text('Vodja discipline')),
                            DropdownMenuItem(value: 'Pomočnik', child: Text('Pomočnik')),
                            DropdownMenuItem(value: 'Glavni sodnik', child: Text('Glavni sodnik')),
                          ],
                          onChanged: (v) {
                            if (v != null) setS(() => vloga = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Dodeljene discipline:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: kDisciplineIds.map((id) {
                      final sel = izbraneDisc.contains(id);
                      return FilterChip(
                        label: Text(kDisciplineNazivi[id] ?? id),
                        selected: sel,
                        onSelected: (v) {
                          setS(() {
                            if (v) {
                              izbraneDisc.add(id);
                            } else {
                              izbraneDisc.remove(id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  SignaturePadWidget(
                    initialBase64: podpis,
                    naslov: 'Podpis sodnika (vektorski za enotno QR):',
                    height: 120,
                    exportVectorJson: true,
                    onSignatureChanged: (b64) => podpis = b64,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Prekliči')),
            FilledButton.icon(
              icon: const Icon(Icons.check),
              label: const Text('Shrani sodnika'),
              onPressed: () {
                if (imeC.text.trim().isNotEmpty || priimekC.text.trim().isNotEmpty) {
                  Navigator.pop(
                    c,
                    SodnikZGS(
                      sodnikId: obstojeci?.sodnikId ?? '${DateTime.now().microsecondsSinceEpoch}',
                      ime: imeC.text.trim(),
                      priimek: priimekC.text.trim(),
                      enota: enotaC.text.trim(),
                      vloga: vloga,
                      discipline: izbraneDisc.toList(),
                      podpisBase64: podpis,
                      ipNaslov: obstojeci?.ipNaslov ?? '',
                      zadnjiPing: obstojeci?.zadnjiPing,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
    imeC.dispose();
    priimekC.dispose();
    enotaC.dispose();

    if (rezultat != null) {
      provider.dodajAliPosodobiSodnika(rezultat);
    }
  }

  // Odpre modalni dialog z enotno QR kodo za konkretnega sodnika ZGS.
  Future<void> _pokaziQrSodnika(BuildContext context, SodnikZGS s) async {
    final payload = provider.server.buildJudgeQrPayload(sodnik: s);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.qr_code_2_rounded),
            const SizedBox(width: 8),
            Expanded(child: Text('Enotna QR koda: ${s.polnoIme}')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NativeQrCodeWidget(data: payload, size: 210),
            const SizedBox(height: 12),
            Text(
              'Enota (OE): ${s.enota}\nWi-Fi: ${provider.server.hotspot.ssid}\nStrežnik: ${provider.server.currentIp}:${provider.server.port} • PIN ${provider.server.securityPin}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Zapri'),
          ),
        ],
      ),
    );
  }

  // Dialog za dodajanje ali urejanje delavca/redarja (Oseba); kliče provider.dodajDelavca oz. posodobiDelavca.
  Future<void> _pokaziDialogDelavec(BuildContext context, {Oseba? obstojeci}) async {
    final imeC = TextEditingController(text: obstojeci?.ime ?? '');
    final vlogaC = TextEditingController(text: obstojeci?.vlogaPripis ?? 'Redar');
    final res = await showDialog<Oseba>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(obstojeci == null ? 'Dodaj delavca / redarja' : 'Uredi delavca / redarja'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: imeC,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Ime in priimek *', prefixIcon: Icon(Icons.person)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: vlogaC,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Vloga (npr. Redar, Novinar, Tehnični delavec)', prefixIcon: Icon(Icons.badge)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Prekliči')),
          FilledButton(
            onPressed: () {
              if (imeC.text.trim().isNotEmpty) {
                Navigator.pop(
                  c,
                  Oseba(
                    id: obstojeci?.id ?? '${DateTime.now().microsecondsSinceEpoch}',
                    ime: imeC.text.trim(),
                    vlogaPripis: vlogaC.text.trim(),
                  ),
                );
              }
            },
            child: const Text('Shrani'),
          ),
        ],
      ),
    );
    imeC.dispose();
    vlogaC.dispose();

    if (res != null) {
      if (obstojeci == null) {
        provider.dodajDelavca(res);
      } else {
        provider.posodobiDelavca(res);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = EditorialPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Tabela Sodniki ZGS (prikazuje status povezave prek zadnjiPing < 5 min, dodeljene discipline in podpis)
        TacticalCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.gavel_rounded, color: cs.primary, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sodniki ZGS (${tekma.sodnikiZgs.length})',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Samodejno se polni ob prijavi telefona ZGS-Sodnik ali z ročnim vnosom',
                          style: TextStyle(fontSize: 12, color: pal.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.person_add),
                    label: const Text('Dodaj sodnika ZGS'),
                    onPressed: () => _pokaziDialogSodnik(context),
                  ),
                ],
              ),
              const Divider(height: 22),
              if (tekma.sodnikiZgs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text('Še ni vpisanih sodnikov ZGS.', style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey)),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(cs.primary.withValues(alpha: 0.1)),
                    columns: const [
                      DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Ime in priimek', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Enota ZGS', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Vloga', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Dodeljene discipline', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Podpis', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Dejanja', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: tekma.sodnikiZgs.map((s) {
                      final hasSig = SignatureDisplayWidget.hasValidSignature(s.podpisBase64);
                      final pingStr = s.zadnjiPing != null
                          ? '${s.zadnjiPing!.hour.toString().padLeft(2, '0')}:${s.zadnjiPing!.minute.toString().padLeft(2, '0')}:${s.zadnjiPing!.second.toString().padLeft(2, '0')}'
                          : 'Ročni vnos';
                      return DataRow(
                        cells: [
                          DataCell(
                            TacticalStatusBadge(
                              label: s.jeAktivnoPovezan ? 'Povezan ($pingStr)' : pingStr,
                              color: s.jeAktivnoPovezan ? Colors.green : Colors.grey,
                              icon: s.jeAktivnoPovezan ? Icons.wifi : Icons.person_pin,
                            ),
                          ),
                          DataCell(Text(s.polnoIme, style: const TextStyle(fontWeight: FontWeight.bold))),
                          DataCell(Text(s.enota)),
                          DataCell(Text(s.vloga)),
                          DataCell(
                            Wrap(
                              spacing: 4,
                              children: s.discipline.isEmpty
                                  ? [const Text('-', style: TextStyle(color: Colors.grey))]
                                  : s.discipline
                                      .map(
                                        (d) => Chip(
                                          label: Text(kDisciplineKratkiNazivi[d] ?? d, style: const TextStyle(fontSize: 11)),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      )
                                      .toList(),
                            ),
                          ),
                          DataCell(
                            hasSig
                                ? Container(
                                    width: 72,
                                    height: 30,
                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                                    child: SignatureDisplayWidget(rawSignature: s.podpisBase64),
                                  )
                                : const Text('-', style: TextStyle(color: Colors.grey)),
                          ),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Enotna QR koda',
                                  icon: Icon(Icons.qr_code_2_rounded, color: cs.primary, size: 20),
                                  onPressed: () => _pokaziQrSodnika(context, s),
                                ),
                                IconButton(
                                  tooltip: 'Uredi',
                                  icon: const Icon(Icons.edit_outlined, size: 19),
                                  onPressed: () => _pokaziDialogSodnik(context, obstojeci: s),
                                ),
                                IconButton(
                                  tooltip: 'Odstrani',
                                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 19),
                                  onPressed: () => provider.odstraniSodnika(s),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Seznam Delavci in redarji (oštevilčen od 1 naprej; izvozi se na dno glavnega lista v Excelu)
        TacticalCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.engineering_rounded, color: cs.primary, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Delavci in redarji (${tekma.delavci.length})',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Oštevilčen seznam se samodejno izvozi na dno glavnega lista v Excelu',
                          style: TextStyle(fontSize: 12, color: pal.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Dodaj delavca'),
                    onPressed: () => _pokaziDialogDelavec(context),
                  ),
                ],
              ),
              const Divider(height: 22),
              if (tekma.delavci.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text('Seznam delavcev in redarjev je prazen.', style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey)),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: tekma.delavci.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final d = tekma.delavci[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: cs.primary.withValues(alpha: 0.14),
                        child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.bold, color: cs.primary)),
                      ),
                      title: Text(d.ime, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(d.vlogaPripis.isEmpty ? 'Redar / Delavec' : d.vlogaPripis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _pokaziDialogDelavec(context, obstojeci: d),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () => provider.odstraniDelavca(d),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
