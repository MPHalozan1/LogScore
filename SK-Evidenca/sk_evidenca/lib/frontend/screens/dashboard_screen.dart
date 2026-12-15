// ============================================================================
// FILE: lib/frontend/screens/dashboard_screen.dart
// ROLE: Glavna nadzorna plošča aktivnega tekmovanja (NadzornaPlosca) s 7 zavihki
//       v NavigationRail (Vnos, Posamezno, Ekipno, Live TV, Osebje, Pravilnik,
//       Strežnik / PIN), povzetkom metapodatkov, zagonom ločenega --live-tv
//       procesa in uradnim Excel izvozom.
// LAYER & APP: SK-Evidenca, Frontend (Shell / Navigation Screen)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/home_screen.dart (ZacetniZaslon & NovaTekmaZaslon -> Navigator.push/pushReplacement -> NadzornaPlosca)
// OUTBOUND CONNECTIONS:
//   - lib/backend/tekmovanje_provider.dart (aktivnoTekmovanje, server, zapisiLiveSyncDatoteko, izvoziVExcel)
//   - lib/backend/pravilnik_presets.dart (TipTekmovanja)
//   - lib/frontend/widgets/custom_title_bar.dart (CustomWindowTitleBar)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalStatusBadge)
//   - lib/frontend/screens/vnos_tab.dart (ZavihekVnos, indeks 0)
//   - lib/frontend/screens/results_tabs.dart (ZavihekPosamezno indeks 1, ZavihekEkipno indeks 2)
//   - lib/frontend/screens/live_tv_screen.dart (LiveTvPogled indeks 3; zagon --live-tv okna)
//   - lib/frontend/screens/staff_tab.dart (ZavihekOsebje indeks 4)
//   - lib/frontend/screens/config_tab.dart (ZavihekKonfiguracija indeks 5)
//   - lib/frontend/screens/server_tab.dart (ZavihekServer indeks 6)
// CROSS-APP LINKS:
//   - NavigationRail zavihek 6 prikazuje število povezanih naprav ZGS-Sodnik
//     (provider.server.povezaneNaprave.length) ter opozorila pravilnika (npr.
//     izguba obračanja letve iz ZGS-Sodnik).
// ============================================================================
//**************
// lib/frontend/screens/dashboard_screen.dart *
// Glavna nadzorna plošča tekmovanja z lastno zgornjo vrstico, *
// stransko navigacijo (Vnos, Posamezno, Ekipno, Live TV, Osebje, *
// Nastavitve pravilnika, Strežnik/PIN) in animiranimi prehodi *
//**************

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';
import '../widgets/custom_title_bar.dart';
import '../widgets/tactical_widgets.dart';
import 'config_tab.dart';
import 'live_tv_screen.dart';
import 'results_tabs.dart';
import 'server_tab.dart';
import 'staff_tab.dart';
import 'vnos_tab.dart';

// Glavni delovni prostor za izbrano tekmovanje; drži le indeks aktivnega zavihka (_selectedIndex).
class NadzornaPlosca extends StatefulWidget {
  const NadzornaPlosca({super.key});

  @override
  State<NadzornaPlosca> createState() => _NadzornaPloscaState();
}

class _NadzornaPloscaState extends State<NadzornaPlosca> {
  // Indeks aktivnega zavihka: 0=Vnos, 1=Posamezno, 2=Ekipno, 3=Live TV, 4=Osebje, 5=Pravilnik, 6=Strežnik/PIN.
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TekmovanjeProvider>();
    final tekma = provider.aktivnoTekmovanje;
    if (tekma == null) return const Scaffold();

    final pal = EditorialPalette.of(context);
    final konfig = tekma.konfiguracija;

    // Izbor aktivne vsebine glede na NavigationRail; ValueKey zagotovi pravilno animacijo v AnimatedSwitcher.
    Widget content;
    switch (_selectedIndex) {
      case 0:
        content = ZavihekVnos(key: const ValueKey(0), tekma: tekma, provider: provider);
        break;
      case 1:
        content = ZavihekPosamezno(key: const ValueKey(1), tekma: tekma);
        break;
      case 2:
        content = ZavihekEkipno(key: const ValueKey(2), tekma: tekma);
        break;
      case 3:
        content = LiveTvPogled(key: const ValueKey(3), tekma: tekma, provider: provider);
        break;
      case 4:
        content = ZavihekOsebje(key: const ValueKey(4), tekma: tekma, provider: provider);
        break;
      case 5:
        content = ZavihekKonfiguracija(key: const ValueKey(5), tekma: tekma, provider: provider);
        break;
      case 6:
        content = ZavihekServer(key: const ValueKey(6), provider: provider);
        break;
      default:
        content = const SizedBox();
    }

    final stEkip = tekma.tekmovalci
        .where((t) => t.ekipa.trim().isNotEmpty)
        .map((t) => t.ekipa.trim())
        .toSet()
        .length;

