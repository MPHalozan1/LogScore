// ============================================================================
// FILE: zgs_sodnik/lib/frontend/domov_frontend.dart
// ROLE: Primary field hub screen (DomovZaslon) watching PovezavaProvider:
//       shows judge/connection status, offline sync queue flush action, active
//       competitor card (picker sheet, offline competitor creation, saw config),
//       and the filtered 6-discipline scoring grid with PDF report links.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/main.dart (_ZacetniUsmerjevalnik renders DomovZaslon as authenticated/skipped home)
//   - lib/frontend/povezava_frontend.dart (_PovezavaZaslonState navigates to DomovZaslon)
// OUTBOUND CONNECTIONS:
//   - lib/backend/povezava_backend.dart (PovezavaProvider.dodajAliUrediTekmovalcaLokalno,
//       posodobiTehnikoTekmovalca, posljiCakajoceRezultate, poveziInOsvezi, izberiTekmovalca,
//       pridobiZapisnik, togglePrikaziVseDiscipline, aktivneDiscipline)
//   - lib/backend/models.dart (TekmovalecModel, DisciplinaInfo)
//   - lib/frontend/povezava_frontend.dart (PovezavaZaslon)
//   - lib/frontend/pdf_porocila_frontend.dart (PdfPorocilaZaslon)
//   - All 6 discipline screens: ObracanjeLetveZaslon, KombiniranRezZaslon, PrecizniRezZaslon,
//     ZasekZaslon, KlescenjeZaslon, BalonZaslon
//   - lib/frontend/editorial_theme.dart (EditorialMobilePalette, EditorialMobileTheme.tabular)
// CROSS-APP LINKS:
//   - Consumes synced TekmovalecModel list & KonfiguracijaPravil from SK-Evidenca;
//     manual queue flush triggers POST /api/rezultat for queued payloads.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import 'balon_frontend.dart';
import 'editorial_theme.dart';
import 'klescenje_frontend.dart';
import 'kombiniran_rez_frontend.dart';
import 'obracanje_letve_frontend.dart';
import 'pdf_porocila_frontend.dart';
import 'povezava_frontend.dart';
import 'precizni_rez_frontend.dart';
import 'zasek_frontend.dart';

// Stateless main field hub reading all reactive state from PovezavaProvider.
// Hosts competitor selection, offline competitor creation, saw configuration,
// queue upload button, and routing to all 6 discipline scoring screens.
class DomovZaslon extends StatelessWidget {
  const DomovZaslon({super.key});

