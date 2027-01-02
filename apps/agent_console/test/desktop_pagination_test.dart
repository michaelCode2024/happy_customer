import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/platform/platform_api.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/state/credential_store.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'package:tongyu_agent_console/src/ui/knowledge_page.dart';
import 'package:tongyu_agent_console/src/ui/manual_quota_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_account_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_admins_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_audit_analytics_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_plans_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_revenue_page.dart';
import 'package:tongyu_agent_console/src/ui/settings_page.dart';
import 'package:tongyu_agent_console/src/ui/stats_page.dart';
import 'package:tongyu_agent_console/src/ui/tenant_admin_page.dart';
import 'package:tongyu_agent_console/src/ui/tickets_page.dart';
import 'package:tongyu_agent_console/src/ui/visitors_crm_page.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/ui/workbench_page.dart';

class _Session extends SessionController {
  _Session(this.api, [this.role = 'SUPERVISOR']);
  final String role;
  @override
  final TongYuApi api;
  @override
  AgentProfile get agent => AgentProfile(
      id: 'a1',
      email: 'test@example.test',
      displayName: '陈主管（企业管理员）',
      role: role,
      presence: 'ONLINE');
  @override
  TenantInfo get tenant =>
      const TenantInfo(id: 't1', name: '测试商户', slug: 'demo');
}

