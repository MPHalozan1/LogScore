#include "wifi_hotspot_channel.h"

#include <roapi.h>
#include <shellapi.h>
#include <windows.security.credentials.h>
#include <wrl/event.h>
#include <wrl/wrappers/corewrappers.h>

#include <atomic>
#include <memory>

namespace {

using ABI::Windows::Devices::WiFiDirect::IWiFiDirectAdvertisement;
using ABI::Windows::Devices::WiFiDirect::IWiFiDirectAdvertisementPublisher;
using ABI::Windows::Devices::WiFiDirect::
    IWiFiDirectAdvertisementPublisherStatusChangedEventArgs;
using ABI::Windows::Devices::WiFiDirect::IWiFiDirectConnectionListener;
using ABI::Windows::Devices::WiFiDirect::
    IWiFiDirectConnectionRequestedEventArgs;
using ABI::Windows::Devices::WiFiDirect::IWiFiDirectLegacySettings;
using ABI::Windows::Devices::WiFiDirect::
    WiFiDirectAdvertisementListenStateDiscoverability_Intensive;
using ABI::Windows::Devices::WiFiDirect::WiFiDirectAdvertisementPublisherStatus;
using ABI::Windows::Devices::WiFiDirect::
    WiFiDirectAdvertisementPublisherStatus_Aborted;
using ABI::Windows::Devices::WiFiDirect::
    WiFiDirectAdvertisementPublisherStatus_Started;
using ABI::Windows::Devices::WiFiDirect::WiFiDirectError;
using ABI::Windows::Devices::WiFiDirect::WiFiDirectError_RadioNotAvailable;
using ABI::Windows::Devices::WiFiDirect::WiFiDirectError_ResourceInUse;
using ABI::Windows::Security::Credentials::IPasswordCredential;
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::HString;
using Microsoft::WRL::Wrappers::HStringReference;

using StatusChangedHandler = __FITypedEventHandler_2_Windows__CDevices__CWiFiDirect__CWiFiDirectAdvertisementPublisher_Windows__CDevices__CWiFiDirect__CWiFiDirectAdvertisementPublisherStatusChangedEventArgs;
using ConnectionRequestedHandler = __FITypedEventHandler_2_Windows__CDevices__CWiFiDirect__CWiFiDirectConnectionListener_Windows__CDevices__CWiFiDirect__CWiFiDirectConnectionRequestedEventArgs;

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                                static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(len), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      out.data(), len);
  return out;
}

std::string WideToUtf8(const wchar_t* wide, unsigned int wide_len) {
  if (!wide || wide_len == 0) return std::string();
  int len = WideCharToMultiByte(CP_UTF8, 0, wide, static_cast<int>(wide_len),
                                nullptr, 0, nullptr, nullptr);
  if (len <= 0) return std::string();
  std::string out(static_cast<size_t>(len), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide, static_cast<int>(wide_len),
                      out.data(), len, nullptr, nullptr);
  return out;
}

std::string HStringToUtf8(HSTRING hstr) {
  if (!hstr) return std::string();
  unsigned int len = 0;
  const wchar_t* raw = WindowsGetStringRawBuffer(hstr, &len);
  return WideToUtf8(raw, len);
}

std::string FormatHrError(const char* stage, HRESULT hr) {
  char buf[96];
  snprintf(buf, sizeof(buf), "%s (HRESULT 0x%08lX)", stage,
           static_cast<unsigned long>(hr));
  return std::string(buf);
}

bool RunHiddenNetsh(const std::wstring& args, DWORD* exit_code_out) {
  std::wstring cmd = L"netsh.exe " + args;
  STARTUPINFOW si{};
  si.cb = sizeof(si);
  si.dwFlags = STARTF_USESHOWWINDOW;
  si.wShowWindow = SW_HIDE;

  PROCESS_INFORMATION pi{};
  BOOL ok = CreateProcessW(nullptr, cmd.data(), nullptr, nullptr, FALSE,
                           CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);
  if (!ok) return false;

  WaitForSingleObject(pi.hProcess, 5000);
  DWORD code = 1;
  GetExitCodeProcess(pi.hProcess, &code);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  if (exit_code_out) *exit_code_out = code;
  return true;
}

}  // namespace

WifiHotspotChannel::WifiHotspotChannel(flutter::BinaryMessenger* messenger) {
  HRESULT ro_hr = RoInitialize(RO_INIT_MULTITHREADED);
  if (ro_hr == S_OK || ro_hr == S_FALSE) {
    com_initialized_ = true;
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "logscore/hotspot",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HandleMethodCall(call, std::move(result));
      });
}

WifiHotspotChannel::~WifiHotspotChannel() {
  StopHotspot();
  if (com_initialized_) {
    RoUninitialize();
    com_initialized_ = false;
  }
}

