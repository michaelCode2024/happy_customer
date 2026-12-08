import 'dart:async';

import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'manual_quota_page.dart';
import 'platform_audit_analytics_page.dart';
import 'platform_plans_page.dart';
import 'package:tongyu_agent_console/src/ui/product_brand.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/platform/platform_models.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/notice_hub.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/platform_account_page.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';

import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/platform/tenant_detail.dart';
import 'package:tongyu_agent_console/src/platform/tenant_table.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';
import 'package:tongyu_agent_console/src/util/notice.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/message_alert_web.dart';

/// The TongYu operations console.
///
/// One shell with four sections rather than four windows: an operator moves
/// between "who is on the platform" and "is the AI working" constantly, and a
/// navigation rail keeps that one click instead of one window switch.
///
/// The tenant list is wide on purpose. A tenant table is scanned by name and
/// compared by number, and the numbers (seats, open conversations, plan) all
/// belong on the row so the operator does not have to open each one.
class PlatformPage extends StatefulWidget {
  const PlatformPage({
    super.key,
    required this.controller,
    required this.onAgentLogin,
  });

  final PlatformController controller;

  /// Signs the operator out and returns to the agent sign-in form.
  final VoidCallback onAgentLogin;

  @override
  State<PlatformPage> createState() => _PlatformPageState();
}

class _PlatformPageState extends State<PlatformPage> {
  final NoticeHubController _noticeHub = NoticeHubController();

  @override
  void dispose() {
    _noticeHub.dispose();
    super.dispose();
  }

  static const _nav = [
    PlatformSection.overview,
    PlatformSection.tenants,
    PlatformSection.plans,
    PlatformSection.history,
    PlatformSection.auditAnalytics,
    PlatformSection.about
  ];
  int _navIndex(PlatformSection section) {
    final i = _nav.indexOf(section);
    return i < 0 ? 5 : i;
  }

