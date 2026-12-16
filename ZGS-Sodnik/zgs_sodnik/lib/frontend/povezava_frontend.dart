// ============================================================================
// FILE: zgs_sodnik/lib/frontend/povezava_frontend.dart
// ROLE: Two-step judge onboarding and server connection screen:
//       Step 1 (judge identity, organization/unit, role, assigned disciplines,
//       optional PodpisnoPlatnoWidget signature) and Step 2 (QR scan, IP/port/PIN,
//       hotspot quick-chips, offline bypass, plus dark-mode/accent/rules expansion).
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/main.dart (_ZacetniUsmerjevalnik opens PovezavaZaslon(jePrviZagon: true) on first run)
//   - lib/frontend/domov_frontend.dart (AppBar judge card, ONLINE/POVEŽI chip, empty-state button)
// OUTBOUND CONNECTIONS:
//   - lib/backend/povezava_backend.dart (PovezavaProvider.shraniNastavitve, poveziInOsvezi,
//       preskociPrvoPrijavo, toggleTheme, spremeniBarvo)
//   - lib/backend/models.dart (SodnikProfil, KonfiguracijaPravil, DisciplinaInfo, parseDoubleSl)
//   - lib/frontend/qr_scanner_screen.dart (QrScannerScreen)
//   - lib/frontend/podpis_dialog_frontend.dart (PodpisnoPlatnoWidget)
//   - lib/frontend/domov_frontend.dart (DomovZaslon)
//   - lib/frontend/editorial_theme.dart (EditorialMobilePalette, EditorialMobileTheme)
// CROSS-APP LINKS:
//   - PovezavaProvider.poveziInOsvezi -> POST /api/sodnik/prijava, GET /api/konfiguracija,
//     GET /api/tekmovalci on SK-Evidenca; QrScannerScreen decodes server.judgeQrPayload
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:signature/signature.dart';

import '../backend/models.dart';
import '../backend/povezava_backend.dart';
import '../backend/signature_vector.dart';
import 'domov_frontend.dart';
import 'editorial_theme.dart';
import 'podpis_dialog_frontend.dart';
import 'qr_scanner_screen.dart';

// Two-step onboarding and Hotspot connection screen.
// When jePrviZagon == true, replaces itself with DomovZaslon upon connect or offline skip;
// otherwise pops back to DomovZaslon after saving/reconnecting.
class PovezavaZaslon extends StatefulWidget {
  final bool jePrviZagon;

  const PovezavaZaslon({super.key, this.jePrviZagon = false});

  @override
  State<PovezavaZaslon> createState() => _PovezavaZaslonState();
}

// Manages TextEditingControllers for judge profile, network settings, and Balon rules,
// SignatureController for judge digital signature, and scroll-lock flag (_podpisuje).
class _PovezavaZaslonState extends State<PovezavaZaslon> {
  late TextEditingController _imeCtrl;
  late TextEditingController _priimekCtrl;
  late TextEditingController _enotaCtrl;
  late TextEditingController _ipCtrl;
  late TextEditingController _portCtrl;
  late TextEditingController _pinCtrl;
  late TextEditingController _ssidCtrl;
  late TextEditingController _wifiPassCtrl;
  late TextEditingController _balonMejaCtrl;
  late TextEditingController _balonPoljaCtrl;

  late String _vloga;
  late List<String> _dodeljeneDiscipline;
  String? _podpisSodnikaBase64;
  bool _urejaPodpis = false;
  bool _podpisuje = false;
  late String _tipTekmovanja;
  String? _validacijskaNapaka;

  late SignatureController _podpisCtrl;

