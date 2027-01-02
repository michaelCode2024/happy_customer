#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <mmsystem.h>
#include <sapi.h>

#include <optional>
#include <thread>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {

constexpr UINT kTrayCallbackMessage = WM_APP + 91;
constexpr UINT kTrayIconId = 1001;

/** 将 UTF-8 字符串安全转换为 Windows 宽字符串。 */
std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  int count = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                  static_cast<int>(utf8.size()), nullptr, 0);
  if (count <= 0) {
    return std::wstring();
  }
  std::wstring out(static_cast<size_t>(count), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      out.data(), count);
  return out;
}

/** 播放 Windows 原生系统通知提示音，若音频别名缺失则回退至标准提示音。 */
void PlayNativeAlertTone() {
  if (!PlaySoundW(L"SystemNotification", nullptr,
                  SND_ALIAS | SND_ASYNC | SND_NODEFAULT)) {
    MessageBeep(MB_OK);
  }
}

/** 在后台线程调用 Windows SAPI 朗读短句，无中文语音包或失败时自动回退系统提示音。 */
void SpeakOrPlayToneAsync(std::wstring text, bool tone_only) {
  if (tone_only || text.empty()) {
    PlayNativeAlertTone();
    return;
  }
  std::thread([spoken = std::move(text)]() {
    HRESULT hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    bool com_ready = SUCCEEDED(hr) || hr == RPC_E_CHANGED_MODE;
    bool spoke = false;
    if (com_ready) {
      ISpVoice* voice = nullptr;
      HRESULT vhr = CoCreateInstance(CLSID_SpVoice, nullptr, CLSCTX_ALL,
                                     IID_ISpVoice,
                                     reinterpret_cast<void**>(&voice));
      if (SUCCEEDED(vhr) && voice != nullptr) {
        voice->SetVolume(80);
        HRESULT shr = voice->Speak(spoken.c_str(),
                                   SPF_DEFAULT | SPF_PURGEBEFORESPEAK, nullptr);
        spoke = SUCCEEDED(shr);
        voice->Release();
      }
      if (SUCCEEDED(hr)) {
        CoUninitialize();
      }
    }
    if (!spoke) {
      PlayNativeAlertTone();
    }
  }).detach();
}

const flutter::EncodableValue* FindMapKey(const flutter::EncodableMap& map,
                                          const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  return it == map.end() ? nullptr : &(it->second);
}

std::string ReadMapString(const flutter::EncodableMap& map, const char* key,
                          const char* fallback = "") {
  const auto* val = FindMapKey(map, key);
  if (val != nullptr && std::holds_alternative<std::string>(*val)) {
    return std::get<std::string>(*val);
  }
  return std::string(fallback);
}

bool ReadMapBool(const flutter::EncodableMap& map, const char* key,
                 bool fallback = false) {
  const auto* val = FindMapKey(map, key);
  if (val != nullptr && std::holds_alternative<bool>(*val)) {
    return std::get<bool>(*val);
  }
  return fallback;
}

int ReadMapInt(const flutter::EncodableMap& map, const char* key,
               int fallback = 0) {
  const auto* val = FindMapKey(map, key);
  if (val == nullptr) {
    return fallback;
  }
  if (std::holds_alternative<int32_t>(*val)) {
    return static_cast<int>(std::get<int32_t>(*val));
  }
  if (std::holds_alternative<int64_t>(*val)) {
    return static_cast<int>(std::get<int64_t>(*val));
  }
  return fallback;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetupAlertChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() { this->Show(); });
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  alert_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }
  Win32Window::OnDestroy();
}

void FlutterWindow::EnsureTrayIcon() {
  if (tray_added_) {
    return;
  }
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  ZeroMemory(&nid_, sizeof(nid_));
  nid_.cbSize = sizeof(NOTIFYICONDATAW);
  nid_.hWnd = hwnd;
  nid_.uID = kTrayIconId;
  nid_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid_.uCallbackMessage = kTrayCallbackMessage;
  HICON app_icon = LoadIconW(GetModuleHandleW(nullptr),
                             MAKEINTRESOURCEW(IDI_APP_ICON));
  nid_.hIcon = app_icon != nullptr ? app_icon : LoadIconW(nullptr, IDI_APPLICATION);
  wcsncpy_s(nid_.szTip, L"KeenChat AI 客服工作台", _TRUNCATE);
  if (Shell_NotifyIconW(NIM_ADD, &nid_)) {
    tray_added_ = true;
  }
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_added_) {
    return;
  }
  Shell_NotifyIconW(NIM_DELETE, &nid_);
  tray_added_ = false;
}

void FlutterWindow::ShowBalloonAlert(const std::wstring& title,
                                     const std::wstring& body) {
  EnsureTrayIcon();
  if (!tray_added_) {
    return;
  }
  NOTIFYICONDATAW info = nid_;
  info.uFlags = NIF_INFO;
  info.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
  wcsncpy_s(info.szInfoTitle,
            title.empty() ? L"KeenChat 新消息提醒" : title.c_str(), _TRUNCATE);
  wcsncpy_s(info.szInfo,
            body.empty() ? L"您有一条新的客户咨询或工单待处理" : body.c_str(),
            _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &info);
}

