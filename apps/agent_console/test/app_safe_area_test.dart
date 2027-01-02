import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tongyu_agent_console/src/ui/app_safe_area.dart';

void main() {
  testWidgets('冷启动后更新安全区，横屏切换时清除旧方向的距离', (tester) async {
    const key = Key('safe-content');
    Future<void> check(EdgeInsets css, Rect expected) async {
      await tester.pumpWidget(MaterialApp(
        builder: (_, child) => AppSafeArea(browserInsets: css, child: child!),
        home: const SafeArea(bottom: false, child: SizedBox.expand(key: key)),
      ));
      expect(tester.getRect(find.byKey(key)), expected);
      final media = MediaQuery.of(tester.element(find.byKey(key)));
      expect(media.size, expected.size);
      expect(media.padding.top, 0);
      expect(media.viewPadding.top, 0);
      expect(media.padding.bottom, css.bottom);
    }

    await check(EdgeInsets.zero, const Rect.fromLTWH(0, 0, 800, 600));
    await check(const EdgeInsets.only(top: 59, bottom: 34),
        const Rect.fromLTWH(0, 59, 800, 541));
    await check(const EdgeInsets.fromLTRB(47, 0, 21, 21),
        const Rect.fromLTWH(47, 0, 732, 600));
    await check(EdgeInsets.zero, const Rect.fromLTWH(0, 0, 800, 600));
  });

  for (final row in [
    (0.0, 34.0, 0.0, 34.0),
    (34.0, 34.0, 0.0, 34.0),
    (0.0, 34.0, 300.0, 0.0),
    (0.0, 0.0, 0.0, 0.0),
    (0.0, 21.0, 0.0, 21.0)
  ]) {
    testWidgets('底部安全区域 native=${row.$1} browser=${row.$2} keyboard=${row.$3}',
        (tester) async {
      MediaQueryData? inside;
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
        data: MediaQueryData(
            size: const Size(800, 600),
            padding: EdgeInsets.only(bottom: row.$1),
            viewPadding: EdgeInsets.only(bottom: row.$1),
            viewInsets: EdgeInsets.only(bottom: row.$3)),
        child: AppSafeArea(
            browserInsets: EdgeInsets.only(bottom: row.$2),
            child: Builder(builder: (context) {
              inside = MediaQuery.of(context);
              return const SizedBox.expand(key: Key('content'));
            })),
      )));
      expect(tester.getBottomLeft(find.byKey(const Key('content'))).dy, 600,
          reason: '安全距离不能把页面整体垫高');
      expect(inside!.padding.bottom, row.$4, reason: '贴底栏自己读取这段高度，页面不再留一条空带');
      expect(inside!.viewInsets.bottom, row.$3,
          reason: '保留键盘距离供 Scaffold 自身避让');
      expect(tester.takeException(), isNull);
    });
  }
}