  @override
  void initState() {
    super.initState();
    final p = context.read<PovezavaProvider>();
    _imeCtrl = TextEditingController(text: p.sodnik.ime);
    _priimekCtrl = TextEditingController(text: p.sodnik.priimek);
    _enotaCtrl = TextEditingController(text: p.sodnik.enota);
    _ipCtrl = TextEditingController(text: p.ipNaslov);
    _portCtrl = TextEditingController(text: p.port);
    _pinCtrl = TextEditingController(text: p.pin);
    _ssidCtrl = TextEditingController(text: p.wifiSsid);
    _wifiPassCtrl = TextEditingController(text: p.wifiPassword);
    _vloga = p.sodnik.vloga;
    _dodeljeneDiscipline = List<String>.from(p.sodnik.dodeljeneDiscipline);
    _podpisSodnikaBase64 = p.sodnik.podpisSodnikaBase64;
    _urejaPodpis = false;

    _tipTekmovanja = p.konfiguracija.tipTekmovanja;
    _balonMejaCtrl = TextEditingController(
      text: p.konfiguracija.balonCasovnaMeja.toStringAsFixed(1),
    );
    _balonPoljaCtrl = TextEditingController(
      text: p.konfiguracija.balonTockePolj.join(', '),
    );

    _podpisCtrl = SignatureController(
      penStrokeWidth: 3.0,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
      exportPenColor: Colors.black,
    );
  }

  @override
  void dispose() {
    _imeCtrl.dispose();
    _priimekCtrl.dispose();
    _enotaCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _pinCtrl.dispose();
    _ssidCtrl.dispose();
    _wifiPassCtrl.dispose();
    _balonMejaCtrl.dispose();
    _balonPoljaCtrl.dispose();
    _podpisCtrl.dispose();
    super.dispose();
  }

  // Exports newly drawn judge signature as compact vector JSON if edited,
  // otherwise preserves the existing signature payload.
  Future<String?> _izvoziAliOhraniPodpis() async {
    if (_urejaPodpis && _podpisCtrl.isNotEmpty) {
      final encoded = SignatureVectorCodec.encodeFromController(_podpisCtrl);
      if (encoded != null && encoded.isNotEmpty) {
        return encoded;
      }
    }
    return _podpisSodnikaBase64;
  }

