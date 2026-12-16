// ============================================================================
// FILE: lib/frontend/screens/vnos_tab.dart
// ROLE: Delovni zavihek za vnos točk in časov po vseh 6 disciplinah (+ opcijska
//       ocena teže hloda), iskanje in filtriranje tekmovalcev, menjavo štartnih
//       številk, urejanje digitalnih prijav/tehničnih pregledov, pregled
//       elektronskih zapisnikov, izvoz osebnega PDF kartona in pošiljanje po
//       Gmailu preko url_launcher.
// LAYER & APP: SK-Evidenca, Frontend (Tab Screen)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca, NavigationRail indeks 0)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovanje, Tekmovalec)
//   - lib/backend/pravilnik_presets.dart (jeTekmovalecGost, kategorijaNaziv)
//   - lib/backend/tekmovanje_provider.dart (naslednjaProstaStartnaStevilka, dodajTekmovalca, posodobiTekmovalca, odstraniTekmovalcaIzTekme, zamenjajStartneStevilke, posodobiPodatke, izvoziPDFZaTekmovalca)
//   - lib/frontend/dialogs/competitor_registration_dialog.dart (CompetitorRegistrationDialog)
//   - lib/frontend/dialogs/zapisnik_detail_dialog.dart (ZapisnikDetailDialog)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge, AnimatedScoreCounter)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.tabular)
//   - package:url_launcher/url_launcher.dart (launchUrl za Gmail compose)
// CROSS-APP LINKS:
//   - Prikazuje opozorilo za izgubo obračanja letve (izgubljenoObracanjeLetve)
//     in število zapisnikov, ki jih pošlje ZGS-Sodnik na POST /api/rezultat;
//     ročni vnosi tukaj se preko TekmovanjeProvider.posodobiPodatke() odrazijo
//     v GET /api/tekmovalci in v Live TV.
// ============================================================================
//**************
// lib/frontend/screens/vnos_tab.dart *
// Zavihek za vnos točk in časov tekmovalcev ter hiter pregled *
// statusa digitalnih prijav (izjava, prva pomoč, skupina žage, *
// zapisniki ZGS-Sodnik) brez izgubljanja fokusa vnosnih polj *
//**************

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../dialogs/competitor_registration_dialog.dart';
import '../dialogs/zapisnik_detail_dialog.dart';
import '../theme.dart';
import '../widgets/tactical_widgets.dart';

// 5 hitrih filtrov seznama tekmovalcev v zavihku Vnos.
enum _FilterVnosa { vsi, manjkaIzjava, manjkaPrvaPomoc, gostje, sZapisniki }

// Glavni zavihek za evidentiranje tekmovalcev in sprotno urejanje točk/časov.
class ZavihekVnos extends StatefulWidget {
  final Tekmovanje tekma;
  final TekmovanjeProvider provider;

  const ZavihekVnos({super.key, required this.tekma, required this.provider});

  @override
  State<ZavihekVnos> createState() => _ZavihekVnosState();
}

class _ZavihekVnosState extends State<ZavihekVnos> {
  String _iskalniNiz = '';
  _FilterVnosa _filter = _FilterVnosa.vsi;
  // Množica ID-jev razširjenih kartic tekmovalcev; ločena od stanja Providerja, da se ob vnosu točk kartica ne zapre.
  final Set<String> _odprtiIds = {};

