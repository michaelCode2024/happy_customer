import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/app_safe_area.dart';
import 'package:tongyu_agent_console/src/ui/mobile_workbench_nav.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';

Widget _withBar() => MaterialApp(
      theme: RelayTheme.light(),
      home: Scaffold(
        bottomNavigationBar: MobileBottomNavBar(
          currentIndex: 0,
          onTap: (_) {},
          unreadCount: 0,
        ),
      ),
    );

void main() {
  test('状态栏跟页面顶色走，不铺一层实色', () {
    final blue = BrowserChrome.overlayFor(const Color(0xFF2251F5));
    expect(blue.statusBarColor, Colors.transparent);
    expect(blue.statusBarIconBrightness, Brightness.light);
    expect(blue.systemStatusBarContrastEnforced, isFalse);

    final white = BrowserChrome.overlayFor(Colors.white);
    expect(white.statusBarColor, Colors.transparent);
    expect(white.statusBarIconBrightness, Brightness.dark);
    expect(white.systemNavigationBarColor, Colors.transparent);
    expect(white.systemNavigationBarIconBrightness, Brightness.dark);
    expect(white.systemNavigationBarContrastEnforced, isFalse);
  });

  test('底部安全距离只算一次，键盘弹起时不补', () {
    const media = MediaQueryData(size: Size(390, 844));
    expect(
        AppSafeArea.resolveBottom(
            media.copyWith(padding: const EdgeInsets.only(bottom: 34)), 21),
        34);
    expect(
        AppSafeArea.resolveBottom(
            media.copyWith(padding: const EdgeInsets.only(bottom: 0)), 34),
        34);
    expect(
        AppSafeArea.resolveBottom(
            media.copyWith(
                padding: const EdgeInsets.only(bottom: 34),
                viewInsets: const EdgeInsets.only(bottom: 300)),
            34),
        0);
  });

  testWidgets('贴底栏把自己的颜色登记给外层安全区', (tester) async {
    await tester.pumpWidget(const BrowserBarChrome.bottom(
        color: Color(0xFF123456), child: SizedBox()));
    expect(BrowserChrome.bottom.value, const Color(0xFF123456));

    await tester.pumpWidget(_withBar());
    await tester.pump();
    expect(BrowserChrome.bottom.value, Colors.white,
        reason: '工作台底栏是白底，iOS Home 条那一截必须同色');

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump();
    expect(BrowserChrome.bottom.value, isNull, reason: '底栏卸载后不能留着旧颜色');
  });

  testWidgets('被新页面整页盖住时不再登记底栏颜色', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: RelayTheme.light(),
      home: TickerMode(
        enabled: false,
        child: Scaffold(
          bottomNavigationBar: MobileBottomNavBar(
            currentIndex: 0,
            onTap: (_) {},
            unreadCount: 0,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(BrowserChrome.bottom.value, isNull);

    await tester.pumpWidget(_withBar());
    await tester.pump();
    expect(BrowserChrome.bottom.value, Colors.white);
  });
}