  // Odpre modalni dialog za dodajanje ali urejanje offline tekmovalca
  // s predlagano naslednjo prosto štartno številko, validacijo podvojene
  // štartne številke/imena ter stikalom osebne prve pomoči.
  Future<void> _odpriDodajLokalnegaTekmovalca(
    BuildContext context,
    PovezavaProvider provider, {
    TekmovalecModel? obstojeci,
  }) async {
    int naslednjaSt = 1;
    for (final t in provider.tekmovalci) {
      if (t.startnaSt >= naslednjaSt) {
        naslednjaSt = t.startnaSt + 1;
      }
    }
    final stCtrl = TextEditingController(
      text: '${obstojeci?.startnaSt ?? naslednjaSt}',
    );
    final imeCtrl = TextEditingController(text: obstojeci?.ime ?? '');
    final priimekCtrl = TextEditingController(text: obstojeci?.priimek ?? '');
    final ekipaCtrl = TextEditingController(text: obstojeci?.ekipa ?? '');
    int matici = obstojeci?.steviloMatic ?? 2;
    int skupina = obstojeci?.skupinaZage ?? 2;
    bool imaPrvoPomoc = obstojeci?.imaPrvoPomoc ?? true;
    String? napaka;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: Text(obstojeci != null ? 'Uredi tekmovalca' : 'Dodaj tekmovalca (Offline)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: stCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Štartna številka',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: imeCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Ime *',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priimekCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Priimek *',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ekipaCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Ekipa / Enota',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Osebna prva pomoč', style: TextStyle(fontSize: 13)),
                  value: imaPrvoPomoc,
                  onChanged: (v) => setDlgState(() => imaPrvoPomoc = v),
                ),
                Row(
                  children: [
                    const Text('Matice:', style: TextStyle(fontSize: 12)),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('1'),
                      selected: matici == 1,
                      onSelected: (_) => setDlgState(() => matici = 1),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('2'),
                      selected: matici == 2,
                      onSelected: (_) => setDlgState(() => matici = 2),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Text('Žaga:', style: TextStyle(fontSize: 12)),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Sk. I (≤55)'),
                      selected: skupina == 1,
                      onSelected: (_) => setDlgState(() => skupina = 1),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('Sk. II (≥56)'),
                      selected: skupina == 2,
                      onSelected: (_) => setDlgState(() => skupina = 2),
                    ),
                  ],
                ),
                if (napaka != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    napaka!,
                    style: TextStyle(
                      color: EditorialMobilePalette.of(context).danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Prekliči'),
            ),
            FilledButton(
              onPressed: () async {
                final st = int.tryParse(stCtrl.text.trim()) ?? 0;
                try {
                  await provider.dodajAliUrediTekmovalcaLokalno(
                    obstojeciId: obstojeci?.id,
                    startnaSt: st,
                    ime: imeCtrl.text,
                    priimek: priimekCtrl.text,
                    ekipa: ekipaCtrl.text,
                    steviloMatic: matici,
                    skupinaZage: skupina,
                    imaPrvoPomoc: imaPrvoPomoc,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setDlgState(() => napaka = e.toString().replaceFirst('Invalid argument(s): ', ''));
                }
              },
              child: Text(obstojeci != null ? 'Shrani' : 'Dodaj'),
            ),
          ],
        ),
      ),
    );

    stCtrl.dispose();
    imeCtrl.dispose();
    priimekCtrl.dispose();
    ekipaCtrl.dispose();
  }

  // Opens quick saw configuration dialog (1/2 clutch nuts for Discipline I and
  // chainsaw displacement group I <=55cm3 / II >=56cm3 for Disciplines II & III),
  // saving via PovezavaProvider.posodobiTehnikoTekmovalca.
  Future<void> _urediTehnikoTekmovalca(
    BuildContext context,
    PovezavaProvider provider,
    TekmovalecModel t,
  ) async {
    int matici = t.steviloMatic;
    int skupina = t.skupinaZage;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: Text('Žaga — #${t.startnaSt} ${t.ime} ${t.priimek}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Število matic na pokrovu sklopke (I. disciplina):',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(value: 1, label: Text('1 matica')),
                  ButtonSegment<int>(value: 2, label: Text('2 matici')),
                ],
                selected: <int>{matici},
                onSelectionChanged: (s) =>
                    setDlgState(() => matici = s.first),
              ),
              const SizedBox(height: 16),
              const Text(
                'Skupina motorne žage (II. in III. disciplina):',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(value: 1, label: Text('I (≤ 55 cm³)')),
                  ButtonSegment<int>(value: 2, label: Text('II (≥ 56 cm³)')),
                ],
                selected: <int>{skupina},
                onSelectionChanged: (s) =>
                    setDlgState(() => skupina = s.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Prekliči'),
            ),
            FilledButton(
              onPressed: () async {
                await provider.posodobiTehnikoTekmovalca(
                  t,
                  steviloMatic: matici,
                  skupinaZage: skupina,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Shrani'),
            ),
          ],
        ),
      ),
    );
  }

  // Odpre iskalnik tekmovalcev ovit v Consumer<PovezavaProvider>, tako da se
  // dodajanje, urejanje ali brisanje offline tekmovalca takoj osveži na seznamu.
  void _odpriIzbiralnikTekmovalca(
    BuildContext context,
    PovezavaProvider provider,
  ) {
    String iskanje = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, setModalState) {
            return Consumer<PovezavaProvider>(
              builder: (_, liveProv, _) {
                final filtrirani = liveProv.tekmovalci.where((t) {
                  if (iskanje.isEmpty) return true;
                  final q = iskanje.toLowerCase().trim();
                  return t.startnaSt.toString() == q ||
                      '${t.ime} ${t.priimek}'.toLowerCase().contains(q) ||
                      t.ekipa.toLowerCase().contains(q);
                }).toList();

                return DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.78,
                  maxChildSize: 0.94,
                  minChildSize: 0.5,
                  builder: (_, scrollCtrl) => Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Izberi tekmovalca',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Row(
                              children: [
                                TextButton.icon(
                                  onPressed: () => _odpriDodajLokalnegaTekmovalca(
                                    sheetCtx,
                                    liveProv,
                                  ),
                                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                                  label: const Text('Dodaj'),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => Navigator.pop(ctx),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          autofocus: true,
                          decoration: InputDecoration(
                            hintText: 'Vpiši štartno št., ime ali ekipo...',
                            prefixIcon: const Icon(Icons.search),
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (v) => setModalState(() => iskanje = v),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: filtrirani.isEmpty
                              ? const Center(
                                  child: Text('Ni najdenih tekmovalcev.'),
                                )
                              : ListView.builder(
                                  controller: scrollCtrl,
                                  itemCount: filtrirani.length,
                                  itemBuilder: (_, i) {
                                    final t = filtrirani[i];
                                    final jeIzbran =
                                        liveProv.izbranTekmovalec?.id == t.id;
                                    final jeLokalni = t.id.startsWith('lok_');
                                    return Card(
                                      margin: const EdgeInsets.symmetric(vertical: 4),
                                      color: jeIzbran
                                          ? Theme.of(context)
                                              .colorScheme
                                              .primary
                                              .withValues(alpha: 0.16)
                                          : null,
                                      child: ListTile(
                                        dense: true,
                                        leading: CircleAvatar(
                                          radius: 18,
                                          backgroundColor:
                                              Theme.of(context).colorScheme.primary,
                                          foregroundColor: Colors.white,
                                          child: Text(
                                            '${t.startnaSt}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        title: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${t.ime} ${t.priimek}',
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            if (jeLokalni)
                                              Container(
                                                margin: const EdgeInsets.only(left: 6),
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.orange.withValues(alpha: 0.18),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: const Text(
                                                  'Terenski',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.deepOrange,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        subtitle: Text(
                                          '${t.ekipa.isEmpty ? 'Brez ekipe' : t.ekipa} • ${t.skupajTockVsehDisciplin} t',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (jeLokalni) ...[
                                              IconButton(
                                                icon: const Icon(Icons.edit_outlined, size: 18),
                                                visualDensity: VisualDensity.compact,
                                                tooltip: 'Uredi tekmovalca',
                                                onPressed: () =>
                                                    _odpriDodajLokalnegaTekmovalca(
                                                  sheetCtx,
                                                  liveProv,
                                                  obstojeci: t,
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  size: 18,
                                                  color: Colors.redAccent,
                                                ),
                                                visualDensity: VisualDensity.compact,
                                                tooltip: 'Izbriši offline tekmovalca',
                                                onPressed: () =>
                                                    liveProv.izbrisiLokalnegaTekmovalca(t.id),
                                              ),
                                            ],
                                            if (jeIzbran)
                                              const Icon(
                                                Icons.check_circle,
                                                color: Colors.green,
                                              ),
                                          ],
                                        ),
                                        onTap: () {
                                          liveProv.izberiTekmovalca(t);
                                          Navigator.pop(ctx);
                                        },
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // Routes to the selected discipline calculator screen for the active competitor;
  // guards against null competitor with a SnackBar prompt to connect or add offline.
  void _odpriDisciplino(
    BuildContext context,
    PovezavaProvider provider,
    DisciplinaInfo disc,
  ) {
    final t = provider.izbranTekmovalec;
    if (t == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Najprej poveži strežnik ali dodaj tekmovalca v offline načinu!',
          ),
        ),
      );
      return;
    }

    HapticFeedback.selectionClick();
    Widget zaslon;
    switch (disc.id) {
      case 'obr_letve':
        zaslon = ObracanjeLetveZaslon(tekmovalec: t);
        break;
      case 'komb_rez':
        zaslon = KombiniranRezZaslon(tekmovalec: t);
        break;
      case 'prec_rez':
        zaslon = PrecizniRezZaslon(tekmovalec: t);
        break;
      case 'zasek':
        zaslon = ZasekZaslon(tekmovalec: t);
        break;
      case 'klescenje':
        zaslon = KlescenjeZaslon(tekmovalec: t);
        break;
      case 'balon':
      default:
        zaslon = BalonZaslon(tekmovalec: t);
        break;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => zaslon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PovezavaProvider>();
    final tekmovalec = provider.izbranTekmovalec;
    final pal = EditorialMobilePalette.of(context);
    final primary = pal.primary;
    final discipline = provider.aktivneDiscipline;
    final bool imaFiltrirane =
        provider.sodnik.dodeljeneDiscipline.length <
            DisciplinaInfo.vseDiscipline.length;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        titleSpacing: 12,
        title: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PovezavaZaslon()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.forest_rounded, color: Colors.white, size: 17),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        provider.imeSodnika,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: pal.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${provider.sodnik.enota.isEmpty ? 'Brez enote' : provider.sodnik.enota} • ${provider.sodnik.vloga}',
                        style: TextStyle(
                          fontSize: 11,
                          color: pal.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          // Offline sync queue flush trigger: visible only while queued payloads exist.
          if (provider.cakajociRezultati.isNotEmpty)
            IconButton(
              icon: Badge(
                label: Text('${provider.cakajociRezultati.length}'),
                backgroundColor: pal.warning,
                child: Icon(
                  Icons.cloud_upload_outlined,
                  color: pal.warning,
                ),
              ),
              tooltip: 'Pošlji čakajoče rezultate',
              onPressed: () async {
                final st = await provider.posljiCakajoceRezultate();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Poslanih $st čakajočih rezultatov.')),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PovezavaZaslon()),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: provider.jePovezano
                      ? pal.success.withValues(alpha: 0.12)
                      : pal.danger.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: provider.jePovezano
                        ? pal.success.withValues(alpha: 0.5)
                        : pal.danger.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      provider.jePovezano ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                      size: 13,
                      color: provider.jePovezano ? pal.success : pal.danger,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      provider.jePovezano ? 'ONLINE' : 'POVEŽI',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: provider.jePovezano ? pal.success : pal.danger,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: provider.seNalaga
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: primary,
                    ),
                  )
                : Icon(Icons.refresh_rounded, size: 20, color: pal.textSecondary),
            visualDensity: VisualDensity.compact,
            tooltip: 'Osveži podatke s strežnika',
            onPressed: provider.seNalaga ? null : () => provider.poveziInOsvezi(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => provider.poveziInOsvezi(),
          child: LayoutBuilder(
            builder: (context, viewport) {
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: viewport.maxHeight - 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Hitra vrstica za ponovni priklop ob izpadu ali čakajoče zapisnike
                      if (!provider.jePovezano && provider.sodnik.jeVeljaven)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: pal.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: pal.border),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.wifi_off_rounded, size: 17, color: pal.warning),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    provider.cakajociRezultati.isNotEmpty
                                        ? 'Offline • ${provider.cakajociRezultati.length} rezultat(ov) čaka na prenos'
                                        : 'Offline način • Podatki se shranjujejo lokalno',
                                    style: TextStyle(fontSize: 12, color: pal.textSecondary, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                  ),
                                  onPressed: provider.seNalaga ? null : () => provider.poveziInOsvezi(),
                                  child: const Text('Ponovno poveži'),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // 1. KARTICA AKTIVNEGA TEKMOVALCA
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: pal.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pal.border),
                        ),
                        child: tekmovalec == null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Ni naloženih tekmovalcev.',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                      color: pal.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => const PovezavaZaslon(),
                                            ),
                                          ),
                                          icon: const Icon(Icons.wifi_rounded, size: 18),
                                          label: const Text('Poveži Hotspot'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () =>
                                              _odpriDodajLokalnegaTekmovalca(
                                            context,
                                            provider,
                                          ),
                                          icon: const Icon(Icons.person_add_outlined, size: 18),
                                          label: const Text('Dodaj offline'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () =>
                                        _odpriIzbiralnikTekmovalca(context, provider),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 21,
                                          backgroundColor: primary,
                                          foregroundColor: Colors.white,
                                          child: Text(
                                            '${tekmovalec.startnaSt}',
                                            style: EditorialMobileTheme.tabular(
                                              const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${tekmovalec.ime} ${tekmovalec.priimek}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 16,
                                                  color: pal.textPrimary,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                '${tekmovalec.ekipa.isEmpty ? 'Brez ekipe' : tekmovalec.ekipa} • Skupaj: ${tekmovalec.skupajTockVsehDisciplin} t',
                                                style: EditorialMobileTheme.tabular(
                                                  TextStyle(
                                                    fontSize: 12.5,
                                                    color: pal.textSecondary,
                                                  ),
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(Icons.swap_vert_rounded, size: 22, color: pal.textSecondary),
                                      ],
                                    ),
                                  ),
                                  if (!tekmovalec.izjavaPodpisana ||
                                      !tekmovalec.imaPrvoPomoc ||
                                      tekmovalec.blokiranNastop ||
                                      !tekmovalec.tehnicnoBrezhiben ||
                                      tekmovalec.id.startsWith('lok_')) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (tekmovalec.blokiranNastop)
                                          _UpozorilnaZnacka(
                                            tekst: 'Blokiran nastop',
                                            barva: pal.danger,
                                            ikona: Icons.block_rounded,
                                          ),
                                        if (!tekmovalec.tehnicnoBrezhiben)
                                          _UpozorilnaZnacka(
                                            tekst: 'Tehnično neustrezna žaga',
                                            barva: pal.danger,
                                            ikona: Icons.build_circle_outlined,
                                          ),
                                        if (!tekmovalec.izjavaPodpisana)
                                          _UpozorilnaZnacka(
                                            tekst: 'Brez podpisane izjave',
                                            barva: pal.danger,
                                            ikona: Icons.description_outlined,
                                          ),
                                        if (!tekmovalec.imaPrvoPomoc)
                                          _UpozorilnaZnacka(
                                            tekst: 'Brez 1. pomoči',
                                            barva: pal.warning,
                                            ikona: Icons.medical_services_outlined,
                                          ),
                                        if (tekmovalec.id.startsWith('lok_'))
                                          _UpozorilnaZnacka(
                                            tekst: 'Terenski vnos (čaka sync)',
                                            barva: pal.warning,
                                            ikona: Icons.cloud_off_rounded,
                                          ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () => _urediTehnikoTekmovalca(
                                            context,
                                            provider,
                                            tekmovalec,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: pal.surfaceSubtle,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: pal.border),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.build_circle_outlined,
                                                  size: 16,
                                                  color: primary,
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    'Žaga: ${tekmovalec.steviloMatic} ${tekmovalec.steviloMatic == 1 ? 'matica' : 'matici'} • Sk. ${tekmovalec.skupinaZage == 1 ? 'I' : 'II'}',
                                                    style: EditorialMobileTheme.tabular(
                                                      TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w600,
                                                        color: pal.textPrimary,
                                                      ),
                                                    ),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton.tonalIcon(
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(48, 40),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 8,
                                          ),
                                        ),
                                        onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => PdfPorocilaZaslon(
                                              tekmovalec: tekmovalec,
                                            ),
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.picture_as_pdf_outlined,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          'PDF Karton',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 12),

                      // 2. VRSTICA ZA PROFIL PRAVIL IN PREKLOP VSEH DISCIPLIN
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: primary.withValues(alpha: 0.28)),
                                ),
                                child: Text(
                                  provider.konfiguracija.opisProfila,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (imaFiltrirane)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              onPressed: () => provider.togglePrikaziVseDiscipline(),
                              icon: Icon(
                                provider.prikaziVseDiscipline
                                    ? Icons.filter_alt_outlined
                                    : Icons.apps_rounded,
                                size: 16,
                              ),
                              label: Text(
                                provider.prikaziVseDiscipline
                                    ? 'Moje discipline'
                                    : 'Vse discipline',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // 3. MREŽA DISCIPLIN (brez preliva na 360x800 in 430x932)
                      // Renders PovezavaProvider.aktivneDiscipline (filtered by KonfiguracijaPravil
                      // & judge assignment unless toggled via togglePrikaziVseDiscipline).
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: discipline.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: viewport.maxWidth >= 700 ? 3 : 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          mainAxisExtent: (136.0 *
                                  MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35))
                              .roundToDouble(),
                        ),
                        itemBuilder: (context, index) {
                          final disc = discipline[index];
                          final int tocke = tekmovalec
                                  ?.getTockeZaDisciplino(disc.kljucTocke) ??
                              0;
                          final double cas =
                              tekmovalec?.getCasZaDisciplino(disc.kljucCas) ??
                                  0.0;
                          final zap = tekmovalec != null
                              ? provider.pridobiZapisnik(tekmovalec.id, disc.id)
                              : null;
                          final bool imaVnos =
                              zap != null || tocke > 0 || cas > 0.0;
                          final bool jeIzgubaObr = disc.id == 'obr_letve' &&
                              (tekmovalec?.izgubaObracanjaLetve ?? false);

                          Color robBarva = pal.border;
                          if (zap?.pritozba == true || jeIzgubaObr) {
                            robBarva = pal.danger;
                          } else if (imaVnos) {
                            robBarva = pal.success;
                          }

                          return Material(
                            color: pal.surface,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () =>
                                  _odpriDisciplino(context, provider, disc),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: robBarva,
                                    width: imaVnos || jeIzgubaObr ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    Positioned(
                                      top: 0,
                                      left: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: pal.surfaceSubtle,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: pal.border),
                                        ),
                                        child: Text(
                                          disc.rimskaStevilka,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (zap != null && tekmovalec != null)
                                      Positioned(
                                        top: -8,
                                        right: -8,
                                        child: IconButton(
                                          icon: Icon(
                                            Icons.picture_as_pdf_outlined,
                                            size: 18,
                                            color: pal.textSecondary,
                                          ),
                                          tooltip: 'Odpri PDF zapisnik',
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => PdfPorocilaZaslon(
                                                tekmovalec: tekmovalec,
                                                zacetnaDisciplinaId: disc.id,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            disc.ikona,
                                            size: 26,
                                            color: jeIzgubaObr
                                                ? pal.danger
                                                : (imaVnos ? pal.success : primary),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            disc.kratkiNaziv,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                              color: pal.textPrimary,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: jeIzgubaObr ||
                                                      (zap?.pritozba ?? false)
                                                  ? pal.danger.withValues(alpha: 0.12)
                                                  : (imaVnos
                                                      ? pal.success.withValues(alpha: 0.12)
                                                      : pal.surfaceSubtle),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              jeIzgubaObr
                                                  ? 'Izguba (0 t)'
                                                  : (zap?.pritozba == true
                                                      ? '$tocke t • PRITOŽBA'
                                                      : (imaVnos
                                                          ? '$tocke t • ${cas.toStringAsFixed(2)}s'
                                                          : 'Brez vnosa')),
                                              style: EditorialMobileTheme.tabular(
                                                TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: jeIzgubaObr ||
                                                          (zap?.pritozba ?? false)
                                                      ? pal.danger
                                                      : (imaVnos
                                                          ? pal.success
                                                          : pal.textSecondary),
                                                ),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// Compact warning pill shown on the competitor card when declaration or First Aid is missing.
class _UpozorilnaZnacka extends StatelessWidget {
  final String tekst;
  final Color barva;
  final IconData ikona;

  const _UpozorilnaZnacka({
    required this.tekst,
    required this.barva,
    required this.ikona,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: barva.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: barva.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikona, size: 12.5, color: barva),
          const SizedBox(width: 4),
          Text(
            tekst,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: barva,
            ),
          ),
        ],
      ),
    );
  }
}
