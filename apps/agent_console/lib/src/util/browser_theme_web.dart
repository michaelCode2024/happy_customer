import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

@JS('tongyuSyncTheme')
external JSFunction? get _tongyuSyncTheme;

String _hex(int rgb) =>
    '#${(rgb & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// 网页底色与底部安全区用页面底色。顶栏可以另给颜色，登录蓝头滚走后要换回浅色。
/// 底部安全区若已有贴底栏，必须用栏的颜色，不能再用页面底色。
void syncBrowserTheme(int rgb, bool dark, {int? topRgb, int? bottomRgb}) {
  final color = _hex(rgb);
  final top = _hex(topRgb ?? rgb);
  // 没有贴底栏时传空串，网页不要用页面底色去盖 Home 条。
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
    insets.value = EdgeInsets.fromLTRB(
      pixels(style.paddingLeft),
      pixels(style.paddingTop),
      pixels(style.paddingRight),
      pixels(style.paddingBottom),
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
  web.document.onVisibilityChange.listen((_) => measure());
  return insets;
}

void markAppReady() =>
    web.window.dispatchEvent(web.CustomEvent('tongyu-app-ready'));
