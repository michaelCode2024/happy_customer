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
import 'package:tongyu_agent_console/src/ui/overview_page.dart';
import 'package:tongyu_agent_console/src/ui/settings_page.dart';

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

void main() {
  for (final width in [320.0, 390.0, 1400.0]) {
    testWidgets('快捷回复与标签共用一行，切换后添加对应素材 $width', (tester) async {
      tester.view.physicalSize = Size(width, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = TongYuApi(
        server: 'http://localhost',
        client: MockClient((request) async {
          final path = request.url.path;
          final items = [
            if (path.endsWith('/canned-responses'))
              {'id': 'r1', 'title': '欢迎问候', 'content': '您好！'},
            if (path.endsWith('/tags')) {'id': 't1', 'name': '待回访'},
          ];
          return http.Response.bytes(
              utf8.encode(jsonEncode({'items': items})), 200);
        }),
      );
      final session = _Session(api);
      final workbench = WorkbenchController(api: api);
      addTearDown(session.dispose);
      addTearDown(workbench.dispose);
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(
        theme: RelayTheme.light(),
        home: KnowledgePage(session: session, workbench: workbench),
      ));
      await tester.pumpAndSettle();
      if (width >= 760 && width < 960) {
        await tester.tap(find.text('更多'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(width < 760 ? '话术标签' : '快捷回复与标签').first);
      await tester.pumpAndSettle();
      for (final tab in ['常用回复', '会话标签']) {
        final replies = tab == '常用回复';
        if (!replies) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
        }
        expect(find.text(tab), findsOneWidget);
        expect(find.text(replies ? '欢迎问候' : '待回访'), findsOneWidget);
        expect(find.text(replies ? '待回访' : '欢迎问候'), findsNothing);
        final add = find.byTooltip('添加$tab');
        final line = tester.getCenter(find.text(tab)).dy;
        expect(tester.getCenter(find.text('常用回复')).dy, closeTo(line, 1));
        final bar = find.ancestor(
            of: find.text(tab), matching: find.byType(TabBar));
        expect(tester.getCenter(add).dy,
            closeTo(width < 760 ? tester.getCenter(bar).dy : line, 2));
        await tester.tap(add);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.byType(TextFormField), findsNWidgets(replies ? 2 : 1));
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('知识筛选、完整内容与真实回答测试 $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      var status = 'ACTIVE';
      var writes = 0;
      var answers = 0;
      final api = TongYuApi(
          server: 'http://localhost',
          client: MockClient((r) async {
            Object body = {};
            final route = r.url.path;
            if (r.method == 'PATCH') {
              status = jsonDecode(r.body)['status'];
              writes++;
            } else if (route.endsWith('/knowledge-categories')) {
              body = {
                'items': [
                  {'id': 'cat1', 'name': '产品说明'}
                ]
              };
            } else if (route.endsWith('/knowledge-gaps')) {
              body = {
                'items': [
                  {
                    'question': '业务退款需要多久',
                    'reason': 'LOW_CONFIDENCE',
                    'count': 3
                  }
                ]
              };
            } else if (route.endsWith('/knowledge/search')) {
              answers++;
              body = {
                'answer': '这是根据资料生成的回答',
                'score': 0.92,
                'provider': 'test-provider',
                'sources': [
                  {
                    'id': 'k1',
                    'title': 'App 接入指南',
                    'content': '完整引用内容',
                    'score': 0.9
                  }
                ]
              };
            } else if (route.endsWith('/knowledge')) {
              body = {
                'items': [
                  {
                    'id': 'k1',
                    'title': 'App 接入指南',
                    'content': '第一段完整内容\n第二段完整内容\n结尾重要说明',
                    'categoryId': 'cat1',
                    'questionExamples': 'App如何接入\n支持H5吗',
                    'status': status,
                    'hitCount': 8
                  },
                  {
                    'id': 'k2',
                    'title': '退换政策',
                    'content': '另一条资料',
                    'status': 'DISABLED'
                  }
                ]
              };
            }
            return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
          }));
      final session = _Session(api);
      final workbench = WorkbenchController(api: api);
      addTearDown(session.dispose);
      addTearDown(workbench.dispose);
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(
          theme: RelayTheme.light(),
          home: KnowledgePage(session: session, workbench: workbench)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('产品说明 (1)'));
      await tester.pumpAndSettle();
      expect(find.text('退换政策'), findsNothing);
      await tester.tap(find.text('App 接入指南').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('结尾重要说明'), findsWidgets);
      await Scrollable.ensureVisible(
          tester.element(find.byKey(const ValueKey('knowledge-status-k1'))),
          alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('knowledge-status-k1')));
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(status, 'DISABLED');
      await Scrollable.ensureVisible(tester.element(find.text('测试此知识')),
          alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(find.text('测试此知识'));
      await tester.pumpAndSettle();
      if (width < 760) {
        expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1);
      }
      await Scrollable.ensureVisible(tester.element(find.text('AI 模拟回答')),
          alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 模拟回答'));
      await tester.pumpAndSettle();
      expect(answers, 1);
      expect(find.text('这是根据资料生成的回答'), findsOneWidget);
      expect(find.text('完整引用内容'), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('knowledge-question')), '另一个问题');
      await tester.pumpAndSettle();
      expect(find.text('这是根据资料生成的回答'), findsNothing);
      if (width >= 760 && width < 960) {
        await tester.tap(find.text('更多'));
        await tester.pumpAndSettle();
      }
      final gaps = find.text(width < 760 ? '未解决' : '未解决问题').first;
      await tester.ensureVisible(gaps);
      await tester.tap(gaps);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('一键补录'));
      await tester.tap(find.text('一键补录'));
      await tester.pumpAndSettle();
      expect(find.text('新增知识条目'), findsOneWidget);
      final title = tester
          .widget<TextField>(find.byKey(const ValueKey('knowledge-title')));
      expect(title.controller!.text, '业务退款需要多久');
      expect(tester.takeException(), isNull);
    });
    testWidgets('个人设置分区与密码验证 $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final api = TongYuApi(
          server: 'http://localhost',
          client: MockClient((_) async => http.Response('{}', 200)));
      final session = _Session(api);
      addTearDown(session.dispose);
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(
          theme: RelayTheme.light(),
          home: SettingsPage(session: session, onThemeModeChanged: (_) {})));
      await tester.pumpAndSettle();
      expect(find.text('企业 ID'), findsNothing);
      expect(find.text('当前密码'), findsNothing);
      expect(find.text('退出登录'), findsOneWidget);
      expect(find.text('界面语言'), findsOneWidget);
      await tester.ensureVisible(find.text('修改登录密码'));
      await tester.tap(find.text('修改登录密码'));
      await tester.pumpAndSettle();
      expect(find.text('当前密码'), findsOneWidget);
      expect(find.text('新密码'), findsOneWidget);
      expect(find.text('确认新密码'), findsOneWidget);
      final changePassword = find.text('修改密码并重新登录');
      await tester.ensureVisible(changePassword);
      await tester.tap(changePassword);
      await tester.pumpAndSettle();
      expect(find.text('请填写当前密码与新密码'), findsOneWidget);
      expect(find.text('确认修改'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('工作台和知识库标题不钻进状态栏', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    const status = 47.0;
    final api = TongYuApi(
        server: 'http://localhost',
        client: MockClient((_) async => http.Response('[]', 200)));
    final session = _Session(api);
    final workbench = WorkbenchController(api: api);
    addTearDown(session.dispose);
    addTearDown(workbench.dispose);
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      theme: RelayTheme.light(),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: status),
        ),
        child: Scaffold(
          body: OverviewPage(
            workbench: workbench,
            name: '客服小林',
            onInbox: () {},
            onKnowledge: () {},
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(
        tester.getTopLeft(find.text('工作台')).dy, greaterThanOrEqualTo(status));

    await tester.pumpWidget(MaterialApp(
      theme: RelayTheme.light(),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: status),
        ),
        child: KnowledgePage(session: session, workbench: workbench),
      ),
    ));
    await tester.pump();
    expect(
        tester.getTopLeft(find.text('知识库')).dy, greaterThanOrEqualTo(status));
  });
}