void FlutterWindow::FlashTaskbarIfBackground(bool force) {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  bool in_background = (IsIconic(hwnd) != FALSE) || (GetForegroundWindow() != hwnd);
  if (!force && !in_background) {
    return;
  }
  FLASHWINFO fw{};
  fw.cbSize = sizeof(FLASHWINFO);
  fw.hwnd = hwnd;
  fw.dwFlags = FLASHW_TRAY | FLASHW_TIMERNOFG;
  fw.uCount = 5;
  fw.dwTimeout = 0;
  FlashWindowEx(&fw);
}

void FlutterWindow::StopTaskbarFlash() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  FLASHWINFO fw{};
  fw.cbSize = sizeof(FLASHWINFO);
  fw.hwnd = hwnd;
  fw.dwFlags = FLASHW_STOP;
  FlashWindowEx(&fw);
}

void FlutterWindow::RestoreAndFocusWindow() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  if (IsIconic(hwnd)) {
    ShowWindow(hwnd, SW_RESTORE);
  } else {
    ShowWindow(hwnd, SW_SHOW);
  }
  SetForegroundWindow(hwnd);
  StopTaskbarFlash();
  if (!pending_conversation_id_.empty() && alert_channel_) {
    std::string target = pending_conversation_id_;
    pending_conversation_id_.clear();
    alert_channel_->InvokeMethod(
        "conversation",
        std::make_unique<flutter::EncodableValue>(target));
  }
}

void FlutterWindow::SetupAlertChannel() {
  alert_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "tongyu/alerts",
          &flutter::StandardMethodCodec::GetInstance());

  alert_channel_->SetMethodCallHandler(
      [this](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
              result) {
        const std::string& method = call.method_name();
        const flutter::EncodableMap empty_map;
        const flutter::EncodableMap* args = &empty_map;
        if (call.arguments() != nullptr &&
            std::holds_alternative<flutter::EncodableMap>(*call.arguments())) {
          args = &std::get<flutter::EncodableMap>(*call.arguments());
        }

        if (method == "windowFocused") {
          HWND hwnd = GetHandle();
          bool focused = hwnd != nullptr && !IsIconic(hwnd) &&
                         GetForegroundWindow() == hwnd;
          result->Success(flutter::EncodableValue(focused));
          return;
        }

        if (method == "tone") {
          PlayNativeAlertTone();
          result->Success();
          return;
        }

        if (method == "setBadge") {
          int count = ReadMapInt(*args, "count", 0);
          HWND hwnd = GetHandle();
          if (hwnd != nullptr) {
            if (count > 0) {
              std::wstring title = L"【" + std::to_wstring(count) +
                                   L"条新消息】KeenChat";
              SetWindowTextW(hwnd, title.c_str());
            } else {
              SetWindowTextW(hwnd, L"KeenChat");
            }
          }
          result->Success();
          return;
        }

        if (method == "test") {
          std::string style = ReadMapString(*args, "style", "sender");
          bool desktop = ReadMapBool(*args, "desktop", true);
          bool sound = ReadMapBool(*args, "sound", true);
          if (sound) {
            SpeakOrPlayToneAsync(L"张先生给你发来了新消息", style == "tone");
          }
          if (desktop) {
            ShowBalloonAlert(L"KeenChat 测试提醒",
                             L"Windows 桌面系统通知、声音提醒与任务栏闪烁工作正常");
            FlashTaskbarIfBackground(true);
          }
          result->Success();
          return;
        }

        if (method == "alert") {
          std::string conv_id = ReadMapString(*args, "conversationId", "");
          std::string sender = ReadMapString(*args, "sender", "客户");
          std::string body = ReadMapString(*args, "body", "发来一条新消息");
          std::string style = ReadMapString(*args, "style", "sender");
          std::string spoken = ReadMapString(*args, "spoken", "");
          bool suppress_sound = ReadMapBool(*args, "suppressSound", false);
          bool desktop_enabled = ReadMapBool(*args, "desktop", true);

          if (!conv_id.empty()) {
            pending_conversation_id_ = conv_id;
          }

          if (!suppress_sound) {
            std::wstring speech_text;
            if (!spoken.empty()) {
              speech_text = Utf8ToWide(spoken);
            } else if (style == "customer") {
              speech_text = L"有客户消息，请及时查看";
            } else if (style == "sender" && !sender.empty()) {
              speech_text = Utf8ToWide(sender) + L"给你发来了新消息";
            } else {
              speech_text = L"你有新的消息来了";
            }
            SpeakOrPlayToneAsync(std::move(speech_text), style == "tone");
          }

          HWND hwnd = GetHandle();
          bool in_background = (hwnd == nullptr) || (IsIconic(hwnd) != FALSE) ||
                               (GetForegroundWindow() != hwnd);
          if (desktop_enabled && in_background) {
            std::wstring w_title =
                sender.empty() ? L"KeenChat 新提醒" : Utf8ToWide(sender);
            std::wstring w_body =
                body.empty() ? L"发来一条新消息，点击立即查看" : Utf8ToWide(body);
            ShowBalloonAlert(w_title, w_body);
            FlashTaskbarIfBackground(false);
          }
          result->Success();
          return;
        }

        result->Success();
      });
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_ACTIVATE:
      if (LOWORD(wparam) != WA_INACTIVE) {
        StopTaskbarFlash();
      }
      break;
    case kTrayCallbackMessage: {
      UINT event_code = LOWORD(lparam);
      if (event_code == NIN_BALLOONUSERCLICK || event_code == WM_LBUTTONUP ||
          event_code == WM_LBUTTONDBLCLK) {
        RestoreAndFocusWindow();
      }
      return 0;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
