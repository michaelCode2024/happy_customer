import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'fake_platform_api.dart';
import 'package:tongyu_agent_console/src/ui/login_shell.dart';
import 'package:tongyu_agent_console/src/ui/login_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_login_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tongyu_agent_console/main.dart';
import 'package:tongyu_agent_console/src/state/credential_store.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';

/// The console's start-up behaviour, driven through the real [SessionController]
/// against a store that never touches the platform channel.
///
/// These assertions are deliberately about what an agent sees on a cold start —
/// the login form, the validation messages, the remembered appearance — rather
/// than about the widget tree's shape, so they survive UI rearrangements.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Finder field(String label) => find
      .descendant(
        of: find.widgetWithText(LoginLabeledField, label),
        matching: find.byType(TextFormField),
      )
      .first;

  Future<void> tapLabel(WidgetTester tester, String label) async {
    final target = find.text(label);
    await Scrollable.ensureVisible(tester.element(target), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  // 平台登录通过独立入口或已保存的门面进入。普通坐席页不展示超管入口。
  Future<void> openPlatform(
      WidgetTester tester, MemoryCredentialStore store) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await store.saveConsoleSurface('platform');
    await tester.pumpWidget(TongYuConsoleApp(credentials: store));
    await tester.pumpAndSettle();
    expect(find.byType(PlatformLoginPage), findsOneWidget);
    expect(find.text('立即登录'), findsOneWidget);
    expect(find.text('申请注册'), findsOneWidget);
  }

  for (final size in const [Size(390, 844), Size(800, 600), Size(1440, 900)]) {
    testWidgets('次级入口切换后表单与返回路径正常 ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final store = MemoryCredentialStore();
      await store.saveServer('http://localhost');
      await tester.pumpWidget(TongYuConsoleApp(credentials: store));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(find.byType(LoginPage), findsOneWidget);
        await openPlatform(tester, store);
        await tapLabel(tester, '切换坐席登录');
        expect(find.byType(LoginPage), findsOneWidget);
        expect(await store.loadConsoleSurface(), 'agent');
        expect(find.text('立即登录'), findsOneWidget);
        expect(field('企业标识'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  Future<void> boot(WidgetTester tester, CredentialStore store) async {
    await tester.pumpWidget(TongYuConsoleApp(credentials: store));
    await tester.pumpAndSettle();
  }

  testWidgets('an empty store lands on the login form', (tester) async {
    await boot(tester, MemoryCredentialStore());

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('账号登录'), findsOneWidget);
    expect(find.text('立即登录'), findsOneWidget);
    expect(find.text('免费注册体验'), findsOneWidget);
    expect(find.text('服务器连接设置'), findsOneWidget);
    expect(field('企业标识'), findsOneWidget);
  });

  testWidgets('submitting an empty form reports every field', (tester) async {
    await boot(tester, MemoryCredentialStore());
    await tapLabel(tester, '服务器连接设置');
    await tester.enterText(field('服务器地址'), '');
    await tapLabel(tester, '立即登录');

    expect(find.text('请填写服务器地址'), findsOneWidget);
    expect(find.text('请填写企业标识'), findsOneWidget);
    expect(find.text('请填写账号或邮箱'), findsOneWidget);
    expect(find.text('请填写登录密码'), findsOneWidget);
  });

  testWidgets('清空服务器地址并折叠后，提交会自动展开并标明必填项', (tester) async {
    await boot(tester, MemoryCredentialStore());
    await tapLabel(tester, '服务器连接设置');
    await tester.enterText(field('服务器地址'), '');
    await tapLabel(tester, '服务器连接设置');
    expect(find.text('服务器地址'), findsNothing);
    await tapLabel(tester, '立即登录');
    expect(find.text('请填写服务器地址'), findsOneWidget);
    expect(find.text('服务器地址'), findsOneWidget);
  });

  testWidgets('手机登录帮助可返回，密码显隐保留输入', (tester) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await boot(tester, MemoryCredentialStore());
    final password = field('登录密码');
    await tester.ensureVisible(password);
    await tester.enterText(password, 'test-password');
    await tester.tap(find.byTooltip('显示密码').first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(password).controller!.text,
        'test-password');
    expect(find.byTooltip('隐藏密码'), findsOneWidget);
    await tapLabel(tester, '登录帮助与支持');
    await tester.pumpAndSettle();
    expect(find.text('登录说明'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(password).controller!.text,
        'test-password');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the remembered appearance is applied before signing in',
      (tester) async {
    final store = MemoryCredentialStore();
    await store.saveThemeMode('light');

    await boot(tester, store);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.light);
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
        Colors.white);
  });

  testWidgets('窄屏使用浅紫底和白色登录卡片', (tester) async {
    await boot(tester, MemoryCredentialStore());
    final canvas = find.byWidgetPredicate(
        (w) => w is Container && w.color == const Color(0xfff6f6ff));
    expect(find.ancestor(of: field('企业标识'), matching: canvas), findsWidgets);
    expect(
        find.ancestor(
            of: field('企业标识'),
            matching: find.byWidgetPredicate((w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color == Colors.white)),
        findsWidgets);
  });

  testWidgets('the operations console is reachable and comes back',
      (tester) async {
    final store = MemoryCredentialStore();
    await openPlatform(tester, store);
    expect(find.text('登录密码'), findsWidgets);
    await tapLabel(tester, '切换坐席登录');
    expect(find.byType(LoginPage), findsOneWidget);
    expect(field('企业标识'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await boot(tester, store);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('an empty operator form reports both fields', (tester) async {
    await openPlatform(tester, MemoryCredentialStore());
    await tapLabel(tester, '立即登录');
    expect(find.text('请输入管理员账号或邮箱及登录密码'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, '请输入登录账号或邮箱'), 'admin@example.com');
    await tapLabel(tester, '立即登录');
    expect(find.text('请输入管理员账号或邮箱及登录密码'), findsOneWidget);
    expect(find.byType(PlatformLoginPage), findsOneWidget);
  });

  testWidgets('both login surfaces fit a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openPlatform(tester, MemoryCredentialStore());
    expect(tester.takeException(), isNull);
    await tapLabel(tester, '切换坐席登录');
    expect(find.byType(LoginPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机登录滚动时浅色顶栏与深色状态栏图标保持可读', (tester) async {
    tester.view.physicalSize = const Size(390, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      BrowserChrome.setTop(null);
    });
    await boot(tester, MemoryCredentialStore());
    expect(BrowserChrome.top.value, const Color(0xFFF6F6FF));
    final overlay = tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first)
        .value;
    expect(overlay.statusBarColor, Colors.transparent,
        reason: '状态栏透明后页面顶部颜色才能透出来');
    expect(overlay.statusBarIconBrightness, Brightness.dark);

    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(BrowserChrome.top.value, const Color(0xFFF6F6FF));
  });

  testWidgets('记住平台门面且无令牌时落在平台登录页', (tester) async {
    final store = MemoryCredentialStore();
    await store.saveConsoleSurface('platform');
    await boot(tester, store);

    // 未登录：必须是登录表单，不能进运营内页。
    expect(find.text('立即登录'), findsOneWidget);
    expect(find.byType(PlatformLoginPage), findsOneWidget);
    expect(find.text('平台概览'), findsNothing);
  });
  testWidgets('有效平台登录恢复后不被客服入口偏好困在登录页', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final store = MemoryCredentialStore();
    await store.saveServer('http://localhost');
    await store.savePlatformToken('test-token');
    await store.saveConsoleSurface('agent');
    final fake = FakePlatformApi();
    await tester.pumpWidget(TongYuConsoleApp(
        credentials: store, platformApiFactory: (_) => fake.buildClient()));
    await tester.pumpAndSettle();
    expect(find.text('立即登录'), findsNothing);
    expect(find.text('平台概览'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
