import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/util/browser_theme.dart';

/// 同一条边有多个来源时，优先使用最后显示的栏。被覆盖的路由不参与取色。
class _BarColors extends ValueNotifier<Color?> {
  _BarColors() : super(null);

  final _colors = <_BrowserBarChromeState, Color>{};
  final height = ValueNotifier<double>(0);
  bool _scheduled = false;

  void update(_BrowserBarChromeState owner, Color? color) {
    if (_colors[owner] == color) return;
    _colors.remove(owner);
    if (color != null) _colors[owner] = color;
    refresh();
  }

  void refresh() {
    // build 和 dispose 都可能在组件树锁定时发生。同一帧的移除和登记只通知一次。
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      final active = _colors.keys.lastOrNull;
      value = _colors[active];
      // 读取布局结果，包含字体缩放、输入栏增高和手势区，横屏两侧不猜固定栏高。
      if (active != null && !active.widget._top) {
        height.value = active.context.size?.height ?? 0;
      } else {
        height.value = 0;
      }
    });
  }
}

class BrowserChrome {
  // 独立窗口可能已在网页外绘制系统栏。此时 Chrome 沿用安装时的
  // manifest 主题色和白色手势区，不能再加高度或依赖动态 meta 改色。
  static bool get fixedStatusBar =>
      isAndroidStandalone && browserSafeInsets.value.top == 0;
  static bool get fixedNavigationBar =>
      isAndroidStandalone && browserSafeInsets.value.bottom == 0;

  static final _tops = _BarColors();
  static final _bottoms = _BarColors();
  static ValueListenable<Color?> get top => _tops;
  static ValueListenable<Color?> get bottom => _bottoms;
  static ValueListenable<double> get bottomHeight => _bottoms.height;

  /// 安卓状态栏不铺实色，让页面顶部自己透出来；只按亮度改图标。
  static SystemUiOverlayStyle overlayFor(Color top) {
    final lightIcons = top.computeLuminance() < 0.45;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }
}

/// 页面只登记贴边颜色，安全距离由 AppSafeArea 和贴底控件消费。
class BrowserBarChrome extends StatefulWidget {
  const BrowserBarChrome.top(
      {super.key, required this.color, required this.child})
      : _top = true;
  const BrowserBarChrome.bottom(
      {super.key, required this.color, required this.child})
      : _top = false;

  final bool _top;
  final Color color;
  final Widget child;

  @override
  State<BrowserBarChrome> createState() => _BrowserBarChromeState();
}

class _BrowserBarChromeState extends State<BrowserBarChrome> {
  _BarColors? _registered;

  @override
  void dispose() {
    _registered?.update(this, null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = widget._top ? BrowserChrome._tops : BrowserChrome._bottoms;
    if (_registered != target) _registered?.update(this, null);
    _registered = target;
    target.update(
        this, TickerMode.valuesOf(context).enabled ? widget.color : null);
    return widget._top
        ? AnnotatedRegion<SystemUiOverlayStyle>(
            value: BrowserChrome.overlayFor(widget.color), child: widget.child)
        : NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              target.refresh();
              return false;
            },
            child: SizeChangedLayoutNotifier(child: widget.child),
          );
  }
}
