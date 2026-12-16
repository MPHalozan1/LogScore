// ============================================================================
// FILE: lib/frontend/screens/server_tab.dart
// ROLE: Nadzorni center za 1-klik strojno Wi-Fi dostopno točko (HotspotManager)
//       in lokalni offline HTTP strežnik (LocalServerManager prek provider.server):
//       samodejna zaznava IP naslova, 1-klik pravilo Windows Požarnega zidu,
//       vedno vidni dvojni QR kodi za sodnike (samodejna povezava na Wi-Fi + API)
//       in gledalce (/live + Wi-Fi QR), zložljive napredne nastavitve ter pregled
//       prijavljenih sodnikov in dnevnika v živo.
// LAYER & APP: SK-Evidenca, Frontend (Tab Screen)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/dashboard_screen.dart (NadzornaPlosca, indeks 6 ter onServerBadgeTap)
// OUTBOUND CONNECTIONS:
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider.server, aktivnoTekmovanje)
//   - lib/backend/local_server.dart (LocalServerManager + HotspotManager)
//   - lib/backend/models.dart (SodnikZGS, PovezanaNaprava, DnevnikVnosa)
//   - lib/backend/pravilnik_presets.dart (kDisciplineKratkiNazivi)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalCard, TacticalStatusBadge, NativeQrCodeWidget)
//   - lib/frontend/theme.dart (EditorialPalette.of, TacticalTheme.tabular)
// CROSS-APP LINKS:
//   - QR koda za sodnike izriše JSON server.judgeQrPayload (ssid, wifiPass, ip, port, pin),
//     ki ga ZGS-Sodnik prebere v QrScannerScreen ter samodejno poveže telefon.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../../backend/tekmovanje_provider.dart';
import '../theme.dart';
import '../widgets/tactical_widgets.dart';

class ZavihekServer extends StatefulWidget {
  final TekmovanjeProvider provider;

  const ZavihekServer({super.key, required this.provider});

  @override
  State<ZavihekServer> createState() => _ZavihekServerState();
}

class _ZavihekServerState extends State<ZavihekServer> {
  late TextEditingController _pinController;
  late TextEditingController _portController;
  late TextEditingController _ssidController;
  late TextEditingController _wifiPassController;
  bool _openingFirewall = false;
  String? _validationError;
  String? _selectedSodnikId;

  @override
  void initState() {
    super.initState();
    final server = widget.provider.server;
    _pinController = TextEditingController(text: server.securityPin);
    _portController = TextEditingController(text: server.port.toString());
    _ssidController = TextEditingController(text: server.hotspot.ssid);
    _wifiPassController = TextEditingController(text: server.hotspot.passphrase);
  }

  @override
  void dispose() {
    _pinController.dispose();
    _portController.dispose();
    _ssidController.dispose();
    _wifiPassController.dispose();
    super.dispose();
  }

  int _parsirajVrata() {
    final p = int.tryParse(_portController.text.trim()) ?? 8080;
    return p.clamp(1024, 65535);
  }

  Future<void> _shraniInPonovnoZazeni() async {
    final ssid = _ssidController.text.trim();
    final pass = _wifiPassController.text.trim();
    final pin = _pinController.text.trim().isEmpty ? '1234' : _pinController.text.trim();
    final port = _parsirajVrata();

    if (ssid.isEmpty) {
      setState(() => _validationError = 'Ime Wi-Fi omrežja (SSID) ne sme biti prazno.');
      return;
    }
    if (pass.length < 8) {
      setState(() => _validationError = 'Geslo za Wi-Fi Hotspot mora imeti najmanj 8 znakov.');
      return;
    }
    setState(() => _validationError = null);

    final server = widget.provider.server;
    await server.hotspot.shraniNastavitve(
      novSsid: ssid,
      novoGeslo: pass,
      novPort: port,
      novPin: pin,
    );
    await server.restart(newPin: pin, customPort: port, restartHotspot: true);
    if (!mounted) return;
    _ssidController.text = server.hotspot.ssid;
    _wifiPassController.text = server.hotspot.passphrase;
    _portController.text = server.port.toString();
    _pinController.text = server.securityPin;
  }

