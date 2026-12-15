// ============================================================================
// FILE: lib/frontend/screens/live_tv_screen.dart
// ROLE: Visoko berljiv Live TV prikazovalnik rezultatov za projektor ali drugi
//       zaslon: vgrajeni zavihek LiveTvPogled (4 samodejno vrteči se pogledi,
//       auto-scroll, drsno obvestilo ob novem rezultatu z zvokom, QR koda za
//       gledalce /live) ter korenska aplikacija LiveTvWindowApp za ločeno
//       nativno okno (--live-tv) s sekundnim osveževanjem in F11/Esc celozaslonskim načinom.
// LAYER & APP: SK-Evidenca, Frontend (Display Screen & Standalone Window Root)
// INBOUND CONNECTIONS:
//   - lib/main.dart (main(['--live-tv']) -> LiveTvWindowApp)
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca, NavigationRail indeks 3 -> LiveTvPogled; gumb 'Ločeno TV okno' -> Process.start(..., ['--live-tv']))
// OUTBOUND CONNECTIONS:
//   - lib/backend/tekmovanje_provider.dart (zadnjiLiveRezultat, zadnjiRezultatiFeed, isTvDarkMode, toggleTvTheme, zapisiLiveSyncDatoteko, preberiLiveSyncDatoteko, server)
//   - lib/backend/models.dart (Tekmovanje, Tekmovalec, ZadnjiLiveRezultat)
//   - lib/backend/pravilnik_presets.dart (primerjajTekmovalcaSkupno, primerjajTekmovalcaPoDisciplini, jeTekmovalecGost, kDisciplineIds, kDisciplineNazivi, GostotaTabel)
//   - lib/frontend/widgets/custom_title_bar.dart (CustomWindowTitleBar, potrdiIzhodIzAplikacije, jeNamiznaPlatforma)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, AnimatedScoreCounter, TacticalStatusBadge, NativeQrCodeWidget)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.lightTheme/darkTheme/tabular)
//   - package:window_manager/window_manager.dart (windowManager.setFullScreen)
// CROSS-APP LINKS:
//   - Prikazuje zadnjiLiveRezultat in zadnjiRezultatiFeed, ki ju napolni
//     TekmovanjeProvider.obdelajPrejetiZapisnik ob sprejemu POST /api/rezultat iz ZGS-Sodnik.
//   - Gumb 'QR /live' po potrebi samodejno zažene LocalServerManager in izriše
//     QR kodo za spletni pogled http://<ip>:<port>/live.
// ============================================================================
//**************
// lib/frontend/screens/live_tv_screen.dart *
// Čist, visoko berljiv prikazovalnik za drugi zaslon / projektor: *
// vgrajeni zavihek in ločeno okno (--live-tv) z neodvisno temo, *
// samodejnim preklapljanjem pogledov, drsenjem lestvice, obvestili *
// o novih rezultatih v živo in QR kodo za gledalce (/live) *
//**************

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';
import '../widgets/custom_title_bar.dart';
import '../widgets/tactical_widgets.dart';

// Filter prikaza tekmovalcev in ekip v LiveTvPogled (vsi, samo domači ali zaklenjeno na ekipno lestvico).
enum _TvFilter { vsi, domaci, ekipe }

// Glavni TV prikazovalnik; deluje tako znotraj NadzornaPlosca (isStandaloneWindow: false)
// kot znotraj ločenega procesa LiveTvWindowApp (isStandaloneWindow: true).
class LiveTvPogled extends StatefulWidget {
  final Tekmovanje? tekma;
  final TekmovanjeProvider provider;
  final bool isStandaloneWindow;

  const LiveTvPogled({
    super.key,
    required this.tekma,
    required this.provider,
    this.isStandaloneWindow = false,
  });

  @override
  State<LiveTvPogled> createState() => _LiveTvPogledState();
}

class _LiveTvPogledState extends State<LiveTvPogled> with SingleTickerProviderStateMixin {
  int _pogledIndex = 0; // 0: Skupno, 1: Ekipno, 2: Vodilni disciplin, 3: Zadnji rezultati
  int _cikelSekunde = 10; // 0 = pavza
  bool _autoScroll = true;
  bool _zvokVklopljen = true;
  _TvFilter _filter = _TvFilter.vsi;

  bool _kontroleVidne = true;
  String _zadnjiPrikazanDogodekId = '';
  bool _prikaziBanner = false;

  Timer? _cikelTimer;
  Timer? _scrollTimer;
  Timer? _skrijKontroleTimer;
  Timer? _bannerTimer;
  Timer? _uraTimer;
  DateTime _zdaj = DateTime.now();

