import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/knowledge_page.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/mobile_workbench_nav.dart';
import 'package:tongyu_agent_console/src/ui/tickets_page.dart';
import 'package:tongyu_agent_console/src/ui/visitors_crm_page.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';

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
        presence: 'ONLINE',
      );
  @override
  TenantInfo get tenant =>
      const TenantInfo(id: 'tenant1', name: '演示企业', slug: 'demo');
}

void main() {
  for (final width in [320.0, 390.0, 768.0, 1120.0, 1224.0]) {
    testWidgets('工单、知识库、客户列表布局和主操作 $width', (t) async {
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final sample = {
        'id': 't01',
        'ticketNo': 'TK-20270101-001',
        'subject': '私有化部署报价咨询',
        'description': '想了解年度云托管与私有化两种方案的差异与交付周期',
        'contactName': '张伟',
        'contactEmail': 'demo@example.com',
        'status': 'OPEN',
        'priority': 'NORMAL',
      };
      final api = TongYuApi(
        server: 'http://localhost',
        client: MockClient((r) async {
          final path = r.url.path;
          final body = path.endsWith('/tickets')
              ? {
                  'items': [sample],
                  'total': 1,
                  'page': 1,
                  'pageSize': 10,
                }
              : path.endsWith('/t01')
                  ? sample
                  : {'items': []};
          return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
        }),
      );
      final s = _Session(api);
      final wb = WorkbenchController(api: api);
      addTearDown(s.dispose);
      addTearDown(wb.dispose);
      addTearDown(api.close);

      Future<void> show(Widget page, int count) async {
        await t.pumpWidget(
            MaterialApp(theme: RelayTheme.light(), home: Scaffold(body: page)));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final bar = find.byType(MobileWorkspaceTabs);
        if (width >= 760) {
          expect(bar, findsNothing);
          return;
        }
        expect(t.getRect(bar), Rect.fromLTWH(0, 56, width, 69));
        final tabs = find.descendant(of: bar, matching: find.byType(Tab));
        expect(tabs.hitTestable(), findsNWidgets(count));
        for (var i = 0; i < count; i++) {
          expect(t.getCenter(tabs.at(i)).dx, closeTo((i + .5) * width / count, 1));
        }
      }

      await show(TicketsPage(session: s, workbench: wb), 4);
      final before = t.getRect(find.text('新建工单'));
      await t.tap(find.text('私有化部署报价咨询'));
      await t.pumpAndSettle();
      expect(find.text('提交记录'), findsOneWidget);
      expect(t.getRect(find.text('新建工单')), before);
      await t.tap(find.byTooltip('关闭详情'));
      await t.pumpAndSettle();
      await t.tap(find.text('新建工单'));
      await t.pumpAndSettle();
      expect(find.byType(LuminousDialog), findsOneWidget);
      expect(t.takeException(), isNull);
      Navigator.of(t.element(find.byType(LuminousDialog))).pop();
      await t.pumpAndSettle();
      await show(KnowledgePage(session: s, workbench: wb), 6);
      if (width < 960) {
        await t.tap(find.text('AI 实测台'));
        await t.pumpAndSettle();
      }
      expect(find.text('AI 模拟回答'), findsOneWidget);
      await t.tap(find.text('新增知识'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('knowledge-title')), findsOneWidget);
      expect(t.takeException(), isNull);
      Navigator.of(t.element(find.byType(LuminousDialog))).pop();
      await t.pumpAndSettle();
      await show(VisitorsCrmPage(session: s, workbench: wb), 3);
      expect(find.text('历史客户名录'), findsOneWidget);
    });
  }
  for (final tickets in [true, false]) {
    for (final kb in [true, false]) {
      testWidgets('手机底栏按可用权限排列 tickets=$tickets knowledge=$kb', (t) async {
        final seen = <int>[];
        await t.pumpWidget(MaterialApp(
            theme: RelayTheme.light(),
            home: Scaffold(
                bottomNavigationBar: MobileBottomNavBar(
                    currentIndex: 0,
                    unreadCount: 120,
                    onTap: seen.add,
                    showTickets: tickets,
                    showKnowledge: kb))));
        await t.pumpAndSettle();
        final labels = ['会话', if (tickets) '工单', if (kb) '知识库', '更多'];
        expect(find.byType(Image), findsNWidgets(labels.length));
        expect(find.text('99+'), findsOneWidget);
        for (final text in labels) {
          await t.tap(find.text(text));
        }
        expect(seen, [for (var i = 1; i < labels.length; i++) i]);
      });
    }
  }
}
