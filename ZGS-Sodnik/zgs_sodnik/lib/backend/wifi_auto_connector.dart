//**************************************************************************
// Legacy Wi-Fi connector wrapper delegating cleanly to WifiBurstService   *
// on channel 'logscore/wifi_burst'. Kept so any existing callers stay     *
// compatible while using the new burst connect/disconnect lifecycle.      *
//**************************************************************************

import 'wifi_burst_service.dart';

class WifiAutoConnector {
  static Future<({bool connected, bool bound, String message})> connectToHotspot({
    required String ssid,
    required String password,
  }) async {
    final res = await WifiBurstService.connect(ssid: ssid, password: password);
    return (connected: res.connected, bound: res.bound, message: res.message);
  }

  static Future<bool> bindExistingWifi() => WifiBurstService.bindExistingWifi();

  static Future<void> disconnectHotspot() => WifiBurstService.disconnect();
}