  String _sectionTitle(PlatformSection section) {
    switch (section) {
      case PlatformSection.overview:
        return AppLocale.tr('平台概览', 'Overview');
      case PlatformSection.tenants:
        return AppLocale.tr('企业与账号', 'Tenants & Accounts');
      case PlatformSection.plans:
        return AppLocale.tr('套餐与额度', 'Plans & Quotas');
      case PlatformSection.ai:
        return AppLocale.tr('智能服务', 'AI Services');
      case PlatformSection.about:
        return AppLocale.tr('平台设置', 'Platform Settings');
      case PlatformSection.account:
        return AppLocale.tr('账号安全', 'Account Security');
      case PlatformSection.history:
        return AppLocale.tr('操作记录', 'Audit Log');
      case PlatformSection.auditAnalytics:
        return AppLocale.tr('日志分析', 'Audit Analytics');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, AppLocale.current]),
      builder: (context, _) {
        final controller = widget.controller;
        final wide = MediaQuery.sizeOf(context).width >= 700;
        final theme = Theme.of(context);
        return Scaffold(
          bottomNavigationBar: wide
              ? null
              : BrowserBottomChrome(
                  color: theme.navigationBarTheme.backgroundColor ??
                      theme.colorScheme.surface,
                  child: NavigationBar(
                    selectedIndex: _navIndex(controller.section),
                    onDestinationSelected: (index) =>
                        controller.selectSection(_nav[index]),
                    destinations: [
                      NavigationDestination(
                          icon: const Icon(Icons.dashboard_outlined),
                          label: AppLocale.tr('概览', 'Overview')),
                      NavigationDestination(
                          icon: const Icon(Icons.apartment_outlined),
                          label: AppLocale.tr('企业', 'Tenants')),
                      NavigationDestination(
                          icon: const Icon(Icons.workspace_premium_outlined),
                          label: AppLocale.tr('额度', 'Plans')),
                      NavigationDestination(
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: AppLocale.tr('记录', 'Logs')),
                      NavigationDestination(
                          icon: const Icon(Icons.analytics_outlined),
                          label: AppLocale.tr('分析', 'Analytics')),
                      NavigationDestination(
                          icon: const Icon(Icons.settings_outlined),
                          label: AppLocale.tr('设置', 'Settings')),
                    ],
                  ),
                ),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: <Widget>[
                  if (controller.error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: ErrorBanner(
                        message: controller.error!,
                        onDismiss: controller.clearError,
                      ),
                    ),
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        if (wide)
                          ConsoleIconRail(
                            selectedIndex: _navIndex(controller.section),
                            onSelected: (index) =>
                                controller.selectSection(_nav[index]),
                            items: [
                              WorkspaceNavItem(AppLocale.tr('平台概览', 'Overview'), Icons.dashboard_outlined),
                              WorkspaceNavItem(AppLocale.tr('企业与账号', 'Tenants'), Icons.apartment_outlined),
                              WorkspaceNavItem(
                                  AppLocale.tr('套餐与额度', 'Plans'), Icons.workspace_premium_outlined),
                              WorkspaceNavItem(AppLocale.tr('操作记录', 'Logs'), Icons.receipt_long_outlined),
                              WorkspaceNavItem(AppLocale.tr('日志分析', 'Analytics'), Icons.analytics_outlined),
                              WorkspaceNavItem(AppLocale.tr('平台设置', 'Settings'), Icons.settings_outlined),
                            ],
                            footer: _PlatformSessionFooter(
                              server: controller.server,
                              onRefresh: controller.busy ? null : _refreshCurrent,
                              onSignOut: _signOut,
                              onAgentLogin: widget.onAgentLogin,
                            ),
                          ),
                        Expanded(
                          child: Column(
                            children: [
                              _PlatformTopBar(
                                controller: controller,
                                noticeHub: _noticeHub,
                                section: controller.section,
                                title: _sectionTitle(controller.section),
                                server: controller.server,
                                operatorName: controller.operatorName,
                                operatorAvatarUrl: controller.operatorAvatarUrl,
                                showBrand: !wide,
                                busy: controller.busy,
                                onRefresh: _refreshCurrent,
                                onCreateTenant: controller.isSuperAdmin
                                    ? () => _TenantsSection(controller: controller)
                                        ._create(context)
                                    : null,
                                onSignOut: wide ? null : _signOut,
                              ),
                              Expanded(child: _section(context)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned.fill(
                child: NoticeHub(controller: _noticeHub),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _refreshCurrent() async {
    switch (widget.controller.section) {
      case PlatformSection.account:
      case PlatformSection.history:
      case PlatformSection.auditAnalytics:
      case PlatformSection.plans:
        return;
      case PlatformSection.overview:
        await widget.controller.refreshOverview();
      case PlatformSection.tenants:
        await widget.controller.refreshTenants();
      case PlatformSection.ai:
        await widget.controller.refreshAiUsage();
      case PlatformSection.about:
        await widget.controller.refreshMeta();
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出运营后台'),
        content: const Text('退出后将返回平台登录页，需重新输入密码才能进入。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    // 只清会话；根路由看到 locked 后留在平台登录页，不跳去客服登录。
    await widget.controller.signOut();
  }

  Widget _section(BuildContext context) {
    switch (widget.controller.section) {
      case PlatformSection.history:
        return ManualQuotaPage(
            key: const ValueKey("history"),
            controller: widget.controller,
            history: true);
      case PlatformSection.auditAnalytics:
        return PlatformAuditAnalyticsPage(
            key: const ValueKey('audit-analytics'),
            controller: widget.controller);
      case PlatformSection.account:
        return _PlatformSettings(
            key: const ValueKey('account'),
            controller: widget.controller,
            index: 2);
      case PlatformSection.overview:
        return ManualQuotaPage(
            key: const ValueKey('overview'),
            controller: widget.controller,
            overview: true);
      case PlatformSection.tenants:
        return _TenantsSection(controller: widget.controller);
      case PlatformSection.plans:
        return Column(children: [
          Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => Scaffold(
                                  appBar: AppBar(title: const Text('套餐详情与年费')),
                                  body: PlatformPlansPage(
                                      controller: widget.controller)))),
                      child: const Text('套餐详情与年费')))),
          Expanded(
              child: ManualQuotaPage(
                  key: const ValueKey('quotas'),
                  controller: widget.controller)),
        ]);
      case PlatformSection.ai:
        return _PlatformSettings(
            key: const ValueKey('ai'), controller: widget.controller, index: 1);
      case PlatformSection.about:
        return _PlatformSettings(
            key: const ValueKey('about'), controller: widget.controller);
    }
  }
}

/// The headline numbers, plus plan mix and the busiest tenants.
class _OverviewSection extends StatefulWidget {
  const _OverviewSection({required this.controller});

  final PlatformController controller;

  @override
  State<_OverviewSection> createState() => _OverviewSectionState();
}

class _OverviewSectionState extends State<_OverviewSection> {
  int _pendingPage = 1;
  int _pendingPageSize = 10;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    final overview = controller.overview;
    if (overview == null) {
      return Center(
        child: controller.busy
            ? const CircularProgressIndicator(strokeWidth: 2)
            : const Text('暂无数据'),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: <Widget>[
        const WorkspaceHeading('工作概览', '查看企业服务、会话负载与平台运行情况'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _StatCard(label: '企业总数', value: '${overview.tenants}'),
            _StatCard(
              label: '正常使用',
              value: '${overview.activeTenants}',
              tone: const Color(0xFF2E7D32),
            ),
            _StatCard(
              label: '已停用',
              value: '${overview.suspendedTenants}',
              tone: overview.suspendedTenants > 0
                  ? theme.colorScheme.error
                  : null,
            ),
            _StatCard(label: '坐席总数', value: '${overview.agents}'),
            _StatCard(label: '会话总数', value: '${overview.conversations}'),
            _StatCard(
              label: '待处理会话',
              value: '${overview.openConversations}',
            ),
            _StatCard(
              label: '今日消息',
              value: compactCount(overview.messagesToday),
            ),
            _StatCard(
              label: '实时连接',
              value: '${overview.realtimeConnections}',
            ),
          ],
        ),
        const SizedBox(height: 24),
        WorkspacePair(
          children: <Widget>[
            Expanded(
              child: _Panel(
                title: '套餐分布',
                child: overview.planDistribution.isEmpty
                    ? const Text('暂无数据')
                    : Column(
                        children: <Widget>[
                          for (final plan in overview.planDistribution)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: <Widget>[
                                  SizedBox(
                                    width: 96,
                                    child: Text(
                                      planLabel(plan.plan),
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  Expanded(
                                    child: LinearProgressIndicator(
                                      minHeight: 6,
                                      value: overview.tenants == 0
                                          ? 0
                                          : plan.tenants / overview.tenants,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    width: 40,
                                    child: Text(
                                      '${plan.tenants}',
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _Panel(
                title: '活跃企业（近 7 天会话）',
                child: overview.topTenants.isEmpty
                    ? const Text('暂无数据')
                    : Column(
                        children: <Widget>[
                          for (final tenant in overview.topTenants)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                tenant.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${tenant.slug} · ${tenant.agents} 坐席',
                                style: theme.textTheme.labelSmall,
                              ),
                              trailing: Text(
                                '${tenant.conversations7d}',
                                style: theme.textTheme.titleSmall,
                              ),
                              onTap: () {
                                controller
                                    .selectSection(PlatformSection.tenants);
                                controller.openTenant(tenant.tenantId);
                              },
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _Panel(
          title: '待处理企业（当前已加载列表）',
          child: () {
            final pendingTenants = controller.tenants
                .where((tenant) => tenant.openConversations > 0)
                .toList();
            if (pendingTenants.isEmpty) {
              return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text('暂无待处理企业'));
            }
            final currentPage = KsTablePagination.clampPage(
                _pendingPage, pendingTenants.length, _pendingPageSize);
            final pagedPending = KsTablePagination.slice(
                pendingTenants, currentPage, _pendingPageSize);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(columns: const [
                      DataColumn(label: Text('企业名称')),
                      DataColumn(label: Text('待处理会话'), numeric: true),
                      DataColumn(label: Text('开通时间')),
                      DataColumn(label: Text('套餐')),
                      DataColumn(label: Text('状态')),
                      DataColumn(label: Text('操作')),
                    ], rows: [
                      for (final tenant in pagedPending)
                        DataRow(cells: [
                          DataCell(Text(tenant.name)),
                          DataCell(Text('${tenant.openConversations}')),
                          DataCell(Text(fullTime(tenant.createdAt))),
                          DataCell(Text(planLabel(tenant.plan))),
                          DataCell(Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                  color: tenant.isSuspended
                                      ? const Color(0xFFFFF2E5)
                                      : const Color(0xFFE8F8ED),
                                  borderRadius: BorderRadius.circular(10)),
                              child: Text(tenantStatusLabel(tenant.status),
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: tenant.isSuspended
                                          ? const Color(0xFFFF7D00)
                                          : const Color(0xFF00B42A))))),
                          DataCell(TextButton(
                              onPressed: () {
                                controller
                                    .selectSection(PlatformSection.tenants);
                                controller.openTenant(tenant.id);
                              },
                              child: const Text('查看'))),
                        ]),
                    ])),
                KsTablePagination(
                  total: pendingTenants.length,
                  page: currentPage,
                  pageSize: _pendingPageSize,
                  onPageChanged: (next) => setState(() => _pendingPage = next),
                  onPageSizeChanged: (nextSize) => setState(() {
                    _pendingPageSize = nextSize;
                    _pendingPage = 1;
                  }),
                ),
              ],
            );
          }(),
        ),
        const SizedBox(height: 24),
        _Panel(
          title: '实例',
          child: Wrap(
            spacing: 24,
            runSpacing: 8,
            children: <Widget>[
              _Metric(label: '实例 ID', value: overview.instance),
              _Metric(label: 'AI', value: _aiStatusLabel(overview.aiProvider)),
              _Metric(
                label: '服务器时间',
                value: fullTime(overview.serverTime),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The tenant list plus whichever detail is open.
class _TenantsSection extends StatelessWidget {
  const _TenantsSection({required this.controller});

  final PlatformController controller;

  @override
  Widget build(BuildContext context) {
    final detail = controller.detail;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final list = TenantTable(
      tenants: controller.tenants,
      query: controller.tenantQuery,
      onQueryChanged: controller.searchTenants,
      selectedId: detail?.id ?? '',
      onOpen: (tenant) => controller.openTenant(tenant.id),
      onRefresh: controller.refreshTenants,
      onAssignPlan:
          controller.busy ? null : (tenant) => _assignPlan(context, tenant.id),
      onLoadMore: controller.hasMoreTenants ? controller.loadMoreTenants : null,
    );

    final listPane = Column(
      children: <Widget>[
        if (controller.assignmentPlan != null)
          Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                    child: Text(
                        '已选择${planLabel(controller.assignmentPlan!)}，请为目标企业点击「分配套餐」。')),
                TextButton(
                    onPressed: controller.clearPlanAssignment,
                    child: const Text('取消')),
              ])),
        Expanded(child: list),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '开通新企业会同时创建管理员账号、客服入口与分配规则。',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
              FilledButton.icon(
                onPressed: controller.busy || !controller.isSuperAdmin
                    ? null
                    : () => _create(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('开通企业'),
              ),
            ],
          ),
        ),
      ],
    );

    // Below this width a side-by-side split leaves the detail too narrow to read,
    // so the detail takes over the section instead of sitting beside the list.
    if (!wide && detail != null) {
      return Column(
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
              child: TextButton.icon(
                onPressed: controller.closeTenant,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('返回企业列表'),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: TenantDetailPane(
              controller: controller,
              tenant: detail,
              busy: controller.busy,
            ),
          ),
        ],
      );
    }

    if (wide) {
      return Row(
        children: <Widget>[
          SizedBox(width: 460, child: listPane),
          const VerticalDivider(width: 1),
          Expanded(
            child: detail == null
                ? const _EmptyDetail()
                : TenantDetailPane(
                    controller: controller,
                    tenant: detail,
                    busy: controller.busy,
                  ),
          ),
        ],
      );
    }
    return listPane;
  }

  Future<void> _assignPlan(BuildContext context, String id) async {
    final plan = controller.assignmentPlan;
    await controller.openTenant(id);
    if (!context.mounted) return;
    final tenant = controller.detail;
    if (tenant == null || tenant.id != id) return;
    final ok =
        await assignTenantPlan(context, controller, tenant, initialPlan: plan);
    if (ok) controller.clearPlanAssignment();
  }

  Future<void> _create(BuildContext context) async {
    final created = await showDialog<CreatedTenant>(
      context: context,
      barrierDismissible: false,
      builder: (context) => CreateTenantDialog(onSubmit: (request) async {
        final result = await controller.createTenant(
            inlineFailure: true,
            name: request.name,
            slug: request.slug,
            ownerEmail: request.ownerEmail,
            ownerName: request.ownerName,
            ownerPassword: request.ownerPassword,
            inboxName: request.inboxName,
            publicKey: request.publicKey,
            plan: request.plan,
            trialDays: request.trialDays);
        if (result == null) {
          throw ApiException(
              statusCode: 400,
              code: 'CREATE_FAILED',
              message: controller.error ?? '开通失败，请重试');
        }
        return result;
      }),
    );
    if (created == null || !context.mounted) return;
    await showCreatedTenant(context, created);
  }
}

class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.apartment_outlined,
            size: 40,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            '从左侧选择一家企业查看详情',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Platform-wide AI deflection.
class _AiSection extends StatelessWidget {
  const _AiSection({required this.controller});

  final PlatformController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usage = controller.aiUsage;
    if (usage == null) {
      return Center(
        child: controller.busy
            ? const CircularProgressIndicator(strokeWidth: 2)
            : const Text('暂无数据'),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: <Widget>[
        const WorkspaceHeading('AI 使用情况', '按时间范围了解模型调用、解决率与转人工原因'),
        Row(
          children: <Widget>[
            Text(
              '近 ${usage.days} 天 AI 表现',
              style: theme.textTheme.titleMedium,
            ),
            const Spacer(),
            LuminousCompactDropdown<int>(
              value: usage.days,
              tooltip: '统计时间范围',
              options: const <LuminousDropdownOption<int>>[
                LuminousDropdownOption<int>(
                  value: 7,
                  label: '近 7 天',
                  icon: Icons.today_rounded,
                  palette: KeenChatIconPalettes.analytics,
                ),
                LuminousDropdownOption<int>(
                  value: 14,
                  label: '近 14 天',
                  icon: Icons.date_range_rounded,
                  palette: KeenChatIconPalettes.overview,
                ),
                LuminousDropdownOption<int>(
                  value: 30,
                  label: '近 30 天',
                  icon: Icons.calendar_month_rounded,
                  palette: KeenChatIconPalettes.inbox,
                ),
                LuminousDropdownOption<int>(
                  value: 90,
                  label: '近 90 天',
                  icon: Icons.insights_rounded,
                  palette: KeenChatIconPalettes.ai,
                ),
              ],
              onChanged: (value) {
                controller.refreshAiUsage(days: value);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!usage.available)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.info_outline,
                    size: 18,
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '当前实例没有配置模型提供方，AI 自动回复处于关闭状态，'
                      '下面的计数全部为零。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _StatCard(label: '总调用', value: '${usage.interactions}'),
            _StatCard(label: 'AI 回答', value: '${usage.answered}'),
            _StatCard(
              label: 'AI 解决率',
              value: percentText(usage.deflectionRate),
              tone: const Color(0xFF2E7D32),
            ),
            _StatCard(label: '统计窗口', value: '${usage.days} 天'),
          ],
        ),
        const SizedBox(height: 20),
        WorkspacePair(
          children: <Widget>[
            Expanded(
              child: _Panel(
                title: '调用情况',
                child: usage.providers.isEmpty
                    ? const Text('窗口内没有 AI 调用')
                    : Column(
                        children: <Widget>[
                          for (final provider in usage.providers)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: <Widget>[
                                  SizedBox(
                                    width: 120,
                                    child: Text(
                                      'AI',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  Expanded(
                                    child: LinearProgressIndicator(
                                      minHeight: 6,
                                      value:
                                          provider.deflectionRate.clamp(0, 1),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    width: 64,
                                    child: Text(
                                      percentText(provider.deflectionRate),
                                      textAlign: TextAlign.right,
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 12),
                          for (final provider in usage.providers)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      'AI · 调用 ${provider.interactions} · '
                                      '平均 ${provider.avgLatencyMs}ms · '
                                      '平均覆盖率 ${provider.avgScore.toStringAsFixed(2)}',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _Panel(
                title: '交接原因',
                child: usage.reasons.isEmpty
                    ? const Text('窗口内没有 AI 调用')
                    : Column(
                        children: <Widget>[
                          for (final entry in _sortedReasons(usage.reasons))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: <Widget>[
                                  SizedBox(
                                    width: 160,
                                    child: Text(
                                      _reasonLabel(entry.key),
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  Expanded(
                                    child: LinearProgressIndicator(
                                      minHeight: 6,
                                      value: usage.interactions == 0
                                          ? 0
                                          : entry.value / usage.interactions,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    width: 48,
                                    child: Text(
                                      '${entry.value}',
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Biggest first, so the reason that is actually hurting is at the top.
  static List<MapEntry<String, int>> _sortedReasons(Map<String, int> reasons) {
    final entries = reasons.entries.toList(growable: false)
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  /// The server's handoff reasons, spelled out. A reason with no translation is
  /// shown as-is: inventing a friendly name for an unknown code would hide a
  /// server change rather than surface it.
  static String _reasonLabel(String reason) => switch (reason) {
        'ANSWERED' => 'AI 已解决',
        'LOW_CONFIDENCE' => '覆盖率不足',
        'NO_KNOWLEDGE' => '知识库无命中',
        'AI_DISABLED' => 'AI 未开启',
        'RATE_LIMITED' => '触发限流',
        'PROVIDER_ERROR' => '模型调用失败',
        'HANDOFF_REQUESTED' => '访客要求转人工',
        'INJECTION_BLOCKED' => '指令注入已拦截',
        'AGENT_ACTIVE' => '人工已接管',
        _ => reason,
      };
}

/// 实例自身信息。只确认版本和 AI 是否启用，不展示厂商或模型名。
class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.controller});

  final PlatformController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = controller.meta;
    if (meta == null) {
      return Center(
        child: controller.busy
            ? const CircularProgressIndicator(strokeWidth: 2)
            : const Text('暂无数据'),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: <Widget>[
        const WorkspaceHeading('平台设置', '查看当前实例配置与服务能力'),
        _Panel(
          title: ProductBrand.nameZh,
          child: Wrap(
            spacing: 32,
            runSpacing: 14,
            children: <Widget>[
              _Metric(label: '服务端版本', value: meta.version),
              _Metric(
                label: 'AI',
                value: meta.aiAvailable ? '已启用' : '未配置',
              ),
              _Metric(label: '存储', value: meta.storage),
              _Metric(
                label: '单文件上限',
                value: meta.uploadMaxMB <= 0 ? '不限制' : '${meta.uploadMaxMB} MB',
              ),
              _Metric(label: 'Webhook 重试', value: '${meta.webhookAttempts} 次'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Panel(
          title: '平台能力',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final feature in meta.platformFeatures)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    '· $feature',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Panel(
          title: '当前连接',
          child: Wrap(
            spacing: 32,
            runSpacing: 14,
            children: <Widget>[
              _Metric(label: '服务器', value: controller.server),
              const _Metric(
                label: '会话有效期',
                value: '8 小时；退出或修改密码后立即失效',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A big number with a caption.
class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, this.tone});

  final String label;
  final String value;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final icon =
        label.contains('企业') || label.contains('使用') || label.contains('停用')
            ? Icons.business_outlined
            : label.contains('坐席')
                ? Icons.people_outline
                : label.contains('连接')
                    ? Icons.wifi
                    : label.contains('AI')
                        ? Icons.auto_awesome_outlined
                        : Icons.chat_bubble_outline;
    return SizedBox(
      width: MediaQuery.sizeOf(context).width < 600 ? 280 : 236,
      child:
          WorkspaceKpiCard(label: label, value: value, icon: icon, tone: tone),
    );
  }
}

/// A bordered block with a title.
class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withAlpha(80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// 页面只区分 AI 开没开。接口里若仍带着厂商或模型名，这里也不原样展示。
String _aiStatusLabel(String raw) {
  switch (raw.trim()) {
    case '':
    case 'none':
    case 'disabled':
    case 'off':
    case '未配置':
    case '未启用':
      return '未配置';
    default:
      return '已启用';
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.isEmpty ? '—' : value,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

/// 侧栏底部会话区：刷新、切客服门面、退出（退出后留在平台登录页）。
class _PlatformSessionFooter extends StatelessWidget {
  const _PlatformSessionFooter({
    required this.server,
    required this.onSignOut,
    required this.onAgentLogin,
    this.onRefresh,
  });

  final String server;
  final VoidCallback? onRefresh;
  final VoidCallback onSignOut;
  final VoidCallback onAgentLogin;

  @override
  Widget build(BuildContext context) {
    // 图标轨只有 72 宽，文字按钮放不下，改成图标并保留原来的操作。
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KsRefreshIconButton(
          tooltip: server.isEmpty ? '刷新当前页' : '刷新当前页\n$server',
          onPressed: onRefresh,
        ),
        IconButton(
          tooltip: '切换到客服登录',
          onPressed: onAgentLogin,
          icon: const Icon(Icons.support_agent_outlined, size: 20),
        ),
        IconButton(
          tooltip: '退出登录',
          onPressed: onSignOut,
          icon: const Icon(Icons.logout, size: 20),
        ),
      ],
    );
  }
}

class _PlatformTopBar extends StatelessWidget {
  const _PlatformTopBar({
    required this.controller,
    required this.noticeHub,
    required this.section,
    required this.title,
    required this.server,
    required this.operatorName,
    required this.operatorAvatarUrl,
    required this.showBrand,
    required this.busy,
    required this.onRefresh,
    required this.onCreateTenant,
    this.onSignOut,
  });

  final PlatformController controller;
  final NoticeHubController noticeHub;
  final PlatformSection section;
  final String title;
  final String server;
  final String operatorName;
  final String operatorAvatarUrl;
  final bool showBrand;
  final bool busy;
  final VoidCallback onRefresh;
  final VoidCallback? onCreateTenant;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final descriptions = <PlatformSection, String>{
      PlatformSection.overview: AppLocale.tr('查看企业服务、平台用量与近期运营动态', 'Inspect tenant workspaces, usage, and platform activity'),
      PlatformSection.tenants: AppLocale.tr('管理企业工作空间、客服账号与服务状态', 'Manage tenant workspaces, agent seats, and service status'),
      PlatformSection.plans: AppLocale.tr('查看企业套餐、可用额度与服务期限', 'Manage tenant plans, quotas, and expirations'),
      PlatformSection.history: AppLocale.tr('追溯平台操作、额度变更与调整原因', 'Audit platform operations and quota changes'),
      PlatformSection.about: AppLocale.tr('管理服务配置、智能服务与账号安全', 'Configure service settings, AI, and security'),
      PlatformSection.account: AppLocale.tr('管理平台管理员资料与登录安全', 'Manage platform administrator profile and security'),
    };
    const icons = <PlatformSection, IconData>{
      PlatformSection.overview: Icons.dashboard_outlined,
      PlatformSection.tenants: Icons.apartment_outlined,
      PlatformSection.plans: Icons.workspace_premium_outlined,
      PlatformSection.history: Icons.receipt_long_outlined,
      PlatformSection.about: Icons.settings_outlined,
      PlatformSection.account: Icons.security_outlined,
    };
    const palettes = <PlatformSection, KeenChatIconPalette>{
      PlatformSection.overview: KeenChatIconPalettes.overview,
      PlatformSection.tenants: KeenChatIconPalettes.enterprise,
      PlatformSection.plans: KeenChatIconPalettes.knowledge,
      PlatformSection.history: KeenChatIconPalettes.analytics,
      PlatformSection.about: KeenChatIconPalettes.settings,
      PlatformSection.account: KeenChatIconPalettes.inbox,
    };
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    // 平台管理端磨砂顶栏：展示当前栏目彩色微立体图标、管理员身份及高频操作按钮。
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white.withAlpha(235),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark
              ? scheme.outlineVariant.withAlpha(120)
              : const Color(0xFFE2E7FF),
        ),
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x16635BFF),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KeenChatColorBadge(
                icon: icons[section] ?? Icons.admin_panel_settings_outlined,
                palette: palettes[section] ?? KeenChatIconPalettes.inbox,
                size: 40,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    descriptions[section] ?? ProductBrand.platformTitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const LanguageSwitchButton(compact: true),
              KsRefreshIconButton(
                tooltip: AppLocale.tr('刷新', 'Refresh'),
                loading: busy,
                onPressed: busy ? null : onRefresh,
              ),
              _PlatformNoticeBell(
                controller: controller,
                noticeHub: noticeHub,
              ),
              if (onCreateTenant != null)
                LuminousGradientButton(
                  label: AppLocale.tr('开通企业', 'New Tenant'),
                  icon: Icons.add_rounded,
                  compact: true,
                  onPressed: busy ? null : onCreateTenant,
                ),
              if (onSignOut != null)
                LuminousActionPill(
                  label: AppLocale.tr('退出', 'Sign Out'),
                  icon: Icons.logout_rounded,
                  danger: true,
                  compact: true,
                  onPressed: onSignOut,
                ),
              if (operatorName.isNotEmpty || operatorAvatarUrl.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF232B3E)
                        : const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: dark
                          ? scheme.outlineVariant.withAlpha(120)
                          : const Color(0xFFE2E7FF),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (operatorAvatarUrl.isNotEmpty)
                        ClipOval(
                          child: Image.network(
                            operatorAvatarUrl,
                            width: 22,
                            height: 22,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      if (operatorAvatarUrl.isNotEmpty &&
                          operatorName.isNotEmpty)
                        const SizedBox(width: 6),
                      if (operatorName.isNotEmpty)
                        Text(
                          operatorName,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 平台设置二级分段容器，采用彩色微立体胶囊切换服务配置、智能服务与账号安全。
class _PlatformSettings extends StatefulWidget {
  const _PlatformSettings(
      {super.key, required this.controller, this.index = 0});
  final PlatformController controller;
  final int index;

  @override
  State<_PlatformSettings> createState() => _PlatformSettingsState();
}

class _PlatformSettingsState extends State<_PlatformSettings> {
  late int _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.index.clamp(0, 2);
  }

  @override
  void didUpdateWidget(covariant _PlatformSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _selected = widget.index.clamp(0, 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: LuminousSegmentedTabs(
                selectedIndex: _selected,
                onSelected: (i) => setState(() => _selected = i),
                specs: const [
                  LuminousSegmentedTabSpec(
                    label: '服务配置',
                    icon: Icons.settings_outlined,
                    glyph: KeenChatGlyph.settings,
                    palette: KeenChatIconPalettes.settings,
                  ),
                  LuminousSegmentedTabSpec(
                    label: '智能服务',
                    icon: Icons.auto_awesome_outlined,
                    glyph: KeenChatGlyph.aiSparkle,
                    palette: KeenChatIconPalettes.ai,
                  ),
                  LuminousSegmentedTabSpec(
                    label: '账号安全',
                    icon: Icons.security_outlined,
                    glyph: KeenChatGlyph.enterprise,
                    palette: KeenChatIconPalettes.enterprise,
                  ),
                  LuminousSegmentedTabSpec(
                    label: '系统公告',
                    icon: Icons.campaign_outlined,
                    glyph: KeenChatGlyph.aiSparkle,
                    palette: KeenChatIconPalettes.ai,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _selected,
            children: [
              _AboutSection(controller: widget.controller),
              _AiSection(controller: widget.controller),
              PlatformAccountPage(controller: widget.controller),
              _PlatformAnnouncementsSection(controller: widget.controller),
            ],
          ),
        ),
      ],
    );
  }
}

/// KeenChat 平台超管系统公告与官网活动横幅管理视图。
class _PlatformAnnouncementsSection extends StatefulWidget {
  const _PlatformAnnouncementsSection({required this.controller});
  final PlatformController controller;

  @override
  State<_PlatformAnnouncementsSection> createState() => _PlatformAnnouncementsSectionState();
}

class _PlatformAnnouncementsSectionState extends State<_PlatformAnnouncementsSection> {
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  final _linkUrlCtrl = TextEditingController(text: '/console/?surface=agent');
  final _linkTextCtrl = TextEditingController(text: '立即免费试用 ›');
  List<Map<String, dynamic>> _items = const [];
  bool _loading = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _linkUrlCtrl.dispose();
    _linkTextCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.controller.api.listAnnouncements();
      if (mounted) setState(() => _items = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _publish() async {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty || content.isEmpty) return;
    setState(() => _saving = true);
    try {
      await widget.controller.api.saveAnnouncement({
        'title': title,
        'content': content,
        'level': 'promo',
        'linkUrl': _linkUrlCtrl.text.trim(),
        'linkText': _linkTextCtrl.text.trim(),
        'enabled': true,
      });
      _titleCtrl.clear();
      _contentCtrl.clear();
      await _load();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('发布官网公告与活动横幅', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: '公告角标标题 *', hintText: '如：年末活动 · 至12月31日')),
                const SizedBox(height: 10),
                TextField(controller: _contentCtrl, decoration: const InputDecoration(labelText: '公告正文 *', hintText: '输入展示给官网访客的内容...')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _linkUrlCtrl, decoration: const InputDecoration(labelText: '跳转链接（选填）'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: _linkTextCtrl, decoration: const InputDecoration(labelText: '按钮文案（选填）'))),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _saving ? null : _publish,
                    child: Text(_saving ? '发布中...' : '保存并发布'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else
          ..._items.map((a) {
            final id = '${a['id'] ?? ''}';
            final enabled = a['enabled'] == true;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text('${a['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${a['content'] ?? ''}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: enabled,
                      onChanged: (v) async {
                        await widget.controller.api.toggleAnnouncement(id, v);
                        await _load();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await widget.controller.api.deleteAnnouncement(id);
                        await _load();
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// 平台超管通知中心条目分类。
enum _PlatformNoticeCategory {
  order,
  tenant,
  risk,
  info,
}

/// 平台超管通知中心单条消息与审计日志记录。
class _PlatformNoticeItem {
  _PlatformNoticeItem({
    required this.id,
    required this.category,
    required this.soundLevel,
    required this.title,
    required this.summary,
    required this.tenantLabel,
    required this.sourceIp,
    required this.createdAtText,
    this.read = false,
  });

  final String id;
  final _PlatformNoticeCategory category;
  final String soundLevel;
  final String title;
  final String summary;
  final String tenantLabel;
  final String sourceIp;
  final String createdAtText;
  bool read;
}

/// 平台超管顶栏通知中心铃铛与消息日志分级弹窗宿主。
///
/// 每 15 秒静默轮询 `/api/v1/platform/audit-analytics?days=1`，首轮仅建立基线不触发声音与浮窗，
/// 后续增量事件按订阅订单、新租户、风控错误分级推入 [NoticeHubController] 并播放对应 Web Audio 提示音。
class _PlatformNoticeBell extends StatefulWidget {
  const _PlatformNoticeBell({
    required this.controller,
    required this.noticeHub,
  });

  final PlatformController controller;
  final NoticeHubController noticeHub;

  @override
  State<_PlatformNoticeBell> createState() => _PlatformNoticeBellState();
}

class _PlatformNoticeBellState extends State<_PlatformNoticeBell> {
  static const Duration _pollInterval = Duration(seconds: 15);
  static const int _maxEntries = 80;

  Timer? _timer;
  bool _polling = false;
  bool _bootstrapped = false;
  bool _soundEnabled = true;
  final Set<String> _seenIds = <String>{};
  final List<_PlatformNoticeItem> _items = <_PlatformNoticeItem>[];

  int get _unreadCount => _items.where((e) => !e.read).length;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  _PlatformNoticeCategory _classifyItem(Map<String, dynamic> raw) {
    final action = '${raw['action'] ?? ''}'.toLowerCase();
    final category = '${raw['category'] ?? ''}'.toLowerCase();
    final severity = '${raw['severity'] ?? ''}'.toLowerCase();
    if (action.contains('subscription') ||
        action.contains('checkout') ||
        action.contains('order') ||
        action.contains('plan') ||
        action.contains('renew') ||
        category == 'billing' ||
        category == 'order') {
      return _PlatformNoticeCategory.order;
    }
    if (action.contains('signup') ||
        action.contains('provision') ||
        action.contains('tenant.create') ||
        category == 'tenant') {
      return _PlatformNoticeCategory.tenant;
    }
    if (severity == 'error' ||
        severity == 'warn' ||
        category == 'risk' ||
        category == 'anomaly' ||
        category == 'webhook') {
      return _PlatformNoticeCategory.risk;
    }
    return _PlatformNoticeCategory.info;
  }

  String _resolveSoundLevel(
    _PlatformNoticeCategory cat,
    Map<String, dynamic> raw,
  ) {
    final severity = '${raw['severity'] ?? ''}'.toLowerCase();
    if (cat == _PlatformNoticeCategory.order) {
      return '${raw['action'] ?? ''}'.toLowerCase().contains('quota')
          ? 'FINANCE'
          : 'ORDER';
    }
    if (cat == _PlatformNoticeCategory.risk) {
      return severity == 'error' ? 'ERROR' : 'WARN';
    }
    return 'INFO';
  }

  String _formatCreatedAt(dynamic value) {
    final dt = DateTime.tryParse('${value ?? ''}')?.toLocal();
    if (dt == null) return '';
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(dt.month)}-${pad(dt.day)} ${pad(dt.hour)}:${pad(dt.minute)}:${pad(dt.second)}';
  }

  _PlatformNoticeItem _toNoticeItem(
    Map<String, dynamic> raw, {
    required bool read,
  }) {
    final cat = _classifyItem(raw);
    final level = _resolveSoundLevel(cat, raw);
    final action = '${raw['action'] ?? ''}'.trim();
    final summary = '${raw['summary'] ?? ''}'.trim();
    final tenantName = '${raw['tenantName'] ?? ''}'.trim();
    final actorLabel = '${raw['actorLabel'] ?? ''}'.trim();
    final ip = '${raw['ip'] ?? ''}'.trim();
    final title = switch (cat) {
      _PlatformNoticeCategory.order =>
        action.isNotEmpty ? '订阅订单 · $action' : '订阅订单动态',
      _PlatformNoticeCategory.tenant =>
        tenantName.isNotEmpty ? '新租户入驻 · $tenantName' : '新租户动态',
      _PlatformNoticeCategory.risk =>
        level == 'ERROR' ? '异常告警 · $action' : '风控预警 · $action',
      _PlatformNoticeCategory.info => action.isNotEmpty ? action : '平台操作日志',
    };
    return _PlatformNoticeItem(
      id: '${raw['id'] ?? ''}',
      category: cat,
      soundLevel: level,
      title: title,
      summary: summary.isNotEmpty ? summary : (actorLabel.isNotEmpty ? actorLabel : '平台审计记录'),
      tenantLabel: tenantName.isNotEmpty ? tenantName : actorLabel,
      sourceIp: ip,
      createdAtText: _formatCreatedAt(raw['createdAt']),
      read: read,
    );
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final res = await widget.controller.api.auditAnalytics(days: 1);
      final rawItems = res['items'];
      if (rawItems is! List) return;
      final maps = rawItems
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => '${e['id'] ?? ''}'.isNotEmpty)
          .toList();

      if (!_bootstrapped) {
        for (final m in maps.take(_maxEntries)) {
          final id = '${m['id']}';
          _seenIds.add(id);
          _items.add(_toNoticeItem(m, read: true));
        }
        _bootstrapped = true;
        if (mounted) setState(() {});
        return;
      }

      final fresh = <_PlatformNoticeItem>[];
      for (final m in maps) {
        final id = '${m['id']}';
        if (_seenIds.add(id)) {
          fresh.add(_toNoticeItem(m, read: false));
        }
      }
      if (fresh.isEmpty) return;

      for (final item in fresh.reversed) {
        _items.insert(0, item);
      }
      if (_items.length > _maxEntries) {
        _items.removeRange(_maxEntries, _items.length);
      }
      if (mounted) setState(() {});

      final top = fresh.first;
      if (_soundEnabled) {
        playClassifiedAlertSound(top.soundLevel);
      }
      widget.noticeHub.show(NoticeItem(
        id: 'plat-${top.id}',
        kind: NoticeKind.card,
        groupKey: 'platform-${top.category.name}',
        kicker: switch (top.category) {
          _PlatformNoticeCategory.order => '订阅订单提醒',
          _PlatformNoticeCategory.tenant => '新租户入驻',
          _PlatformNoticeCategory.risk =>
            top.soundLevel == 'ERROR' ? '系统异常告警' : '风控日志提醒',
          _PlatformNoticeCategory.info => '平台运营动态',
        },
        title: top.title,
        body: top.summary,
        icon: switch (top.category) {
          _PlatformNoticeCategory.order => Icons.payments_outlined,
          _PlatformNoticeCategory.tenant => Icons.apartment_outlined,
          _PlatformNoticeCategory.risk => Icons.warning_amber_rounded,
          _PlatformNoticeCategory.info => Icons.notifications_active_outlined,
        },
        accent: switch (top.category) {
          _PlatformNoticeCategory.order => const Color(0xFF635BFF),
          _PlatformNoticeCategory.tenant => const Color(0xFF059669),
          _PlatformNoticeCategory.risk => top.soundLevel == 'ERROR'
              ? const Color(0xFFE11D48)
              : const Color(0xFFD97706),
          _PlatformNoticeCategory.info => const Color(0xFF4F46E5),
        },
      ));
    } catch (_) {
      // 轮询失败时静默保持现状，等待下一周期重试。
    } finally {
      _polling = false;
    }
  }

  Future<void> _openDialog() async {
    await _poll();
    if (!mounted) return;
    var filter = 'all';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final filtered = _items.where((item) {
            return switch (filter) {
              'order' => item.category == _PlatformNoticeCategory.order,
              'tenant' => item.category == _PlatformNoticeCategory.tenant,
              'risk' => item.category == _PlatformNoticeCategory.risk,
              _ => true,
            };
          }).toList();

          return LuminousDialog(
            title: AppLocale.tr('超管通知与日志中心', 'Platform Notice Center'),
            subtitle: _unreadCount > 0
                ? '$_unreadCount 条未读动态'
                : '实时汇聚订阅订单、新租户与风控错误日志',
            asset3d: KeenChat3dAsset.bellNotify,
            width: 620,
            scrollable: false,
            contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            content: SizedBox(
              height: 480,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tab in const [
                            ('all', '全部'),
                            ('order', '订阅订单'),
                            ('tenant', '新租户'),
                            ('risk', '风控与错误'),
                          ])
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => refresh(() => filter = tab.$1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 6),
                                decoration: BoxDecoration(
                                  color: filter == tab.$1
                                      ? const Color(0xFF635BFF)
                                      : const Color(0xFFF3F0FF),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  tab.$2,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: filter == tab.$1
                                        ? Colors.white
                                        : const Color(0xFF475569),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            '声音',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF475569)),
                          ),
                          const SizedBox(width: 6),
                          LuminousLoadingSwitch(
                            value: _soundEnabled,
                            onChanged: (v) {
                              setState(() => _soundEnabled = v);
                              refresh(() {});
                            },
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () {
                              final sample = switch (filter) {
                                'order' => 'ORDER',
                                'risk' => 'ERROR',
                                _ => 'FINANCE',
                              };
                              playClassifiedAlertSound(sample);
                            },
                            icon: const Icon(Icons.volume_up_rounded, size: 15),
                            label: const Text('试听'),
                          ),
                          const SizedBox(width: 6),
                          TextButton(
                            onPressed: _unreadCount == 0
                                ? null
                                : () {
                                    setState(() {
                                      for (final item in _items) {
                                        item.read = true;
                                      }
                                    });
                                    refresh(() {});
                                  },
                            child: const Text('全部已读'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              '当前分类暂无记录',
                              style: TextStyle(
                                color: Theme.of(ctx)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final item = filtered[idx];
                              final (tagColor, tagBg, tagLabel) =
                                  switch (item.category) {
                                _PlatformNoticeCategory.order => (
                                    const Color(0xFF635BFF),
                                    const Color(0xFFEEF2FF),
                                    '订单',
                                  ),
                                _PlatformNoticeCategory.tenant => (
                                    const Color(0xFF059669),
                                    const Color(0xFFECFDF5),
                                    '新租户',
                                  ),
                                _PlatformNoticeCategory.risk =>
                                  item.soundLevel == 'ERROR'
                                      ? (
                                          const Color(0xFFE11D48),
                                          const Color(0xFFFFF1F2),
                                          'ERROR',
                                        )
                                      : (
                                          const Color(0xFFD97706),
                                          const Color(0xFFFFFBEB),
                                          'WARN',
                                        ),
                                _PlatformNoticeCategory.info => (
                                    const Color(0xFF475569),
                                    const Color(0xFFF1F5F9),
                                    'INFO',
                                  ),
                              };
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  if (!item.read) {
                                    setState(() => item.read = true);
                                    refresh(() {});
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: item.read
                                        ? Colors.white
                                        : const Color(0xFFFAF8FF),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: item.read
                                          ? const Color(0xFFE2E8F0)
                                          : const Color(0xFFC7D2FE),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: tagBg,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              tagLabel,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: tagColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (!item.read)
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFFE11D48),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        item.summary,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          if (item.tenantLabel.isNotEmpty)
                                            Text(
                                              item.tenantLabel,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF64748B),
                                              ),
                                            ),
                                          if (item.sourceIp.isNotEmpty) ...[
                                            const SizedBox(width: 10),
                                            Text(
                                              item.sourceIp,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                          const Spacer(),
                                          Text(
                                            item.createdAtText,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _unreadCount > 0;
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    final bg = hasUnread
        ? (dark ? const Color(0xFF3B121D) : const Color(0xFFFFF1F2))
        : Colors.transparent;
    return Tooltip(
      message: AppLocale.tr(
        '超管通知中心 · $_unreadCount 条未读',
        'Platform Notices · $_unreadCount unread',
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('platform-notifications-open'),
          borderRadius: BorderRadius.circular(8),
          onTap: _openDialog,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 30,
            padding: EdgeInsets.symmetric(horizontal: hasUnread ? 4 : 0),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeenChat3dGlassIcon(
                  asset: KeenChat3dAsset.bellNotify,
                  size: 30,
                  active: hasUnread,
                ),
                if (hasUnread) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE11D48),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _unreadCount > 99 ? '99+' : '$_unreadCount',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
