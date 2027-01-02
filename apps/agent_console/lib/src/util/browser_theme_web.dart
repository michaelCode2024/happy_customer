import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

@JS('tongyuSyncTheme')
external JSFunction? get _tongyuSyncTheme;

final isAndroidStandalone =
    web.window.navigator.userAgent.contains('Android') &&
    web.window.matchMedia('(display-mode: standalone)').matches;

String _hex(int rgb) =>
    '#${(rgb & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// 状态栏和底部手势区分别跟随当前页面及贴底控件。
void syncBrowserTheme(int rgb, bool dark, {int? topRgb, int? bottomRgb}) {
  final color = _hex(rgb);
  final top = _hex(topRgb ?? rgb);
  final bottom = bottomRgb == null ? '' : _hex(bottomRgb);
  final sync = _tongyuSyncTheme;
  if (sync != null) {
    sync.callAsFunction(
        web.window, color.toJS, dark.toJS, top.toJS, bottom.toJS);
  }
}

/// 与应用窗口同寿命。独立 PWA 在启动、恢复和旋转时都可能重新计算 CSS 安全区。
final ValueListenable<EdgeInsets> browserSafeInsets = _observeSafeInsets();

ValueListenable<EdgeInsets> _observeSafeInsets() {
  final probe = web.HTMLDivElement()
    ..id = 'tongyu-safe-area-probe'
    ..setAttribute('aria-hidden', 'true')
    ..style.cssText = 'position:fixed;top:0;left:0;visibility:hidden;'
        'pointer-events:none;box-sizing:content-box;width:0;height:0;'
        'padding:env(safe-area-inset-top,0px) env(safe-area-inset-right,0px) '
        'env(safe-area-inset-bottom,0px) env(safe-area-inset-left,0px)';
  web.document.body!.appendChild(probe);
  final insets = ValueNotifier(EdgeInsets.zero);
  double pixels(String value) =>
      double.tryParse(value.replaceAll('px', '')) ?? 0;
  void measure() {
    final style = web.window.getComputedStyle(probe);
    // 部分独立窗口只缩小 visualViewport，Flutter 的 viewInsets 此时仍可能为零。
    // 缩放页面不等于打开键盘，键盘引发的向上滚动也不应恢复 Home 条。
    final viewport = web.window.visualViewport;
    final keyboard = viewport != null &&
        (viewport.scale - 1).abs() < .01 &&
        web.window.innerHeight - viewport.height > 80;
    insets.value = EdgeInsets.fromLTRB(
      pixels(style.paddingLeft),
      pixels(style.paddingTop),
      pixels(style.paddingRight),
      keyboard ? 0 : pixels(style.paddingBottom),
    );
  }

  measure();
  // 只变 padding 时内容盒尺寸仍为零，必须观察边框盒。
  web.ResizeObserver(
          ((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver __) {
    measure();
  }).toJS)
      .observe(probe, web.ResizeObserverOptions(box: 'border-box'));
  final refresh = ((web.Event _) => measure()).toJS;
  web.window.addEventListener('resize', refresh);
  web.window.addEventListener('pageshow', refresh);
  web.window.addEventListener('orientationchange', refresh);
  web.window.visualViewport?.addEventListener('resize', refresh);
  web.window.visualViewport?.addEventListener('scroll', refresh);
  web.document.onVisibilityChange.listen((_) => measure());
  return insets;
}

void markAppReady() =>
    web.window.dispatchEvent(web.CustomEvent('tongyu-app-ready'));
