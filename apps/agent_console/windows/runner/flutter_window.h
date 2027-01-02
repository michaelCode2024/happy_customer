#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <shellapi.h>

#include <memory>
#include <string>

#include "win32_window.h"

/**
 * Windows 原生宿主窗口，承载 Flutter 视图并注册 `tongyu/alerts` 原生提醒通道，
 * 支持系统托盘右下角桌面通知、任务栏图标闪烁、原生提示音与中文语音播报及窗口标题未读角标。
 */
class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SetupAlertChannel();
  void EnsureTrayIcon();
  void RemoveTrayIcon();
  void ShowBalloonAlert(const std::wstring& title, const std::wstring& body);
  void FlashTaskbarIfBackground(bool force);
  void StopTaskbarFlash();
  void RestoreAndFocusWindow();

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      alert_channel_;
  NOTIFYICONDATAW nid_{};
  bool tray_added_ = false;
  std::string pending_conversation_id_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
