// ============================================================================
// FILE: zgs_sodnik/lib/backend/wifi_auto_connector.dart
// ROLE: Dart ovojnica za Android MethodChannel ('logscore/wifi'), ki omogoča
//       samodejno povezavo na računalnikov Wi-Fi Hotspot brez interneta in
//       vezavo procesa aplikacije na Wi-Fi vmesnik (bindProcessToNetwork),
//       tako da Android ne preusmeri lokalnega prometa na mobilne podatke.
// LAYER & APP: ZGS-Sodnik, Backend (Native Wi-Fi Binding)
// INBOUND CONNECTIONS:
//   - lib/backend/povezava_backend.dart (PovezavaProvider.samodejnoPoveziIzQr,
//     poveziInOsvezi, naloziNastavitve)
// OUTBOUND CONNECTIONS:
//   - android/.../MainActivity.kt (MethodChannel 'logscore/wifi')
// ============================================================================

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class WifiAutoConnector {
  static const MethodChannel _channel = MethodChannel('logscore/wifi');

  static bool get _jeAndroid => !kIsWeb && Platform.isAndroid;

  // Samodejno poveže telefon na navedeni Wi-Fi SSID in veže omrežni promet na Wi-Fi.
  static Future<({bool connected, bool bound, String message})> connectToHotspot({
    required String ssid,
    required String password,
  }) async {
    if (!_jeAndroid || ssid.trim().isEmpty) {
      return (connected: false, bound: false, message: '');
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('connectToHotspot', {
        'ssid': ssid.trim(),
        'password': password.trim(),
      });
      return (
        connected: res?['connected'] == true,
        bound: res?['bound'] == true,
        message: (res?['message'] ?? '').toString(),
      );
    } on MissingPluginException {
      return (connected: false, bound: false, message: '');
    } catch (e) {
      return (connected: false, bound: false, message: '$e');
    }
  }

  // Če je telefon že povezan na Wi-Fi brez interneta, veže proces na Wi-Fi vmesnik.
  static Future<bool> bindExistingWifi() async {
    if (!_jeAndroid) return false;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('bindExistingWifi');
      return res?['bound'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> disconnectHotspot() async {
    if (!_jeAndroid) return;
    try {
      await _channel.invokeMethod('disconnectHotspot');
    } catch (_) {}
  }
}
