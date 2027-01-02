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
        expect(tester.getBottomLeft(nav).dy, size.height);
        expect(size.height - tester.getBottomLeft(label).dy,
            inInclusiveRange(scenario.$4, scenario.$4 + 6));
        expect(tester.takeException(), isNull);
      }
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
      home: WorkbenchPage(session: session),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('更多').last);
    await tester.pumpAndSettle();
    expect(find.byType(MobileMoreHubPage), findsOneWidget);

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(MobileMoreHubPage), findsNothing);

    // 系统返回 / 手势路径：只退二级，回到「更多」枢纽。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MobileMoreHubPage), findsOneWidget);
    expect(find.byType(SettingsPage), findsNothing);
    // 底栏仍停在「更多」，没有被重置成消息首页。
    expect(find.text('日常接待'), findsWidgets);
  });
}