  Future<void> _odpriPozarniZid() async {
    setState(() => _openingFirewall = true);
    final server = widget.provider.server;
    final ok = await server.hotspot.allowFirewallPort(server.port);
    if (!mounted) return;
    setState(() => _openingFirewall = false);
    final pal = EditorialPalette.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Pravilo Windows Požarnega zidu za vrata ${server.port} je odprto.'
              : 'Pravilo ni bilo potrjeno (preverite skrbniško dovoljenje UAC).',
        ),
        backgroundColor: ok ? pal.success : pal.warning,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final server = widget.provider.server;
    final hotspot = server.hotspot;
    final tekma = widget.provider.aktivnoTekmovanje;
    final isRunning = server.isRunning;
    final pal = EditorialPalette.of(context);
    final interfaces = server.visibleInterfaces;
    final liveUrl = 'http://${server.currentIp}:${server.port}/live';

    final leftPanel = TacticalCard(
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Hero statusna kartica (Hotspot antena + Strežnik + Požarni zid)
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: (isRunning ? pal.success : pal.primary).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    hotspot.isActive ? Icons.wifi_tethering_rounded : Icons.router_outlined,
                    size: 28,
                    color: isRunning ? pal.success : pal.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Offline Povezovalni Center (Hotspot + API)',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TacticalStatusBadge(
                            label: hotspot.isActive ? 'Wi-Fi Antena: ${hotspot.ssid}' : 'Wi-Fi Antena: izklopljena',
                            color: hotspot.isActive ? pal.success : pal.textSecondary,
                            icon: Icons.wifi_tethering,
                          ),
                          TacticalStatusBadge(
                            label: isRunning ? '${server.currentIp}:${server.port}' : 'HTTP ustavljen',
                            color: isRunning ? pal.primary : pal.danger,
                            icon: Icons.lan_outlined,
                          ),
                          TacticalStatusBadge(
                            label: hotspot.firewallAllowed == true
                                ? 'Požarni zid: OK'
                                : (hotspot.firewallAllowed == false ? 'Požarni zid: ZAPRTO' : 'Požarni zid: ?'),
                            color: hotspot.firewallAllowed == true
                                ? pal.success
                                : (hotspot.firewallAllowed == false ? pal.warning : pal.textSecondary),
                            icon: Icons.shield_outlined,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Samodejno zaznaj najboljši IP vmesnik',
                  icon: const Icon(Icons.my_location_rounded),
                  onPressed: () async {
                    server.manualIpLocked = false;
                    await server.osveziOmrezneVmesnike();
                    if (server.isRunning) {
                      await server.preveriDosegljivostStreznika();
                    }
                  },
                ),
              ],
            ),

            if (hotspot.lastError.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: pal.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: pal.warning.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: pal.warning, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hotspot.lastError,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Primarni akcijski gumbi
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  icon: hotspot.isBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(isRunning ? Icons.stop_circle_outlined : Icons.wifi_tethering_rounded),
                  label: Text(
                    isRunning ? 'Ustavi Hotspot + strežnik' : 'Zaženi Hotspot + strežnik',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isRunning ? pal.danger : pal.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
                  ),
                  onPressed: hotspot.isBusy
                      ? null
                      : () {
                          if (isRunning) {
                            server.stop(stopHotspot: true);
                          } else {
                            server.zazeniVseSamodejno();
                          }
                        },
                ),
                if (isRunning)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: const Text('Ponovni zagon'),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14)),
                    onPressed: hotspot.isBusy
                        ? null
                        : () => server.restart(
                              newPin: _pinController.text,
                              customPort: _parsirajVrata(),
                              restartHotspot: true,
                            ),
                  ),
                OutlinedButton.icon(
                  icon: _openingFirewall
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(
                          Icons.security_rounded,
                          size: 18,
                          color: hotspot.firewallAllowed == true ? pal.success : pal.warning,
                        ),
                  label: Text(
                    hotspot.firewallAllowed == true ? 'Požarni zid odprt' : 'Odpri požarni zid',
                  ),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14)),
                  onPressed: _openingFirewall ? null : _odpriPozarniZid,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: const Text('Test povezave'),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14)),
                  onPressed: isRunning ? () => server.preveriDosegljivostStreznika() : null,
                ),
              ],
            ),

            if (server.selfCheckMessage.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                server.selfCheckMessage,
                style: TacticalTheme.tabular(
                  TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: server.selfCheckPassed == false ? pal.warning : pal.success,
                  ),
                ),
              ),
            ],

            const Divider(height: 24),

            // 2. Vedno vidni dvojni QR panel (Sodniki + Gledalci) ter kartica /prva-pomoc
            LayoutBuilder(
              builder: (ctx, c) {
                final sodniki = widget.provider.aktivnoTekmovanje?.sodnikiZgs ?? [];
                final izbraniSodnik = _selectedSodnikId == null
                    ? null
                    : sodniki.where((s) => s.sodnikId == _selectedSodnikId).firstOrNull;
                final qrData = server.buildJudgeQrPayload(sodnik: izbraniSodnik);

                final judgeCard = Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: pal.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: pal.primary.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.qr_code_scanner_rounded, color: pal.primary, size: 18),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Sodniki (ZGS-Sodnik)',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: pal.textPrimary),
                            ),
                          ),
                        ],
                      ),
                      if (sodniki.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String?>(
                          initialValue: izbraniSodnik?.sodnikId,
                          isDense: true,
                          decoration: const InputDecoration(
                            labelText: 'Profil v QR kodi (opcijsko)',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Splošna QR (samo povezava + Wi-Fi)'),
                            ),
                            ...sodniki.map(
                              (s) => DropdownMenuItem<String?>(
                                value: s.sodnikId,
                                child: Text(
                                  '${s.polnoIme} (${s.enota})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (v) => setState(() => _selectedSodnikId = v),
                        ),
                      ],
                      const SizedBox(height: 10),
                      NativeQrCodeWidget(data: qrData, size: 148),
                      const SizedBox(height: 10),
                      _PodatekZnacka(oznaka: 'WI-FI', vrednost: '${hotspot.ssid} / ${hotspot.passphrase}'),
                      const SizedBox(height: 6),
                      _PodatekZnacka(oznaka: 'STREŽNIK', vrednost: '${server.currentIp}:${server.port} • PIN ${server.securityPin}'),
                      const SizedBox(height: 6),
                      Text(
                        izbraniSodnik != null
                            ? 'Enotna QR za ${izbraniSodnik.polnoIme}: poveže telefon, shrani OE ter priloži podpis.'
                            : '1 skeniranje v aplikaciji ZGS-Sodnik samodejno poveže telefon na PC Wi-Fi in strežnik.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: pal.textSecondary),
                      ),
                    ],
                  ),
                );

                final spectatorCard = Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: pal.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: pal.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.live_tv_rounded, color: pal.success, size: 18),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Gledalci (/live rezultati)',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: pal.textPrimary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          Column(
                            children: [
                              Text('1. Wi-Fi omrežje', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.textSecondary)),
                              const SizedBox(height: 4),
                              NativeQrCodeWidget(data: hotspot.spectatorWifiQrPayload, size: 112),
                            ],
                          ),
                          Column(
                            children: [
                              Text('2. Rezultati v živo', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.textSecondary)),
                              const SizedBox(height: 4),
                              NativeQrCodeWidget(data: liveUrl, size: 112),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _PodatekZnacka(oznaka: 'URL', vrednost: liveUrl),
                      const SizedBox(height: 6),
                      Text(
                        'Gledalec s kamero najprej skenira Wi-Fi QR, nato URL za živo lestvico v brskalniku.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: pal.textSecondary),
                      ),
                    ],
                  ),
                );

                if (c.maxWidth < 680) {
                  return Column(
                    children: [judgeCard, const SizedBox(height: 12), spectatorCard],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: judgeCard),
                    const SizedBox(width: 12),
                    Expanded(child: spectatorCard),
                  ],
                );
              },
            ),

            const SizedBox(height: 14),

            // 2b. Spletna forma za Prvo pomoč (/prva-pomoc)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: pal.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: Row(
                children: [
                  NativeQrCodeWidget(data: server.prvaPomocUrl, size: 96),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.medical_services_outlined, size: 18, color: pal.primary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Spletna forma Prva pomoč (/prva-pomoc)',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: pal.textPrimary),
                              ),
                            ),
                            TacticalStatusBadge(
                              label: 'Zapisnikov: ${widget.provider.aktivnoTekmovanje?.prvaPomocZapisniki.length ?? 0}',
                              color: pal.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '100 % offline brskalniška forma za ekipo Prve pomoči (tablica/telefon v omrežju) z digitalnim podpisom.',
                          style: TextStyle(fontSize: 12, color: pal.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        _PodatekZnacka(oznaka: 'URL', vrednost: server.prvaPomocUrl),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.open_in_browser_rounded, size: 17),
                              label: const Text('Odpri v brskalniku'),
                              onPressed: isRunning
                                  ? () => launchUrl(
                                        Uri.parse('http://127.0.0.1:${server.port}/prva-pomoc?pin=${server.securityPin}'),
                                        mode: LaunchMode.externalApplication,
                                      )
                                  : null,
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text('Kopiraj povezavo'),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: server.prvaPomocUrl));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('URL za /prva-pomoc kopiran.')),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 3. Zložljive napredne omrežne nastavitve
            Container(
              decoration: BoxDecoration(
                color: pal.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: pal.border),
              ),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: Icon(Icons.tune_rounded, color: pal.primary),
                title: const Text(
                  'Napredne omrežne nastavitve (IP, Wi-Fi SSID/geslo, vrata, PIN)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                children: [
                  const SizedBox(height: 8),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Omrežni vmesnik / IP naslov',
                      prefixIcon: Icon(Icons.lan_outlined),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    ),
                    child: interfaces.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              'Ni zaznanih aktivnih IPv4 vmesnikov (${server.currentIp}).',
                              style: TextStyle(color: pal.textSecondary, fontSize: 13),
                            ),
                          )
                        : DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: interfaces.any((n) => n.ip == server.currentIp)
                                  ? server.currentIp
                                  : interfaces.first.ip,
                              items: interfaces.map((info) {
                                return DropdownMenuItem<String>(
                                  value: info.ip,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${info.ip}  (${info.interfaceName})',
                                          overflow: TextOverflow.ellipsis,
                                          style: TacticalTheme.tabular(const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      TacticalStatusBadge(
                                        label: info.oznakaTipa,
                                        color: info.isPreferredHotspot
                                            ? pal.success
                                            : (info.isVirtual ? pal.textSecondary : pal.primary),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  server.izberiIp(val, rocnazaklenitev: true);
                                  if (server.isRunning) {
                                    server.preveriDosegljivostStreznika();
                                  }
                                }
                              },
                            ),
                          ),
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: server.showVirtualInterfaces,
                    title: Text(
                      'Prikaži navidezne / VPN vmesnike (vEthernet, WSL, Docker, VMware)',
                      style: TextStyle(fontSize: 12, color: pal.textSecondary),
                    ),
                    onChanged: (v) => server.nastaviPrikazNavideznihVmesnikov(v ?? false),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ssidController,
                          decoration: const InputDecoration(
                            labelText: 'Wi-Fi ime (SSID)',
                            prefixIcon: Icon(Icons.wifi_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _wifiPassController,
                          decoration: const InputDecoration(
                            labelText: 'Wi-Fi geslo (min 8 znakov)',
                            prefixIcon: Icon(Icons.key_rounded),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: TextField(
                          controller: _portController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: TacticalTheme.tabular(const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                          decoration: const InputDecoration(
                            labelText: 'TCP Vrata (Port)',
                            prefixIcon: Icon(Icons.settings_ethernet_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 6,
                        child: TextField(
                          controller: _pinController,
                          style: TacticalTheme.tabular(const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                          decoration: const InputDecoration(
                            labelText: 'Varnostni PIN (ZGS-Sodnik)',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_validationError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _validationError!,
                      style: TextStyle(color: pal.danger, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('Shrani nastavitve in ponovno zaženi'),
                          onPressed: _shraniInPonovnoZazeni,
                        ),
                      ),
                      const SizedBox(width: 10),
                      TextButton.icon(
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        label: const Text('Windows Hotspot'),
                        onPressed: () => server.odpriHotspotNastavitve(),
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

    final sodniki = tekma?.sodnikiZgs ?? <SodnikZGS>[];

    final rightPanel = Column(
      children: [
        Expanded(
          flex: 5,
          child: TacticalCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.how_to_reg_outlined, color: pal.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Prijavljeni sodniki & naprave (${sodniki.length} sodnikov / ${server.povezaneNaprave.length} naprav)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 18),
                Expanded(
                  child: sodniki.isEmpty && server.povezaneNaprave.isEmpty
                      ? Center(
                          child: Text(
                            'Noben sodnik ali telefon še ni povezan.',
                            style: TextStyle(fontStyle: FontStyle.italic, color: pal.textSecondary),
                          ),
                        )
                      : ListView(
                          children: [
                            ...sodniki.map((s) {
                              final ping = s.zadnjiPing;
                              final pingStr = ping != null
                                  ? '${ping.hour.toString().padLeft(2, '0')}:${ping.minute.toString().padLeft(2, '0')}:${ping.second.toString().padLeft(2, '0')}'
                                  : 'Ročni vnos';
                              final online = s.jeAktivnoPovezan;
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                leading: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: online ? pal.success : pal.textSecondary.withValues(alpha: 0.45),
                                  ),
                                ),
                                title: Text(
                                  '${s.polnoIme} • ${s.enota}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                ),
                                subtitle: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text('${s.vloga}${s.ipNaslov.isNotEmpty ? ' • ${s.ipNaslov}' : ''}',
                                        style: TextStyle(fontSize: 12, color: pal.textSecondary)),
                                    ...s.discipline.map(
                                      (d) => TacticalStatusBadge(
                                        label: kDisciplineKratkiNazivi[d] ?? d,
                                        color: pal.primary,
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: Text(
                                  pingStr,
                                  style: TacticalTheme.tabular(
                                    TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: online ? pal.success : pal.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }),
                            ...server.povezaneNaprave
                                .where((dev) => !sodniki.any((s) =>
                                    (dev.sodnikId.isNotEmpty && s.sodnikId == dev.sodnikId) ||
                                    (s.ipNaslov == dev.ip && s.polnoIme == dev.imeSodnika)))
                                .map((dev) {
                              final casStr =
                                  '${dev.zadnjaAktivnost.hour.toString().padLeft(2, '0')}:${dev.zadnjaAktivnost.minute.toString().padLeft(2, '0')}:${dev.zadnjaAktivnost.second.toString().padLeft(2, '0')}';
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                leading: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(shape: BoxShape.circle, color: pal.success),
                                ),
                                title: Text(dev.imeSodnika, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                subtitle: Text(
                                  'IP: ${dev.ip}${dev.enota.isNotEmpty ? ' • ${dev.enota}' : ''}',
                                  style: TextStyle(fontSize: 12, color: pal.textSecondary),
                                ),
                                trailing: Text(
                                  casStr,
                                  style: TacticalTheme.tabular(TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: pal.success)),
                                ),
                              );
                            }),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          flex: 5,
          child: TacticalCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.terminal_rounded, color: pal.warning, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Dnevnik aktivnosti strežnika',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 18),
                Expanded(
                  child: server.dnevnik.isEmpty
                      ? Center(
                          child: Text(
                            'Dnevnik je prazen.',
                            style: TextStyle(fontStyle: FontStyle.italic, color: pal.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          itemCount: server.dnevnik.length,
                          itemBuilder: (ctx, i) {
                            final log = server.dnevnik[i];
                            final casStr =
                                '${log.cas.hour.toString().padLeft(2, '0')}:${log.cas.minute.toString().padLeft(2, '0')}:${log.cas.second.toString().padLeft(2, '0')}';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                '[$casStr] ${log.sporocilo}',
                                style: TacticalTheme.tabular(
                                  TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: log.isError
                                        ? pal.danger
                                        : (log.isWarning ? pal.warning : pal.textPrimary),
                                    fontWeight: i == 0 || log.isWarning ? FontWeight.w600 : FontWeight.normal,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (ctx, c) {
          if (c.maxWidth < 940) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  leftPanel,
                  const SizedBox(height: 16),
                  SizedBox(height: 540, child: rightPanel),
                ],
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: leftPanel),
              const SizedBox(width: 18),
              Expanded(flex: 5, child: rightPanel),
            ],
          );
        },
      ),
    );
  }
}

class _PodatekZnacka extends StatelessWidget {
  final String oznaka;
  final String vrednost;

  const _PodatekZnacka({required this.oznaka, required this.vrednost});

  @override
  Widget build(BuildContext context) {
    final pal = EditorialPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: pal.border),
      ),
      child: Row(
        children: [
          Text(
            '$oznaka:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.textSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              vrednost,
              style: TacticalTheme.tabular(
                TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
