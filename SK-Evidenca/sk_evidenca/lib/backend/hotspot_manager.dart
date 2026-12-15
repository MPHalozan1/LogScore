// ============================================================================
// FILE: lib/backend/hotspot_manager.dart
// ROLE: Upravlja strojno Wi-Fi dostopno točko (Hotspot) neposredno na anteni
//       računalnika brez zahteve po internetni povezavi (Windows Wi-Fi Direct
//       Legacy SoftAP prek MethodChannel 'logscore/hotspot' ali Linux nmcli)
//       ter preverja in odpira Windows Požarni zid za TCP vrata 8080/80.
// LAYER & APP: SK-Evidenca, Backend (Hardware Hotspot & Firewall Control)
// INBOUND CONNECTIONS:
//   - lib/backend.dart (re-export)
//   - lib/backend/local_server.dart (LocalServerManager.hotspot)
//   - lib/frontend/screens/server_tab.dart (ZavihekServer UI in QR za gledalce)
// OUTBOUND CONNECTIONS:
//   - windows/runner/wifi_hotspot_channel.cpp (MethodChannel 'logscore/hotspot')
//   - package:shared_preferences (ključi 'hotspot_ssid', 'hotspot_pass',
//     'srv_port', 'srv_pin')
// CROSS-APP LINKS: Ustvarjena SSID in geslo se zapišeta v judgeQrPayload
//   (ZGS-Sodnik samodejno poveže telefon na Wi-Fi) ter v standardno Wi-Fi QR
//   kodo za gledalce (/live).
// ============================================================================

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HotspotManager {
  static const MethodChannel _channel = MethodChannel('logscore/hotspot');

  static const String _prefSsid = 'hotspot_ssid';
  static const String _prefPass = 'hotspot_pass';
  static const String _prefPort = 'srv_port';
  static const String _prefPin = 'srv_pin';

  String ssid = 'LogScore-Tekma';
  String passphrase = 'LogScore2026';
  int savedPort = 8080;
  String savedPin = '1234';

  bool isActive = false;
  bool isBusy = false;
  bool? firewallAllowed;
  String lastError = '';
  bool _prefsLoaded = false;

  final VoidCallback onStateChange;

  HotspotManager({required this.onStateChange});

  // Standardna Wi-Fi QR vsebina (WPA2) za kamero katerega koli telefona (gledalci /live).
  String get spectatorWifiQrPayload {
    String esc(String v) =>
        v.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll(':', '\\:');
    return 'WIFI:T:WPA;S:${esc(ssid)};P:${esc(passphrase)};;';
  }

  Future<void> naloziNastavitve() async {
    if (_prefsLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString(_prefSsid);
      final p = prefs.getString(_prefPass);
      final prt = prefs.getInt(_prefPort);
      final pin = prefs.getString(_prefPin);
      if (s != null && s.trim().isNotEmpty) ssid = s.trim();
      if (p != null && p.trim().length >= 8) passphrase = p.trim();
      if (prt != null && prt > 0 && prt <= 65535) savedPort = prt;
      if (pin != null && pin.trim().isNotEmpty) savedPin = pin.trim();
      _prefsLoaded = true;
    } catch (_) {}
  }

  Future<void> shraniNastavitve({
    required String novSsid,
    required String novoGeslo,
    required int novPort,
    required String novPin,
  }) async {
    if (novSsid.trim().isNotEmpty) ssid = novSsid.trim();
    if (novoGeslo.trim().length >= 8) passphrase = novoGeslo.trim();
    if (novPort > 0 && novPort <= 65535) savedPort = novPort;
    if (novPin.trim().isNotEmpty) savedPin = novPin.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSsid, ssid);
      await prefs.setString(_prefPass, passphrase);
      await prefs.setInt(_prefPort, savedPort);
      await prefs.setString(_prefPin, savedPin);
    } catch (_) {}
    onStateChange();
  }

  Future<bool> startHotspot() async {
    await naloziNastavitve();
    isBusy = true;
    lastError = '';
    onStateChange();

    try {
      if (Platform.isWindows) {
        final res = await _channel.invokeMapMethod<String, dynamic>('startHotspot', {
          'ssid': ssid,
          'passphrase': passphrase,
        });
        final started = res?['started'] == true;
        isActive = started;
        if (started) {
          final effSsid = (res?['ssid'] ?? '').toString().trim();
          final effPass = (res?['passphrase'] ?? '').toString().trim();
          if (effSsid.isNotEmpty) ssid = effSsid;
          if (effPass.length >= 8) passphrase = effPass;
          lastError = '';
        } else {
          lastError = (res?['error'] ?? 'Zagon Wi-Fi dostopne točke ni uspel.').toString();
        }
        isBusy = false;
        onStateChange();
        return started;
      } else if (Platform.isLinux) {
        final proc = await Process.run('nmcli', [
          'dev',
          'wifi',
          'hotspot',
          'ifname',
          'wlan0',
          'ssid',
          ssid,
          'password',
          passphrase,
        ]);
        isActive = proc.exitCode == 0;
        if (!isActive) {
          lastError = proc.stderr.toString().trim();
        }
        isBusy = false;
        onStateChange();
        return isActive;
      }
    } on MissingPluginException {
      // V testnem ali nepodprtem okolju tiho preskoči strojni klic
      isActive = false;
    } catch (e) {
      isActive = false;
      lastError = 'Napaka Wi-Fi antene: $e';
    }

    isBusy = false;
    onStateChange();
    return isActive;
  }

  Future<void> stopHotspot() async {
    try {
      if (Platform.isWindows) {
        await _channel.invokeMethod('stopHotspot');
      } else if (Platform.isLinux && isActive) {
        await Process.run('nmcli', ['con', 'down', 'Hotspot']);
      }
    } catch (_) {}
    isActive = false;
    onStateChange();
  }

  Future<bool?> checkFirewallRule(int port) async {
    if (!Platform.isWindows) {
      firewallAllowed = true;
      onStateChange();
      return true;
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('checkFirewallRule', {
        'port': port,
      });
      firewallAllowed = res?['allowed'] == true;
    } catch (_) {
      firewallAllowed = null;
    }
    onStateChange();
    return firewallAllowed;
  }

  Future<bool> allowFirewallPort(int port, {bool includePort80 = true}) async {
    if (!Platform.isWindows) return true;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('allowFirewallPort', {
        'port': port,
        'includePort80': includePort80,
      });
      final allowed = res?['allowed'] == true;
      firewallAllowed = allowed;
      onStateChange();
      return allowed;
    } catch (_) {
      return false;
    }
  }
}