  // Odpre 3-stopenjski CompetitorRegistrationDialog za novo prijavo (obstojeci == null) ali urejanje;
  // rezultat zapiše prek provider.dodajTekmovalca oz. provider.posodobiTekmovalca.
  Future<void> _odpriRegistracijskiDialog(BuildContext context, {Tekmovalec? obstojeci}) async {
    final res = await showDialog<Tekmovalec>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CompetitorRegistrationDialog(
        obstojeci: obstojeci,
        datumTekme: widget.tekma.datum,
        konfiguracija: widget.tekma.konfiguracija,
        obstojeciTekmovalci: widget.tekma.tekmovalci,
        predlaganaStartnaSt: widget.provider.naslednjaProstaStartnaStevilka(),
      ),
    );
    if (res != null) {
      if (obstojeci == null) {
        widget.provider.dodajTekmovalca(res);
      } else {
        widget.provider.posodobiTekmovalca(res);
      }
    }
  }

  // Potrditveni dialog pred trajnim izbrisom tekmovalca iz aktivne tekme (provider.odstraniTekmovalcaIzTekme).
  void _potrdiOdstranitev(BuildContext context, Tekmovalec t) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Odstrani tekmovalca?'),
        content: Text('Res želiš trajno izbrisati tekmovalca ${t.ime} ${t.priimek}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Prekliči')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () {
              widget.provider.odstraniTekmovalcaIzTekme(t.id);
              Navigator.pop(c);
            },
            child: const Text('Izbriši'),
          ),
        ],
      ),
    );
  }

  // Dialog za zamenjavo štartne številke ob kliku na krog s številko; če je nova številka zasedena,
  // ju provider.zamenjajStartneStevilke atomarno zamenja med tekmovalcema.
  Future<void> _pokaziDialogZaMenjavo(
    BuildContext context,
    String tekmovalecId,
    int trenutnaSt,
  ) async {
    final stCtrl = TextEditingController(text: trenutnaSt.toString());
    try {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Menjava štartne številke'),
          content: TextField(
            controller: stCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Nova štartna številka'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Prekliči')),
            FilledButton(
              onPressed: () {
                final nova = int.tryParse(stCtrl.text) ?? trenutnaSt;
                widget.provider.zamenjajStartneStevilke(tekmovalecId, nova);
                Navigator.pop(c);
              },
              child: const Text('Zamenjaj'),
            ),
          ],
        ),
      );
    } finally {
      stCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = EditorialPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final konfig = widget.tekma.konfiguracija;

    // Vedno uredi po startnaSt naraščajoče, nato uporabi iskalni niz in enega izmed 5 filtrov _FilterVnosa.
    List<Tekmovalec> sortiraniZavnos = List.from(widget.tekma.tekmovalci)
      ..sort((a, b) => a.startnaSt.compareTo(b.startnaSt));

    if (_iskalniNiz.isNotEmpty) {
      final q = _iskalniNiz.toLowerCase().trim();
      sortiraniZavnos = sortiraniZavnos.where((t) {
        final polnoIme = '${t.ime} ${t.priimek}'.toLowerCase();
        return polnoIme.contains(q) ||
            t.ekipa.toLowerCase().contains(q) ||
            t.startnaSt.toString() == q;
      }).toList();
    }

    switch (_filter) {
      case _FilterVnosa.manjkaIzjava:
        sortiraniZavnos = sortiraniZavnos.where((t) => !t.izjavaPodpisana).toList();
        break;
      case _FilterVnosa.manjkaPrvaPomoc:
        sortiraniZavnos = sortiraniZavnos.where((t) => !t.imaPrvoPomoc).toList();
        break;
      case _FilterVnosa.gostje:
        sortiraniZavnos = sortiraniZavnos.where((t) => jeTekmovalecGost(t, konfig)).toList();
        break;
      case _FilterVnosa.sZapisniki:
        sortiraniZavnos = sortiraniZavnos.where((t) => t.zapisniki.isNotEmpty).toList();
        break;
      case _FilterVnosa.vsi:
        break;
    }

    final stBrezIzjave = widget.tekma.tekmovalci.where((t) => !t.izjavaPodpisana).length;
    final stBrezPomoci = widget.tekma.tekmovalci.where((t) => !t.imaPrvoPomoc).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Hitri filter po imenu, priimku, ekipi ali štartni številki...',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _iskalniNiz = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.medical_services_outlined, size: 18),
                    label: const Text('Prva pomoč'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                    ),
                    onPressed: () {
                      final s = widget.provider.server;
                      launchUrl(
                        Uri.parse('http://127.0.0.1:${s.port}/prva-pomoc?pin=${s.securityPin}'),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('Digitalna prijava tekmovalca'),
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15)),
                    onPressed: () => _odpriRegistracijskiDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('Vsi (${widget.tekma.tekmovalci.length})'),
                      selected: _filter == _FilterVnosa.vsi,
                      onSelected: (_) => setState(() => _filter = _FilterVnosa.vsi),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Manjka izjava ($stBrezIzjave)'),
                      selected: _filter == _FilterVnosa.manjkaIzjava,
                      selectedColor: Colors.red.withValues(alpha: 0.25),
                      onSelected: (_) => setState(() => _filter = _FilterVnosa.manjkaIzjava),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Brez 1. pomoči ($stBrezPomoci)'),
                      selected: _filter == _FilterVnosa.manjkaPrvaPomoc,
                      selectedColor: Colors.orange.withValues(alpha: 0.25),
                      onSelected: (_) => setState(() => _filter = _FilterVnosa.manjkaPrvaPomoc),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Gostujoči'),
                      selected: _filter == _FilterVnosa.gostje,
                      onSelected: (_) => setState(() => _filter = _FilterVnosa.gostje),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Z zapisniki ZGS'),
                      selected: _filter == _FilterVnosa.sZapisniki,
                      onSelected: (_) => setState(() => _filter = _FilterVnosa.sZapisniki),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 30),
            itemCount: sortiraniZavnos.length,
            itemBuilder: (context, index) {
              final t = sortiraniZavnos[index];
              final bool jeOdprt = _odprtiIds.contains(t.id);
              final bool opozoriloBlok = !t.izjavaPodpisana || !t.imaPrvoPomoc || t.blokiranNastop;

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                child: TacticalCard(
                  borderColor: opozoriloBlok ? Colors.redAccent.withValues(alpha: 0.6) : null,
                  child: Column(
                    children: [
                      ListTile(
                        onTap: () {
                          setState(() {
                            if (jeOdprt) {
                              _odprtiIds.remove(t.id);
                            } else {
                              _odprtiIds.add(t.id);
                            }
                          });
                        },
                        leading: GestureDetector(
                          onTap: () => _pokaziDialogZaMenjavo(context, t.id, t.startnaSt),
                          child: Tooltip(
                            message: 'Klikni za menjavo štartne številke',
                            child: CircleAvatar(
                              backgroundColor: opozoriloBlok ? Colors.red.shade700 : cs.primary,
                              foregroundColor: Colors.white,
                              radius: 22,
                              child: Text('${t.startnaSt}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                            ),
                          ),
                        ),
                        title: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${t.ime} ${t.priimek} ${t.ekipa.isNotEmpty ? "(${t.ekipa})" : ""}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            TacticalStatusBadge(
                              label: t.izjavaPodpisana ? 'IZJAVA DA' : 'BREZ IZJAVE!',
                              color: t.izjavaPodpisana ? Colors.green : Colors.redAccent,
                              icon: t.izjavaPodpisana ? Icons.verified : Icons.warning,
                            ),
                            TacticalStatusBadge(
                              label: t.imaPrvoPomoc ? '1. POMOČ OK' : 'NI 1. POMOČI',
                              color: t.imaPrvoPomoc ? Colors.teal : Colors.orange,
                              icon: Icons.medical_services_outlined,
                            ),
                            TacticalStatusBadge(
                              label: 'Sk. ${t.skupinaZage == 1 ? 'I' : 'II'} • ${t.steviloMatic}m',
                              color: cs.secondary,
                            ),
                            if (t.izgubljenoObracanjeLetve)
                              const TacticalStatusBadge(
                                label: 'OBR. LET. = 0t',
                                color: Colors.redAccent,
                                icon: Icons.gpp_maybe,
                                filled: true,
                              ),
                            if (t.zapisniki.isNotEmpty)
                              TacticalStatusBadge(
                                label: '${t.zapisniki.length} zapisn.',
                                color: Colors.blueAccent,
                                icon: Icons.description_outlined,
                                onTap: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => ZapisnikDetailDialog(tekmovalec: t, provider: widget.provider),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Skupaj točk: ', style: TextStyle(color: pal.primary, fontWeight: FontWeight.w600)),
                              AnimatedScoreCounter(
                                value: t.skupajTocke,
                                style: TextStyle(color: pal.primary, fontWeight: FontWeight.w900, fontSize: 15),
                              ),
                              Text(
                                '• Čas: ${t.skupajCas.toStringAsFixed(2)}s • ${kategorijaNaziv(t.kategorija)}',
                                style: TacticalTheme.tabular(TextStyle(fontSize: 12.5, color: pal.textSecondary)),
                              ),
                            ],
                          ),
                        ),
                        trailing: Icon(jeOdprt ? Icons.expand_less : Icons.expand_more),
                      ),

                      if (jeOdprt)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                          ),
                          child: Column(
                            children: [
                              if (t.izgubljenoObracanjeLetve)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.red.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.redAccent),
                                  ),
                                  child: Text(
                                    t.razlogIzgubeObrLetve,
                                    style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12.5),
                                  ),
                                ),
                                // Vrstica s 6 vnosnimi polji za discipline + opcijsko oceno teže hloda;
                                // vsaka sprememba takoj posodobi model Tekmovalec in kliče provider.posodobiPodatke().
                                Wrap(
                                  spacing: 14,
                                runSpacing: 14,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (konfig.jeDisciplinaAktivna('obr_letve'))
                                    VnosDisciplinePolje(
                                      label: 'Obračanje letve',
                                      tocke: t.obrLetve,
                                      cas: t.casObrLetve,
                                      onTockeChanged: (v) {
                                        t.obrLetve = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                      onCasChanged: (v) {
                                        t.casObrLetve = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                  if (konfig.jeDisciplinaAktivna('komb_rez'))
                                    VnosDisciplinePolje(
                                      label: 'Kombiniran rez',
                                      tocke: t.kombRez,
                                      cas: t.casKombRez,
                                      onTockeChanged: (v) {
                                        t.kombRez = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                      onCasChanged: (v) {
                                        t.casKombRez = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                  if (konfig.jeDisciplinaAktivna('prec_rez'))
                                    VnosDisciplinePolje(
                                      label: 'Precizni rez',
                                      tocke: t.precRez,
                                      cas: t.casPrecRez,
                                      onTockeChanged: (v) {
                                        t.precRez = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                      onCasChanged: (v) {
                                        t.casPrecRez = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                  if (konfig.jeDisciplinaAktivna('zasek'))
                                    VnosDisciplinePolje(
                                      label: 'Zasek',
                                      tocke: t.zasek,
                                      cas: t.casZasek,
                                      onTockeChanged: (v) {
                                        t.zasek = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                      onCasChanged: (v) {
                                        t.casZasek = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                  if (konfig.jeDisciplinaAktivna('klescenje'))
                                    VnosDisciplinePolje(
                                      label: 'Kleščenje',
                                      tocke: t.klescenje,
                                      cas: t.casKlescenje,
                                      onTockeChanged: (v) {
                                        t.klescenje = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                      onCasChanged: (v) {
                                        t.casKlescenje = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                  if (konfig.jeDisciplinaAktivna('balon'))
                                    VnosDisciplinePolje(
                                      label: 'Balon',
                                      tocke: t.balon,
                                      cas: t.casBalon,
                                      onTockeChanged: (v) {
                                        t.balon = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                      onCasChanged: (v) {
                                        t.casBalon = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                  if (konfig.vklopiOcenoTezeHloda)
                                    _VnosTezeHlodaPolje(
                                      vrednostKg: t.ocenaTezeHlodaKg,
                                      onChanged: (v) {
                                        t.ocenaTezeHlodaKg = v;
                                        widget.provider.posodobiPodatke();
                                      },
                                    ),
                                ],
                              ),
                              const Divider(height: 22),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  FilledButton.tonalIcon(
                                    icon: const Icon(Icons.assignment_ind_outlined),
                                    label: const Text('Digitalna prijava / Tehnični pregled'),
                                    onPressed: () => _odpriRegistracijskiDialog(context, obstojeci: t),
                                  ),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.description_outlined, color: Colors.blueAccent),
                                    label: Text('Zapisniki (${t.zapisniki.length})'),
                                    onPressed: () => showDialog<void>(
                                      context: context,
                                      builder: (_) => ZapisnikDetailDialog(tekmovalec: t, provider: widget.provider),
                                    ),
                                  ),
                                  // Izvozi osebni PDF karton preko provider.izvoziPDFZaTekmovalca(t) in prikaže pot v SnackBaru.
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.picture_as_pdf, color: Colors.orange),
                                    label: const Text('Osebni karton PDF'),
                                    onPressed: () async {
                                      final path = await widget.provider.izvoziPDFZaTekmovalca(t);
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(path != null ? 'PDF shranjen:\n$path' : 'Napaka pri shranjevanju PDF!'),
                                          backgroundColor: path != null ? Colors.green : Colors.red,
                                        ),
                                      );
                                    },
                                  ),
                                  // Najprej ustvari osebni PDF karton, nato v brskalniku odpre Gmail sestavljalnik z izpolnjenim prejemnikom in zadevo.
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.email, color: Colors.green),
                                    label: const Text('Pošlji Gmail'),
                                    onPressed: () async {
                                      if (t.email.isEmpty) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Tekmovalec nima vpisanega e-poštnega naslova.')),
                                        );
                                        return;
                                      }
                                      await widget.provider.izvoziPDFZaTekmovalca(t);
                                      if (!context.mounted) return;
                                      final dStr = '${widget.tekma.datum.day}.${widget.tekma.datum.month}.${widget.tekma.datum.year}';
                                      final subject = 'Rezultati gozdarsko tekmovanje - $dStr';
                                      final body =
                                          'Pozdravljeni,\n\nv priponki vam pošiljamo uradne rezultate tekmovanja.\n\nLep pozdrav,\n${konfig.organizator}';
                                      final uri = Uri.parse(
                                        'https://mail.google.com/mail/?view=cm&fs=1&to=${t.email}&su=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
                                      );
                                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                                    },
                                  ),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                    label: const Text('Odstrani', style: TextStyle(color: Colors.redAccent)),
                                    onPressed: () => _potrdiOdstranitev(context, t),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// Fokusno varno vnosno polje za revialno disciplino 'Ocena teže hloda' (kg).
// V didUpdateWidget osveži _ctrl.text samo kadar !_focus.hasFocus, zato zunanji prenosi
// (npr. iz ZGS-Sodnik ali rebuildi) med tipkanjem ne prepišejo besedila in ne podrejo kurzorja.
class _VnosTezeHlodaPolje extends StatefulWidget {
  final double? vrednostKg;
  final ValueChanged<double?> onChanged;

  const _VnosTezeHlodaPolje({required this.vrednostKg, required this.onChanged});

  @override
  State<_VnosTezeHlodaPolje> createState() => _VnosTezeHlodaPoljeState();
}

class _VnosTezeHlodaPoljeState extends State<_VnosTezeHlodaPolje> {
  late final TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.vrednostKg?.toString() ?? '');
  }

  @override
  void didUpdateWidget(covariant _VnosTezeHlodaPolje oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.vrednostKg != oldWidget.vrednostKg) {
      _ctrl.text = widget.vrednostKg?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 175,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          const Text('Ocena teže hloda', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            focusNode: _focus,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(
              labelText: 'Ocena (kg)',
              labelStyle: TextStyle(fontSize: 11),
              contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 6),
              isDense: true,
            ),
            onChanged: (v) {
              if (v.trim().isEmpty) {
                widget.onChanged(null);
              } else {
                widget.onChanged(double.tryParse(v.replaceAll(',', '.')));
              }
            },
          ),
        ],
      ),
    );
  }
}

//**************
// Gradnik VnosDisciplinePolje ohranja trajni TextEditingController
// in FocusNode za točke ter čas posamezne discipline.
// Namen: v didUpdateWidget posodobi besedilo samo takrat, ko polje NIMA fokusa
// (!hasFocus), kar prepreči skok kurzorja ali izgubo fokusa ob sprotnem
// klicu provider.posodobiPodatke() (notifyListeners) po vsaki vtipkani števki.
//**************
class VnosDisciplinePolje extends StatefulWidget {
  final String label;
  final int tocke;
  final double cas;
  final ValueChanged<int> onTockeChanged;
  final ValueChanged<double> onCasChanged;

  const VnosDisciplinePolje({
    super.key,
    required this.label,
    required this.tocke,
    required this.cas,
    required this.onTockeChanged,
    required this.onCasChanged,
  });

  @override
  State<VnosDisciplinePolje> createState() => _VnosDisciplinePoljeState();
}

class _VnosDisciplinePoljeState extends State<VnosDisciplinePolje> {
  late final TextEditingController _tockeCtrl;
  late final TextEditingController _casCtrl;
  final FocusNode _tockeFocus = FocusNode();
  final FocusNode _casFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _tockeCtrl = TextEditingController(text: widget.tocke == 0 ? '' : widget.tocke.toString());
    _casCtrl = TextEditingController(text: widget.cas == 0.0 ? '' : widget.cas.toString());
  }

  @override
  void didUpdateWidget(covariant VnosDisciplinePolje oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_tockeFocus.hasFocus && widget.tocke != oldWidget.tocke) {
      _tockeCtrl.text = widget.tocke == 0 ? '' : widget.tocke.toString();
    }
    if (!_casFocus.hasFocus && widget.cas != oldWidget.cas) {
      _casCtrl.text = widget.cas == 0.0 ? '' : widget.cas.toString();
    }
  }

  @override
  void dispose() {
    _tockeCtrl.dispose();
    _casCtrl.dispose();
    _tockeFocus.dispose();
    _casFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 180,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(widget.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _tockeCtrl,
                  focusNode: _tockeFocus,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Točke',
                    labelStyle: TextStyle(fontSize: 11),
                    contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    isDense: true,
                  ),
                  onChanged: (val) {
                    widget.onTockeChanged(int.tryParse(val) ?? 0);
                  },
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _casCtrl,
                  focusNode: _casFocus,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: const InputDecoration(
                    labelText: 'Čas (s)',
                    labelStyle: TextStyle(fontSize: 11),
                    contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    isDense: true,
                  ),
                  onChanged: (val) {
                    widget.onCasChanged(double.tryParse(val.replaceAll(',', '.')) ?? 0.0);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
