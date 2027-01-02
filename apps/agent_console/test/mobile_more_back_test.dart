import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/app_safe_area.dart';
import 'package:tongyu_agent_console/src/ui/mobile_workbench_nav.dart';
import 'package:tongyu_agent_console/src/ui/settings_page.dart';
import 'package:tongyu_agent_console/src/ui/workbench_page.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';

class _Session extends SessionController {
  _Session(this.client);
  final TongYuApi client;
  @override
  TongYuApi get api => client;
  @override
  AgentProfile get agent => const AgentProfile(
      id: 'a1',
      email: 'service@example.com',
      displayName: '客服小林',
      role: 'SUPERVISOR',
      presence: 'ONLINE');
  @override
  TenantInfo get tenant =>
      const TenantInfo(id: 'tenant1', name: '演示企业', slug: 'demo');
}

_Session _createSession() {
  final api = TongYuApi(
      server: 'http://localhost',
      client: MockClient((r) async {
        final path = r.url.path;
        Object body = {'items': [], 'features': {}};
        if (path.endsWith('/conversations')) body = {'items': []};
        if (path.endsWith('/agents')) body = {'items': []};
        if (path.endsWith('/entitlements')) {
          body = {
            'features': {
              'groups': true,
              'integrations': true,
              'automation': true,
              'channels': true,
              'ai': true,
            }
          };
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }));
  final session = _Session(api);
  addTearDown(session.dispose);
  addTearDown(api.close);

  return session;
}

void main() {
  for (final scenario in [
    ('无刘海', 0.0, 0.0, 0.0),
    ('PWA', 0.0, 59.0, 34.0),
    ('Android', 32.0, 0.0, 24.0),
    ('PWA + native', 47.0, 47.0, 34.0),
  ]) {
    testWidgets('${scenario.$1} 四个底栏页面避让系统栏，切换时只留一次安全距离', (tester) async {
      const size = Size(393, 852);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = _createSession();
      final top = scenario.$2 > scenario.$3 ? scenario.$2 : scenario.$3;
      final native = EdgeInsets.only(
          top: scenario.$2, bottom: scenario.$2 == 0 ? 0 : scenario.$4);
      await tester.pumpWidget(MaterialApp(
        theme: RelayTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(padding: native, viewPadding: native),
          child: AppSafeArea(
            browserInsets: EdgeInsets.only(
                top: scenario.$3, bottom: scenario.$3 == 0 ? 0 : scenario.$4),
            child: child!,
          ),
        ),
        home: WorkbenchPage(session: session),
      ));
      await tester.pumpAndSettle();
      final nav = find.byType(MobileBottomNavBar);
      for (final tab in ['会话', '工单', '知识库', '更多', '会话']) {
        final label = find.descendant(of: nav, matching: find.text(tab));
        await tester.tap(label);
        await tester.pumpAndSettle();
        final title = find
            .text(switch (tab) {
              '会话' => '客户会话',
              '工单' => '工单中心',
              _ => tab,
            })
            .first;
        final bounds = tester.getRect(title);
        expect(bounds.top, greaterThanOrEqualTo(top), reason: tab);
        expect(bounds.top, lessThan(top + 48), reason: '标题不能重复避让状态栏');
        if (tab == '工单') {
          expect(tester.getTopLeft(find.text('新建工单').first).dy,
              greaterThanOrEqualTo(top));
        }
        expect(BrowserChrome.top.value,
            tab == '更多' ? const Color(0xFFF2F4F8) : RelayTheme.surfaceLavender,
            reason: '状态栏应跟随当前页头');
        if (tab != '更多') {
          final header = tester.getRect(find.byType(WorkspaceHeaderBackground));
          expect(header.top, top, reason: tab);
          expect(header.height, 56, reason: '单行标题栏高度应一致');
          final tabs = tester.getRect(find.byType(MobileWorkspaceTabs));
          expect(tabs, Rect.fromLTWH(0, header.bottom, size.width, 69));
        }
        expect(BrowserChrome.bottom.value, Colors.white);
        expect(tester.getSize(nav).height, 64 + scenario.$4);
        expect(BrowserChrome.bottomHeight.value, tester.getSize(nav).height);
        expect(tester.getBottomLeft(nav).dy, size.height);
        expect(size.height - tester.getBottomLeft(label).dy,
            inInclusiveRange(scenario.$4, scenario.$4 + 6));
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final width in [320.0, 360.0, 393.0]) {
    testWidgets('手机会话页仅有一组筛选，切换队列、清空搜索与返回 $width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = _createSession();
      await tester.pumpWidget(MaterialApp(
        theme: RelayTheme.light(),
        home: WorkbenchPage(session: session),
      ));
      await tester.pumpAndSettle();
      expect(find.text('待接待'), findsOneWidget);
      expect(find.text('我的会话'), findsNothing);
      expect(find.text('知识库'), findsOneWidget);
      expect(find.byTooltip('刷新队列'), findsOneWidget);
      expect(tester.getBottomLeft(find.text('已结束')).dy, lessThan(155));
      expect(
          tester
              .getSize(find.byKey(const ValueKey('desk-notifications-open')))
              .width,
          greaterThanOrEqualTo(44));
      await tester.tap(find.text('待接待'));
      await tester.pumpAndSettle();
      expect(find.text('待接待队列已清空'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'demo');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      await tester.tap(find.text('更多').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('会话').last);
      await tester.pumpAndSettle();
      expect(find.text('demo'), findsOneWidget);
      await tester.tap(find.byTooltip('清空搜索'));
      await tester.pumpAndSettle();
      expect(find.text('待接待队列已清空'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('更多二级页系统返回回到枢纽，不直跳消息首页', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final session = _createSession();
    await tester.pumpWidget(MaterialApp(
      theme: RelayTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: const EdgeInsets.only(bottom: 16),
          viewPadding: const EdgeInsets.only(bottom: 16),
        ),
        child: child!,
      ),
      home: WorkbenchPage(session: session),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('更多').last);
    await tester.pumpAndSettle();
    expect(find.byType(MobileMoreHubPage), findsOneWidget);

    for (final label in ['客户与群聊', '团队与套餐', '自动回复与值班', '网站接入与装修']) {
      await tester.ensureVisible(find.text(label).first);
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      final tabs = tester.getRect(find.byType(MobileWorkspaceTabs));
      expect(tabs.top, 56, reason: label);
      expect(tabs.height, 69, reason: label);
      final page = find.ancestor(
        of: find.byType(MobileWorkspaceTabs),
        matching: find.byType(Scaffold),
      ).first;
      expect(tester.getBottomLeft(page).dy, 844 - 16, reason: label);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('设置').first);
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(BrowserChrome.top.value, RelayTheme.canvasLight);
    expect(BrowserChrome.bottom.value, isNull);
    expect(find.byType(MobileMoreHubPage), findsNothing);

    // 系统返回 / 手势路径：只退二级，回到「更多」枢纽。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MobileMoreHubPage), findsOneWidget);
    expect(find.byType(SettingsPage), findsNothing);
    expect(BrowserChrome.top.value, const Color(0xFFF2F4F8));
    expect(BrowserChrome.bottom.value, Colors.white);
    // 底栏仍停在「更多」，没有被重置成消息首页。
    expect(find.text('日常接待'), findsWidgets);
  });
}
