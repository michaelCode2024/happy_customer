import 'dart:async';

import 'package:web/web.dart' as web;

/// 标签页可见且浏览器窗口有焦点，才算「人在看工作台」。
/// 只看可见性不够：坐席切去别的应用、标签页还露着，那也算离开。
/// 查询焦点失败时只看可见性。
bool get viewingWorkbench {
  if (web.document.visibilityState != 'visible') return false;
  try {
    return web.document.hasFocus();
  } catch (_) {
    return true;
  }
}

final List<StreamSubscription<web.Event>> _subscriptions = [];
void Function(bool viewing)? _listener;

void startActivityMonitor(void Function(bool viewing) onChange) {
  stopActivityMonitor();
  _listener = onChange;
  void emit(web.Event _) => _listener?.call(viewingWorkbench);
  _subscriptions.addAll(<StreamSubscription<web.Event>>[
    web.document.onVisibilityChange.listen(emit),
    web.EventStreamProviders.focusEvent.forTarget(web.window).listen(emit),
    web.EventStreamProviders.blurEvent.forTarget(web.window).listen(emit),
  ]);
  scheduleMicrotask(() => _listener?.call(viewingWorkbench));
}

void stopActivityMonitor() {
  for (final subscription in _subscriptions) {
    subscription.cancel();
  }
  _subscriptions.clear();
  _listener = null;
}