  late final AnimationController _pulseCtrl;
  final ScrollController _scrollCtrl = ScrollController();
  double _scrollDir = 1.0;

  static const List<(String, IconData)> _pogledi = [
    ('Skupna lestvica', Icons.leaderboard_outlined),
    ('Ekipna lestvica', Icons.groups_outlined),
    ('Vodilni po disciplinah', Icons.grid_view_outlined),
    ('Zadnji rezultati', Icons.sensors_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _zadnjiPrikazanDogodekId = widget.provider.zadnjiLiveRezultat?.dogodekId ?? '';
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _zazeniCasovnike();
    _ponastaviSkrijKontrole();
  }

  // Zazna nov zadnjiLiveRezultat iz TekmovanjeProvider (dogodekId se spremeni ob novem zapisniku iz ZGS-Sodnik)
  // in sproži zvočno ter drsno obvestilo na vrhu zaslona.
  @override
  void didUpdateWidget(covariant LiveTvPogled oldWidget) {
    super.didUpdateWidget(oldWidget);
    final zadnji = widget.provider.zadnjiLiveRezultat;
    if (zadnji != null && zadnji.dogodekId != _zadnjiPrikazanDogodekId) {
      _zadnjiPrikazanDogodekId = zadnji.dogodekId;
      _sproziNovoObvestilo();
    }
  }

  // Predvaja sistemski zvočni signal (če je omogočen) in za 7 sekund prikaže drsni toast zadnjega rezultata.
  void _sproziNovoObvestilo() {
    if (_zvokVklopljen) {
      SystemSound.play(SystemSoundType.alert);
    }
    setState(() => _prikaziBanner = true);
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => _prikaziBanner = false);
    });
  }

  // Zažene periodične časovnike za digitalno uro (1 s), samodejno ping-pong drsenje tabele (45 ms)
  // ter samodejno kroženje med 4 pogledi (_ponastaviCikelTimer).
  void _zazeniCasovnike() {
    _uraTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _zdaj = DateTime.now());
    });

    _scrollTimer = Timer.periodic(const Duration(milliseconds: 45), (_) {
      if (!_autoScroll || !_scrollCtrl.hasClients) return;
      final max = _scrollCtrl.position.maxScrollExtent;
      if (max <= 0) return;
      final next = _scrollCtrl.offset + (_scrollDir * 1.1);
      if (next >= max) {
        _scrollDir = -1.0;
      } else if (next <= 0) {
        _scrollDir = 1.0;
      }
      _scrollCtrl.jumpTo(next.clamp(0.0, max));
    });

    _ponastaviCikelTimer();
  }

  void _zamenjajPogled(int novIndex) {
    setState(() => _pogledIndex = novIndex);
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.jumpTo(0);
    }
    _scrollDir = 1.0;
  }

  // Nastavi časovnik za samodejno menjavo med 4 pogledi (5/10/15 s ali 0 = pavza);
  // pri filtru _TvFilter.ekipe zaklene pogled na indeks 1 (Ekipna lestvica).
  void _ponastaviCikelTimer() {
    _cikelTimer?.cancel();
    if (_cikelSekunde <= 0) return;
    _cikelTimer = Timer.periodic(Duration(seconds: _cikelSekunde), (_) {
      if (!mounted) return;
      if (_filter == _TvFilter.ekipe) {
        _zamenjajPogled(1);
      } else {
        _zamenjajPogled((_pogledIndex + 1) % _pogledi.length);
      }
    });
  }

  // Ob premiku miške prikaže spodnjo kontrolno vrstico in jo po 4 sekundah neaktivnosti skrije.
  void _ponastaviSkrijKontrole() {
    if (!_kontroleVidne) {
      setState(() => _kontroleVidne = true);
    }
    _skrijKontroleTimer?.cancel();
    _skrijKontroleTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _kontroleVidne = false);
    });
  }

  @override
  void dispose() {
    _cikelTimer?.cancel();
    _scrollTimer?.cancel();
    _skrijKontroleTimer?.cancel();
    _bannerTimer?.cancel();
    _uraTimer?.cancel();
    _pulseCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // Odpre ali fokusira enojno ločeno TV okno preko TekmovanjeProvider.odpriLocenoTvOkno().
  Future<void> _odpriLocenoTvOkno() async {
    final launched = await widget.provider.odpriLocenoTvOkno();
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ločeno Live TV okno je že odprto.')),
      );
    }
  }

  // Če Hotspot HTTP strežnik še ne teče, ga samodejno zažene skupaj z Wi-Fi anteno
  // ter prikaže obe QR kodi za gledalce (1. priklop na Wi-Fi Hotspot, 2. URL /live).
  Future<void> _pokaziQrKodoZaGledalce() async {
    final server = widget.provider.server;
    if (!server.isRunning) {
      await server.zazeniVseSamodejno();
    }
    if (!mounted) return;
    final pal = EditorialPalette.of(context);
    final url = 'http://${server.currentIp}:${server.port}/live';
    final wifiQr = server.hotspot.spectatorWifiQrPayload;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(
          'Povezava za gledalce (Wi-Fi + rezultati /live)',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '1. Poveži Wi-Fi (${server.hotspot.ssid})',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: pal.textPrimary),
                        ),
                        const SizedBox(height: 8),
                        NativeQrCodeWidget(data: wifiQr, size: 175),
                        const SizedBox(height: 6),
                        Text(
                          'Geslo: ${server.hotspot.passphrase}',
                          style: TacticalTheme.tabular(TextStyle(fontSize: 12, color: pal.textSecondary)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '2. Odpri rezultate v živo',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: pal.textPrimary),
                        ),
                        const SizedBox(height: 8),
                        NativeQrCodeWidget(data: url, size: 175),
                        const SizedBox(height: 6),
                        SelectableText(
                          url,
                          textAlign: TextAlign.center,
                          style: TacticalTheme.tabular(
                            TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: pal.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'S kamero telefona najprej skenirajte levo QR kodo za samodejni vstop v Wi-Fi omrežje brez interneta, nato desno QR kodo za brskalnik.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Zapri')),
        ],
      ),
    );
  }

  int _steviloZakljucenih(List<Tekmovalec> seznam) {
    return seznam.where((t) => t.skupajTocke > 0 || t.zapisniki.isNotEmpty).length;
  }

  @override
  Widget build(BuildContext context) {
    // Ovije vsebino v lasten Theme widget, da ima Live TV neodvisno temo (isTvDarkMode) od glavnega okna.
    final tvTheme = widget.provider.isTvDarkMode
        ? TacticalTheme.darkTheme(widget.provider.seedColor, widget.provider.gostotaTabel)
        : TacticalTheme.lightTheme(widget.provider.seedColor, widget.provider.gostotaTabel);

    return Theme(
      data: tvTheme,
      child: Builder(
        builder: (themedContext) => _buildContent(themedContext),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final pal = EditorialPalette.of(context);
    final tekma = widget.tekma;
    if (tekma == null) {
      return Container(
        color: pal.canvas,
        child: Center(
          child: Text(
            'Čakanje na aktivno tekmovanje iz glavnega okna SK-Evidenca...',
            style: TextStyle(fontSize: 18, color: pal.textSecondary),
          ),
        ),
      );
    }

    final konfig = tekma.konfiguracija;
    final uraStr =
        '${_zdaj.hour.toString().padLeft(2, '0')}:${_zdaj.minute.toString().padLeft(2, '0')}:${_zdaj.second.toString().padLeft(2, '0')}';
    final zadnji = widget.provider.zadnjiLiveRezultat;
    final zakljucenih = _steviloZakljucenih(tekma.tekmovalci);
    final vseh = tekma.tekmovalci.length;

    return Container(
      color: pal.canvas,
      child: MouseRegion(
        onHover: (_) => _ponastaviSkrijKontrole(),
        onEnter: (_) => _ponastaviSkrijKontrole(),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                children: [
                  // Tanki zgornji nadzorni trak znotraj toka postavitve (nikoli ne zakrije rezultatov na dnu)
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: _kontroleVidne
                        ? Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: pal.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: pal.border),
                            ),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...List.generate(_pogledi.length, (i) {
                                  final sel = _pogledIndex == i;
                                  return ChoiceChip(
                                    label: Text(_pogledi[i].$1, style: const TextStyle(fontSize: 12)),
                                    selected: sel,
                                    onSelected: (_) => _zamenjajPogled(i),
                                  );
                                }),
                                IconButton(
                                  tooltip: widget.provider.isTvDarkMode
                                      ? 'Preklopi Live TV v svetli način (prosto)'
                                      : 'Preklopi Live TV v temni način (projektor)',
                                  icon: Icon(
                                    widget.provider.isTvDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                                    size: 19,
                                  ),
                                  onPressed: () => widget.provider.toggleTvTheme(),
                                ),
                                IconButton(
                                  tooltip: _cikelSekunde == 0 ? 'Nadaljuj vrtenje pogledov' : 'Zaustavi vrtenje',
                                  icon: Icon(_cikelSekunde == 0 ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 19),
                                  onPressed: () {
                                    setState(() => _cikelSekunde = _cikelSekunde == 0 ? 10 : 0);
                                    _ponastaviCikelTimer();
                                  },
                                ),
                                DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    isDense: true,
                                    value: _cikelSekunde,
                                    items: const [
                                      DropdownMenuItem(value: 5, child: Text('5 s')),
                                      DropdownMenuItem(value: 10, child: Text('10 s')),
                                      DropdownMenuItem(value: 15, child: Text('15 s')),
                                      DropdownMenuItem(value: 0, child: Text('Pavza')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _cikelSekunde = v);
                                        _ponastaviCikelTimer();
                                      }
                                    },
                                  ),
                                ),
                                FilterChip(
                                  label: const Text('Auto-scroll'),
                                  selected: _autoScroll,
                                  onSelected: (v) => setState(() => _autoScroll = v),
                                ),
                                ChoiceChip(
                                  label: const Text('Vsi'),
                                  selected: _filter == _TvFilter.vsi,
                                  onSelected: (_) => setState(() => _filter = _TvFilter.vsi),
                                ),
                                ChoiceChip(
                                  label: const Text('Domači'),
                                  selected: _filter == _TvFilter.domaci,
                                  onSelected: (_) => setState(() => _filter = _TvFilter.domaci),
                                ),
                                ChoiceChip(
                                  label: const Text('Ekipe'),
                                  selected: _filter == _TvFilter.ekipe,
                                  onSelected: (_) {
                                    setState(() => _filter = _TvFilter.ekipe);
                                    _zamenjajPogled(1);
                                  },
                                ),
                                IconButton(
                                  tooltip: _zvokVklopljen ? 'Izklopi zvočni signal' : 'Vklopi zvočni signal',
                                  icon: Icon(_zvokVklopljen ? Icons.volume_up_outlined : Icons.volume_off_outlined, size: 19),
                                  onPressed: () => setState(() => _zvokVklopljen = !_zvokVklopljen),
                                ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                                  label: const Text('QR Wi-Fi /live'),
                                  onPressed: _pokaziQrKodoZaGledalce,
                                ),
                                if (!widget.isStandaloneWindow)
                                  FilledButton.icon(
                                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                                    label: const Text('Ločeno TV okno'),
                                    onPressed: _odpriLocenoTvOkno,
                                  )
                                else
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(backgroundColor: pal.danger),
                                    icon: const Icon(Icons.close, size: 17),
                                    label: const Text('Zapri TV'),
                                    onPressed: () => potrdiIzhodIzAplikacije(
                                      context,
                                      widget.provider,
                                      isTvOnlyWindow: true,
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),

                  // Čista TV glava brez preliva
                  Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        decoration: BoxDecoration(
                          color: pal.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pal.border),
                        ),
                        child: LayoutBuilder(
                          builder: (ctx, c) {
                            final titleSection = Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: pal.primary,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.forest_rounded, color: Colors.white, size: 22),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        konfig.nazivTekmovanja,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.2,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${konfig.organizator} • ${konfig.kraj} • ${tekma.datum.day}.${tekma.datum.month}.${tekma.datum.year}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TacticalTheme.tabular(TextStyle(fontSize: 13, color: pal.textSecondary)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );

                            final metaSection = Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                // Aktivni pogled
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: pal.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: pal.primary.withValues(alpha: 0.35)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(_pogledi[_pogledIndex].$2, size: 15, color: pal.primary),
                                      const SizedBox(width: 6),
                                      Text(
                                        _pogledi[_pogledIndex].$1,
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: pal.primary),
                                      ),
                                    ],
                                  ),
                                ),
                                // Napredek zaključenih
                                TacticalStatusBadge(
                                  label: '$zakljucenih / $vseh zaključenih',
                                  color: pal.textSecondary,
                                  icon: Icons.check_circle_outline,
                                ),
                                // Ura
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: pal.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: pal.border),
                                  ),
                                  child: Text(
                                    uraStr,
                                    style: TacticalTheme.tabular(
                                      TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: pal.textPrimary),
                                    ),
                                  ),
                                ),
                                // Utripajoča značka V ŽIVO
                                AnimatedBuilder(
                                  animation: _pulseCtrl,
                                  builder: (_, _) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: pal.success.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: pal.success.withValues(alpha: 0.45)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Opacity(
                                          opacity: 0.45 + (_pulseCtrl.value * 0.55),
                                          child: Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(shape: BoxShape.circle, color: pal.success),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          'V ŽIVO',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                            color: pal.success,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );

                            if (c.maxWidth < 980) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [titleSection, const SizedBox(height: 10), metaSection],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: titleSection),
                                const SizedBox(width: 14),
                                metaSection,
                              ],
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Glavna vsebina z mehkim prehodom med pogledi
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: _zgradiAktivniPogled(context, tekma),
                        ),
                      ),
                    ],
                  ),
                ),

                // Drsno obvestilo ob novem prejetem rezultatu
                Positioned(
                  top: 26,
                  right: 26,
                  child: IgnorePointer(
                    ignoring: !_prikaziBanner,
                    child: AnimatedSlide(
                      offset: (_prikaziBanner && zadnji != null) ? Offset.zero : const Offset(1.15, 0),
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: (_prikaziBanner && zadnji != null) ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 240),
                        child: zadnji == null
                            ? const SizedBox.shrink()
                            : ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 460),
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: pal.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: zadnji.opozoriloIzgubaLetve ? pal.danger : pal.primary,
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.14),
                                        blurRadius: 18,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: (zadnji.opozoriloIzgubaLetve ? pal.danger : pal.success)
                                              .withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          zadnji.opozoriloIzgubaLetve ? Icons.warning_amber_rounded : Icons.bolt_rounded,
                                          color: zadnji.opozoriloIzgubaLetve ? pal.danger : pal.success,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '#${zadnji.startnaSt} ${zadnji.tekmovalecIme}',
                                              style: TacticalTheme.tabular(
                                                TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: pal.textPrimary),
                                              ),
                                            ),
                                            Text(
                                              '${zadnji.disciplinaNaziv}: ${zadnji.tocke} t (${zadnji.cas.toStringAsFixed(2)} s)',
                                              style: TacticalTheme.tabular(
                                                TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: pal.primary),
                                              ),
                                            ),
                                            Text(
                                              'Sodnik: ${zadnji.sodnikIme}',
                                              style: TextStyle(fontSize: 12, color: pal.textSecondary),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
      ),
    );
  }

  // Razveji izris na enega od 4 pogledov glede na _pogledIndex:
  // 0=Skupna lestvica, 1=Ekipna lestvica, 2=Vodilni po disciplinah, 3=Zadnji rezultati.
  Widget _zgradiAktivniPogled(BuildContext context, Tekmovanje tekma) {
    final konfig = tekma.konfiguracija;
    List<Tekmovalec> sortirani = List<Tekmovalec>.from(tekma.tekmovalci)
      ..sort(primerjajTekmovalcaSkupno);
    if (_filter == _TvFilter.domaci) {
      sortirani = sortirani.where((t) => !jeTekmovalecGost(t, konfig)).toList();
    }

    switch (_pogledIndex) {
      case 0:
        return _pogledSkupnaLestvica(context, sortirani);
      case 1:
        return _pogledEkipnaLestvica(context, tekma);
      case 2:
        return _pogledVodilniPoDisciplinah(context, sortirani, konfig);
      case 3:
        return _pogledZadnjiRezultati(context, tekma);
      default:
        return _pogledSkupnaLestvica(context, sortirani);
    }
  }

  // Pogled 0: Kartice prvih 3 mest na vrhu in popolna DataTable lestvica vseh tekmovalcev s poudarkom zadnjega prejetega rezultata.
  Widget _pogledSkupnaLestvica(BuildContext context, List<Tekmovalec> sortirani) {
    final pal = EditorialPalette.of(context);
    const List<Color> barveMedalj = [Color(0xFFC99A2E), Color(0xFF7A8694), Color(0xFFA86434)];
    const List<String> oznakeMedalj = ['1. MESTO', '2. MESTO', '3. MESTO'];

    return Column(
      key: const ValueKey('tv_skupno'),
      children: [
        if (sortirani.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: LayoutBuilder(
              builder: (ctx, c) {
                final count = sortirani.length >= 3 ? 3 : sortirani.length;
                return Row(
                  children: List.generate(count, (i) {
                    final t = sortirani[i];
                    return Expanded(
                      child: Container(
                        margin: EdgeInsets.only(right: i < count - 1 ? 12 : 0),
                        decoration: BoxDecoration(
                          color: pal.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pal.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(width: 5, color: barveMedalj[i]),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              oznakeMedalj[i],
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.6,
                                                color: barveMedalj[i],
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '#${t.startnaSt} ${t.ime} ${t.priimek}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TacticalTheme.tabular(
                                                TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: pal.textPrimary),
                                              ),
                                            ),
                                            Text(
                                              t.ekipa.isEmpty ? 'Samostojni' : t.ekipa,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          AnimatedScoreCounter(
                                            value: t.skupajTocke,
                                            suffix: ' t',
                                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: pal.primary),
                                          ),
                                          Text(
                                            '${t.skupajCas.toStringAsFixed(2)} s',
                                            style: TacticalTheme.tabular(
                                              TextStyle(fontSize: 12.5, color: pal.textSecondary),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        Expanded(
          child: TacticalCard(
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (ctx, c) => SingleChildScrollView(
                controller: _scrollCtrl,
                padding: const EdgeInsets.only(bottom: 28),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: c.maxWidth - 28),
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(pal.surfaceSubtle),
                      columns: const [
                        DataColumn(label: Text('Mesto', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Št.', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Tekmovalec', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Obr.', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Komb.', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Prec.', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Zasek', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Klešč.', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Balon', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('SKUPAJ', style: TextStyle(fontWeight: FontWeight.w800))),
                        DataColumn(label: Text('Skupaj čas', style: TextStyle(fontWeight: FontWeight.w700))),
                      ],
                      rows: List.generate(sortirani.length, (i) {
                        final t = sortirani[i];
                        final jeZadnji = widget.provider.zadnjiLiveRezultat?.tekmovalecId == t.id;
                        final numStyle = TacticalTheme.tabular(const TextStyle(fontSize: 14.5));
                        return DataRow(
                          color: jeZadnji
                              ? WidgetStateProperty.all(pal.success.withValues(alpha: 0.14))
                              : null,
                          cells: [
                            DataCell(Text('${i + 1}.', style: TacticalTheme.tabular(const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)))),
                            DataCell(
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: pal.primary.withValues(alpha: 0.14),
                                foregroundColor: pal.primary,
                                child: Text('${t.startnaSt}', style: TacticalTheme.tabular(const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                              ),
                            ),
                            DataCell(
                              Text(
                                '${t.ime} ${t.priimek}  (${t.ekipa.isEmpty ? '-' : t.ekipa})',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                              ),
                            ),
                            DataCell(Text('${t.obrLetve}', style: numStyle)),
                            DataCell(Text('${t.kombRez}', style: numStyle)),
                            DataCell(Text('${t.precRez}', style: numStyle)),
                            DataCell(Text('${t.zasek}', style: numStyle)),
                            DataCell(Text('${t.klescenje}', style: numStyle)),
                            DataCell(Text('${t.balon}', style: numStyle)),
                            DataCell(
                              AnimatedScoreCounter(
                                value: t.skupajTocke,
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: pal.primary),
                              ),
                            ),
                            DataCell(Text('${t.skupajCas.toStringAsFixed(2)} s', style: numStyle)),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Pogled 1: Mreža ekip z napredkom točk in najboljših N upoštevanih članov (konfig.steviloClanovEkipe).
  Widget _pogledEkipnaLestvica(BuildContext context, Tekmovanje tekma) {
    final pal = EditorialPalette.of(context);
    final konfig = tekma.konfiguracija;
    final ekipnoList = izracunajEkipnoLestvico(
      tekma.tekmovalci,
      konfig,
      samoDomaci: _filter == _TvFilter.domaci,
    );

    if (ekipnoList.isEmpty) {
      return Center(
        child: Text('Nobena ekipa še ni vpisana.', style: TextStyle(fontSize: 16, color: pal.textSecondary)),
      );
    }

    final maxT = ekipnoList.first.skupajTocke > 0 ? ekipnoList.first.skupajTocke : 1;

    return LayoutBuilder(
      builder: (ctx, c) {
        final cols = c.maxWidth >= 820 ? 2 : 1;
        return GridView.builder(
          key: const ValueKey('tv_ekipno'),
          controller: _scrollCtrl,
          padding: const EdgeInsets.only(bottom: 28),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisExtent: 146,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
          ),
          itemCount: ekipnoList.length,
          itemBuilder: (ctx, i) {
            final ek = ekipnoList[i];
            return TacticalCard(
              borderColor: i == 0 ? const Color(0xFFC99A2E) : pal.border,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: i == 0 ? const Color(0xFFC99A2E) : pal.primary,
                        foregroundColor: Colors.white,
                        child: Text('${i + 1}.', style: TacticalTheme.tabular(const TextStyle(fontWeight: FontWeight.w800))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          ek.ekipa,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: pal.textPrimary),
                        ),
                      ),
                      AnimatedScoreCounter(
                        value: ek.skupajTocke,
                        suffix: ' t',
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: pal.primary),
                      ),
                    ],
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: (ek.skupajTocke / maxT).clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: pal.surfaceSubtle,
                      valueColor: AlwaysStoppedAnimation<Color>(i == 0 ? const Color(0xFFC99A2E) : pal.primary),
                    ),
                  ),
                  Text(
                    ek.upostevaniClani.map((m) => '#${m.startnaSt} ${m.ime} ${m.priimek} (${m.skupajTocke} t)').join('  •  '),
                    style: TacticalTheme.tabular(TextStyle(fontSize: 13, color: pal.textSecondary)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Pogled 2: Kartice aktivnih disciplin s prvimi 3 tekmovalci po primerjajTekmovalcaPoDisciplini.
  Widget _pogledVodilniPoDisciplinah(
    BuildContext context,
    List<Tekmovalec> sortirani,
    KonfiguracijaTekmovanja konfig,
  ) {
    final pal = EditorialPalette.of(context);
    final aktivneDisc = kDisciplineIds.where(konfig.jeDisciplinaAktivna).toList();
    final seznamDisc = aktivneDisc.isEmpty ? kDisciplineIds : aktivneDisc;

    return LayoutBuilder(
      builder: (ctx, c) {
        final cols = c.maxWidth >= 960 ? 3 : (c.maxWidth >= 600 ? 2 : 1);
        final rows = (seznamDisc.length / cols).ceil().clamp(1, 6);
        final availH = c.maxHeight - ((rows - 1) * 14);
        final extent = (availH / rows).clamp(185.0, 320.0);

        return GridView.builder(
          key: const ValueKey('tv_discipline'),
          controller: _scrollCtrl,
          padding: const EdgeInsets.only(bottom: 28),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisExtent: extent,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
          ),
          itemCount: seznamDisc.length,
          itemBuilder: (ctx, i) {
            final discId = seznamDisc[i];
            final top = List<Tekmovalec>.from(sortirani)
              ..sort((a, b) => primerjajTekmovalcaPoDisciplini(a, b, discId));
            final top3 = top.take(3).toList();
            return TacticalCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emoji_events_outlined, color: pal.primary, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          kDisciplineNazivi[discId]?.toUpperCase() ?? discId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: pal.primary, letterSpacing: 0.4),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Expanded(
                    child: top3.isEmpty
                        ? Center(child: Text('Brez vnosov', style: TextStyle(color: pal.textSecondary)))
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: List.generate(top3.length, (rank) {
                              final t = top3[rank];
                              final tocke = t.tockeZaDisciplino(discId);
                              final cas = t.casZaDisciplino(discId);
                              return Row(
                                children: [
                                  SizedBox(
                                    width: 24,
                                    child: Text(
                                      '${rank + 1}.',
                                      style: TacticalTheme.tabular(
                                        TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                          color: rank == 0 ? pal.primary : pal.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      '#${t.startnaSt} ${t.ime} ${t.priimek}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TacticalTheme.tabular(
                                        TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: rank == 0 ? FontWeight.w700 : FontWeight.w500,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '$tocke t (${cas.toStringAsFixed(2)} s)',
                                    style: TacticalTheme.tabular(
                                      TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: rank == 0 ? pal.primary : pal.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Pogled 3: Izpostavljena kartica zadnjega prejetega rezultata (zadnjiLiveRezultat) in časovnica zadnjih rezultatov/dnevnika.
  Widget _pogledZadnjiRezultati(BuildContext context, Tekmovanje tekma) {
    final pal = EditorialPalette.of(context);
    final zadnji = widget.provider.zadnjiLiveRezultat;
    final feed = widget.provider.zadnjiRezultatiFeed;
    final dogodki = widget.provider.server.dnevnik;

    final featuredCard = TacticalCard(
      borderColor: zadnji != null ? pal.primary : pal.border,
      padding: const EdgeInsets.all(24),
      child: zadnji == null
          ? Center(
              child: Text(
                'Čakanje na prvi rezultat iz sodniških telefonov...',
                style: TextStyle(fontSize: 18, color: pal.textSecondary),
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TacticalStatusBadge(label: 'ZADNJI PREJETI REZULTAT', color: pal.success, icon: Icons.sensors, filled: true),
                const SizedBox(height: 18),
                Text(
                  '#${zadnji.startnaSt} ${zadnji.tekmovalecIme}',
                  style: TacticalTheme.tabular(TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: pal.textPrimary)),
                ),
                const SizedBox(height: 4),
                Text(
                  zadnji.ekipa.isEmpty ? 'Samostojni tekmovalec' : 'Ekipa: ${zadnji.ekipa}',
                  style: TextStyle(fontSize: 16, color: pal.textSecondary),
                ),
                const Divider(height: 30),
                Text(
                  zadnji.disciplinaNaziv.toUpperCase(),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: pal.primary, letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AnimatedScoreCounter(
                      value: zadnji.tocke,
                      suffix: ' točk',
                      style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: pal.primary),
                    ),
                    Text(
                      '${zadnji.cas.toStringAsFixed(2)} s',
                      style: TacticalTheme.tabular(TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Sodnik: ${zadnji.sodnikIme}', style: TextStyle(fontSize: 14, color: pal.textSecondary)),
              ],
            ),
    );

    final timelineCard = TacticalCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Zadnji rezultati v živo',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: pal.textPrimary),
          ),
          const Divider(height: 18),
          Expanded(
            child: feed.isNotEmpty
                ? ListView.separated(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: feed.length,
                    separatorBuilder: (_, _) => const Divider(height: 12),
                    itemBuilder: (c, i) {
                      final r = feed[i];
                      final t =
                          '${r.prejetoOb.hour.toString().padLeft(2, '0')}:${r.prejetoOb.minute.toString().padLeft(2, '0')}:${r.prejetoOb.second.toString().padLeft(2, '0')}';
                      return Row(
                        children: [
                          Text(t, style: TacticalTheme.tabular(TextStyle(fontSize: 12.5, color: pal.textSecondary))),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '#${r.startnaSt} ${r.tekmovalecIme} — ${r.disciplinaNaziv}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TacticalTheme.tabular(TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: pal.textPrimary)),
                                ),
                                Text('Sodnik: ${r.sodnikIme}', style: TextStyle(fontSize: 12, color: pal.textSecondary)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          TacticalStatusBadge(
                            label: '${r.tocke} t (${r.cas.toStringAsFixed(2)} s)',
                            color: r.opozoriloIzgubaLetve ? pal.danger : pal.primary,
                          ),
                        ],
                      );
                    },
                  )
                : (dogodki.isEmpty
                    ? Center(child: Text('Še ni prejetih rezultatov.', style: TextStyle(color: pal.textSecondary)))
                    : ListView.builder(
                        itemCount: dogodki.length,
                        itemBuilder: (c, i) {
                          final d = dogodki[i];
                          final t =
                              '${d.cas.hour.toString().padLeft(2, '0')}:${d.cas.minute.toString().padLeft(2, '0')}:${d.cas.second.toString().padLeft(2, '0')}';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Text(
                              '[$t] ${d.sporocilo}',
                              style: TacticalTheme.tabular(
                                TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13,
                                  color: d.isError ? pal.danger : (d.isWarning ? pal.warning : pal.textPrimary),
                                ),
                              ),
                            ),
                          );
                        },
                      )),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      key: const ValueKey('tv_zadnji'),
      builder: (ctx, c) {
        if (c.maxWidth < 860) {
          return Column(
            children: [
              Expanded(flex: 5, child: featuredCard),
              const SizedBox(height: 14),
              Expanded(flex: 5, child: timelineCard),
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: 5, child: featuredCard),
            const SizedBox(width: 16),
            Expanded(flex: 5, child: timelineCard),
          ],
        );
      },
    );
  }
}

//**************
// Korenski MaterialApp za ločeno nativno okno (--live-tv), ki ga zažene
// lib/main.dart ob zastavici '--live-tv'.
// Vsako sekundo bere datoteko sk_evidenca_live_sync.json preko
// TekmovanjeProvider.preberiLiveSyncDatoteko() in neodvisno uporablja
// temo isTvDarkMode ter lastno naslovno vrstico CustomWindowTitleBar(isTvWindow: true).
//**************
class LiveTvWindowApp extends StatefulWidget {
  const LiveTvWindowApp({super.key});

  @override
  State<LiveTvWindowApp> createState() => _LiveTvWindowAppState();
}

class _LiveTvWindowAppState extends State<LiveTvWindowApp> {
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<TekmovanjeProvider>();
      _syncTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        p.preberiLiveSyncDatoteko();
      });
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTvDarkMode = context.select<TekmovanjeProvider, bool>((p) => p.isTvDarkMode);
    final seedColor = context.select<TekmovanjeProvider, Color>((p) => p.seedColor);
    final gostota = context.select<TekmovanjeProvider, GostotaTabel>((p) => p.gostotaTabel);
    final provider = context.watch<TekmovanjeProvider>();

    return MaterialApp(
      title: 'SK-Evidenca Live TV',
      debugShowCheckedModeBanner: false,
      theme: TacticalTheme.lightTheme(seedColor, gostota),
      darkTheme: TacticalTheme.darkTheme(seedColor, gostota),
      themeMode: isTvDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: LiveTvPogled(
          tekma: provider.aktivnoTekmovanje,
          provider: provider,
          isStandaloneWindow: true,
        ),
      ),
    );
  }
}
