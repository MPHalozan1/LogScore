// ============================================================================
// FILE: lib/frontend/screens/home_screen.dart
// ROLE: Začetni zaslon aplikacije SK-Evidenca (ZacetniZaslon) z zavihkoma
//       Nedavna tekmovanja in Arhiv tekmovanj (filtrirano po isArchived) ter
//       zaslon za pripravo novega tekmovanja (NovaTekmaZaslon) z izbiro profila
//       pravilnika (TipTekmovanja), prijavo tekmovalcev in žrebom štartnih št.
// LAYER & APP: SK-Evidenca, Frontend (Screens)
// INBOUND CONNECTIONS:
//   - lib/main.dart (GozdarskaAplikacija.home -> ZacetniZaslon)
// OUTBOUND CONNECTIONS:
//   - lib/backend/tekmovanje_provider.dart (zgodovina, odpriTekmovanje, izbrisiTekmovanje, spremeniStatusArhiva, naslednjaProstaStartnaStevilka, ustvariNovoTekmovanje)
//   - lib/backend/models.dart (Tekmovanje, Tekmovalec, KonfiguracijaTekmovanja.drzavno/lokalno)
//   - lib/backend/pravilnik_presets.dart (TipTekmovanja)
//   - lib/frontend/dialogs/competitor_registration_dialog.dart (CompetitorRegistrationDialog)
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca)
//   - lib/frontend/widgets/custom_title_bar.dart (CustomWindowTitleBar)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.tabular)
// CROSS-APP LINKS: Izbrani TipTekmovanja in KonfiguracijaTekmovanja se po
//   odprtju nadzorne plošče posredujeta telefonom ZGS-Sodnik preko GET /api/tekma.
// ============================================================================
//**************
// lib/frontend/screens/home_screen.dart *
// Začetni zaslon aplikacije SK-Evidenca (LogScore) z nedavnimi *
// in arhiviranimi tekmovanji ter zaslonom za pripravo nove tekme *
//**************

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../dialogs/competitor_registration_dialog.dart';
import '../theme.dart';
import '../widgets/custom_title_bar.dart';
import '../widgets/tactical_widgets.dart';
import 'dashboard_screen.dart';

// Korenski začetni zaslon SK-Evidenca z dvema zavihkoma (Nedavna / Arhiv).
// Opazuje TekmovanjeProvider.zgodovina in odpira NadzornaPlosca ali NovaTekmaZaslon.
class ZacetniZaslon extends StatelessWidget {
  const ZacetniZaslon({super.key});

