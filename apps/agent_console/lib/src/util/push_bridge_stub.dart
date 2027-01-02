import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart';

/// 原生客户端后台提醒桥接，统一适配 Android 值班服务与 Windows / macOS 桌面系统通知。
final ValueNotifier<int> _pushRevision = ValueNotifier<int>(0);

/// 推送或系统提醒开关状态变化通知器。
Listenable get pushStateListenable => _pushRevision;

/// 触发推送提醒状态刷新。
void notifyPushStateChanged() => _pushRevision.value++;

final _conversationEvents = StreamController<String>.broadcast();
bool _handlerBound = false;

bool get _supportsNativeAlerts =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// 监听用户点击操作系统通知（Android 通知栏、Windows 托盘气泡或 macOS 通知中心）回传的目标会话或工单 ID。
Stream<String> notificationConversationEvents() {
  if (!_supportsNativeAlerts) {
    return const Stream.empty();
  }
  if (!_handlerBound) {
    _handlerBound = true;
    const MethodChannel('tongyu/alerts').setMethodCallHandler((call) async {
      if (call.method == 'conversation' && call.arguments is String) {
        final target = (call.arguments as String).trim();
        if (target.isNotEmpty) {
          _conversationEvents.add(target);
        }
      }
    });
  }
  return _conversationEvents.stream;
}

/// 读取 Android 冷启动点击通知携带的初始会话或工单标识。
Future<String?> initialNotificationConversation() async {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    return await const MethodChannel('tongyu/alerts')
        .invokeMethod<String>('initialConversation');
  } catch (_) {
    return null;
  }
}

/// 关闭原生客户端后台系统提醒。
Future<String> disableBackgroundPush(TongYuApi api) async {
  await disableBackgroundAlerts(userDisabled: true);
  if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS) {
    setDeskAlertsEnabled(false);
    notifyPushStateChanged();
    return '桌面后台弹窗提醒已关闭';
  }
  return '后台接待提醒已关闭';
}

/// 退出登录或主动停用时停止 Android 后台轮询并清除未读角标。
Future<void> disableBackgroundAlerts({bool userDisabled = false}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      await const MethodChannel('tongyu/alerts')
          .invokeMethod<void>('disableBackground', {'userDisabled': userDisabled});
      setDeskAlertsEnabled(false);
    } catch (_) {}
  } else if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS) {
    try {
      await const MethodChannel('tongyu/alerts')
          .invokeMethod<void>('setBadge', {'count': 0});
    } catch (_) {}
  }
}

bool get androidPushUnconfirmed => false;

/// 原生客户端无需展示浏览器通知权限申请横幅。
Future<bool> pushNeedsEnable(TongYuApi api) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    // 登录后自动确保 Android 前台值班提醒服务就绪（已授权时静默拉起）。
    unawaited(enableBackgroundPush(api, automatic: true));
  }
  return false;
}

/// 开启原生客户端后台消息提醒（Android 前台值班服务 / Windows & macOS 桌面系统通知）。
Future<String> enableBackgroundPush(TongYuApi api,
    {bool automatic = false}) async {
  if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS) {
    setDeskAlertsEnabled(true);
    notifyPushStateChanged();
    return '桌面系统通知与任务栏提醒已开启';
  }
  if (defaultTargetPlatform != TargetPlatform.android) {
    return '此设备请使用网页版开启浏览器通知';
  }
  try {
    const channel = MethodChannel('tongyu/alerts');
    final message = await channel.invokeMethod<String>('enableBackground', {
      'server': api.server,
      'token': api.token,
      'automatic': automatic,
    });
    final enabled = await channel.invokeMethod<bool>('backgroundEnabled') == true;
    setDeskAlertsEnabled(enabled);
    notifyPushStateChanged();
    if (!enabled && (message == null || message.contains('已开启'))) {
      return '后台提醒未开启，请检查系统通知权限';
    }
    return message ?? '安卓本机消息提醒已开启';
  } catch (_) {
    setDeskAlertsEnabled(false);
    notifyPushStateChanged();
    return '后台提醒未开启，请允许系统通知权限后重试';
  }
}
