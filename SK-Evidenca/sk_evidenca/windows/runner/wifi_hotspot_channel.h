#ifndef RUNNER_WIFI_HOTSPOT_CHANNEL_H_
#define RUNNER_WIFI_HOTSPOT_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <windows.h>
#include <wrl/client.h>
#include <windows.devices.wifidirect.h>

#include <memory>
#include <string>

// Native Windows Wi-Fi Direct Legacy SoftAP + Firewall MethodChannel ("logscore/hotspot").
// Starts the PC's Wi-Fi hotspot antenna without requiring internet access or admin rights.
class WifiHotspotChannel {
 public:
  explicit WifiHotspotChannel(flutter::BinaryMessenger* messenger);
  ~WifiHotspotChannel();

  WifiHotspotChannel(const WifiHotspotChannel&) = delete;
  WifiHotspotChannel& operator=(const WifiHotspotChannel&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableMap StartHotspot(const std::string& ssid,
                                     const std::string& passphrase);
  bool StopHotspot();
  flutter::EncodableMap GetHotspotStatus() const;
  bool CheckFirewallRule(int port) const;
  bool AllowFirewallPort(int port, bool include_port_80) const;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  Microsoft::WRL::ComPtr<
      ABI::Windows::Devices::WiFiDirect::IWiFiDirectAdvertisementPublisher>
      publisher_;
  Microsoft::WRL::ComPtr<
      ABI::Windows::Devices::WiFiDirect::IWiFiDirectConnectionListener>
      listener_;
  EventRegistrationToken status_token_{};
  EventRegistrationToken conn_token_{};
  bool has_status_token_ = false;
  bool has_conn_token_ = false;
  bool is_active_ = false;
  bool com_initialized_ = false;
  std::string active_ssid_;
  std::string active_passphrase_;
};

#endif  // RUNNER_WIFI_HOTSPOT_CHANNEL_H_