  // Prikaže potrditveni dialog za trajni izbris tekmovanja; ob potrditvi pokliče provider.izbrisiTekmovanje(t).
  Future<void> _potrdiBrisanje(BuildContext context, Tekmovanje t, TekmovanjeProvider provider) async {
    final potrdi = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Trajno izbriši tekmovanje?'),
        content: const Text('Tega dejanja ni mogoče razveljaviti. Vsi rezultati in zapisniki bodo trajno izbrisani.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Prekliči')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Izbriši'),
          ),
        ],
      ),
    );
    if (potrdi == true) {
      provider.izbrisiTekmovanje(t);
    }
  }

  // Zgradi seznam kartic tekmovanj za aktivni zavihek (nedavna ali arhiv).
  // Klik na kartico nastavi aktivnoTekmovanje prek provider.odpriTekmovanje(t) in odpre NadzornaPlosca;
  // meni s tremi pikami omogoča arhiviranje/odarhiviranje (spremeniStatusArhiva) in brisanje.
  Widget _zgradiSeznamTekmovanj(
    List<Tekmovanje> tekmovanja,
    BuildContext context,
    TekmovanjeProvider provider,
  ) {
    final pal = EditorialPalette.of(context);
    if (tekmovanja.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forest_outlined, size: 56, color: pal.primary.withValues(alpha: 0.4)),
            const SizedBox(height: 12),
            Text(
              'Seznam tekmovanj je prazen.',
              style: TextStyle(fontSize: 15.5, color: pal.textSecondary),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: tekmovanja.length,
      itemBuilder: (context, index) {
        final t = tekmovanja[index];
        final k = t.konfiguracija;
        final jeDrzavno = k.tip == TipTekmovanja.drzavno;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: TacticalCard(
            onTap: () {
              provider.odpriTekmovanje(t);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const NadzornaPlosca()));
            },
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              leading: CircleAvatar(
                radius: 22,
                backgroundColor: pal.primary.withValues(alpha: 0.12),
                child: Icon(Icons.emoji_events_outlined, color: pal.primary, size: 22),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${k.nazivTekmovanja} (${t.datum.day}.${t.datum.month}.${t.datum.year})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TacticalTheme.tabular(
                        const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TacticalStatusBadge(
                    label: jeDrzavno ? 'DRŽAVNO ZGS' : 'LOKALNO / SK',
                    color: jeDrzavno ? pal.warning : pal.primary,
                  ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  '${k.organizator} • ${k.kraj}  |  Tekmovalcev: ${t.tekmovalci.length}  •  Sodnikov: ${t.sodnikiZgs.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacticalTheme.tabular(TextStyle(fontSize: 13, color: pal.textSecondary)),
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_forward_ios_rounded, size: 15, color: pal.primary),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, color: pal.textSecondary),
                    tooltip: 'Možnosti',
                    onSelected: (value) {
                      if (value == 'delete') {
                        _potrdiBrisanje(context, t, provider);
                      } else if (value == 'archive') {
                        provider.spremeniStatusArhiva(t, true);
                      } else if (value == 'unarchive') {
                        provider.spremeniStatusArhiva(t, false);
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (!t.isArchived) const PopupMenuItem(value: 'archive', child: Text('Premakni v arhiv')),
                      if (t.isArchived) const PopupMenuItem(value: 'unarchive', child: Text('Vrni med nedavna')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Izbriši tekmovanje', style: TextStyle(color: pal.danger, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TekmovanjeProvider>();
    final pal = EditorialPalette.of(context);
    // Ločitev zgodovine na aktivna/nedavna tekmovanja in arhiv (samodejno arhiviranje >180 dni v providerju).
    final aktivna = provider.zgodovina.where((t) => !t.isArchived).toList();
    final arhiv = provider.zgodovina.where((t) => t.isArchived).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(
          children: [
            const CustomWindowTitleBar(title: 'SK-EVIDENCA • LOGSCORE — EVIDENCA TEKMOVANJ'),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    children: [
                      const SizedBox(height: 22),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TacticalCard(
                          padding: const EdgeInsets.all(22),
                          child: LayoutBuilder(
                            builder: (ctx, c) {
                              final narrow = c.maxWidth < 680;
                              final cta = FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                                ),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const NovaTekmaZaslon()),
                                ),
                                icon: const Icon(Icons.add_circle_outline),
                                label: const Text('USTVARI NOVO TEKMO', style: TextStyle(fontWeight: FontWeight.w700)),
                              );
                              final info = Row(
                                children: [
                                  Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: pal.primary,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(Icons.forest_rounded, size: 30, color: Colors.white),
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'LOGSCORE — SK-EVIDENCA',
                                          style: TextStyle(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.4,
                                            color: pal.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Urejen sistem za vodenje gozdarskih tekmovanj strojnih krožkov, digitalne prijave, živo sinhronizacijo s telefoni ZGS-Sodnik in uradni Excel/PDF izvoz.',
                                          style: TextStyle(fontSize: 13.5, color: pal.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                              if (narrow) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [info, const SizedBox(height: 14), cta],
                                );
                              }
                              return Row(children: [Expanded(child: info), const SizedBox(width: 16), cta]);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TabBar(
                        labelColor: pal.primary,
                        unselectedLabelColor: pal.textSecondary,
                        indicatorColor: pal.primary,
                        tabs: [
                          Tab(text: 'NEDAVNA TEKMOVANJA (${aktivna.length})', icon: const Icon(Icons.history)),
                          Tab(text: 'ARHIV TEKMOVANJ (${arhiv.length})', icon: const Icon(Icons.inventory_2_outlined)),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _zgradiSeznamTekmovanj(aktivna, context, provider),
                            _zgradiSeznamTekmovanj(arhiv, context, provider),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

//**************
// Zaslon za pripravo novega tekmovanja, izbiro profila pravilnika
// (TipTekmovanja.lokalno ali drzavno), datuma, kraja ter digitalno
// prijavo začetnih tekmovalcev pred zagonom NadzornaPlosca.
//**************
class NovaTekmaZaslon extends StatefulWidget {
  const NovaTekmaZaslon({super.key});

  @override
  State<NovaTekmaZaslon> createState() => _NovaTekmaZaslonState();
}

class _NovaTekmaZaslonState extends State<NovaTekmaZaslon> {
  DateTime izbranDatum = DateTime.now();
  TipTekmovanja _tip = TipTekmovanja.lokalno;
  PredlogaPravil? _izbranaPredloga;
  final TextEditingController _nazivC = TextEditingController(text: 'Gozdarsko tekmovanje strojnih krožkov');
  final TextEditingController _organizatorC = TextEditingController(text: 'Strojni krožek Žetalanec');
  final TextEditingController _krajC = TextEditingController(text: 'Žetale');
  bool _izzrebajStevilke = true;
  final List<Tekmovalec> zacasniTekmovalci = [];

  @override
  void dispose() {
    _nazivC.dispose();
    _organizatorC.dispose();
    _krajC.dispose();
    super.dispose();
  }

  // Odpre 3-stopenjski CompetitorRegistrationDialog za dodajanje tekmovalca v začasni seznam pred kreiranjem tekme.
  Future<void> _dodajTekmovalcaDigitalno() async {
    final provider = context.read<TekmovanjeProvider>();
    final konfig = _sestaviKonfiguracijo();
    final res = await showDialog<Tekmovalec>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CompetitorRegistrationDialog(
        datumTekme: izbranDatum,
        konfiguracija: konfig,
        obstojeciTekmovalci: zacasniTekmovalci,
        predlaganaStartnaSt: provider.naslednjaProstaStartnaStevilka(zacasniTekmovalci),
      ),
    );
    if (res != null) {
      setState(() => zacasniTekmovalci.add(res));
    }
  }

  // Sestavi začetno KonfiguracijaTekmovanja glede na izbrani TipTekmovanja (.drzavno zaklene pravila ZGS/IALC 2022).
  KonfiguracijaTekmovanja _sestaviKonfiguracijo() {
    if (_izbranaPredloga != null) {
      return _izbranaPredloga!.konfiguracija.copyWith(
        tip: _tip,
        nazivTekmovanja: _nazivC.text.trim(),
        organizator: _organizatorC.text.trim(),
        kraj: _krajC.text.trim(),
      );
    }
    if (_tip == TipTekmovanja.drzavno) {
      return KonfiguracijaTekmovanja.drzavno(
        naziv: _nazivC.text.trim(),
        organizator: _organizatorC.text.trim(),
        kraj: _krajC.text.trim(),
      );
    }
    return KonfiguracijaTekmovanja.lokalno(
      naziv: _nazivC.text.trim(),
      organizator: _organizatorC.text.trim(),
      kraj: _krajC.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final predloge = context.watch<TekmovanjeProvider>().predlogePravil;
    return Scaffold(
      body: Column(
        children: [
          const CustomWindowTitleBar(title: 'SK-EVIDENCA • PRIPRAVA NOVEGA TEKMOVANJA'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Row(
                      children: [
                        IconButton.outlined(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 12),
                        const Text('Priprava novega gozdarskega tekmovanja', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TacticalCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Osnovne nastavitve in profil pravilnika', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          const SizedBox(height: 12),
                          SegmentedButton<TipTekmovanja>(
                            segments: const [
                              ButtonSegment(
                                value: TipTekmovanja.lokalno,
                                icon: Icon(Icons.tune),
                                label: Text('Lokalno / Strojni krožek'),
                              ),
                              ButtonSegment(
                                value: TipTekmovanja.drzavno,
                                icon: Icon(Icons.lock),
                                label: Text('Državno (ZGS / IALC 2022)'),
                              ),
                            ],
                            selected: {_tip},
                            onSelectionChanged: (sel) => setState(() {
                              _tip = sel.first;
                              if (_tip == TipTekmovanja.drzavno &&
                                  _izbranaPredloga?.konfiguracija.tip != TipTekmovanja.drzavno) {
                                _izbranaPredloga = null;
                              }
                            }),
                          ),
                          if (predloge.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text('Predloga:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                ...predloge.map((p) {
                                  final sel = _izbranaPredloga?.id == p.id;
                                  return ChoiceChip(
                                    label: Text(p.imePredloge),
                                    selected: sel,
                                    onSelected: (v) {
                                      setState(() {
                                        _izbranaPredloga = v ? p : null;
                                        if (v) {
                                          _tip = p.konfiguracija.tip;
                                        }
                                      });
                                    },
                                  );
                                }),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          LayoutBuilder(
                            builder: (ctx, c) {
                              final datePickerField = InkWell(
                                onTap: () async {
                                  final pick = await showDatePicker(
                                    context: context,
                                    initialDate: izbranDatum,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2100),
                                  );
                                  if (pick != null) setState(() => izbranDatum = pick);
                                },
                                child: InputDecorator(
                                  decoration: const InputDecoration(labelText: 'Datum tekme', prefixIcon: Icon(Icons.calendar_month)),
                                  child: Text('${izbranDatum.day}.${izbranDatum.month}.${izbranDatum.year}'),
                                ),
                              );
                              if (c.maxWidth < 700) {
                                return Column(
                                  children: [
                                    TextField(controller: _nazivC, decoration: const InputDecoration(labelText: 'Naziv tekmovanja')),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(child: TextField(controller: _organizatorC, decoration: const InputDecoration(labelText: 'Organizator'))),
                                        const SizedBox(width: 10),
                                        Expanded(child: TextField(controller: _krajC, decoration: const InputDecoration(labelText: 'Kraj'))),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    datePickerField,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(flex: 3, child: TextField(controller: _nazivC, decoration: const InputDecoration(labelText: 'Naziv tekmovanja'))),
                                  const SizedBox(width: 10),
                                  Expanded(flex: 2, child: TextField(controller: _organizatorC, decoration: const InputDecoration(labelText: 'Organizator'))),
                                  const SizedBox(width: 10),
                                  Expanded(flex: 2, child: TextField(controller: _krajC, decoration: const InputDecoration(labelText: 'Kraj'))),
                                  const SizedBox(width: 10),
                                  Expanded(flex: 2, child: datePickerField),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Prijavljeni tekmovalci (${zacasniTekmovalci.length}):', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        FilledButton.icon(
                          icon: const Icon(Icons.person_add),
                          label: const Text('Digitalna prijava tekmovalca'),
                          onPressed: _dodajTekmovalcaDigitalno,
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    if (zacasniTekmovalci.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            'Seznam je prazen. Dodaj tekmovalce zdaj ali pa ustvari prazno tekmo in jih dodajaj na terenu.',
                            style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: zacasniTekmovalci.map((t) {
                        return InputChip(
                          avatar: CircleAvatar(
                            backgroundColor: cs.primary,
                            foregroundColor: Colors.white,
                            child: Text('${t.startnaSt}', style: const TextStyle(fontSize: 11)),
                          ),
                          label: Text(
                            '${t.ime} ${t.priimek} ${t.ekipa.isNotEmpty ? "(${t.ekipa})" : ""} • ${t.izjavaPodpisana ? "Izjava OK" : "Brez izjave"}',
                          ),
                          deleteIcon: const Icon(Icons.cancel, size: 18),
                          onDeleted: () => setState(() => zacasniTekmovalci.remove(t)),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    SwitchListTile(
                      value: _izzrebajStevilke,
                      title: const Text('Naključno izžrebaj štartne številke ob zagonu tekmovanja'),
                      subtitle: const Text('Če izklopite, se ohranijo ročno vpisane štartne številke.'),
                      onChanged: (v) => setState(() => _izzrebajStevilke = v),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 54,
                      child: FilledButton.icon(
                        icon: Icon(_izzrebajStevilke ? Icons.shuffle : Icons.rocket_launch),
                        label: Text(
                          _izzrebajStevilke && zacasniTekmovalci.isNotEmpty
                              ? 'ZAKLJUČI PRIJAVO IN IZŽREBAJ ŠTARTNE ŠTEVILKE'
                              : 'ODPRI NADZORNO PLOŠČO TEKMOVANJA',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        // Ustvari tekmovanje prek TekmovanjeProvider.ustvariNovoTekmovanje (po želji naključno premeša startnaSt)
                        // in zamenja trenutni zaslon z NadzornaPlosca.
                        onPressed: () {
                          context.read<TekmovanjeProvider>().ustvariNovoTekmovanje(
                                izbranDatum,
                                [],
                                [],
                                zacasniTekmovalci,
                                konfiguracija: _sestaviKonfiguracijo(),
                                izzrebajStartneStevilke: _izzrebajStevilke,
                              );
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (_) => const NadzornaPlosca()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