Future<http.Response> _respond(http.Request request) async {
  final path = request.url.path;
  final q = request.url.queryParameters;
  final limit = int.parse(q['limit'] ?? q['pageSize'] ?? '19');
  final page = int.parse(q['page'] ?? '1');
  final offset = int.tryParse(q['offset'] ?? '') ?? (page - 1) * limit;
  final items = List.generate(
      19,
      (i) => {
            'id': 'id$i',
            'before': {},
            'after': {},
            'name': '企业$i',
            'slug': 'test$i',
            'displayName': '成员$i',
            'email': 'test$i@example.test',
            'status': 'ACTIVE',
            'plan': 'GROWTH',
            'role': 'SUPERVISOR',
            'action': 'agent.login',
            'actionLabel': '工作台操作',
            'summary': '',
            'createdAt': '2027-01-02T06:08:56Z',
            'title': '记录$i',
            'question': '问题$i',
            'answer': '回答$i',
            'subject': '工单$i',
            'publicKey': 'key$i',
            'mchOrderNo': 'order$i',
            'tenantName': '企业$i',
            'tenantId': 'id$i',
            'agentId': 'a$i',
          });
  final list = {
    'items': items.skip(offset).take(limit).toList(),
    'total': 19,
    'page': page,
    'pageSize': limit
  };
  final body = switch (path.split('/').last) {
    'login' => {'token': 'local'},
    'me' => {'role': 'SUPER_ADMIN', 'displayName': '平台管理员'},
    'subscription' => {
        'orders': items,
        'plan': 'GROWTH',
        'seatLimit': 25,
        'usedSeats': 19
      },
    'overview' => {'scope': 'tenant', 'leaderboard': items},
    'revenue' => {'orders': list},
    'entitlements' => {
        'features': {'ai': true, 'automation': true, 'channels': true}
      },
    'tickets' ||
    'visitors' ||
    'agents' ||
    'inboxes' ||
    'audit' ||
    'knowledge' ||
    'tenants' ||
    'admins' ||
    'logs' ||
    'my-logs' ||
    'audit-analytics' ||
    'quotas' ||
    'quota-adjustments' ||
    'announcements' =>
      list,
    _ => {'items': []},
  };
  return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final pager = find.byType(KsTablePagination);
  Finder inside(Finder child) => find.descendant(of: pager, matching: child);
  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('分页边界、宽窄布局、直达、输入保持和加载锁定', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var current = 1, size = 10, total = 19;
    var busy = false;
    late StateSetter update;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: StatefulBuilder(builder: (context, set) {
      update = set;
      return KsTablePagination(
          total: total,
          page: current,
          pageSize: size,
          loading: busy,
          onPageChanged: (v) => set(() => current = v),
          onPageSizeChanged: (v) => set(() {
                size = v;
                current = 1;
              }));
    }))));
    for (final count in [0, 1, 10, 11, 19, 70, 9999]) {
      for (final width in [
        320,
        375,
        480,
        592,
        720,
        900,
        1024,
        1280,
        1366,
        1440,
        1536,
        1920,
        2560
      ]) {
        t.view.physicalSize = Size(width.toDouble(), 768);
        update(() {
          total = count;
          current = count == 9999 ? 500 : 1;
        });
        await t.pump();
        expect(t.takeException(), isNull, reason: '$width / $count');
        final h = t.getSize(pager).height;
        if (count <= 10) {
          expect(h, 0);
          continue;
        }
        if (width >= 900) expect(h, lessThan(60), reason: '$width / $count');
      }
    }
    update(() {
      total = 120;
      current = 1;
    });
    await t.pump();
    await press(t, find.text('上一页'));
    expect(current, 1);
    await press(t, find.text('2'));
    expect(current, 2);
    await t.enterText(find.byType(TextField), '999');
    update(() {});
    await t.pump();
    await press(t, find.text('直达'));
    expect(current, 12);
    await press(t, find.text('下一页'));
    expect(current, 12);
    await t.enterText(find.byType(TextField), '0');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(current, 1);
    update(() {
      busy = true;
    });
    await t.pump();
    await t.tap(find.text('下一页'));
    await t.tap(find.text('2'));
    await t.tap(find.text('10 条/页'));
    expect(current, 1);
    expect(find.text('20 条/页'), findsNothing);
    update(() {
      busy = false;
    });
    await t.pumpAndSettle();
    for (final n in [20, 50, 100, 10]) {
      await press(t, find.byTooltip('选择每页展示条数'));
      await press(t, find.text('$n 条/页').last);
      expect(size, n);
    }
    expect(KsTablePagination.slice(List.generate(19, (i) => i), 9, 10),
        List.generate(9, (i) => i + 10));
  });

  for (final name in [
    '工单',
    '访客',
    '历史客户',
    '知识库',
    '排行榜',
    '订单',
    '成员',
    '入口',
    '审计',
    '企业',
    '额度',
    '调额记录',
    '营收',
    '平台管理员',
    '平台日志',
    '平台个人日志',
    '系统公告',
    '工作台导航',
    '普通坐席',
    '个人日志',
    '套餐布局',
    '网址抓取布局',
    '平台导航'
  ]) {
    testWidgets('PC $name', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      addTearDown(t.view.reset);
      final api =
          TongYuApi(server: 'http://localhost', client: MockClient(_respond));
      final session = _Session(api, name == '普通坐席' ? 'AGENT' : 'SUPERVISOR');
      final workbench = WorkbenchController(api: api);
      final platform = PlatformController(
          store: MemoryCredentialStore(),
          apiFactory: (origin) =>
              PlatformApi(server: origin, client: MockClient(_respond)));
      await platform.signIn(
          server: 'http://localhost',
          email: 'test@example.test',
          password: 'test');
      addTearDown(api.close);
      addTearDown(session.dispose);
      addTearDown(workbench.dispose);

      addTearDown(platform.dispose);
      if (name == '企业') platform.selectSection(PlatformSection.tenants);
      if (name == '系统公告') platform.selectSection(PlatformSection.about);
      final body = switch (name) {
        '工单' => TicketsPage(session: session, workbench: workbench),
        '访客' ||
        '历史客户' =>
          VisitorsCrmPage(session: session, workbench: workbench),
        '排行榜' => StatsPage(session: session, workbench: workbench),
        '套餐布局' => PlatformPlansPage(controller: platform),
        '知识库' ||
        '网址抓取布局' => KnowledgePage(session: session, workbench: workbench),
        '订单' || '成员' || '入口' || '审计' => TenantAdminPage(
            api: api, initialTab: ['订单', '成员', '入口', '审计'].indexOf(name)),
        '额度' ||
        '调额记录' =>
          ManualQuotaPage(controller: platform, history: name == '调额记录'),
        '营收' => PlatformRevenuePage(controller: platform),
        '平台管理员' => PlatformAdminsPage(controller: platform),
        '平台日志' => PlatformAuditAnalyticsPage(controller: platform),
        '平台个人日志' => PlatformAccountPage(controller: platform),
        '工作台导航' || '普通坐席' => WorkbenchPage(session: session),
        '个人日志' => SettingsPage(session: session, workbench: workbench),
        _ => PlatformPage(controller: platform, onAgentLogin: () {}),
      };
      await t.pumpWidget(
          MaterialApp(theme: RelayTheme.light(), home: Scaffold(body: body)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      Finder rail(String label) => find.descendant(
          of: find.byType(ConsoleIconRail), matching: find.text(label));
      if (name == '套餐布局' || name == '网址抓取布局') {
        final crawl = name == '网址抓取布局';
        if (crawl) await press(t, find.text('网址一键抓取'));
        for (final width in [808, 744, 390, 320, 1224]) {
          t.view.physicalSize = Size(width.toDouble(), 900);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$name / $width');
          if (crawl) {
            final address = t.getRect(find.text('目标网页地址'));
            final action = t.getRect(find.text('开始抓取预览'));
            expect(action.right, lessThanOrEqualTo(width));
            if (width < 680) expect(action.top, greaterThan(address.bottom));
          } else {
            expect(find.text('去开通企业'), findsOneWidget);
          }
        }
        return;
      }
      if (name == '普通坐席') {
        expect(rail('新建客服账号'), findsNothing);
        return;
      }
      if (name == '工作台导航') {
        expect(find.text('所属企业 · 测试商户 · demo'), findsOneWidget);
        for (final tab in [
          '新建客服账号',
          '团队成员',
          '客服入口',
          '套餐与续费',
          '操作记录',
          '新建客服账号'
        ]) {
          await press(t, rail(tab));
          if (tab == '新建客服账号') {
            expect(find.text('添加团队成员'), findsOneWidget);
            expect(find.text('所属企业 · 测试商户 · demo'), findsNWidgets(2));
            await t.binding.handlePopRoute();
            await t.pumpAndSettle();
          } else {
            expect(find.text(tab), findsWidgets);
            expect(
                t
                    .widget<TenantAdminPage>(find.byType(TenantAdminPage))
                    .initialTab,
                ['套餐与续费', '团队成员', '客服入口', '操作记录'].indexOf(tab));
          }
        }
        return;
      }
      if (name == '平台导航') {
        await press(t, rail('新建客户账号'));
        await press(
            t,
            find.descendant(
                of: find.byType(Dialog), matching: find.text('企业0')));
        expect(find.text('所属企业 · 企业0 · test0'), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await press(t, rail('开通企业'));
        expect(find.text('为企业建立独立工作空间，并创建首位客服主管账号。'), findsOneWidget);
        return;
      }
      if (name == '个人日志') {
        expect(find.text('成员登录'), findsWidgets);
        expect(find.text('工作台操作'), findsNothing);
        final action = t.getRect(find.text('成员登录').first);
        final time = t.getRect(find.text('2027-01-02 14:08:56').first);
        expect(action.center.dy, closeTo(time.center.dy, 1));
        expect(time.left - action.right, greaterThan(100));
        return;
      }
      if (name == '历史客户') await press(t, find.text('历史客户名录'));
      if (name == '系统公告') await press(t, find.text('系统公告').first);
      for (int i = 0; i < 10 && pager.evaluate().isEmpty; i++) {
        await t.dragFrom(const Offset(720, 730), const Offset(0, -480));
        await t.pumpAndSettle();
      }
      expect(pager, findsOneWidget);
      KsTablePagination model() => t.widget<KsTablePagination>(pager);
      expect(model().total, 19);
      expect(t.getSize(pager).height, lessThan(60));
      for (final width in [1024, 1280, 1366, 1536, 1920]) {
        t.view.physicalSize = Size(width.toDouble(), width == 1366 ? 768 : 900);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$name / $width');
        if (pager.evaluate().isNotEmpty) {
          expect(t.getSize(pager).height, lessThan(60),
              reason: '$name / $width');
        }
      }
      t.view.physicalSize = const Size(1440, 900);
      await t.pumpAndSettle();
      final compact = inside(find.text('下一页')).evaluate().isEmpty;
      Finder nav(bool next) => inside(compact
          ? find.byTooltip(next ? '下一页' : '上一页')
          : find.text(next ? '下一页' : '上一页'));
      await press(t, nav(true));
      expect(model().page, 2);
      await press(t, nav(false));
      expect(model().page, 1);
      if (!compact) {
        await press(t, inside(find.text('2')));
        expect(model().page, 2);
        await t.enterText(inside(find.byType(TextField)), '1');
        await press(t, inside(find.text('直达')));
        expect(model().page, 1);
      }
      await press(t, inside(find.byTooltip('选择每页展示条数')));
      await press(t, find.text('20 条/页').last);
      for (int i = 0; i < 6 && pager.evaluate().isEmpty; i++) {
        await t.dragFrom(const Offset(720, 730), const Offset(0, -480));
        await t.pumpAndSettle();
      }
      expect(model().pageSize, 20);
      expect(model().page, 1);
      expect(t.takeException(), isNull);
    });
  }
}