    return Scaffold(
      body: Column(
        children: [
          // Lastna zgornja vrstica okna; klik na značko strežnika preklopi na zavihek 6 (Strežnik / PIN).
          CustomWindowTitleBar(
            title: 'SK-EVIDENCA • ${konfig.nazivTekmovanja.toUpperCase()}',
            onServerBadgeTap: () => setState(() => _selectedIndex = 6),
          ),

          // Umirjena pod-glava aktivnega tekmovanja z odzivnim prelomom za 1280x720+
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: pal.surface,
              border: Border(bottom: BorderSide(color: pal.border)),
            ),
            child: LayoutBuilder(
              builder: (ctx, c) {
                final actions = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Odpre neodvisno nativno okno za projektor/drugi zaslon: najprej zapiše sk_evidenca_live_sync.json
                    // preko zapisiLiveSyncDatoteko(), nato zažene nov proces z zastavico '--live-tv' (main.dart -> LiveTvWindowApp).
                    // Ob napaki pri zagonu procesa preklopi na vgrajeni zavihek Live TV (indeks 3).
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.tv_rounded, size: 18),
                      label: const Text('Ločeno TV okno'),
                      onPressed: () async {
                        final launched = await provider.odpriLocenoTvOkno();
                        if (!launched && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Ločeno Live TV okno je že odprto.')),
                          );
                        }
                      },
                    ),
                    // Izvozi uradno Excel preglednico v mapo Prenosi (Downloads) preko TekmovanjeProvider.izvoziVExcel().
                    FilledButton.icon(
                      icon: const Icon(Icons.table_view_rounded, size: 18),
                      label: const Text('Shrani Excel'),
                      onPressed: () async {
                        final path = await provider.izvoziVExcel();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              path != null
                                  ? 'Excel uspešno shranjen v Prenose!\n$path'
                                  : 'Napaka pri shranjevanju Excela.',
                            ),
                            backgroundColor: path != null ? pal.success : pal.danger,
                            duration: const Duration(seconds: 4),
                          ),
                        );
                      },
                    ),
                  ],
                );

                final meta = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${tekma.datum.day}.${tekma.datum.month}.${tekma.datum.year} • ${konfig.organizator}',
                      style: TacticalTheme.tabular(
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: pal.textPrimary),
                      ),
                    ),
                    TacticalStatusBadge(
                      label: konfig.tip == TipTekmovanja.drzavno ? 'DRŽAVNO ZGS' : 'LOKALNO / SK',
                      color: konfig.tip == TipTekmovanja.drzavno ? pal.warning : pal.primary,
                    ),
                    TacticalStatusBadge(
                      label: '${tekma.tekmovalci.length} tekmovalcev • $stEkip ekip',
                      color: pal.textSecondary,
                      icon: Icons.groups_outlined,
                    ),
                    // Klikabilno opozorilo za kršitve/opozorila pravilnika (npr. izguba obračanja letve) -> skok na dnevnik strežnika.
                    if (tekma.dnevnikSpremembe.any((d) => d.isWarning))
                      TacticalStatusBadge(
                        label: '${tekma.dnevnikSpremembe.where((d) => d.isWarning).length} opozoril pravilnika',
                        color: pal.danger,
                        icon: Icons.warning_amber_rounded,
                        onTap: () => setState(() => _selectedIndex = 6),
                      ),
                  ],
                );

                if (c.maxWidth < 960) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.arrow_back, size: 16),
                            label: const Text('Tekmovanja'),
                            onPressed: () {
                              provider.zapriAktivnoTekmovanje();
                              Navigator.pop(context);
                            },
                          ),
                          const Spacer(),
                          actions,
                        ],
                      ),
                      const SizedBox(height: 8),
                      meta,
                    ],
                  );
                }

                return Row(
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Tekmovanja'),
                      onPressed: () {
                        provider.zapriAktivnoTekmovanje();
                        Navigator.pop(context);
                      },
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: meta),
                    const SizedBox(width: 12),
                    actions,
                  ],
                );
              },
            ),
          ),

          Expanded(
            child: Row(
              children: [
                // Stranska navigacija med 7 glavnimi moduli tekmovanja; zavihek 6 kaže Badge s številom povezanih telefonov.
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (int index) => setState(() => _selectedIndex = index),
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: pal.surfaceSubtle,
                  indicatorColor: pal.primary.withValues(alpha: 0.14),
                  selectedIconTheme: IconThemeData(color: pal.primary),
                  unselectedIconTheme: IconThemeData(color: pal.textSecondary),
                  selectedLabelTextStyle: TextStyle(color: pal.primary, fontWeight: FontWeight.w700, fontSize: 11.5),
                  unselectedLabelTextStyle: TextStyle(color: pal.textSecondary, fontSize: 11),
                  destinations: [
                    const NavigationRailDestination(icon: Icon(Icons.edit_note_outlined), label: Text('Vnos & Prijave')),
                    const NavigationRailDestination(icon: Icon(Icons.person_outline), label: Text('Posamezno')),
                    const NavigationRailDestination(icon: Icon(Icons.groups_outlined), label: Text('Ekipno')),
                    const NavigationRailDestination(icon: Icon(Icons.tv_rounded), label: Text('Live TV')),
                    const NavigationRailDestination(icon: Icon(Icons.badge_outlined), label: Text('Osebje')),
                    const NavigationRailDestination(icon: Icon(Icons.tune_rounded), label: Text('Pravilnik')),
                    NavigationRailDestination(
                      icon: Badge(
                        isLabelVisible: provider.server.isRunning,
                        label: Text('${provider.server.povezaneNaprave.length}'),
                        backgroundColor: pal.success,
                        child: Icon(
                          Icons.router_outlined,
                          color: provider.server.isRunning ? pal.success : pal.textSecondary,
                        ),
                      ),
                      label: const Text('Strežnik / PIN'),
                    ),
                  ],
                ),
                VerticalDivider(thickness: 1, width: 1, color: pal.border),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    switchInCurve: Curves.easeOutCubic,
                    child: content,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