  // Validates manual IP/hostname and TCP port range (1..65535).
  bool _preveriOmrezneVnose() {
    final ip = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim());
    if (ip.isEmpty) {
      setState(() {
        _validacijskaNapaka = 'Vnesite veljaven IP naslov ali ime strežnika.';
      });
      return false;
    }
    if (port == null || port < 1 || port > 65535) {
      setState(() {
        _validacijskaNapaka = 'Vrata strežnika morajo biti število med 1 in 65535.';
      });
      return false;
    }
    return true;
  }

  // Builds KonfiguracijaPravil from the local rules fields (competition type, Balon time limit
  // clamped to 5..300s, and target zone point values) for offline or fallback scoring.
  KonfiguracijaPravil _sestaviKonfiguracijo(PovezavaProvider p) {
    final double meja = parseDoubleSl(_balonMejaCtrl.text, 45.0).clamp(5.0, 300.0);
    final polja = _balonPoljaCtrl.text
        .split(RegExp(r'[,;\s]+'))
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
    return p.konfiguracija.copyWith(
      tipTekmovanja: _tipTekmovanja,
      nazivTekmovanja: _tipTekmovanja == 'drzavno'
          ? 'Državno tekmovanje lastnikov gozdov Slovenije'
          : 'Lokalno tekmovanje / Strojni krožek',
      balonCasovnaMeja: meja,
      balonTockePolj: polja.isNotEmpty
          ? polja
          : (_tipTekmovanja == 'drzavno'
              ? const <int>[45, 30, 20, 10, 5]
              : const <int>[45, 30, 20, 15, 10, 5]),
    );
  }

  // Validates Step 1 judge fields (strictly required for server login, optional for offline skip),
  // generates a persistent sodnikId if empty, and defaults to all 6 disciplines if none checked.
  Future<SodnikProfil?> _sestaviInPreveriProfil({required bool strogo}) async {
    final ime = _imeCtrl.text.trim();
    final priimek = _priimekCtrl.text.trim();
    final enota = _enotaCtrl.text.trim();

    if (strogo && (ime.isEmpty || priimek.isEmpty || enota.isEmpty)) {
      setState(() {
        _validacijskaNapaka =
            'Izpolnite obvezna polja: Ime, Priimek in Organizacija / Pripadnost.';
      });
      return null;
    }

    setState(() => _validacijskaNapaka = null);

    final p = context.read<PovezavaProvider>();
    final id = p.sodnik.sodnikId.isNotEmpty
        ? p.sodnik.sodnikId
        : SodnikProfil.generirajId();

    final podpis = await _izvoziAliOhraniPodpis();
    if (!mounted) return null;
    if (podpis != null) {
      setState(() {
        _podpisSodnikaBase64 = podpis;
        _urejaPodpis = false;
      });
    }

    return SodnikProfil(
      sodnikId: id,
      ime: ime,
      priimek: priimek,
      enota: enota,
      vloga: _vloga,
      dodeljeneDiscipline: _dodeljeneDiscipline.isEmpty
          ? DisciplinaInfo.vseDiscipline.map((d) => d.id).toList()
          : _dodeljeneDiscipline,
      podpisSodnikaBase64: podpis,
    );
  }

  //****************************************************************************
  // Launches QrScannerScreen, populates server settings, Wi-Fi Burst         *
  // Hotspot credentials, and optional pre-configured judge profile/signature, *
  // then immediately runs a Wi-Fi Burst sync when the judge profile is valid. *
  //****************************************************************************
  Future<void> _skenirajQr() async {
    final res = await Navigator.push<ParsedUnifiedQr>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (res == null || !mounted) return;

    setState(() {
      _ipCtrl.text = res.ip;
      _portCtrl.text = res.port;
      if (res.pin.isNotEmpty) _pinCtrl.text = res.pin;
      if (res.ssid.isNotEmpty) _ssidCtrl.text = res.ssid;
      if (res.wifiPass.isNotEmpty) _wifiPassCtrl.text = res.wifiPass;
      if (res.ime.isNotEmpty) _imeCtrl.text = res.ime;
      if (res.priimek.isNotEmpty) _priimekCtrl.text = res.priimek;
      if (res.oe.isNotEmpty) _enotaCtrl.text = res.oe;
      if (res.vloga.isNotEmpty) _vloga = res.vloga;
      if (res.discipline.isNotEmpty) {
        _dodeljeneDiscipline = List<String>.from(res.discipline);
      }
      if (res.podpis.isNotEmpty) {
        _podpisSodnikaBase64 = res.podpis;
        _urejaPodpis = false;
      }
      _validacijskaNapaka = null;
    });

    final provider = context.read<PovezavaProvider>();
    final profil = await _sestaviInPreveriProfil(strogo: false);
    if (!mounted) return;

    if (profil != null && profil.jeVeljaven) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enotna QR prebrana! Povezujem se prek Wi-Fi Burst...'),
          duration: Duration(seconds: 2),
        ),
      );
      final ok = await provider.samodejnoPoveziIzQr(
        ip: _ipCtrl.text,
        port: _portCtrl.text,
        pin: _pinCtrl.text,
        ssid: _ssidCtrl.text,
        wifiPass: _wifiPassCtrl.text,
        ime: profil.ime,
        priimek: profil.priimek,
        oe: profil.enota,
        vloga: profil.vloga,
        discipline: profil.dodeljeneDiscipline,
        podpis: profil.podpisSodnikaBase64 ?? '',
      );
      if (!mounted) return;
      if (ok) {
        HapticFeedback.mediumImpact();
        if (widget.jePrviZagon) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const DomovZaslon()),
          );
        } else {
          Navigator.pop(context);
        }
        return;
      }
    }

    await provider.shraniNastavitve(
      novIp: _ipCtrl.text,
      novPort: _portCtrl.text,
      novPin: _pinCtrl.text,
      novWifiSsid: _ssidCtrl.text,
      novWifiPass: _wifiPassCtrl.text,
      novProfil: profil,
      novaKonfiguracija: _sestaviKonfiguracijo(provider),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          profil != null && profil.jeVeljaven
              ? 'QR podatki shranjeni (${res.ip}:${res.port}). Preverite omrežje in pritisnite Poveži.'
              : 'QR podatki shranjeni (${res.ip}:${res.port}). Izpolnite še Ime, Priimek in Organizacijo ter pritisnite Poveži.',
        ),
        backgroundColor: EditorialMobilePalette.of(context).success,
      ),
    );
  }

  // Offline bypass: saves judge profile, network fields, and local rules via
  // provider.shraniNastavitve, sets provider.preskociPrvoPrijavo() on first launch
  // (which flips provider.preskocenaPrijava = true), and enters DomovZaslon.
  Future<void> _delajOffline() async {
    FocusScope.of(context).unfocus();
    final provider = context.read<PovezavaProvider>();
    final profil = await _sestaviInPreveriProfil(strogo: false);
    if (profil == null) return;

    await provider.shraniNastavitve(
      novIp: _ipCtrl.text,
      novPort: _portCtrl.text,
      novPin: _pinCtrl.text,
      novWifiSsid: _ssidCtrl.text,
      novWifiPass: _wifiPassCtrl.text,
      novProfil: profil,
      novaKonfiguracija: _sestaviKonfiguracijo(provider),
    );
    HapticFeedback.mediumImpact();

    if (!mounted) return;
    if (widget.jePrviZagon) {
      provider.preskociPrvoPrijavo();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const DomovZaslon()),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Profil in pravila shranjena lokalno.'),
          backgroundColor: EditorialMobilePalette.of(context).success,
        ),
      );
      Navigator.pop(context);
    }
  }

  // Strict online registration: validates Step 1 profile and network inputs,
  // persists settings once, runs Wi-Fi Burst connection + sync, and enters DomovZaslon.
  Future<void> _poveziInPrijavi() async {
    FocusScope.of(context).unfocus();
    final provider = context.read<PovezavaProvider>();
    final profil = await _sestaviInPreveriProfil(strogo: true);
    if (profil == null || !_preveriOmrezneVnose()) return;

    final bool uspeh;
    if (_ssidCtrl.text.trim().isNotEmpty) {
      uspeh = await provider.samodejnoPoveziIzQr(
        ip: _ipCtrl.text,
        port: _portCtrl.text,
        pin: _pinCtrl.text,
        ssid: _ssidCtrl.text,
        wifiPass: _wifiPassCtrl.text,
        ime: profil.ime,
        priimek: profil.priimek,
        oe: profil.enota,
        vloga: profil.vloga,
        discipline: profil.dodeljeneDiscipline,
        podpis: profil.podpisSodnikaBase64 ?? '',
      );
    } else {
      await provider.shraniNastavitve(
        novIp: _ipCtrl.text,
        novPort: _portCtrl.text,
        novPin: _pinCtrl.text,
        novWifiSsid: _ssidCtrl.text,
        novWifiPass: _wifiPassCtrl.text,
        novProfil: profil,
        novaKonfiguracija: _sestaviKonfiguracijo(provider),
      );
      uspeh = await provider.poveziInOsvezi();
    }
    if (!mounted) return;

    if (uspeh) {
      // Posodobi polja pravil v primeru, da je strežnik poslal posodobljeno konfiguracijo
      setState(() {
        _tipTekmovanja = provider.konfiguracija.tipTekmovanja;
        _balonMejaCtrl.text =
            provider.konfiguracija.balonCasovnaMeja.toStringAsFixed(1);
        _balonPoljaCtrl.text =
            provider.konfiguracija.balonTockePolj.join(', ');
      });
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Prijavljen! Naloženih ${provider.tekmovalci.length} tekmovalcev.',
          ),
          backgroundColor: EditorialMobilePalette.of(context).success,
          duration: const Duration(seconds: 2),
        ),
      );
      if (widget.jePrviZagon) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const DomovZaslon()),
        );
      } else {
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PovezavaProvider>();
    final pal = EditorialMobilePalette.of(context);
    final vseIzbrane =
        _dodeljeneDiscipline.length == DisciplinaInfo.vseDiscipline.length;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.jePrviZagon,
        title: const Text(
          'Prijava sodnika in povezava',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        centerTitle: false,
        actions: [
          if (widget.jePrviZagon)
            TextButton(
              onPressed: _delajOffline,
              child: const Text('Preskoči'),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: _podpisuje
              ? const NeverScrollableScrollPhysics()
              : const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status povezave
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: provider.jePovezano
                      ? pal.success.withValues(alpha: 0.10)
                      : pal.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: provider.jePovezano
                        ? pal.success.withValues(alpha: 0.5)
                        : pal.border,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (provider.jePovezano ? pal.success : pal.warning)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        provider.jePovezano
                            ? Icons.cloud_done_outlined
                            : Icons.wifi_tethering_outlined,
                        color: provider.jePovezano ? pal.success : pal.warning,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            provider.jePovezano
                                ? 'Povezano s SK-Evidenco'
                                : 'Priprava povezave na lokalni Hotspot',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: provider.jePovezano
                                  ? pal.success
                                  : pal.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            provider.jePovezano
                                ? 'Tekmovalcev: ${provider.tekmovalci.length} • Čakalna vrsta: ${provider.cakajociRezultati.length}'
                                : 'Internet ni potreben. Prijavite se in prenesite tekmovalce ter pravila.',
                            style: EditorialMobileTheme.tabular(
                              TextStyle(fontSize: 12.5, color: pal.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // HITRA ENOTNA QR PRIJAVA
              Card(
                color: pal.primary.withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: pal.primary.withValues(alpha: 0.35)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.qr_code_2_rounded, color: pal.primary, size: 22),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Enotna QR prijava (Wi-Fi Burst)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: pal.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ena QR koda iz SK-Evidence samodejno prenese IP, PIN, Wi-Fi Hotspot in vaš sodniški profil ter podpis.',
                        style: TextStyle(fontSize: 12.5, color: pal.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _skenirajQr,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('Skeniraj enotno QR kodo iz SK-Evidence'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // KORAK 1: PODATKI SODNIKA
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _KorakGlava(
                        stevilka: '1',
                        naslov: 'Identiteta sodnika',
                        podnaslov: 'Podatki se zapišejo na zapisnike in v uradni Excel.',
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _imeCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Ime *',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _priimekCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Priimek *',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      Text(
                        'Organizacija / Pripadnost / Enota *',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _enotaCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Vpišite poljubno organizacijo ali izberite spodaj',
                          prefixIcon: Icon(Icons.account_balance_outlined),
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      // Quick Hotspot preset chips for Windows Mobile Hotspot and Linux NetworkManager.
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: SodnikProfil.prednastavljeneEnote.map((e) {
                          final izbrana = _enotaCtrl.text.trim() == e;
                          return ChoiceChip(
                            label: Text(e, style: const TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            selected: izbrana,
                            onSelected: (_) =>
                                setState(() => _enotaCtrl.text = e),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),

                      Text(
                        'Vloga',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SegmentedButton<String>(
                        segments: SodnikProfil.mozneVloge
                            .map(
                              (v) => ButtonSegment<String>(
                                value: v,
                                label: Text(v, style: const TextStyle(fontSize: 12.5)),
                                icon: Icon(
                                  v == 'Vodja discipline'
                                      ? Icons.workspace_premium_outlined
                                      : Icons.support_agent_outlined,
                                  size: 17,
                                ),
                              ),
                            )
                            .toList(),
                        selected: <String>{_vloga},
                        onSelectionChanged: (s) =>
                            setState(() => _vloga = s.first),
                      ),
                      const SizedBox(height: 14),

                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Dodeljene discipline (opcijsko ali vse)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: pal.textSecondary,
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () {
                              setState(() {
                                if (vseIzbrane) {
                                  _dodeljeneDiscipline.clear();
                                } else {
                                  _dodeljeneDiscipline = DisciplinaInfo
                                      .vseDiscipline
                                      .map((d) => d.id)
                                      .toList();
                                }
                              });
                            },
                            child: Text(vseIzbrane ? 'Počisti' : 'Vse'),
                          ),
                        ],
                      ),
                      // Quick Hotspot preset chips for Windows Mobile Hotspot and Linux NetworkManager.
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: DisciplinaInfo.vseDiscipline.map((d) {
                          final izbrana = _dodeljeneDiscipline.contains(d.id);
                          return FilterChip(
                            label: Text(
                              '${d.rimskaStevilka}. ${d.kratkiNaziv}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: izbrana,
                            visualDensity: VisualDensity.compact,
                            onSelected: (sel) {
                              setState(() {
                                if (sel) {
                                  if (!_dodeljeneDiscipline.contains(d.id)) {
                                    _dodeljeneDiscipline.add(d.id);
                                  }
                                } else {
                                  _dodeljeneDiscipline.remove(d.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),

                      // Kompaktni razširljivi podpis sodnika
                      if (!_urejaPodpis &&
                          SignatureVectorCodec.hasValidSignature(_podpisSodnikaBase64))
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: pal.surfaceSubtle,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: pal.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 96,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: pal.border),
                                ),
                                child: SignaturePreviewWidget(
                                  rawSignature: _podpisSodnikaBase64!,
                                  penColor: const Color(0xFF141B17),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Podpis sodnika shranjen',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: pal.success,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  _podpisCtrl.clear();
                                  setState(() => _urejaPodpis = true);
                                },
                                child: const Text('Spremeni'),
                              ),
                            ],
                          ),
                        )
                      else
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          initiallyExpanded: _urejaPodpis,
                          onExpansionChanged: (v) =>
                              setState(() => _urejaPodpis = v),
                          title: Text(
                            'Digitalni podpis sodnika (neobvezno tukaj)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: pal.textPrimary,
                            ),
                          ),
                          children: [
                            PodpisnoPlatnoWidget(
                              controller: _podpisCtrl,
                              naslov: 'Podpis za uradne zapisnike',
                              visina: 115,
                              onPodpisAktivnost: (aktivno) =>
                                  setState(() => _podpisuje = aktivno),
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.tonalIcon(
                                onPressed: () {
                                  if (_podpisCtrl.isEmpty) return;
                                  final encoded = SignatureVectorCodec.encodeFromController(
                                    _podpisCtrl,
                                  );
                                  if (encoded != null && encoded.isNotEmpty) {
                                    HapticFeedback.mediumImpact();
                                    setState(() {
                                      _podpisSodnikaBase64 = encoded;
                                      _urejaPodpis = false;
                                    });
                                  }
                                },
                                icon: const Icon(Icons.check, size: 17),
                                label: const Text('Potrdi podpis'),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // KORAK 2: POVEZAVA S STREŽNIKOM (QR + ROČNI VNOS)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _KorakGlava(
                        stevilka: '2',
                        naslov: 'Povezava na strežnik (Hotspot)',
                        podnaslov: 'Skenirajte QR kodo iz SK-Evidence ali vnesite IP, vrata in PIN.',
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _skenirajQr,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text(
                          'Skeniraj QR kodo iz SK-Evidence',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Quick Hotspot preset chips for Windows Mobile Hotspot and Linux NetworkManager.
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          ActionChip(
                            label: const Text('Windows Hotspot (192.168.137.1)', style: TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                setState(() => _ipCtrl.text = '192.168.137.1'),
                          ),
                          ActionChip(
                            label: const Text('Linux (10.42.0.1)', style: TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                setState(() => _ipCtrl.text = '10.42.0.1'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 7,
                            child: TextField(
                              controller: _ipCtrl,
                              style: EditorialMobileTheme.tabular(const TextStyle(fontSize: 14.5)),
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'IP naslov',
                                prefixIcon: Icon(Icons.lan_outlined),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _portCtrl,
                              style: EditorialMobileTheme.tabular(const TextStyle(fontSize: 14.5)),
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                labelText: 'Vrata',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _pinCtrl,
                        style: EditorialMobileTheme.tabular(const TextStyle(fontSize: 14.5)),
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'PIN koda seje',
                          prefixIcon: Icon(Icons.lock_outline),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.wifi_tethering_rounded, size: 19),
                        title: Text(
                          _ssidCtrl.text.trim().isEmpty
                              ? 'Wi-Fi Hotspot (samodejni priklop iz QR)'
                              : 'Wi-Fi Hotspot: ${_ssidCtrl.text}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        children: [
                          TextField(
                            controller: _ssidCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Wi-Fi SSID (iz QR kode)',
                              prefixIcon: Icon(Icons.wifi_rounded),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _wifiPassCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Wi-Fi geslo',
                              prefixIcon: Icon(Icons.key_rounded),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_validacijskaNapaka != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: pal.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: pal.warning.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    _validacijskaNapaka!,
                    style: TextStyle(
                      color: pal.warning,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              if (provider.zadnjaNapaka.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: pal.danger.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: pal.danger.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    provider.zadnjaNapaka,
                    style: TextStyle(
                      color: pal.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Primarni gumb za prijavo in sinhronizacijo
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  icon: provider.seNalaga
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync_rounded),
                  label: Text(
                    provider.seNalaga
                        ? 'Povezovanje in prenos...'
                        : 'Poveži in prijavi se',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                    ),
                  ),
                  onPressed: provider.seNalaga ? null : _poveziInPrijavi,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: provider.seNalaga ? null : _delajOffline,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text(
                    'Delaj offline / Shrani profil',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Zložljive nastavitve videza in lokalnih pravil
              Card(
                child: ExpansionTile(
                  title: const Text(
                    'Videz in lokalne nastavitve pravil',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    provider.jePovezano
                        ? 'Pravila samodejno sinhronizirana s strežnikom'
                        : 'Svetli/temni način, barva in pravila za offline delo',
                    style: TextStyle(fontSize: 12, color: pal.textSecondary),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Temni način (za šibko svetlobo)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        provider.isDarkMode
                            ? 'Temno zeleno-grafitno ozadje'
                            : 'Svetli editorialni način (priporočeno na soncu)',
                        style: TextStyle(fontSize: 12, color: pal.textSecondary),
                      ),
                      value: provider.isDarkMode,
                      onChanged: (_) => provider.toggleTheme(),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: EditorialMobileTheme.barvePoudarka.map((item) {
                        final c = item.$2;
                        final jeIzbrana =
                            provider.seedColor.toARGB32() == c.toARGB32();
                        return ChoiceChip(
                          avatar: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                          ),
                          label: Text(item.$1, style: const TextStyle(fontSize: 11.5)),
                          selected: jeIzbrana,
                          onSelected: (_) => provider.spremeniBarvo(c),
                        );
                      }).toList(),
                    ),
                    const Divider(height: 22),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment<String>(
                          value: 'drzavno',
                          label: Text('Državno (ZGS)', style: TextStyle(fontSize: 12)),
                        ),
                        ButtonSegment<String>(
                          value: 'lokalno',
                          label: Text('Lokalno / Krožek', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                      selected: <String>{_tipTekmovanja},
                      onSelectionChanged: (s) {
                        setState(() {
                          _tipTekmovanja = s.first;
                          if (_tipTekmovanja == 'drzavno') {
                            _balonMejaCtrl.text = '45.0';
                            _balonPoljaCtrl.text = '45, 30, 20, 10, 5';
                          } else {
                            _balonPoljaCtrl.text = '45, 30, 20, 15, 10, 5';
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: TextField(
                            controller: _balonMejaCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Balon meja (s)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 6,
                          child: TextField(
                            controller: _balonPoljaCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Točke polj Balon',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Numbered step section header badge used for Step 1 (Identiteta) and Step 2 (Povezava).
class _KorakGlava extends StatelessWidget {
  final String stevilka;
  final String naslov;
  final String podnaslov;

  const _KorakGlava({
    required this.stevilka,
    required this.naslov,
    required this.podnaslov,
  });

  @override
  Widget build(BuildContext context) {
    final pal = EditorialMobilePalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: pal.primary,
          foregroundColor: Colors.white,
          child: Text(
            stevilka,
            style: EditorialMobileTheme.tabular(
              const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                naslov,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: pal.textPrimary,
                ),
              ),
              Text(
                podnaslov,
                style: TextStyle(fontSize: 12, color: pal.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