void WifiHotspotChannel::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* args =
      std::get_if<flutter::EncodableMap>(call.arguments());

  if (call.method_name() == "startHotspot") {
    std::string ssid = "LogScore-Tekma";
    std::string pass = "LogScore2026";
    if (args) {
      auto it_s = args->find(flutter::EncodableValue("ssid"));
      if (it_s != args->end()) {
        if (const auto* s = std::get_if<std::string>(&it_s->second)) {
          if (!s->empty()) ssid = *s;
        }
      }
      auto it_p = args->find(flutter::EncodableValue("passphrase"));
      if (it_p != args->end()) {
        if (const auto* p = std::get_if<std::string>(&it_p->second)) {
          if (p->size() >= 8) pass = *p;
        }
      }
    }
    result->Success(flutter::EncodableValue(StartHotspot(ssid, pass)));
    return;
  }

  if (call.method_name() == "stopHotspot") {
    result->Success(flutter::EncodableValue(StopHotspot()));
    return;
  }

  if (call.method_name() == "getHotspotStatus") {
    result->Success(flutter::EncodableValue(GetHotspotStatus()));
    return;
  }

  if (call.method_name() == "checkFirewallRule") {
    int port = 8080;
    if (args) {
      auto it = args->find(flutter::EncodableValue("port"));
      if (it != args->end()) {
        if (const auto* p = std::get_if<int>(&it->second)) {
          if (*p > 0) port = *p;
        }
      }
    }
    flutter::EncodableMap res;
    res[flutter::EncodableValue("allowed")] =
        flutter::EncodableValue(CheckFirewallRule(port));
    result->Success(flutter::EncodableValue(res));
    return;
  }

  if (call.method_name() == "allowFirewallPort") {
    int port = 8080;
    bool include_80 = true;
    if (args) {
      auto it = args->find(flutter::EncodableValue("port"));
      if (it != args->end()) {
        if (const auto* p = std::get_if<int>(&it->second)) {
          if (*p > 0) port = *p;
        }
      }
      auto it80 = args->find(flutter::EncodableValue("includePort80"));
      if (it80 != args->end()) {
        if (const auto* b = std::get_if<bool>(&it80->second)) {
          include_80 = *b;
        }
      }
    }
    bool ok = AllowFirewallPort(port, include_80);
    flutter::EncodableMap res;
    res[flutter::EncodableValue("allowed")] = flutter::EncodableValue(ok);
    result->Success(flutter::EncodableValue(res));
    return;
  }

  result->NotImplemented();
}

