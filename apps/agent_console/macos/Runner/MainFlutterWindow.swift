import AVFoundation
import Cocoa
import FlutterMacOS
import UserNotifications

/// macOS 桌面客户端主宿主窗口，挂载 Flutter 渲染视图并实现 `tongyu/alerts` 原生消息提醒通道。
class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  private let speechSynthesizer = AVSpeechSynthesizer()
  private var alertChannel: FlutterMethodChannel?

  /// 初始化 Flutter 视图控制器、注册插件并绑定原生通知与语音提醒通道。
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    setupAlertChannel(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  /// 播放 macOS 系统内置清脆通知音效；指定音效缺失时回退系统标准提示音。
  private func playSystemTone() {
    if let sound = NSSound(named: NSSound.Name("Glass")) {
      sound.play()
    } else {
      NSSound.beep()
    }
  }

  /// 按配置执行中文语音合成播报或纯铃声提醒；本机缺少中文语音包时自动回退系统提示音。
  ///
  /// - Parameters:
  ///   - text: 待朗读的中文提醒短句。
  ///   - toneOnly: 为 true 时仅播放系统提示音而不调用语音合成。
  private func speakOrBeep(text: String, toneOnly: Bool) {
    if toneOnly || text.isEmpty {
      playSystemTone()
      return
    }
    if speechSynthesizer.isSpeaking {
      speechSynthesizer.stopSpeaking(at: .immediate)
    }
    let utterance = AVSpeechUtterance(string: text)
    if let zhVoice = AVSpeechSynthesisVoice(language: "zh-CN") {
      utterance.voice = zhVoice
      utterance.rate = AVSpeechUtteranceDefaultSpeechRate
      utterance.volume = 0.8
      speechSynthesizer.speak(utterance)
    } else {
      playSystemTone()
    }
  }

  /// 向 macOS 系统通知中心投递桌面横幅通知，并请求程序坞图标跳动提示坐席。
  ///
  /// - Parameters:
  ///   - title: 通知主标题（通常为访客名称）。
  ///   - body: 通知正文摘要。
  ///   - conversationId: 关联会话或工单目标标识，点击通知时回传给 Flutter 路由跳转。
  private func deliverMacNotification(title: String, body: String, conversationId: String) {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
      guard granted else { return }
      let content = UNMutableNotificationContent()
      content.title = title.isEmpty ? "KeenChat 新提醒" : title
      content.body = body.isEmpty ? "您有一条新的客户咨询或工单待处理" : body
      if !conversationId.isEmpty {
        content.userInfo = ["conversationId": conversationId]
      }
      let req = UNNotificationRequest(
        identifier: "keenchat-\(UUID().uuidString)",
        content: content,
        trigger: nil
      )
      center.add(req, withCompletionHandler: nil)
    }
    DispatchQueue.main.async {
      NSApp.requestUserAttention(.informationalRequest)
    }
  }

  /// 注册 `tongyu/alerts` 方法通道处理器，响应窗口焦点查询、角标更新、测试提醒与实时消息播报。
  private func setupAlertChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "tongyu/alerts", binaryMessenger: messenger)
    self.alertChannel = channel
    UNUserNotificationCenter.current().delegate = self

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "windowFocused":
        result(NSApp.isActive && self.isKeyWindow && !self.isMiniaturized)
      case "tone":
        self.playSystemTone()
        result(nil)
      case "setBadge":
        let count = args["count"] as? Int ?? 0
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
        result(nil)
      case "test":
        let style = args["style"] as? String ?? "sender"
        let sound = args["sound"] as? Bool ?? true
        let desktop = args["desktop"] as? Bool ?? true
        if sound {
          self.speakOrBeep(text: "张先生给你发来了新消息", toneOnly: style == "tone")
        }
        if desktop {
          self.deliverMacNotification(
            title: "KeenChat 测试提醒",
            body: "macOS 系统通知、声音提示与程序坞角标工作正常",
            conversationId: ""
          )
        }
        result(nil)
      case "alert":
        let convId = args["conversationId"] as? String ?? ""
        let sender = args["sender"] as? String ?? "客户"
        let body = args["body"] as? String ?? "发来一条新消息"
        let style = args["style"] as? String ?? "sender"
        let spoken = args["spoken"] as? String ?? ""
        let suppressSound = args["suppressSound"] as? Bool ?? false
        let desktop = args["desktop"] as? Bool ?? true

        if !suppressSound {
          let speechText: String
          if !spoken.isEmpty {
            speechText = spoken
          } else if style == "customer" {
            speechText = "有客户消息，请及时查看"
          } else if style == "sender" && !sender.isEmpty {
            speechText = "\(sender)给你发来了新消息"
          } else {
            speechText = "你有新的消息来了"
          }
          self.speakOrBeep(text: speechText, toneOnly: style == "tone")
        }

        let inBackground = !NSApp.isActive || self.isMiniaturized || !self.isVisible
        if desktop && inBackground {
          self.deliverMacNotification(title: sender, body: body, conversationId: convId)
        }
        result(nil)
      default:
        result(nil)
      }
    }
  }

  /// 响应用户点击系统通知横幅动作，唤醒主窗口并通知 Flutter 打开目标会话或离线工单。
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    NSApp.activate(ignoringOtherApps: true)
    self.makeKeyAndOrderFront(nil)
    if let convId = response.notification.request.content.userInfo["conversationId"] as? String,
      !convId.isEmpty
    {
      alertChannel?.invokeMethod("conversation", arguments: convId)
    }
    completionHandler()
  }
}
