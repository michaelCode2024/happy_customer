import 'dart:async';

import 'package:tongyu_agent_console/src/platform/create_agent_dialog.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'package:tongyu_agent_console/src/ui/manual_quota_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_audit_analytics_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_plans_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_revenue_page.dart';
import 'package:tongyu_agent_console/src/ui/product_brand.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/platform/platform_models.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/notice_hub.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/platform_account_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_admins_page.dart';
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
  static const String _sidebarCollapsePrefKey = 'kc_platform_sb_collapsed';

  final NoticeHubController _noticeHub = NoticeHubController();
  final GlobalKey<_PlatformNoticeBellState> _noticeBellKey =
      GlobalKey<_PlatformNoticeBellState>();
  bool _sidebarCollapsed = false;

  @override
  void initState() {
    super.initState();
    _restoreSidebarCollapse();
  }

  /// 读取本地持久化的平台侧栏折叠状态。
  Future<void> _restoreSidebarCollapse() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_sidebarCollapsePrefKey) ?? false;
    if (mounted && saved != _sidebarCollapsed) {
      setState(() => _sidebarCollapsed = saved);
    }
  }

  /// 切换平台侧栏折叠状态并写入本地偏好存储。
  Future<void> _toggleSidebarCollapse() async {
    final next = !_sidebarCollapsed;
    setState(() => _sidebarCollapsed = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sidebarCollapsePrefKey, next);
  }

  @override
  void dispose() {
    _noticeHub.dispose();
    super.dispose();
  }

  Future<void> _newCustomerAccount() async {
    final controller = widget.controller;
    if (!controller.isSuperAdmin || controller.busy) return;
    unawaited(controller.refreshTenants());
    final tenant = await showDialog<TenantSummary>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 640,
          height: 620,
          child: Column(children: [
            ListTile(
              title: Text(AppLocale.tr('新建客户账号 · 选择所属企业', 'Select a workspace')),
              trailing: IconButton(
                tooltip: AppLocale.tr('取消', 'Cancel'),
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => _TenantsSection(
                  controller: controller,
                  onPick: (tenant) => Navigator.pop(context, tenant),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
    if (!mounted || tenant == null || !controller.isSuperAdmin) return;
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateAgentDialog(
        controller: controller,
        tenantId: tenant.id,
        tenantLabel: '${tenant.name} · ${tenant.slug}',
      ),
    );
    if (!mounted || created != true) return;
    controller.selectSection(PlatformSection.tenants);
    unawaited(controller.refreshTenants());
    showDeskNotice(context, '已为 ${tenant.name} 建立账号，请在企业后台分配客服入口。');
  }

  static const _nav = [
    PlatformSection.overview,
    PlatformSection.tenants,
    PlatformSection.revenue,
    PlatformSection.plans,
    PlatformSection.admins,
    PlatformSection.history,
    PlatformSection.auditAnalytics,
    PlatformSection.about
  ];
  int _navIndex(PlatformSection section) {
    final i = _nav.indexOf(section);
    return i;
  }

  String _sectionTitle(PlatformSection section) {
    switch (section) {
      case PlatformSection.overview:
        return AppLocale.tr('平台概览', 'Overview');
      case PlatformSection.tenants:
        return AppLocale.tr('企业与账号', 'Tenants & Accounts');
      case PlatformSection.revenue:
        return AppLocale.tr('营收与订单', 'Revenue & Orders');
      case PlatformSection.plans:
        return AppLocale.tr('套餐与额度', 'Plans & Quotas');
      case PlatformSection.admins:
        return AppLocale.tr('账号与审批', 'Admins & Approvals');
      case PlatformSection.ai:
        return AppLocale.tr('智能服务', 'AI Services');
      case PlatformSection.about:
        return AppLocale.tr('平台设置', 'Platform Settings');
      case PlatformSection.account:
        return AppLocale.tr('个人中心', 'Personal Center');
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
        final actions = <({WorkspaceNavItem item, VoidCallback open})>[
          if (controller.isSuperAdmin) ...[
            (
              item: WorkspaceNavItem(AppLocale.tr('新建客户账号', 'New account'),
                  Icons.person_add_alt_1_rounded, id: 'createMember',
                  group: AppLocale.tr('租户与营收', 'Tenants & Billing')),
              open: _newCustomerAccount,
            ),
            (
              item: WorkspaceNavItem(AppLocale.tr('开通企业', 'New workspace'),
                  Icons.add_business_rounded, id: 'createTenant',
                  group: AppLocale.tr('租户与营收', 'Tenants & Billing')),
              open: () {
                if (!controller.busy) _TenantsSection(controller: controller)._create(context);
              },
            ),
          ],
        ];
        final afterTenants = _navIndex(PlatformSection.tenants) + 1;
        final selected = _navIndex(controller.section);
        final theme = Theme.of(context);
        return Scaffold(
          bottomNavigationBar: wide
              ? null
              : BrowserBarChrome.bottom(
                  color: theme.navigationBarTheme.backgroundColor ??
                      theme.colorScheme.surface,
                  child: NavigationBar(
                    selectedIndex: _navIndex(controller.section) < 0
                        ? 0
                        : _navIndex(controller.section),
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
                          icon: const Icon(Icons.payments_outlined),
                          label: AppLocale.tr('营收', 'Revenue')),
                      NavigationDestination(
                          icon: const Icon(Icons.workspace_premium_outlined),
                          label: AppLocale.tr('额度', 'Plans')),
                      NavigationDestination(
                          icon: const Icon(Icons.verified_user_outlined),
                          label: AppLocale.tr('审批', 'Admins')),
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
                            selectedIndex: selected < afterTenants
                                ? selected : selected + actions.length,
                            collapsed: _sidebarCollapsed,
                            onToggleCollapse: _toggleSidebarCollapse,
                            brandSubtitle:
                                AppLocale.tr('平台超管后台', 'Platform Admin'),
                            onSelected: (index) {
                              final offset = index - afterTenants;
                              if (offset >= 0 && offset < actions.length) {
                                actions[offset].open();
                              } else {
                                controller.selectSection(_nav[offset < 0 ? index : index - actions.length]);
                              }
                            },
                            items: [
                              WorkspaceNavItem(
                                AppLocale.tr('平台概览', 'Overview'),
                                Icons.dashboard_outlined,
                                id: 'overview',
                              ),
                              WorkspaceNavItem(
                                AppLocale.tr('企业与账号', 'Tenants'),
                                Icons.apartment_outlined,
                                id: 'tenants',
                                group: AppLocale.tr('租户与营收', 'Tenants & Billing'),
                              ),
                              for (final action in actions) action.item,
                              WorkspaceNavItem(
                                AppLocale.tr('营收与订单', 'Revenue'),
                                Icons.payments_outlined,
                                id: 'revenue',
                                group: AppLocale.tr('租户与营收', 'Tenants & Billing'),
                              ),
                              WorkspaceNavItem(
                                AppLocale.tr('套餐与额度', 'Plans'),
                                Icons.workspace_premium_outlined,
                                id: 'plans',
                                group: AppLocale.tr('租户与营收', 'Tenants & Billing'),
                              ),
                              WorkspaceNavItem(
                                AppLocale.tr('账号与审批', 'Admins'),
                                Icons.verified_user_outlined,
                                id: 'admins',
                                count: controller.pendingAdminsCount,
                                group: AppLocale.tr('风控与设置', 'Audit & Settings'),
                              ),
                              WorkspaceNavItem(
                                AppLocale.tr('操作记录', 'Logs'),
                                Icons.receipt_long_outlined,
                                id: 'history',
                                group: AppLocale.tr('风控与设置', 'Audit & Settings'),
                              ),
                              WorkspaceNavItem(
                                AppLocale.tr('日志分析', 'Analytics'),
                                Icons.analytics_outlined,
                                id: 'analytics',
                                group: AppLocale.tr('风控与设置', 'Audit & Settings'),
                              ),
                              WorkspaceNavItem(
                                AppLocale.tr('平台设置', 'Settings'),
                                Icons.settings_outlined,
                                id: 'settings',
                                group: AppLocale.tr('风控与设置', 'Audit & Settings'),
                              ),
                            ],
                          ),
                        Expanded(
                          child: Column(
                            children: [
                              _PlatformTopBar(
                                controller: controller,
                                noticeHub: _noticeHub,
                                noticeBellKey: _noticeBellKey,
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
                child: NoticeHub(
                  controller: _noticeHub,
                  onOpen: (openId) =>
                      _noticeBellKey.currentState?.openByNoticeId(openId),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 刷新当前所在栏目数据；独立管理自身状态的子页通过控制器刷新计数器同步重载。
  Future<void> _refreshCurrent() async {
    switch (widget.controller.section) {
      case PlatformSection.overview:
        await widget.controller.refreshOverview();
        widget.controller.bumpRefreshTick();
      case PlatformSection.tenants:
        await widget.controller.refreshTenants();
      case PlatformSection.revenue:
      case PlatformSection.plans:
      case PlatformSection.admins:
      case PlatformSection.history:
      case PlatformSection.auditAnalytics:
        widget.controller.bumpRefreshTick();
      case PlatformSection.ai:
        await widget.controller.refreshAiUsage();
      case PlatformSection.account:
      case PlatformSection.about:
        await widget.controller.refreshMeta();
        widget.controller.bumpRefreshTick();
    }
  }

  /// 弹窗二次确认并清除当前平台控制台会话。
  Future<void> _signOut() async {
    final confirmed = await showLuminousConfirmDialog(
      context: context,
      title: '退出平台控制台',
      message: '退出后将清除当前会话并返回登录页，可随时使用账号密码或 Google 重新登录。',
      confirmLabel: '确认退出',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (confirmed != true) {
      return;
    }
    // 清除会话后由根路由保持在平台登录页，不跳转至坐席登录页。
    await widget.controller.signOut();
  }

  Widget _section(BuildContext context) {
    switch (widget.controller.section) {
      case PlatformSection.history:
        return ManualQuotaPage(
            key: const ValueKey('history'),
            controller: widget.controller,
            history: true);
      case PlatformSection.auditAnalytics:
        return PlatformAuditAnalyticsPage(
            key: const ValueKey('audit-analytics'),
            controller: widget.controller);
      case PlatformSection.admins:
        return PlatformAdminsPage(
            key: const ValueKey('admins'), controller: widget.controller);
      case PlatformSection.account:
        return PlatformAccountPage(
            key: const ValueKey('account'),
            controller: widget.controller,
            onSignOut: _signOut);
      case PlatformSection.overview:
        return ManualQuotaPage(
            key: const ValueKey('overview'),
            controller: widget.controller,
            overview: true);
      case PlatformSection.tenants:
        return _TenantsSection(controller: widget.controller);
      case PlatformSection.revenue:
        return PlatformRevenuePage(
            key: const ValueKey('revenue'), controller: widget.controller);
      case PlatformSection.plans:
        return _PlatformPlansAndQuotasView(controller: widget.controller);
      case PlatformSection.ai:
        return _PlatformSettings(
            key: const ValueKey('ai'), controller: widget.controller, index: 1);
      case PlatformSection.about:
        return _PlatformSettings(
            key: const ValueKey('about'), controller: widget.controller);
    }
  }
}

/// The tenant list plus whichever detail is open.
class _TenantsSection extends StatelessWidget {
  const _TenantsSection({required this.controller, this.onPick});
  final ValueChanged<TenantSummary>? onPick;

  final PlatformController controller;

  @override
  Widget build(BuildContext context) {
    final detail = controller.detail;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final list = TenantTable(
      tenants: controller.tenants,
      total: controller.tenantTotal,
      page: controller.tenantPage,
      pageSize: controller.tenantPageSize,
      status: controller.tenantStatus,
      query: controller.tenantQuery,
      loading: controller.tenantsLoading,
      onQueryChanged: controller.searchTenants,
      onStatusChanged: (next) => unawaited(controller.setTenantStatus(next)),
      onPageChanged: (next) => unawaited(controller.setTenantPage(next)),
      onPageSizeChanged: (nextSize) =>
          unawaited(controller.setTenantPageSize(nextSize)),
      selectedId: detail?.id ?? '',
      onOpen: onPick ?? (tenant) => controller.openTenant(tenant.id),
      onRefresh: controller.refreshTenants,
      onCreateTenant: onPick == null && controller.isSuperAdmin && !controller.busy
          ? () => _create(context)
          : null,
      onAssignPlan:
          onPick != null || controller.busy ? null : (tenant) => _assignPlan(context, tenant.id),
    );

    if (onPick != null) return list;

    final listPane = Column(
      children: <Widget>[
        if (controller.assignmentPlan != null)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F3FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE6E4F6)),
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  '已选择${planLabel(controller.assignmentPlan!)}，请为目标企业点击「分配套餐」。',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF4338CA)),
                ),
              ),
              TextButton(
                onPressed: controller.clearPlanAssignment,
                child: const Text('取消'),
              ),
            ]),
          ),
        Expanded(child: list),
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
      final listWidth = MediaQuery.sizeOf(context).width >= 1280 ? 520.0 : 460.0;
      return Row(
        children: <Widget>[
          Container(
            width: listWidth,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(right: BorderSide(color: Color(0xFFE6E4F6))),
            ),
            child: listPane,
          ),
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

/// 企业列表未选中时的空状态提示卡片，采用 Luminous 磨砂层叠卡片风格。
class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(235),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE6E4F6)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06635BFF),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 68,
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: 2,
                    child: Container(
                      width: 52,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F3FF),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFD6DCFF)),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 2,
                    child: Container(
                      width: 60,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFFFFF), Color(0xFFF6F7FF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x16635BFF),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.apartment_rounded,
                        size: 20,
                        color: Color(0xFF701CEB),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '从左侧选择一家企业查看详情',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF131B2E),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '选中后可查看套餐额度、坐席配置与服务状态',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF64748B),
              ),
            ),
          ],
        ),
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
            padding: const EdgeInsets.only(bottom: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE6E4F6)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Color(0xFF641BCF),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '当前实例没有配置模型提供方，AI 自动回复处于关闭状态，'
                      '下面的计数全部为零。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 820 ? 4 : 2;
            const gap = 12.0;
            final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
            final items = [
              (
                '总调用',
                '${usage.interactions}',
                Icons.chat_bubble_outline,
                KeenChatIconPalettes.inbox,
              ),
              (
                'AI 回答',
                '${usage.answered}',
                Icons.auto_awesome_outlined,
                KeenChatIconPalettes.ai,
              ),
              (
                'AI 解决率',
                percentText(usage.deflectionRate),
                Icons.verified_rounded,
                KeenChatIconPalettes.groups,
              ),
              (
                '统计窗口',
                '${usage.days} 天',
                Icons.analytics_outlined,
                KeenChatIconPalettes.overview,
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: <Widget>[
                for (final item in items)
                  SizedBox(
                    width: cardW,
                    child: WorkspaceKpiCard(
                      label: item.$1,
                      value: item.$2,
                      icon: item.$3,
                      palette: item.$4,
                    ),
                  ),
              ],
            );
          },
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

