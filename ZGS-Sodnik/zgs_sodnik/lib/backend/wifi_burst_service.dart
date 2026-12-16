//**************************************************************************
// Wi-Fi Burst Service bridging Dart sync workflows to the Android Kotlin   *
// MethodChannel ('logscore/wifi_burst'). Wraps every burst operation in   *
// a strict try/finally block so the hotspot slot is ALWAYS released.      *
//**************************************************************************

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class BurstConnectResult {
  final bool connected;
  final bool bound;
  final bool hotspotFull;
  final bool alreadyConnected;
  final String message;

  const BurstConnectResult({
    required this.connected,
    required this.bound,
    this.hotspotFull = false,
    this.alreadyConnected = false,
    this.message = '',
  });
}

class WifiBurstService {
  static const MethodChannel _channel = MethodChannel('logscore/wifi_burst');

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  static Future<BurstConnectResult> connect({
    required String ssid,
    required String password,
    int timeoutMs = 12000,
  }) async {
    if (!isAndroid || ssid.trim().isEmpty) {
      return const BurstConnectResult(
        connected: true,
        bound: false,
        message: 'Lokalna/LAN povezava brez Wi-Fi preklopa.',
      );
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('connect', {
        'ssid': ssid.trim(),
        'password': password.trim(),
        'timeoutMs': timeoutMs,
      });
      return BurstConnectResult(
        connected: res?['connected'] == true,
        bound: res?['bound'] == true,
        hotspotFull: res?['hotspotFull'] == true,
        alreadyConnected: res?['alreadyConnected'] == true,
        message: (res?['message'] ?? '').toString(),
      );
    } on MissingPluginException {
      return const BurstConnectResult(
        connected: true,
        bound: false,
        message: 'Platformni kanal ni registriran (test/namizje).',
      );
    } catch (e) {
      return BurstConnectResult(
        connected: false,
        bound: false,
        hotspotFull: true,
        message: '$e',
      );
    }
  }

  static Future<bool> bindExistingWifi() async {
    if (!isAndroid) return false;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('bindExistingWifi');
      return res?['bound'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> disconnect() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('disconnect');
    } catch (_) {}
  }

  // Executes [action] inside a strict connect -> action -> disconnect cycle.
  // Guarantees Wi-Fi unbinding in finally even on HTTP error or timeout.
  static Future<T> runBurst<T>({
    required String ssid,
    required String password,
    required Future<T> Function(BurstConnectResult conn) action,
  }) async {
    BurstConnectResult conn = const BurstConnectResult(
      connected: true,
      bound: false,
    );
    try {
      if (ssid.trim().isNotEmpty && isAndroid) {
        conn = await connect(ssid: ssid, password: password);
      } else if (isAndroid) {
        await bindExistingWifi();
      }
      return await action(conn);
    } finally {
      await disconnect();
    }
  }
}