flutter::EncodableMap WifiHotspotChannel::StartHotspot(
    const std::string& ssid, const std::string& passphrase) {
  flutter::EncodableMap out;
  StopHotspot();

  ComPtr<IInspectable> pub_insp;
  HRESULT hr = Windows::Foundation::ActivateInstance(
      HStringReference(
          RuntimeClass_Windows_Devices_WiFiDirect_WiFiDirectAdvertisementPublisher)
          .Get(),
      &pub_insp);
  if (FAILED(hr) || !pub_insp) {
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] = flutter::EncodableValue(
        FormatHrError("WiFiDirectPublisher aktivacija ni uspela", hr));
    return out;
  }

  hr = pub_insp.As(&publisher_);
  if (FAILED(hr) || !publisher_) {
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] =
        flutter::EncodableValue(FormatHrError("IWiFiDirectAdvertisementPublisher", hr));
    return out;
  }

  ComPtr<IWiFiDirectAdvertisement> adv;
  hr = publisher_->get_Advertisement(&adv);
  if (FAILED(hr) || !adv) {
    StopHotspot();
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] =
        flutter::EncodableValue(FormatHrError("get_Advertisement", hr));
    return out;
  }

  adv->put_IsAutonomousGroupOwnerEnabled(TRUE);
  adv->put_ListenStateDiscoverability(
      WiFiDirectAdvertisementListenStateDiscoverability_Intensive);

  ComPtr<IWiFiDirectLegacySettings> legacy;
  hr = adv->get_LegacySettings(&legacy);
  if (FAILED(hr) || !legacy) {
    StopHotspot();
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] =
        flutter::EncodableValue(FormatHrError("get_LegacySettings", hr));
    return out;
  }

  hr = legacy->put_IsEnabled(TRUE);
  if (FAILED(hr)) {
    StopHotspot();
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] =
        flutter::EncodableValue(FormatHrError("LegacySettings.IsEnabled", hr));
    return out;
  }

  std::wstring w_ssid = Utf8ToWide(ssid);
  if (!w_ssid.empty()) {
    HRESULT ssid_hr = legacy->put_Ssid(HStringReference(w_ssid.c_str()).Get());
    if (FAILED(ssid_hr)) {
      std::wstring fallback_ssid = L"DIRECT-LS-" + w_ssid;
      if (fallback_ssid.size() > 32) {
        fallback_ssid.resize(32);
      }
      legacy->put_Ssid(HStringReference(fallback_ssid.c_str()).Get());
    }
  }

  ComPtr<IPasswordCredential> cred;
  if (FAILED(legacy->get_Passphrase(&cred)) || !cred) {
    ComPtr<IInspectable> cred_insp;
    if (SUCCEEDED(Windows::Foundation::ActivateInstance(
            HStringReference(
                RuntimeClass_Windows_Security_Credentials_PasswordCredential)
                .Get(),
            &cred_insp)) &&
        cred_insp) {
      cred_insp.As(&cred);
    }
  }
  if (cred) {
    std::wstring w_pass = Utf8ToWide(passphrase);
    if (w_pass.size() >= 8) {
      cred->put_Password(HStringReference(w_pass.c_str()).Get());
      legacy->put_Passphrase(cred.Get());
    }
  }

  // Activate connection listener so Windows accepts incoming legacy Wi-Fi clients
  ComPtr<IInspectable> list_insp;
  if (SUCCEEDED(Windows::Foundation::ActivateInstance(
          HStringReference(
              RuntimeClass_Windows_Devices_WiFiDirect_WiFiDirectConnectionListener)
              .Get(),
          &list_insp)) &&
      list_insp && SUCCEEDED(list_insp.As(&listener_)) && listener_) {
    auto conn_cb = Callback<Microsoft::WRL::Implements<
        Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>,
        ConnectionRequestedHandler, Microsoft::WRL::FtmBase>>(
        [](IWiFiDirectConnectionListener* /*sender*/,
           IWiFiDirectConnectionRequestedEventArgs* /*args*/) -> HRESULT {
          return S_OK;
        });
    if (SUCCEEDED(listener_->add_ConnectionRequested(conn_cb.Get(),
                                                      &conn_token_))) {
      has_conn_token_ = true;
    }
  }

  struct StartupWaitState {
    HANDLE ready_evt = nullptr;
    std::atomic<int> status{0};
    std::atomic<int> error{0};
    ~StartupWaitState() {
      if (ready_evt) CloseHandle(ready_evt);
    }
  };
  auto wait_state = std::make_shared<StartupWaitState>();
  wait_state->ready_evt = CreateEventW(nullptr, TRUE, FALSE, nullptr);

  auto status_cb = Callback<Microsoft::WRL::Implements<
      Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>,
      StatusChangedHandler, Microsoft::WRL::FtmBase>>(
      [wait_state](
          IWiFiDirectAdvertisementPublisher* /*sender*/,
          IWiFiDirectAdvertisementPublisherStatusChangedEventArgs* args)
          -> HRESULT {
        if (args) {
          WiFiDirectAdvertisementPublisherStatus st{};
          WiFiDirectError err{};
          if (SUCCEEDED(args->get_Status(&st))) {
            wait_state->status.store(static_cast<int>(st));
          }
          if (SUCCEEDED(args->get_Error(&err))) {
            wait_state->error.store(static_cast<int>(err));
          }
          if (st == WiFiDirectAdvertisementPublisherStatus_Started ||
              st == WiFiDirectAdvertisementPublisherStatus_Aborted) {
            if (wait_state->ready_evt) SetEvent(wait_state->ready_evt);
          }
        }
        return S_OK;
      });

  if (SUCCEEDED(publisher_->add_StatusChanged(status_cb.Get(), &status_token_))) {
    has_status_token_ = true;
  }

  hr = publisher_->Start();
  if (FAILED(hr)) {
    StopHotspot();
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] = flutter::EncodableValue(
        FormatHrError("Zagon Wi-Fi antene ni uspel", hr));
    return out;
  }

  if (wait_state->ready_evt) {
    WaitForSingleObject(wait_state->ready_evt, 3500);
  }
  if (has_status_token_) {
    publisher_->remove_StatusChanged(status_token_);
    has_status_token_ = false;
  }

  WiFiDirectAdvertisementPublisherStatus cur_status{};
  if (SUCCEEDED(publisher_->get_Status(&cur_status))) {
    wait_state->status.store(static_cast<int>(cur_status));
  }

  bool started = (wait_state->status.load() ==
                  WiFiDirectAdvertisementPublisherStatus_Started);
  if (!started) {
    int err_code = wait_state->error.load();
    StopHotspot();
    std::string msg = "Wi-Fi dostopna točka se ni mogla zagnati.";
    if (err_code == WiFiDirectError_RadioNotAvailable) {
      msg =
          "Wi-Fi antena na računalniku ni na voljo ali je izklopljena (preveri "
          "letalski način / Wi-Fi stikalo).";
    } else if (err_code == WiFiDirectError_ResourceInUse) {
      msg =
          "Wi-Fi Direct vir je že zaseden (zapri drug hotspot ali ponovno "
          "zaženi Wi-Fi adapter).";
    }
    out[flutter::EncodableValue("started")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("error")] = flutter::EncodableValue(msg);
    return out;
  }

  // Read back effective SSID and Passphrase
  std::string eff_ssid = ssid;
  std::string eff_pass = passphrase;
  HString raw_ssid;
  if (SUCCEEDED(legacy->get_Ssid(raw_ssid.GetAddressOf()))) {
    std::string tmp = HStringToUtf8(raw_ssid.Get());
    if (!tmp.empty()) eff_ssid = tmp;
  }
  ComPtr<IPasswordCredential> cred_out;
  HString raw_pass;
  if (SUCCEEDED(legacy->get_Passphrase(&cred_out)) && cred_out &&
      SUCCEEDED(cred_out->get_Password(raw_pass.GetAddressOf()))) {
    std::string tmp = HStringToUtf8(raw_pass.Get());
    if (!tmp.empty()) eff_pass = tmp;
  }

  is_active_ = true;
  active_ssid_ = eff_ssid;
  active_passphrase_ = eff_pass;

  out[flutter::EncodableValue("started")] = flutter::EncodableValue(true);
  out[flutter::EncodableValue("ssid")] = flutter::EncodableValue(eff_ssid);
  out[flutter::EncodableValue("passphrase")] =
      flutter::EncodableValue(eff_pass);
  out[flutter::EncodableValue("error")] = flutter::EncodableValue("");
  return out;
}