/// 实例自身信息。只确认版本和 AI 是否启用，不展示厂商、模型名或服务器内部路径。
class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.controller});

  final PlatformController controller;

  String _friendlyStorage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('s3') || lower.contains('r2') || lower.contains('oss')) {
      return '云端对象存储';
    }
    if (lower.contains('local')) {
      return '服务器本地安全存储';
    }
    return raw.isEmpty ? '已就绪' : '平台托管存储';
  }

  @override
  Widget build(BuildContext context) {
    final meta = controller.meta;
    if (meta == null) {
      return Center(
        child: controller.busy
            ? const CircularProgressIndicator(strokeWidth: 2)
            : const WorkspaceEmptyState(
                title: '暂无实例配置信息',
                description: '请点击右上角刷新按钮重新同步当前平台状态。',
                icon: Icons.settings_outlined,
              ),
      );
    }
    final metrics = [
      (
        '服务版本',
        meta.version.replaceAll('-dev', ''),
        Icons.verified_outlined,
        KeenChatIconPalettes.overview,
      ),
      (
        '智能服务',
        meta.aiAvailable ? '已启用' : '未配置',
        Icons.auto_awesome_outlined,
        meta.aiAvailable
            ? KeenChatIconPalettes.groups
            : KeenChatIconPalettes.warning,
      ),
      (
        '文件存储',
        _friendlyStorage(meta.storage),
        Icons.cloud_done_outlined,
        KeenChatIconPalettes.inbox,
      ),
      (
        '单文件上限',
        meta.uploadMaxMB <= 0 ? '不限制' : '${meta.uploadMaxMB} MB',
        Icons.upload_file_outlined,
        KeenChatIconPalettes.analytics,
      ),
      (
        'Webhook 重试',
        '${meta.webhookAttempts} 次',
        Icons.sync_rounded,
        KeenChatIconPalettes.ai,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
      children: <Widget>[
        WorkspaceCard(
          title: ProductBrand.nameZh,
          subtitle: '当前实例运行参数与服务能力总览',
          icon: Icons.dns_outlined,
          palette: KeenChatIconPalettes.settings,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 920
                  ? 5
                  : constraints.maxWidth >= 560
                      ? 3
                      : 2;
              const gap = 12.0;
              final itemW = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final m in metrics)
                    SizedBox(
                      width: itemW,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F6FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE6E4F6)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                KeenChatColorBadge(
                                  icon: m.$3,
                                  palette: m.$4,
                                  size: 24,
                                  iconSize: 13,
                                  radius: 7,
                                  elevated: false,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    m.$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              m.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF131B2E),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        WorkspaceCard(
          title: '平台能力',
          subtitle: '当前实例已开放的核心业务模块',
          icon: Icons.layers_outlined,
          palette: KeenChatIconPalettes.ai,
          child: meta.platformFeatures.isEmpty
              ? const Text(
                  '暂无能力清单',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    for (final feature in meta.platformFeatures)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F5FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE6E4F6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 15,
                              color: Color(0xFF701CEB),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              feature,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        WorkspaceCard(
          title: '当前连接与会话策略',
          subtitle: '管理端安全访问与会话有效期说明',
          icon: Icons.shield_outlined,
          palette: KeenChatIconPalettes.enterprise,
          child: Wrap(
            spacing: 24,
            runSpacing: 14,
            children: <Widget>[
              _Metric(label: '服务端地址', value: controller.server),
              const _Metric(
                label: '会话有效期',
                value: '8 小时；退出登录或修改密码后立即失效',
              ),
            ],
          ),
        ),
      ],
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
    return WorkspaceCard(
      title: title,
      icon: Icons.analytics_outlined,
      palette: KeenChatIconPalettes.ai,
      child: child,
    );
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

class _PlatformTopBar extends StatelessWidget {
  const _PlatformTopBar({
    required this.controller,
    required this.noticeHub,
    required this.noticeBellKey,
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
  final GlobalKey<_PlatformNoticeBellState> noticeBellKey;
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
      PlatformSection.revenue: AppLocale.tr('查看全平台实收趋势、套餐占比、试用转化率与全量订单', 'Track platform revenue, plan mix, trial conversion, and orders'),
      PlatformSection.plans: AppLocale.tr('查看企业套餐、可用额度与服务期限', 'Manage tenant plans, quotas, and expirations'),
      PlatformSection.admins: AppLocale.tr('管理平台管理员账号、审批新注册申请与重置密码', 'Manage platform admins, approvals, and passwords'),
      PlatformSection.history: AppLocale.tr('追溯平台操作、额度变更与调整原因', 'Audit platform operations and quota changes'),
      PlatformSection.auditAnalytics: AppLocale.tr('分析跨租户安全风控拦截、登录认证与异常日志', 'Analyze security blocks, logins, and anomalies'),
      PlatformSection.about: AppLocale.tr('管理服务配置、智能服务、账号安全与系统公告', 'Configure service settings, AI, security, and announcements'),
      PlatformSection.account: AppLocale.tr('查看个人档案、独立密码与本人操作日志', 'Manage personal profile, password, and activity logs'),
    };
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final inProfile = section == PlatformSection.account;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 680;
    // 平台管理端 52px 方案 A 极简无框收紧通栏，与左侧品牌区底边严格齐线。
    return Container(
      height: 52,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 18),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white.withAlpha(245),
        border: Border(
          bottom: BorderSide(
            color: dark
                ? scheme.outlineVariant.withAlpha(120)
                : const Color(0xFFE5E9F5),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Text(
                      '· ${descriptions[section] ?? ProductBrand.platformTitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KsRefreshIconButton(
                tooltip: AppLocale.tr('刷新', 'Refresh'),
                loading: busy,
                size: 32,
                iconSize: 17,
                borderless: true,
                onPressed: busy ? null : onRefresh,
              ),
              const SizedBox(width: 2),
              _PlatformNoticeBell(
                key: noticeBellKey,
                controller: controller,
                noticeHub: noticeHub,
              ),
              Container(
                width: 1,
                height: 18,
                margin: EdgeInsets.symmetric(horizontal: compact ? 4 : 10),
                color: dark
                    ? scheme.outlineVariant.withAlpha(120)
                    : const Color(0xFFE2E7F5),
              ),
              if (operatorName.isNotEmpty || operatorAvatarUrl.isNotEmpty) ...[
                Tooltip(
                  message: AppLocale.tr('打开个人中心', 'Open Personal Center'),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () =>
                          controller.selectSection(PlatformSection.account),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: inProfile
                              ? const Color(0xFFF2EFFF)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (operatorAvatarUrl.isNotEmpty)
                              ClipOval(
                                child: Image.network(
                                  operatorAvatarUrl,
                                  width: 24,
                                  height: 24,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                ),
                              )
                            else
                              Container(
                                width: 24,
                                height: 24,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xFF701CEB),
                                      Color(0xFF7928CA),
                                    ],
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  operatorName.isNotEmpty
                                      ? operatorName
                                          .substring(0, 1)
                                          .toUpperCase()
                                      : 'A',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            if (operatorName.isNotEmpty) ...[
                              const SizedBox(width: 7),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                    maxWidth: compact ? 103 : 148),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(operatorName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                        controller.isSuperAdmin
                                            ? AppLocale.tr('平台超管 · 全部企业',
                                                'Super admin · All workspaces')
                                            : AppLocale.tr('平台管理员 · 平台全局',
                                                'Platform administrator'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 10.5,
                                            color: scheme.primary)),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
    _selected = widget.index.clamp(0, 3);
  }

  @override
  void didUpdateWidget(covariant _PlatformSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _selected = widget.index.clamp(0, 3);
    }
  }

  @override
  Widget build(BuildContext context) {
    const specs = [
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
    ];
    void select(int index) => setState(() => _selected = index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (MobileWorkspaceTabs.forPhone(context))
          MobileWorkspaceTabs(
            specs: specs,
            selectedIndex: _selected,
            onSelected: select,
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: LuminousSegmentedTabs(
                  specs: specs,
                  selectedIndex: _selected,
                  onSelected: select,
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
  final _linkTextCtrl = TextEditingController(text: '立即免费试用');
  List<Map<String, dynamic>> _items = const [];
  int _page = 1;
  int _pageSize = 10;
  int _lastRefreshTick = 0;
  bool _loading = false;
  bool _saving = false;
  final Set<String> _deletingIds = <String>{};
  final Set<String> _togglingIds = <String>{};

  @override
  void initState() {
    super.initState();
    _lastRefreshTick = widget.controller.refreshTick;
    widget.controller.addListener(_onControllerChanged);
    _load();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _linkUrlCtrl.dispose();
    _linkTextCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (widget.controller.refreshTick != _lastRefreshTick) {
      _lastRefreshTick = widget.controller.refreshTick;
      _load();
    }
  }

  /// 加载公告列表；[silent] 为 true 时仅原地更新数据，不将整块列表切回加载态导致闪烁。
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() => _loading = true);
    }
    try {
      final list = await widget.controller.api.listAnnouncements();
      if (mounted) setState(() => _items = list);
    } catch (_) {
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  /// 带确认弹窗与行内加载态地删除公告，成功后原地移除条目避免整卡闪烁。
  Future<void> _deleteAnnouncement(Map<String, dynamic> item) async {
    final id = '${item['id'] ?? ''}';
    if (id.isEmpty || _deletingIds.contains(id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除公告'),
        content: Text('确定删除公告「${item['title'] ?? ''}」吗？删除后将立即从官网下线。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
            ),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deletingIds.add(id));
    try {
      await widget.controller.api.deleteAnnouncement(id);
      if (!mounted) return;
      setState(() {
        _items = _items.where((row) => '${row['id'] ?? ''}' != id).toList();
      });
    } finally {
      if (mounted) setState(() => _deletingIds.remove(id));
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
      await _load(silent: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
      children: [
        WorkspaceCard(
          title: '发布官网公告与活动横幅',
          subtitle: '发布后将在官网顶部与产品活动位同步展示',
          icon: Icons.campaign_outlined,
          palette: KeenChatIconPalettes.ai,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: '公告角标标题 *',
                  hintText: '如：产品版本升级公告',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _contentCtrl,
                decoration: const InputDecoration(
                  labelText: '公告正文 *',
                  hintText: '输入展示给官网访客的内容...',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _linkUrlCtrl,
                      decoration: const InputDecoration(labelText: '跳转链接（选填）'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _linkTextCtrl,
                      decoration: const InputDecoration(labelText: '按钮文案（选填）'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: LuminousGradientButton(
                  label: _saving ? '发布中…' : '保存并发布',
                  icon: Icons.send_rounded,
                  loading: _saving,
                  compact: true,
                  onPressed: _saving ? null : _publish,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          )
        else ...[
          if (_items.isEmpty)
            const WorkspaceCard(
              child: WorkspaceEmptyState(
                title: '暂无系统公告',
                description: '在上方填写标题和正文后即可向官网访客发布活动横幅。',
                icon: Icons.campaign_outlined,
                compact: true,
              ),
            )
          else ...() {
            final currentPage =
                KsTablePagination.clampPage(_page, _items.length, _pageSize);
            final paged =
                KsTablePagination.slice(_items, currentPage, _pageSize);
            return <Widget>[
              WorkspaceCard(
                title: '已发布公告列表',
                subtitle: '共 ${_items.length} 条，支持实时启停与删除',
                icon: Icons.article_outlined,
                palette: KeenChatIconPalettes.overview,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < paged.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: Color(0xFFEEF1FA)),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '${paged[i]['title'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF131B2E),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      WorkspaceTag(
                                        text: paged[i]['enabled'] == true
                                            ? '展示中'
                                            : '已停用',
                                        tone: paged[i]['enabled'] == true
                                            ? const Color(0xFF059669)
                                            : const Color(0xFF64748B),
                                        dense: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${paged[i]['content'] ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '更新于 ${beijingTimeFromRaw(paged[i]['updatedAt'])}（北京时间）',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF68758C),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            LuminousLoadingSwitch(
                              value: paged[i]['enabled'] == true,
                              loading:
                                  _togglingIds.contains('${paged[i]['id'] ?? ''}'),
                              onChanged: (v) async {
                                final id = '${paged[i]['id'] ?? ''}';
                                if (id.isEmpty || _togglingIds.contains(id)) {
                                  return;
                                }
                                setState(() => _togglingIds.add(id));
                                try {
                                  await widget.controller.api
                                      .toggleAnnouncement(id, v);
                                  await _load(silent: true);
                                } finally {
                                  if (mounted) {
                                    setState(() => _togglingIds.remove(id));
                                  }
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            if (_deletingIds.contains('${paged[i]['id'] ?? ''}'))
                              const SizedBox(
                                width: 36,
                                height: 36,
                                child: Center(
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFFE11D48),
                                    ),
                                  ),
                                ),
                              )
                            else
                              IconButton(
                                tooltip: '删除公告',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 19,
                                  color: Color(0xFFE11D48),
                                ),
                                onPressed: () => _deleteAnnouncement(paged[i]),
                              ),
                          ],
                        ),
                      ),
                    ],
                    KsTablePagination(
                      total: _items.length,
                      page: currentPage,
                      pageSize: _pageSize,
                      onPageChanged: (next) => setState(() => _page = next),
                      onPageSizeChanged: (nextSize) => setState(() {
                        _pageSize = nextSize;
                        _page = 1;
                      }),
                    ),
                  ],
                ),
              ),
            ];
          }(),
        ],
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

/// 将后端审计英文动作码转换为纯中文业务标题，禁止在界面直接暴露原始动作码。
String _humanizePlatformAction(String rawAction) {
  final a = rawAction.trim().toLowerCase();
  return switch (a) {
    'checkout.created' => '新建订阅收银订单',
    'checkout.paid' => '订阅订单已支付到账',
    'agent.sso_signup' => '一键授权注册新租户',
    'tenant.self_signup' => '邮箱自助注册新租户',
    'tenant.create' => '超管后台新建企业租户',
    'tenant.update' => '企业资料或配置变更',
    'tenant.owner_reset' => '重置企业管理员密码',
    'tenant.telegram.update' => '更新企业 Telegram 客服配置',
    'quota.adjust' || 'quota.set' => '调整企业服务套餐与额度',
    'quota.add' => '一次性追加企业服务额度',
    'webhook.failed' => 'Webhook 回调投递失败',
    'signup.rate_limited' => '高频注册限流拦截',
    'signup.invalid_email' => '无效或测试邮箱注册拦截',
    'turnstile.blocked' => '人机校验拦截异常请求',
    'platform.sso_login' => '平台超管登录控制台',
    'platform.sso_forbidden' => '非白名单账号访问超管台被拒',
    'agent.sso_login' || 'agent.login' => '坐席登录工作台',
    'agent.login_failed' => '坐席登录校验失败',
    _ => a.contains('checkout') || a.contains('order') || a.contains('renew')
        ? '订阅订单状态更新'
        : a.contains('signup') || a.contains('tenant')
            ? '企业租户状态变更'
            : a.contains('quota')
                ? '企业服务额度变更'
                : a.contains('webhook')
                    ? 'Webhook 投递动态'
                    : a.contains('login') || a.contains('sso')
                        ? '账号登录认证动态'
                        : a.contains('rate_limited') ||
                                a.contains('blocked') ||
                                a.contains('forbidden')
                            ? '安全风控拦截告警'
                            : a.contains('failed') || a.contains('error')
                                ? '系统异常告警'
                                : '平台运营操作记录',
  };
}

/// 平台超管通知中心单条消息与审计日志记录。
class _PlatformNoticeItem {
  _PlatformNoticeItem({
    required this.id,
    required this.category,
    required this.soundLevel,
    required this.rawAction,
    required this.title,
    required this.summary,
    required this.tenantId,
    required this.tenantLabel,
    required this.actorLabel,
    required this.sourceIp,
    required this.createdAtText,
    this.read = false,
  });

  final String id;
  final _PlatformNoticeCategory category;
  final String soundLevel;
  final String rawAction;
  final String title;
  final String summary;
  final String tenantId;
  final String tenantLabel;
  final String actorLabel;
  final String sourceIp;
  final String createdAtText;
  bool read;
}

/// 平台超管顶栏通知中心铃铛与消息日志分级弹窗宿主。
///
/// 每 15 秒静默轮询 `/api/v1/platform/audit-analytics?days=1`，首轮仅建立基线不触发声音与浮窗，
/// 后续增量事件按订阅订单、新租户、风控错误分级推入 [NoticeHubController] 并播放对应 Web Audio 提示音。
/// 已读集合与声音开关通过 [SharedPreferences] 持久化，刷新网页后保留未读计数与静音状态。
class _PlatformNoticeBell extends StatefulWidget {
  const _PlatformNoticeBell({
    super.key,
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
  static const int _maxPersistedReadIds = 400;
  static const String _prefReadIdsKey = 'keenchat.platform_notice.read_ids';
  static const String _prefSoundKey = 'keenchat.platform_notice.sound_enabled';
  static const String _prefInitKey = 'keenchat.platform_notice.initialized';

  Timer? _timer;
  bool _polling = false;
  bool _bootstrapped = false;
  bool _prefsLoaded = false;
  bool _wasInitializedBefore = false;
  bool _soundEnabled = true;
  final Set<String> _seenIds = <String>{};
  final Set<String> _readIds = <String>{};
  final List<_PlatformNoticeItem> _items = <_PlatformNoticeItem>[];

  int get _unreadCount => _items.where((e) => !e.read).length;

  @override
  void initState() {
    super.initState();
    _initAndStartPolling();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initAndStartPolling() async {
    await _loadPrefs();
    if (!mounted) return;
    await _poll();
    if (!mounted) return;
    _timer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  Future<void> _loadPrefs() async {
    if (_prefsLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _soundEnabled = prefs.getBool(_prefSoundKey) ?? true;
      _wasInitializedBefore = prefs.getBool(_prefInitKey) ?? false;
      final savedIds = prefs.getStringList(_prefReadIdsKey) ?? const <String>[];
      _readIds.addAll(savedIds);
    } catch (_) {
      // 无本地存储环境（如部分单测）时静默降级为内存态。
    }
    _prefsLoaded = true;
  }

  Future<void> _persistReadIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _readIds.toList();
      final trimmed = list.length > _maxPersistedReadIds
          ? list.sublist(list.length - _maxPersistedReadIds)
          : list;
      await prefs.setStringList(_prefReadIdsKey, trimmed);
      await prefs.setBool(_prefInitKey, true);
    } catch (_) {}
  }

  Future<void> _persistSoundEnabled(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefSoundKey, value);
    } catch (_) {}
  }

  /// 供右下角悬浮通知卡片点击回调调用：根据通知 ID 打开对应详情弹窗。
  Future<void> openByNoticeId(String noticeId) async {
    if (!mounted) return;
    final cleanId = noticeId.startsWith('plat-')
        ? noticeId.substring('plat-'.length)
        : noticeId;
    final idx = _items.indexWhere((e) => e.id == cleanId);
    if (idx >= 0) {
      await _openDetailDialog(_items[idx]);
      return;
    }
    await _openDialog();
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

  String _formatCreatedAt(dynamic value) =>
      beijingTimeFromRaw(value, fallback: '');

  _PlatformNoticeItem _toNoticeItem(
    Map<String, dynamic> raw, {
    required bool read,
  }) {
    final cat = _classifyItem(raw);
    final level = _resolveSoundLevel(cat, raw);
    final action = '${raw['action'] ?? ''}'.trim();
    final cnAction = _humanizePlatformAction(action);
    final summary = '${raw['summary'] ?? ''}'.trim();
    final tenantId = '${raw['tenantId'] ?? ''}'.trim();
    final tenantName = '${raw['tenantName'] ?? ''}'.trim();
    final actorLabel = '${raw['actorLabel'] ?? ''}'.trim();
    final ip = '${raw['ip'] ?? ''}'.trim();
    final title = switch (cat) {
      _PlatformNoticeCategory.order => '订阅订单 · $cnAction',
      _PlatformNoticeCategory.tenant =>
        tenantName.isNotEmpty ? '$cnAction · $tenantName' : cnAction,
      _PlatformNoticeCategory.risk =>
        level == 'ERROR' ? '异常告警 · $cnAction' : '风控预警 · $cnAction',
      _PlatformNoticeCategory.info => cnAction,
    };
    return _PlatformNoticeItem(
      id: '${raw['id'] ?? ''}',
      category: cat,
      soundLevel: level,
      rawAction: action,
      title: title,
      summary: summary.isNotEmpty
          ? summary
          : (actorLabel.isNotEmpty ? actorLabel : '平台审计记录'),
      tenantId: tenantId,
      tenantLabel: tenantName.isNotEmpty ? tenantName : '平台全局',
      actorLabel: actorLabel.isNotEmpty ? actorLabel : '系统自动触发',
      sourceIp: ip,
      createdAtText: _formatCreatedAt(raw['createdAt']),
      read: read,
    );
  }

  /// 根据通知类别确定「直达对应页面」的跳转目标栏目与按钮文案。
  (PlatformSection, String) _resolveTargetSection(_PlatformNoticeItem item) {
    final raw = item.rawAction.toLowerCase();
    if (item.category == _PlatformNoticeCategory.order) {
      return (PlatformSection.revenue, '前往营收与订单');
    }
    if (item.category == _PlatformNoticeCategory.tenant) {
      return (PlatformSection.tenants, '前往企业与账号');
    }
    if (raw.contains('quota')) {
      return (PlatformSection.history, '前往操作记录');
    }
    return (PlatformSection.auditAnalytics, '前往日志分析');
  }

  /// 展示单条平台通知的完整详情弹窗，支持直达对应业务页面。
  Future<void> _openDetailDialog(_PlatformNoticeItem item) async {
    if (!item.read) {
      setState(() {
        item.read = true;
        _readIds.add(item.id);
      });
      unawaited(_persistReadIds());
    }
    if (!mounted) return;
    final (targetSection, actionLabel) = _resolveTargetSection(item);
    final categoryLabel = switch (item.category) {
      _PlatformNoticeCategory.order => '订阅订单',
      _PlatformNoticeCategory.tenant => '新租户入驻',
      _PlatformNoticeCategory.risk =>
        item.soundLevel == 'ERROR' ? '系统异常告警' : '风控预警',
      _PlatformNoticeCategory.info => '平台操作动态',
    };
    await showDialog<void>(
      context: context,
      builder: (ctx) => LuminousDialog(
        title: item.title,
        subtitle: '$categoryLabel · ${item.createdAtText}（北京时间）',
        asset3d: KeenChat3dAsset.bellNotify,
        width: 520,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _detailRow('所属企业', item.tenantLabel),
            _detailRow('操作人', item.actorLabel),
            _detailRow('来源 IP', item.sourceIp.isEmpty ? '—' : item.sourceIp),
            _detailRow('发生时间', '${item.createdAtText}（北京时间）'),
            const SizedBox(height: 12),
            const Text(
              '事件详情',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: SelectableText(
                item.summary,
                style: const TextStyle(fontSize: 13, height: 1.55),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.controller.selectSection(targetSection);
              if (targetSection == PlatformSection.tenants &&
                  item.tenantId.isNotEmpty) {
                unawaited(widget.controller.openTenant(item.tenantId));
              }
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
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
        final markInitialAsRead = !_wasInitializedBefore;
        for (final m in maps.take(_maxEntries)) {
          final id = '${m['id']}';
          _seenIds.add(id);
          if (markInitialAsRead) {
            _readIds.add(id);
          }
          _items.add(_toNoticeItem(m, read: _readIds.contains(id)));
        }
        _bootstrapped = true;
        if (markInitialAsRead) {
          _wasInitializedBefore = true;
          unawaited(_persistReadIds());
        }
        if (mounted) setState(() {});
        return;
      }

      final fresh = <_PlatformNoticeItem>[];
      for (final m in maps) {
        final id = '${m['id']}';
        if (_seenIds.add(id)) {
          fresh.add(_toNoticeItem(m, read: _readIds.contains(id)));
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
        openId: top.id,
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
          _PlatformNoticeCategory.order => const Color(0xFF701CEB),
          _PlatformNoticeCategory.tenant => const Color(0xFF059669),
          _PlatformNoticeCategory.risk => top.soundLevel == 'ERROR'
              ? const Color(0xFFE11D48)
              : const Color(0xFFD97706),
          _PlatformNoticeCategory.info => const Color(0xFF641BCF),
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
                                      ? const Color(0xFF701CEB)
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
                              unawaited(_persistSoundEnabled(v));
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
                                        _readIds.add(item.id);
                                      }
                                    });
                                    unawaited(_persistReadIds());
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
                                    const Color(0xFF701CEB),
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
                                          '异常告警',
                                        )
                                      : (
                                          const Color(0xFFD97706),
                                          const Color(0xFFFFFBEB),
                                          '风险预警',
                                        ),
                                _PlatformNoticeCategory.info => (
                                    const Color(0xFF475569),
                                    const Color(0xFFF1F5F9),
                                    '常规动态',
                                  ),
                              };
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  if (!item.read) {
                                    setState(() {
                                      item.read = true;
                                      _readIds.add(item.id);
                                    });
                                    unawaited(_persistReadIds());
                                    refresh(() {});
                                  }
                                  Navigator.of(ctx).pop();
                                  await _openDetailDialog(item);
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: item.read
                                        ? Colors.white
                                        : const Color(0xFFF6F6FF),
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
                                              color: Color(0xFF68758C),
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
    return Tooltip(
      message: AppLocale.tr(
        '超管通知中心 · $_unreadCount 条未读',
        'Platform Notices · $_unreadCount unread',
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('platform-notifications-open'),
          borderRadius: BorderRadius.circular(9),
          hoverColor: dark ? const Color(0xFF232046) : const Color(0xFFF2F3FF),
          focusColor: Colors.transparent,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          onTap: _openDialog,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.notifications_none_rounded,
                  size: 19,
                  color: dark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                ),
                if (hasUnread)
                  Positioned(
                    top: 2,
                    right: 1,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 15),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE11D48),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: dark ? const Color(0xFF1A202E) : Colors.white,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _unreadCount > 99 ? '99+' : '$_unreadCount',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.05,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 平台超管「套餐与额度」分段切换视图，用统一胶囊标签承载额度管理与套餐年费配置。
class _PlatformPlansAndQuotasView extends StatefulWidget {
  /// 构造套餐与额度组合视图。
  const _PlatformPlansAndQuotasView({required this.controller});

  /// 平台控制器实例。
  final PlatformController controller;

  @override
  State<_PlatformPlansAndQuotasView> createState() =>
      _PlatformPlansAndQuotasViewState();
}

class _PlatformPlansAndQuotasViewState
    extends State<_PlatformPlansAndQuotasView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (MobileWorkspaceTabs.forPhone(context))
          MobileWorkspaceTabs(
            specs: const [
              LuminousSegmentedTabSpec(
                label: '额度与到期管理',
                icon: Icons.schedule_rounded,
                palette: KeenChatIconPalettes.overview,
              ),
              LuminousSegmentedTabSpec(
                label: '套餐详情与年费',
                icon: Icons.workspace_premium_rounded,
                palette: KeenChatIconPalettes.knowledge,
              ),
            ],
            selectedIndex: _tab,
            onSelected: (index) => setState(() => _tab = index),
          )
        else
          WorkspaceTabs(
            labels: const ['额度与到期管理', '套餐详情与年费'],
            selectedIndex: _tab,
            onSelected: (index) => setState(() => _tab = index),
          ),
        Expanded(
          child: _tab == 0
              ? ManualQuotaPage(
                  key: const ValueKey('quotas'),
                  controller: widget.controller,
                )
              : PlatformPlansPage(
                  key: const ValueKey('plans-detail'),
                  controller: widget.controller,
                ),
        ),
      ],
    );
  }
}
