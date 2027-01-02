import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 顶部和两侧由应用外壳让出，覆盖没有 AppBar 的工单、知识库及弹层。
/// 底部交给导航和输入栏绘制，保持背景延伸到 Home 条。
class AppSafeArea extends StatelessWidget {
  const AppSafeArea({
    super.key,
    required this.child,
    this.browserInsets = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsets browserInsets;

  /// 贴底栏应让出的高度。键盘弹起时为 0。
  static double resolveBottom(MediaQueryData media, double browserBottom) =>
      media.viewInsets.bottom > 0
          ? 0.0
          : math.max(media.padding.bottom, browserBottom);

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // 原生和 CSS 可能同时报告同一个刘海，按边取大值，只消费一次。
    final reserved = EdgeInsets.only(
      left: math.max(media.padding.left, browserInsets.left),
      top: math.max(media.padding.top, browserInsets.top),
      right: math.max(media.padding.right, browserInsets.right),
    );
    final bottom = resolveBottom(media, browserInsets.bottom);
    final physical = math.max(media.viewPadding.bottom, browserInsets.bottom);
    return Padding(
      padding: reserved,
      child: MediaQuery(
        data: media.copyWith(
          size: reserved.deflateSize(media.size),
          padding: EdgeInsets.only(bottom: bottom),
          viewPadding: EdgeInsets.only(bottom: physical),
        ),
        child: child,
      ),
    );
  }
}