bool WifiHotspotChannel::StopHotspot() {
  if (publisher_) {
    if (has_status_token_) {
      publisher_->remove_StatusChanged(status_token_);
      has_status_token_ = false;
    }
    publisher_->Stop();
    publisher_.Reset();
  }
  if (listener_) {
    if (has_conn_token_) {
      listener_->remove_ConnectionRequested(conn_token_);
      has_conn_token_ = false;
    }
    listener_.Reset();
  }
  is_active_ = false;
  active_ssid_.clear();
  active_passphrase_.clear();
  return true;
}

flutter::EncodableMap WifiHotspotChannel::GetHotspotStatus() const {
  flutter::EncodableMap out;
  out[flutter::EncodableValue("isActive")] =
      flutter::EncodableValue(is_active_);
  out[flutter::EncodableValue("ssid")] = flutter::EncodableValue(active_ssid_);
  out[flutter::EncodableValue("passphrase")] =
      flutter::EncodableValue(active_passphrase_);
  return out;
}

bool WifiHotspotChannel::CheckFirewallRule(int port) const {
  std::wstring args = L"advfirewall firewall show rule name=\"LogScore SK-Evidenca TCP " +
                      std::to_wstring(port) + L"\"";
  DWORD code = 1;
  if (!RunHiddenNetsh(args, &code)) return false;
  return code == 0;
}

bool WifiHotspotChannel::AllowFirewallPort(int port,
                                           bool include_port_80) const {
  std::wstring p_str = std::to_wstring(port);
  std::wstring rule_main = L"LogScore SK-Evidenca TCP " + p_str;
  std::wstring cmd_args =
      L"/c netsh advfirewall firewall delete rule name=\"" + rule_main +
      L"\" >nul 2>&1 & netsh advfirewall firewall add rule name=\"" +
      rule_main + L"\" dir=in action=allow protocol=TCP localport=" + p_str +
      L" profile=any";

  if (include_port_80 && port != 80) {
    cmd_args +=
        L" & netsh advfirewall firewall delete rule name=\"LogScore SK-Evidenca "
        L"TCP 80\" >nul 2>&1 & netsh advfirewall firewall add rule "
        L"name=\"LogScore SK-Evidenca TCP 80\" dir=in action=allow "
        L"protocol=TCP localport=80 profile=any";
  }

  SHELLEXECUTEINFOW sei{};
  sei.cbSize = sizeof(sei);
  sei.fMask = SEE_MASK_NOCLOSEPROCESS;
  sei.lpVerb = L"runas";
  sei.lpFile = L"cmd.exe";
  sei.lpParameters = cmd_args.c_str();
  sei.nShow = SW_HIDE;

  if (!ShellExecuteExW(&sei)) {
    return CheckFirewallRule(port);
  }
  if (sei.hProcess) {
    WaitForSingleObject(sei.hProcess, 15000);
    CloseHandle(sei.hProcess);
  }
  return CheckFirewallRule(port);
}
