import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:web/web.dart' as web;

@JS('tongyuClearPush')
external JSPromise<JSAny?> _tongyuClearPush();

@JS('tongyuDisablePush')
external JSPromise<JSAny?> _tongyuDisablePush(JSString server, JSString token);

@JS('tongyuPreparePush')
external JSPromise<JSAny?> _tongyuPreparePush(JSString server, JSString token);

@JS('tongyuPushStatus')
external JSObject _tongyuPushStatus();

@JS('tongyuEnablePush')
external JSPromise<JSAny?> _tongyuEnablePush(JSString server, JSString token);

extension type _PushStatus(JSObject _) implements JSObject {
  external JSString? get stage;
}

extension type _JsError(JSObject _) implements JSObject {
  external JSString? get message;
}

/// 推送订阅状态变化时自增，供顶部横幅等界面同步刷新。
/// 卡片开启成功后靠它让横幅立即收起，不用等下次切回页面。
final ValueNotifier<int> _pushRevision = ValueNotifier<int>(0);
Listenable get pushStateListenable => _pushRevision;

// Android 断网重试成功后，唤醒已挂载的提醒横幅重新核对状态。
final _onPushRecovered = ((web.Event event) => notifyPushStateChanged()).toJS;
void notifyPushStateChanged() => _pushRevision.value++;

@JS('navigator.serviceWorker')
external web.ServiceWorkerContainer? get _serviceWorker;

Stream<String> notificationConversationEvents() {
  final worker = _serviceWorker;
  if (worker == null) return const Stream.empty();
  return web.EventStreamProviders.messageEvent
      .forTarget(worker)
      .map((event) => event.data.dartify())
      .where((data) =>
          data is Map &&
          data['type'] == 'OPEN_CONVERSATION' &&
          data['id'] is String)
      .map((data) => (data as Map)['id'] as String);
}

Future<String?> initialNotificationConversation() async =>
    Uri.base.queryParameters['conversation'];

Future<void> disableBackgroundAlerts() async {
  try {
    await _tongyuClearPush().toDart;
  } catch (_) {}
}

Future<String> disableBackgroundPush(TongYuApi api) async {
  try {
    await _tongyuDisablePush(api.server.toJS, api.token.toJS).toDart;
    return '后台消息提醒已关闭';
  } catch (_) {
    return '关闭失败，请检查网络后重试';
  }
}

/// 安卓浏览器允许展示在线提醒，不代表离线推送已经订阅成功。
bool get androidPushUnconfirmed {
  if (!web.window.navigator.userAgent.contains('Android')) return false;
  try {
    return _PushStatus(_tongyuPushStatus()).stage?.toDart != 'enabled';
  } catch (_) {
    return true;
  }
}

Future<bool> pushNeedsEnable(TongYuApi api) async {
  try {
    await _tongyuPreparePush(api.server.toJS, api.token.toJS).toDart;
  } catch (_) {}
  try {
    final stage = _PushStatus(_tongyuPushStatus()).stage?.toDart;
    return stage != 'enabled';
  } catch (_) {
    return true;
  }
}

Future<String> enableBackgroundPush(TongYuApi api) async {
  try {
    if (web.window.navigator.userAgent.contains('Android')) {
      web.window.addEventListener('tongyu-push-recovered', _onPushRecovered);
    }
    // 权限请求留在用户点击事件中，避免 Safari 丢失手势授权。
    final result =
        await _tongyuEnablePush(api.server.toJS, api.token.toJS).toDart;
    return result?.dartify()?.toString() ?? '已开启后台消息提醒';
  } catch (error) {
    final message = _pushErrorText(error);
    if (message.isNotEmpty) return message;
    return '未能开启。请允许浏览器通知后重试。';
  }
}

String _pushErrorText(Object error) {
  try {
    final message = _JsError(error as JSObject).message?.toDart;
    if (message != null && message.trim().isNotEmpty) return message.trim();
  } catch (_) {}
  final text = error.toString().trim();
  const prefix = 'Exception: ';
  if (text.startsWith(prefix)) return text.substring(prefix.length).trim();
  return text == 'null' ? '' : text;
}
