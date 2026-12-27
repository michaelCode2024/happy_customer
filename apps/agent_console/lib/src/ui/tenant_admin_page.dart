import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/message_alert_web.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/support_assets_page.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/console_form_dialog.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/platform_support.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:url_launcher/url_launcher.dart';

/// 企业管理员的自助管理空间；所有数据仍由服务端按当前企业鉴权。
class TenantAdminPage extends StatefulWidget {
  const TenantAdminPage({
    super.key,
    required this.api,
    this.tenantSlug = '',
    this.supportVisitorName = '',
    this.initialTab = 0,
    this.onMemberSaved,
  });
  final TongYuApi api;
  final String tenantSlug;
  final String supportVisitorName;

  /// 默认打开的页签索引（0=套餐与续费）。
  final int initialTab;
  final Future<void> Function()? onMemberSaved;
  @override
  State<TenantAdminPage> createState() => _TenantAdminPageState();
}

class _TenantAdminPageState extends State<TenantAdminPage> {
  bool _loading = true;
  String? _error;
  String _memberQuery = '';
  int _memberPage = 1;
  int _memberPageSize = 10;
  int _inboxesPage = 1;
  int _inboxesPageSize = 10;
  int _ordersPage = 1;
  int _ordersPageSize = 10;
  int _auditPage = 1;
  int _auditPageSize = 10;
  List<Map<String, dynamic>> _members = [], _inboxes = [], _audit = [];
  Map<String, dynamic> _subscription = {};
  bool _canAI = false;
  int _autoCloseMinutes = 30;
  bool _savingAutoClose = false;

  /// 套餐对比区当前选中的计费周期月数（1=按月开通，12=按年开通 85 折）。
  int _billingMonths = 1;

  /// 正在发起 PayKit 收银台下单的套餐标识；为空表示当前无进行中的下单请求。
  String? _creatingCheckoutPlan;

  /// 最近一次创建的 PayKit 收银台订单信息，用于在页面内联展示支付链接与自动监听状态。
  Map<String, dynamic>? _latestCheckout;

  /// PayKit 收银台订单自动轮询定时器，每 3 秒静默检查到账状态。
  Timer? _checkoutPollTimer;

  /// 当前激活的企业管理页签索引（0=套餐与续费, 1=团队成员, 2=客服入口, 3=操作记录, 4=团队素材）。
  late int _activeTab;

  /// 同步触发嵌入式团队素材子页刷新的递增计数器。
  int _assetsRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 4);
    _load();
  }

  @override
  void dispose() {
    _stopCheckoutPolling();
    super.dispose();
  }

  /// 停止 PayKit 收银台订单自动到账轮询定时器。
  void _stopCheckoutPolling() {
    _checkoutPollTimer?.cancel();
    _checkoutPollTimer = null;
  }

  /// 启动 PayKit 收银台订单每 3 秒自动到账监听，确认支付后自动刷新企业套餐并关闭待付卡片。
  void _startCheckoutPolling(String mchOrderNo) {
    _stopCheckoutPolling();
    final cleanNo = mchOrderNo.trim();
    if (cleanNo.isEmpty) return;
    _checkoutPollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!mounted) {
        _stopCheckoutPolling();
        return;
      }
      try {
        final res = await widget.api.adminGet(
          'checkout/status?mchOrderNo=${Uri.encodeQueryComponent(cleanNo)}',
        );
        final status = asString(res['status']).toUpperCase();
        if (status == 'PAID') {
          _stopCheckoutPolling();
          if (!mounted) return;
          setState(() => _latestCheckout = null);
          _notice(AppLocale.tr(
            '链上付款已确认，套餐权益已自动开通',
            'On-chain payment confirmed. Plan activated.',
          ));
          await _load();
        } else if (status == 'EXPIRED' || status == 'FAILED') {
          _stopCheckoutPolling();
        }
      } catch (_) {
        // 忽略单次轮询网络波动
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _assetsRefreshTick++;
    });
    try {
      final results = await Future.wait([
        widget.api.adminGet('agents'),
        widget.api.adminGet('inboxes'),
        widget.api.adminGet('subscription'),
        widget.api.adminGet('audit'),
        widget.api.entitlements(),
        widget.api.adminGet('tenant'),
      ]);
      if (!mounted) return;
      final features = Map<String, dynamic>.from(
          (results[4]['features'] as Map?) ?? const {});
      setState(() {
        _members = asMapList(results[0]['items']);
        _inboxes = asMapList(results[1]['items']);
        _subscription = results[2];
        _audit = asMapList(results[3]['items']);
        _canAI = features['ai'] == true;
        _autoCloseMinutes = asInt(results[5]['conversationAutoCloseMinutes']);
        if (_autoCloseMinutes != 0 &&
            (_autoCloseMinutes < 15 || _autoCloseMinutes > 240)) {
          _autoCloseMinutes = 30;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _notice(String text) => showDeskNotice(context, text);

  Future<void> _saveAutoClose(int minutes) async {
    setState(() => _savingAutoClose = true);
    try {
      await widget.api.adminWrite('PATCH', 'tenant', {
        'conversationAutoCloseMinutes': minutes,
      });
      if (!mounted) return;
      setState(() => _autoCloseMinutes = minutes);
      _notice(minutes == 0 ? '已关闭自动结束' : '自动结束时长已保存');
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } finally {
      if (mounted) setState(() => _savingAutoClose = false);
    }
  }

  Future<void> _member([Map<String, dynamic>? member]) async {
    String? initialPassword;
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _MemberDialog(
            member: member,
            inboxes: _inboxes,
            onSubmit: (data) async {
              if (member == null) {
                // 主管自助建号：席位由服务端校验；初始密码仅本次响应返回。
                final created = await widget.api.adminWrite(
                    'POST',
                    'agents',
                    _fields(data, [
                      'displayName',
                      'email',
                      'role',
                      'maxConcurrent',
                      'inboxIds'
                    ]));
                initialPassword = asString(created['initialPassword']);
                return;
              }
              await widget.api.adminWrite(
                  'PATCH',
                  'agents/${member['id']}',
                  _fields(data, [
                    'displayName',
                    'role',
                    'maxConcurrent',
                    'status',
                    'inboxIds'
                  ]));
            }));
    if (saved == true && mounted) {
      await _load();
      await widget.onMemberSaved?.call();
      if ((initialPassword ?? '').isNotEmpty && mounted) {
        await showDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
                  title: const Text('成员已创建'),
                  content: SelectableText(
                      '登录用户名与初始密码仅显示一次，请立即交予对应成员，并请其于首次登录后尽快修改密码。\n\n'
                      '初始密码：$initialPassword'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('已记下'))
                  ],
                ));
      }
    }
  }

  Future<void> _inbox([Map<String, dynamic>? inbox]) async {
    try {
      final detail = inbox == null
          ? null
          : await widget.api.adminGet('inboxes/${inbox['id']}');
      if (!mounted) return;
      final saved = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _InboxDialog(
                inbox: detail,
                members: _members,
                // 与 /entitlements 的 ai 能力对齐，避免只看套餐名与服务端脱节。
                canAI: _canAI,
                onSubmit: (data) async {
                  if (inbox == null) {
                    await widget.api.adminWrite(
                        'POST',
                        'inboxes',
                        _fields(data, [
                          'name',
                          'welcomeMessage',
                          'offlineMessage',
                          'allowedDomains',
                          'autoAssign',
                          'autoAccept',
                          'logoUrl',
                          'avatarUrl',
                          'fontFamily',
                          'bubbleRadius',
                          'customCss'
                        ]));
                  } else {
                    final id = asString(inbox['id']);
                    final payload = _fields(data, [
                      'name',
                      'welcomeMessage',
                      'offlineMessage',
                      'allowedDomains',
                      'autoAssign',
                      'autoAccept',
                      'status',
                      'logoUrl',
                      'avatarUrl',
                      'fontFamily',
                      'bubbleRadius',
                      'customCss'
                    ]);
                    if (_canAI) {
                      payload['aiEnabled'] = data['aiEnabled'];
                      payload['confidenceThreshold'] =
                          data['confidenceThreshold'];
                    }
                    payload['routing'] = {
                      'strategy': data['strategy'],
                      'fixedAgentId': data['fixedAgentId'],
                      'maxConcurrent': data['maxConcurrent'],
                      'acceptanceTimeoutSeconds':
                          data['acceptanceTimeoutSeconds']
                    };
                    await widget.api
                        .adminWrite('PATCH', 'inboxes/$id', payload);
                  }
                },
              ));
      if (saved != true || !mounted) return;
      await _load();
      if (mounted) _notice('已保存。请在团队成员中确认该入口的接待成员。');
    } on ApiException catch (e) {
      if (mounted) _notice('配置未全部保存：${e.message}，请重新打开检查');
    }
  }

  /// 构造企业管理页的磨砂顶栏控制条（珊瑚玫红微立体盾牌图标 + 带 Loading 的唯一刷新按钮）。
  Widget _buildEnterpriseHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(235),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E7FF)),
        boxShadow: const [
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
        spacing: 16,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const KeenChatColorBadge(
                icon: Icons.apartment_outlined,
                glyph: KeenChatGlyph.enterprise,
                palette: KeenChatIconPalettes.enterprise,
                size: 40,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocale.tr('企业管理', 'Organization'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    AppLocale.tr(
                      '统一管理商业套餐、团队成员权限、客服入口、共用素材与操作记录',
                      'Manage plans, team seats, inboxes, assets, and audit logs',
                    ),
                    style: const TextStyle(
                        fontSize: 11.5, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KsRefreshIconButton(
                tooltip: AppLocale.tr('刷新', 'Refresh'),
                loading: _loading,
                onPressed: _loading ? null : _load,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 构造企业管理 5 项彩色微立体图标胶囊分段切换器。
  Widget _buildEnterpriseTabs() {
    final specs = <({
      String label,
      IconData icon,
      KeenChatGlyph glyph,
      KeenChatIconPalette palette,
      String? badge,
      bool pro,
    })>[
      (
        label: AppLocale.tr('套餐与续费', 'Plans & Billing'),
        icon: Icons.workspace_premium_outlined,
        glyph: KeenChatGlyph.crownPro,
        palette: KeenChatIconPalettes.enterprise,
        badge: null,
        pro: false,
      ),
      (
        label: AppLocale.tr('团队成员', 'Team'),
        icon: Icons.people_outline_rounded,
        glyph: KeenChatGlyph.profile,
        palette: KeenChatIconPalettes.inbox,
        badge: _members.isEmpty ? null : '${_members.length}',
        pro: false,
      ),
      (
        label: AppLocale.tr('客服入口', 'Inboxes'),
        icon: Icons.inbox_outlined,
        glyph: KeenChatGlyph.channels,
        palette: KeenChatIconPalettes.channels,
        badge: _inboxes.isEmpty ? null : '${_inboxes.length}',
        pro: false,
      ),
      (
        label: AppLocale.tr('操作记录', 'Audit Log'),
        icon: Icons.history_rounded,
        glyph: KeenChatGlyph.stats,
        palette: KeenChatIconPalettes.analytics,
        badge: null,
        pro: false,
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F2FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E8FF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < specs.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                splashFactory: NoSplash.splashFactory,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                onTap: () => setState(() => _activeTab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: _activeTab == i
                        ? Colors.white
                        : const Color(0x00FFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: _activeTab == i
                            ? const Color(0x22635BFF)
                            : const Color(0x00635BFF),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KeenChatColorBadge(
                        icon: specs[i].icon,
                        glyph: specs[i].glyph,
                        palette: specs[i].palette,
                        size: 22,
                        radius: 6,
                        elevated: false,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        specs[i].label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: _activeTab == i
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: _activeTab == i
                              ? const Color(0xFF4F46E5)
                              : const Color(0xFF64748B),
                        ),
                      ),
                      if (specs[i].pro) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF635BFF), Color(0xFF7C3AED)],
                            ),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'PRO',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ] else if (specs[i].badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            specs[i].badge!,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, _, __) => Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).scaffoldBackgroundColor
            : const Color(0xFFFAF8FF),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildEnterpriseHeader(),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: _buildEnterpriseTabs(),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: ErrorBanner(
                                message: _error!, onDismiss: _load),
                          )
                        : IndexedStack(
                            index: _activeTab > 3 ? 0 : _activeTab,
                            children: [
                              _usage(),
                              _memberList(),
                              _inboxList(),
                              _auditList(),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(String title, String description, String action,
          VoidCallback callback) =>
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 20,
              runSpacing: 10,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontSize: 15)),
                  const SizedBox(height: 3),
                  Text(description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant))
                ]),
                LuminousGradientButton(
                  label: action,
                  icon: Icons.add_rounded,
                  onPressed: callback,
                ),
              ]));
  Widget _memberList() => LayoutBuilder(builder: (context, constraints) {
        final theme = Theme.of(context);
        final members = _members
            .where((m) => '${m['displayName']} ${m['email']}'
                .toLowerCase()
                .contains(_memberQuery.toLowerCase()))
            .toList();
        final online = _members
            .where((m) => m['status'] == 'ACTIVE' && m['presence'] == 'ONLINE')
            .length;
        final supervisors =
            _members.where((m) => m['role'] == 'SUPERVISOR').length;
        final seatLimit = asInt(_subscription['seatLimit']);
        final usedSeats = asInt(_subscription['usedSeats']);
        final seatsLeft =
            seatLimit > 0 ? (seatLimit - usedSeats).clamp(0, seatLimit) : 0;
        final isTrial = asString(_subscription['plan']).toUpperCase() == 'TRIAL';
        final atSeatCap = isTrial && seatLimit > 0 && usedSeats >= seatLimit;
        return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              _heading(
                  '团队成员',
                  seatLimit > 0
                      ? '集中查看团队账号、接待权限与在线状态。可在席位额度内添加成员（已用 $usedSeats / $seatLimit，剩余 $seatsLeft）。'
                      : '集中查看团队账号、接待权限与在线状态。可在席位额度内添加成员。',
                  atSeatCap ? '添加成员 PRO' : '添加成员',
                  atSeatCap
                      ? () => _showProUpgradePrompt(
                            AppLocale.tr('额外坐席（PRO）', 'Extra Seats (PRO)'),
                            AppLocale.tr(
                              '免费体验版仅包含 1 个坐席，升级套餐后可添加更多团队成员。',
                              'Free trial includes 1 seat. Upgrade to add more team seats.',
                            ),
                          )
                      : () => _member()),
              // 汇总当前企业的真实成员数据；搜索只筛选列表，不改变团队总览。
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(children: [
                  Expanded(
                      child: _memberMetric('团队成员', _members.length,
                          Icons.groups_2_outlined, const Color(0xFF635BFF))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: _memberMetric('在线成员', online, Icons.bolt_rounded,
                          const Color(0xFF31977C))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: _memberMetric('主管', supervisors,
                          Icons.shield_outlined, const Color(0xFF7C5CFC))),
                ]),
              ),
              WorkspaceCard(
                  padding: EdgeInsets.zero,
                  title: '成员列表',
                  subtitle: '共 ${_members.length} 人 · 搜索只影响下方结果',
                  icon: Icons.people_alt_outlined,
                  actions: [
                    SizedBox(
                        width: constraints.maxWidth < 420
                            ? constraints.maxWidth - 120
                            : 240,
                        child: TextField(
                            onChanged: (v) => setState(() {
                              _memberQuery = v;
                              _memberPage = 1;
                            }),
                            style: const TextStyle(fontSize: 12.5),
                            decoration: const InputDecoration(
                                isDense: true,
                                hintText: '搜索姓名或用户名',
                                fillColor: Color(0xFFF7F9FD),
                                prefixIconConstraints:
                                    BoxConstraints(minWidth: 32, minHeight: 32),
                                prefixIcon:
                                    Icon(Icons.search_rounded, size: 16),
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 8)))),
                  ],
                  child: members.isEmpty
                      ? const WorkspaceEmptyState(
                          icon: Icons.person_search_outlined,
                          title: '没有匹配的团队成员',
                          description: '换一个姓名或用户名再试，或点击「添加成员」新建账号。',
                          compact: true)
                      : () {
                          final currentMemberPage = KsTablePagination.clampPage(
                              _memberPage, members.length, _memberPageSize);
                          final pagedMembers = KsTablePagination.slice(
                              members, currentMemberPage, _memberPageSize);
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                  if (constraints.maxWidth >= 850)
                                    SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                                minWidth:
                                                    constraints.maxWidth - 42),
                                            child: DataTable(columns: const [
                                              DataColumn(label: Text('成员')),
                                              DataColumn(label: Text('登录用户名')),
                                              DataColumn(label: Text('角色')),
                                              DataColumn(label: Text('接待渠道')),
                                              DataColumn(label: Text('会话并发')),
                                              DataColumn(label: Text('状态')),
                                              DataColumn(label: Text('创建时间')),
                                              DataColumn(label: Text('最近在线')),
                                              DataColumn(label: Text('操作'))
                                            ], rows: [
                                              for (final member in pagedMembers)
                                                DataRow(cells: [
                                                  DataCell(Row(children: [
                                                    Container(
                                                      width: 24,
                                                      height: 24,
                                                      decoration: BoxDecoration(
                                                        color: theme
                                                            .colorScheme.primary
                                                            .withOpacity(.09),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                                6),
                                                      ),
                                                      alignment: Alignment.center,
                                                      child: Text(
                                                          asString(member[
                                                                      'displayName'])
                                                                  .isEmpty
                                                              ? '人'
                                                              : asString(member[
                                                                      'displayName'])
                                                                  .substring(0, 1),
                                                          style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight:
                                                                  FontWeight.w600,
                                                              color: theme
                                                                  .colorScheme
                                                                  .primary)),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(asString(
                                                        member['displayName']))
                                                  ])),
                                                  DataCell(Text(
                                                      asString(member['email']))),
                                                  DataCell(
                                                      Text(_role(member['role']))),
                                                  DataCell(Text(
                                                      '${asList(member['inboxIds']).length} 个渠道')),
                                                  DataCell(Text(
                                                      '${asInt(member['openConversations'])} / ${asInt(member['maxConcurrent']) > 0 ? asInt(member['maxConcurrent']) : 5}')),
                                                  DataCell(Row(children: [
                                                    Icon(Icons.circle,
                                                        size: 7,
                                                        color: member['status'] !=
                                                                'ACTIVE'
                                                            ? Colors.grey
                                                            : member['presence'] ==
                                                                    'ONLINE'
                                                                ? const Color(
                                                                    0xff34a853)
                                                                : Colors.grey),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                        member['status'] != 'ACTIVE'
                                                            ? '已停用'
                                                            : member['presence'] ==
                                                                    'ONLINE'
                                                                ? '在线'
                                                                : '离线')
                                                  ])),
                                                  DataCell(Text(
                                                      beijingTimeFromRaw(
                                                          member['createdAt']))),
                                                  DataCell(Text(
                                                      beijingTimeFromRaw(
                                                          member['lastSeenAt']))),
                                                  DataCell(TextButton(
                                                      onPressed: () =>
                                                          _member(member),
                                                      child: const Text('编辑'))),
                                                ])
                                            ]))),
                                  if (constraints.maxWidth < 850)
                                    for (final member in pagedMembers)
                                      ListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          title:
                                              Text(asString(member['displayName'])),
                                          subtitle: Text(
                                              '${member['email']} · ${_role(member['role'])} · ${asList(member['inboxIds']).length} 个渠道 · 并发 ${asInt(member['openConversations'])}/${asInt(member['maxConcurrent']) > 0 ? asInt(member['maxConcurrent']) : 5}\n创建：${beijingTimeFromRaw(member['createdAt'])} · 最近在线：${beijingTimeFromRaw(member['lastSeenAt'])}'),
                                          isThreeLine: true,
                                          trailing: TextButton(
                                              onPressed: () => _member(member),
                                              child: const Text('编辑'))),
                                  KsTablePagination(
                                    total: members.length,
                                    page: currentMemberPage,
                                    pageSize: _memberPageSize,
                                    onPageChanged: (next) =>
                                        setState(() => _memberPage = next),
                                    onPageSizeChanged: (nextSize) => setState(() {
                                      _memberPageSize = nextSize;
                                      _memberPage = 1;
                                    }),
                                  ),
                                ]);
                        }()),
            ]);
      });

  Widget _memberMetric(String label, int count, IconData icon, Color tone) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final palette = tone.value == 0xFF31977C
        ? KeenChatIconPalettes.groups
        : tone.value == 0xFF7C5CFC
            ? KeenChatIconPalettes.ai
            : KeenChatIconPalettes.inbox;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark
              ? theme.colorScheme.outlineVariant.withAlpha(120)
              : const Color(0xFFE5E8FF),
        ),
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0E635BFF),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Row(children: [
        KeenChatColorBadge(
          icon: icon,
          palette: palette,
          size: 32,
          iconSize: 16,
          radius: 9,
          elevated: false,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11, color: theme.colorScheme.onSurfaceVariant)),
              Text('$count 人',
                  style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17, fontWeight: FontWeight.w700, height: 1.25)),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _inboxList() =>
      ListView(padding: const EdgeInsets.only(bottom: 20), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: WorkspaceCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('会话自动结束',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontSize: 15)),
                const SizedBox(height: 4),
                Text(
                  '双方都不再发消息达到这个时长后，会话自动结束。转交和内部备注不重新计时。全企业共用。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                LuminousDropdownField<int>(
                  key: ValueKey('auto-close-$_autoCloseMinutes'),
                  label: '自动结束时长',
                  value: _autoCloseMinutes,
                  enabled: !_savingAutoClose,
                  options: const [
                    LuminousDropdownOption(
                      value: 0,
                      label: '不自动结束',
                      icon: Icons.all_inclusive_rounded,
                      palette: KeenChatIconPalettes.settings,
                    ),
                    LuminousDropdownOption(
                      value: 15,
                      label: '15 分钟',
                      icon: Icons.timer_outlined,
                      palette: KeenChatIconPalettes.overview,
                    ),
                    LuminousDropdownOption(
                      value: 30,
                      label: '30 分钟',
                      icon: Icons.timer_outlined,
                      palette: KeenChatIconPalettes.overview,
                    ),
                    LuminousDropdownOption(
                      value: 45,
                      label: '45 分钟',
                      icon: Icons.timer_outlined,
                      palette: KeenChatIconPalettes.inbox,
                    ),
                    LuminousDropdownOption(
                      value: 60,
                      label: '1 小时',
                      icon: Icons.schedule_rounded,
                      palette: KeenChatIconPalettes.inbox,
                    ),
                    LuminousDropdownOption(
                      value: 90,
                      label: '1.5 小时',
                      icon: Icons.schedule_rounded,
                      palette: KeenChatIconPalettes.ai,
                    ),
                    LuminousDropdownOption(
                      value: 120,
                      label: '2 小时',
                      icon: Icons.schedule_rounded,
                      palette: KeenChatIconPalettes.ai,
                    ),
                    LuminousDropdownOption(
                      value: 180,
                      label: '3 小时',
                      icon: Icons.hourglass_bottom_rounded,
                      palette: KeenChatIconPalettes.knowledge,
                    ),
                    LuminousDropdownOption(
                      value: 240,
                      label: '4 小时',
                      icon: Icons.hourglass_bottom_rounded,
                      palette: KeenChatIconPalettes.knowledge,
                    ),
                  ],
                  onChanged: (value) {
                    unawaited(_saveAutoClose(value));
                  },
                ),
              ],
            ),
          ),
        ),
        _heading(
          '客服入口',
          '每个入口单独设置接待文案、允许域名，以及「自动分配 / 分配后自动接单」（点进入口编辑）。',
          (asString(_subscription['plan']).toUpperCase() == 'TRIAL' &&
                  _inboxes.isNotEmpty)
              ? '创建入口 PRO'
              : '创建入口',
          (asString(_subscription['plan']).toUpperCase() == 'TRIAL' &&
                  _inboxes.isNotEmpty)
              ? () => _showProUpgradePrompt(
                    AppLocale.tr('多客服入口（PRO）', 'Multiple Inboxes (PRO)'),
                    AppLocale.tr(
                      '免费体验版仅限 1 个客服入口，升级套餐后可创建更多站点与渠道入口。',
                      'Free trial is limited to 1 inbox. Upgrade to create additional inboxes.',
                    ),
                  )
              : () => _inbox(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: WorkspaceCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                const Icon(Icons.verified_outlined, size: 20, color: Color(0xFF635BFF)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            AppLocale.tr('去除访客端底部品牌标识', 'Remove Powered-by Branding'),
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 8),
                          _statusPill('PRO', const Color(0xFF635BFF)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (asString(_subscription['plan']).toUpperCase() == 'GROWTH' ||
                                asString(_subscription['plan']).toUpperCase() == 'ENTERPRISE')
                            ? AppLocale.tr('当前套餐已自动隐藏访客端底部 KeenChat 品牌标识', 'White-label branding removal is active on your plan')
                            : AppLocale.tr('体验版与基础版默认展示 KeenChat 标识，升级年付或私有化版本自动去除', 'Requires Growth or Enterprise plan to hide visitor widget branding'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ...() {
          final currentInboxPage = KsTablePagination.clampPage(
              _inboxesPage, _inboxes.length, _inboxesPageSize);
          final pagedInboxes = KsTablePagination.slice(
              _inboxes, currentInboxPage, _inboxesPageSize);
          return <Widget>[
            for (final inbox in pagedInboxes)
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: WorkspaceCard(
                    padding: EdgeInsets.zero,
                    child: WorkspaceListRow(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: asString(inbox['name']),
                      subtitle:
                          '${inbox['publicKey']} · ${inbox['autoAssign'] == true ? (inbox['autoAccept'] == true ? '自动分配并接单' : '自动分配（仍需点接单）') : '人工领取'} · 坐席 ${asInt(inbox['agentCount'])} · 待处理 ${asInt(inbox['openConversations'])} · ${asList(inbox['allowedDomains']).isEmpty ? '全域名放行' : '限 ${asList(inbox['allowedDomains']).join(', ')}'} · 创建：${beijingTimeFromRaw(inbox['createdAt'])}',
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (inbox['aiEnabled'] == true) ...[
                          const WorkspaceTag(
                              text: 'AI 已启用',
                              tone: Color(0xFF635BFF)),
                          const SizedBox(width: 6),
                        ],
                        WorkspaceTag(
                            text: inbox['status'] == 'ACTIVE' ? '已启用' : '已停用',
                            tone: inbox['status'] == 'ACTIVE'
                                ? const Color(0xFF31977C)
                                : const Color(0xFFF97316)),
                        const SizedBox(width: 8),
                        OutlinedButton(
                            onPressed: () => _inbox(inbox),
                            child: const Text('配置')),
                      ]),
                    ),
                  )),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: KsTablePagination(
                total: _inboxes.length,
                page: currentInboxPage,
                pageSize: _inboxesPageSize,
                onPageChanged: (next) => setState(() => _inboxesPage = next),
                onPageSizeChanged: (nextSize) => setState(() {
                  _inboxesPageSize = nextSize;
                  _inboxesPage = 1;
                }),
              ),
            ),
          ];
        }(),
      ]);
  /// 渲染「套餐与续费」页签，包含当前套餐状态、三列自助升级对比区及订阅账单记录。
  Widget _usage() {
    final isEn = AppLocale.isEn;
    final currentPlan = asString(_subscription['plan']).toUpperCase();
    final status = asString(_subscription['status']).toUpperCase();
    final plans = _resolvedPlanCatalog();
    final orders = asMapList(_subscription['orders']);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        WorkspaceHeading(
          AppLocale.tr('套餐与续费', 'Plans & Billing'),
          AppLocale.tr(
            '查看当前服务额度、按需订阅升级续期并追踪账单记录',
            'Review active quotas, upgrade or renew on demand, and track billing history',
          ),
        ),
        _buildCurrentPlanCard(currentPlan, status, isEn),
        if (_latestCheckout != null) ...[
          const SizedBox(height: 16),
          _buildPendingCheckoutBanner(_latestCheckout!),
        ],
        const SizedBox(height: 20),
        _buildPlanComparisonSection(currentPlan, plans, isEn),
        const SizedBox(height: 20),
        _buildOrdersSection(orders, isEn),
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            onPressed: () => openPlatformSupport(
              context,
              origin: widget.api.server,
              displayName: widget.supportVisitorName,
              subject: AppLocale.tr('工作台席位与套餐', 'Workspace Seats & Billing'),
            ),
            icon: const Icon(Icons.headset_mic_outlined, size: 16),
            label: Text(
              AppLocale.tr(
                '如需定制坐席、私有化部署或对公转账，请联系 KeenChat 技术支持',
                'Need custom seats or dedicated deployment? Contact KeenChat Support',
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 构建顶部当前套餐状态卡片，展示商业版本勋章、到期时间及三列实时用量微卡片。
  Widget _buildCurrentPlanCard(String currentPlan, String status, bool isEn) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final statusColor = _statusToneColor(status, scheme);
    final serviceEndText = _subscription['serviceEndsAt'] == null
        ? AppLocale.tr('长期有效', 'No expiration')
        : fullTime(asDate(_subscription['serviceEndsAt']));

    final usedSeats = asInt(_subscription['usedSeats']);
    final seatLimit = asInt(_subscription['seatLimit']);
    final usedMsgs = asInt(_subscription['usedMessages']);
    final msgLimit = asInt(_subscription['monthlyMessageLimit']);
    final usedAi = asInt(_subscription['usedAi']);
    final aiLimit = asInt(_subscription['monthlyAiLimit']);

    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark
              ? scheme.outlineVariant.withAlpha(110)
              : const Color(0xFFE2E7FF),
        ),
        boxShadow: WbTokens.cardShadow(context),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: RelayTheme.actionGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: RelayTheme.indigo.withAlpha(56),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const KeenChatVectorIcon(
                  glyph: KeenChatGlyph.crownPro,
                  color: Colors.white,
                  size: 20,
                  strokeWidth: 1.9,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _localizedPlanName(currentPlan, isEn),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                  fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        _statusPill(
                          _localizedBillingStatus(status, isEn),
                          statusColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${AppLocale.tr('服务有效期至', 'Valid until')}：$serviceEndText'
                      '${currentPlan == 'TRIAL' && _subscription['trialEndsAt'] != null ? ' · ${AppLocale.tr('试用截止', 'Trial ends')} ${fullTime(asDate(_subscription['trialEndsAt']))}' : ''}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (asString(_subscription['proSourceUrl']).isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(asString(_subscription['proSourceUrl'])),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.download_for_offline_outlined, size: 16),
                  label: Text(
                      AppLocale.tr('私有化源码包', 'Self-Hosted Kit')),
                ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final threeCol = constraints.maxWidth >= 680;
              final cards = [
                _quotaTile(
                  label: AppLocale.tr('活跃坐席', 'Active Seats'),
                  used: usedSeats,
                  limit: seatLimit,
                  glyph: KeenChatGlyph.groups,
                  tone: const Color(0xFF635BFF),
                ),
                _quotaTile(
                  label: AppLocale.tr('本月消息额度', 'Monthly Messages'),
                  used: usedMsgs,
                  limit: msgLimit,
                  glyph: KeenChatGlyph.messages,
                  tone: const Color(0xFF0284C7),
                ),
                _quotaTile(
                  label: AppLocale.tr('本月 AI 回复', 'Monthly AI Replies'),
                  used: usedAi,
                  limit: aiLimit,
                  glyph: KeenChatGlyph.aiSparkle,
                  tone: const Color(0xFF059669),
                ),
              ];
              if (threeCol) {
                return Row(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: cards[i]),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    cards[i],
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// 构建单个资源额度微卡片，展示格式化千分位用量、上限与进度条。
  Widget _quotaTile({
    required String label,
    required int used,
    required int limit,
    required KeenChatGlyph glyph,
    required Color tone,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final ratio = limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerLow : const Color(0xFFF8F9FE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark
              ? scheme.outlineVariant.withAlpha(90)
              : const Color(0xFFE7EAF6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              KeenChatVectorIcon(
                glyph: glyph,
                color: tone,
                size: 15,
                strokeWidth: 1.85,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                '${(ratio * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: tone,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: _formatCommaInt(used),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                TextSpan(
                  text: ' / ${_formatCommaInt(limit)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              color: tone,
              backgroundColor:
                  dark ? scheme.surfaceContainerHighest : const Color(0xFFE2E7FF),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建内联 PayKit 收银台订单横幅，展示支付链接、复制按钮与刷新到账状态入口。
  Widget _buildPendingCheckoutBanner(Map<String, dynamic> order) {
    final scheme = Theme.of(context).colorScheme;
    final url = asString(order['checkoutUrl']);
    final orderNo = firstNonEmpty(
        asString(order['orderNo']), asString(order['mchOrderNo']));
    final amount = asString(order['amountUsd']);
    final plan = asString(order['plan']);
    final months = asInt(order['months']);

    return WorkspaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.payments_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    '收银台订单已生成 · 请完成支付开通',
                    'Checkout Order Ready · Complete Payment',
                  ),
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: AppLocale.tr('收起', 'Dismiss'),
                onPressed: () => setState(() => _latestCheckout = null),
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${AppLocale.tr('单号', 'Order')}: $orderNo · '
            '${_localizedPlanName(plan, AppLocale.isEn)} ($months ${AppLocale.tr('个月', 'mo')}) · '
            '${_formatOrderAmountSummary(amount)}',
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          if (url.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              url,
              style: TextStyle(
                fontSize: 12,
                color: scheme.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (url.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.north_east_rounded, size: 16),
                  label: Text(AppLocale.tr('前往在线收银台', 'Open Checkout')),
                ),
              if (url.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (mounted) {
                      _notice(AppLocale.tr('已复制收银台链接', 'Checkout URL copied'));
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: Text(AppLocale.tr('复制链接', 'Copy Link')),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.22)),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      '正在自动监听链上到账，付款确认后自动开通套餐 · 多付金额自动顺延服务天数',
                      'Listening for on-chain payment automatically · Overpaid amount extends validity',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建中部自助升级对比区，展示多链结算信任标识与三列商业化套餐卡片。
  Widget _buildPlanComparisonSection(
    String currentPlan,
    List<Map<String, dynamic>> plans,
    bool isEn,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final hasActivePaidTier = plans.any(
      (p) => asString(p['plan']).toUpperCase() == currentPlan,
    );
    final currentTierRank = _planRank(currentPlan);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocale.tr('自助升级与续费', 'Self-Serve Upgrade & Renewal'),
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  AppLocale.tr(
                    '支持多链 USDT / USDC 实时结算，链上确认后自动叠加服务有效期',
                    'Multi-chain USDT/USDC settlement; validity extends automatically upon confirmation',
                  ),
                  style: TextStyle(
                      fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_rounded,
                      size: 14, color: Color(0xFF059669)),
                  const SizedBox(width: 6),
                  Text(
                    AppLocale.tr(
                      'USDT · USDC 自动核销开通',
                      'Automated USDT · USDC Activation',
                    ),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF047857),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final isThreeCol = constraints.maxWidth >= 820;
            if (isThreeCol) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < plans.length; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      Expanded(
                        child: _buildPlanCard(
                          plans[i],
                          currentPlan: currentPlan,
                          currentTierRank: currentTierRank,
                          hasActivePaidTier: hasActivePaidTier,
                          isEn: isEn,
                          stretchHeight: true,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < plans.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _buildPlanCard(
                    plans[i],
                    currentPlan: currentPlan,
                    currentTierRank: currentTierRank,
                    hasActivePaidTier: hasActivePaidTier,
                    isEn: isEn,
                    stretchHeight: false,
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  /// 构建单个商业套餐对比卡片，严格确保仅当前套餐或体验期唯一推荐卡呈高亮态。
  Widget _buildPlanCard(
    Map<String, dynamic> plan, {
    required String currentPlan,
    required int currentTierRank,
    required bool hasActivePaidTier,
    required bool isEn,
    required bool stretchHeight,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final planKey = asString(plan['plan']).toUpperCase();
    final planRank = _planRank(planKey);
    final isCurrent = planKey == currentPlan;
    // 仅当企业尚未命中任何付费档位（例如处于试用期）时高亮推荐档，避免同时出现两张高亮卡片。
    final isRecommended = !hasActivePaidTier && planKey == 'GROWTH';
    final isHighlighted = isCurrent || isRecommended;
    final isUpgrade = !isCurrent && planRank > currentTierRank;

    final title = AppLocale.tr(
      asString(plan['titleZh']),
      asString(plan['titleEn']),
    );
    final isAnnualPlan =
        asString(plan['billingCycle']).toLowerCase() == 'annual';
    final basePrice = double.tryParse(asString(plan['priceUsd'])) ?? 0;
    final payableTotal = isAnnualPlan
        ? basePrice
        : (_billingMonths >= 12
            ? basePrice * _billingMonths * 0.85
            : basePrice * _billingMonths);
    final localPayableText = AppLocale.formatLocalFromUsd(payableTotal);
    final usdtPayableText = AppLocale.formatUsdtAmount(payableTotal);
    final localOriginalAnnualText =
        AppLocale.formatLocalFromUsd(basePrice * _billingMonths);
    final localMonthlyEquivText = AppLocale.formatLocalFromUsd(basePrice / 12);
    final highlights = _localizedPlanHighlights(
      plan,
      localMonthlyEquivText: localMonthlyEquivText,
    );
    final isSubmitting = _creatingCheckoutPlan == planKey;

    final accentBorder = isHighlighted
        ? RelayTheme.indigo
        : (dark ? scheme.outlineVariant : const Color(0xFFE4E7F5));
    final cardBg = dark
        ? const Color(0xFF1A202E)
        : (isHighlighted ? const Color(0xFFFAF9FF) : Colors.white);
    final cycleLabel = isAnnualPlan
        ? AppLocale.tr('年付', '/ yr')
        : (_billingMonths == 12
            ? AppLocale.tr('年付实付', '12 mo')
            : AppLocale.tr('月付', '/ mo'));
    final priceMetaLabel = AppLocale.currencyCode == 'USD'
        ? 'USDT/USDC · $cycleLabel'
        : '$cycleLabel · ≈ $usdtPayableText USDT/USDC';

    final bodyContent = Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        mainAxisSize: stretchHeight ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ),
              if (isCurrent)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(
                    gradient: RelayTheme.actionGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const KeenChatVectorIcon(
                        glyph: KeenChatGlyph.crownPro,
                        color: Colors.white,
                        size: 11,
                        strokeWidth: 2,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        AppLocale.tr('当前套餐', 'Current'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                )
              else if (isRecommended)
                _statusPill(
                  AppLocale.tr('推荐方案', 'Recommended'),
                  RelayTheme.indigo,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            runSpacing: 2,
            children: [
              Text(
                localPayableText,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.1,
                  color: isHighlighted ? RelayTheme.indigo : scheme.onSurface,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  priceMetaLabel,
                  style: TextStyle(
                      fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          if (!isAnnualPlan) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: dark
                    ? scheme.surfaceContainerHighest
                    : const Color(0xFFF2F3FF),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _billingCycleChip(
                    label: AppLocale.tr('按月开通', 'Monthly'),
                    selected: _billingMonths == 1,
                    onTap: () => setState(() => _billingMonths = 1),
                  ),
                  _billingCycleChip(
                    label: AppLocale.tr('年付 85 折', 'Annual -15%'),
                    selected: _billingMonths == 12,
                    onTap: () => setState(() => _billingMonths = 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _billingMonths >= 12
                  ? '${AppLocale.tr('原价', 'List')} $localOriginalAnnualText · ${AppLocale.tr('已享年付 85 折优惠', '15% annual discount applied')}'
                  : AppLocale.tr(
                      '按月灵活订阅 · 随时可升级至年付不限坐席',
                      'Flexible monthly billing · upgrade anytime',
                    ),
              style: TextStyle(
                fontSize: 11.5,
                color: _billingMonths >= 12
                    ? RelayTheme.indigo
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ] else ...[
            const SizedBox(height: 4),
            Text(
              planKey == 'ENTERPRISE'
                  ? '${AppLocale.tr('折合约', 'Approx.')} $localMonthlyEquivText/${AppLocale.tr('月', 'mo')} · ${AppLocale.tr('独立服务器整套交付 · 不限坐席', 'Dedicated server · Unlimited seats')}'
                  : '${AppLocale.tr('折合约', 'Approx.')} $localMonthlyEquivText/${AppLocale.tr('月', 'mo')} · ${AppLocale.tr('不限坐席数量 · 云端全托管', 'Unlimited seats · Fully managed cloud')}',
              style: TextStyle(
                fontSize: 11.5,
                color: isHighlighted
                    ? RelayTheme.indigo
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Divider(color: scheme.outlineVariant.withOpacity(.7), height: 1),
          const SizedBox(height: 12),
          for (final item in highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: isHighlighted
                        ? RelayTheme.indigo
                        : const Color(0xFF059669),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(fontSize: 12.5, height: 1.38),
                    ),
                  ),
                ],
              ),
            ),
          if (stretchHeight) const Spacer(),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: isHighlighted
                ? FilledButton.icon(
                    onPressed: _creatingCheckoutPlan != null
                        ? null
                        : () => _openPlanACheckoutDrawer(
                              planKey: planKey,
                              monthsOverride: isAnnualPlan ? 12 : _billingMonths,
                              displayPrice: localPayableText,
                            ),
                    icon: isSubmitting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.bolt_rounded, size: 17),
                    label: Text(
                      isCurrent
                          ? AppLocale.tr('续期当前套餐', 'Renew Current Plan')
                          : AppLocale.tr('立即开通年付', 'Subscribe Now'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  )
                : OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isUpgrade
                          ? RelayTheme.indigo
                          : scheme.onSurfaceVariant,
                      side: BorderSide(
                        color: isUpgrade
                            ? RelayTheme.indigo.withAlpha(140)
                            : scheme.outlineVariant,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _creatingCheckoutPlan != null
                        ? null
                        : () => _openPlanACheckoutDrawer(
                              planKey: planKey,
                              monthsOverride: isAnnualPlan ? 12 : _billingMonths,
                              displayPrice: localPayableText,
                            ),
                    icon: isSubmitting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.payments_outlined, size: 16),
                    label: Text(
                      isUpgrade
                          ? AppLocale.tr('升级到此版本', 'Upgrade to This Tier')
                          : AppLocale.tr('按此档位购买', 'Purchase This Plan'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
          ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: isHighlighted
            ? [
                BoxShadow(
                  color: RelayTheme.indigo.withAlpha(dark ? 40 : 24),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ]
            : WbTokens.softShadow(context),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentBorder,
          width: isHighlighted ? 1.8 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: bodyContent,
    );
  }

  Widget _billingCycleChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? Colors.white : const Color(0x00FFFFFF),
          borderRadius: BorderRadius.circular(999),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x14131B2E),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? RelayTheme.indigo : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  /// 返回套餐档位等级数值，用于判断升级或降级按钮呈现风格。
  static int _planRank(String plan) => switch (plan.toUpperCase()) {
        'TRIAL' => 0,
        'STARTER' => 1,
        'GROWTH' => 2,
        'ENTERPRISE' => 3,
        _ => 0,
      };

  /// 为大额整数添加千分位逗号分隔符，提升额度读取清晰度。
  static String _formatCommaInt(int value) {
    final raw = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(raw[i]);
    }
    return buf.toString();
  }

  /// 构建底部「订阅与续费账单记录」卡片列表，展示单号、套餐时长、金额、状态与时间。
  Widget _buildOrdersSection(List<Map<String, dynamic>> orders, bool isEn) {
    final scheme = Theme.of(context).colorScheme;
    return WorkspaceCard(
      title: AppLocale.tr('订阅与续费账单记录', 'Subscription & Renewal Orders'),
      subtitle: AppLocale.tr(
        '记录最近发起的套餐订阅订单与自动到账状态',
        'Recent subscription checkout orders and settlement status',
      ),
      icon: Icons.receipt_long_rounded,
      padding: orders.isEmpty
          ? const EdgeInsets.all(20)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: orders.isEmpty
          ? WorkspaceEmptyState(
              icon: Icons.receipt_long_outlined,
              title: AppLocale.tr('暂无订阅账单记录', 'No subscription orders yet'),
              description: AppLocale.tr(
                '选择上方任意套餐发起在线支付后，订单将在此实时留档',
                'Orders appear here once you complete a checkout above',
              ),
            )
          : () {
              final currentOrderPage = KsTablePagination.clampPage(
                  _ordersPage, orders.length, _ordersPageSize);
              final pagedOrders = KsTablePagination.slice(
                  orders, currentOrderPage, _ordersPageSize);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < pagedOrders.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1,
                          color: scheme.outlineVariant.withOpacity(.6)),
                    _buildOrderRow(pagedOrders[i], isEn),
                  ],
                  KsTablePagination(
                    total: orders.length,
                    page: currentOrderPage,
                    pageSize: _ordersPageSize,
                    onPageChanged: (next) =>
                        setState(() => _ordersPage = next),
                    onPageSizeChanged: (nextSize) => setState(() {
                      _ordersPageSize = nextSize;
                      _ordersPage = 1;
                    }),
                  ),
                ],
              );
            }(),
    );
  }

  /// 构建单条账单记录行。
  Widget _buildOrderRow(Map<String, dynamic> order, bool isEn) {
    final scheme = Theme.of(context).colorScheme;
    final orderNo = firstNonEmpty(
        asString(order['orderNo']), asString(order['mchOrderNo']));
    final plan = asString(order['plan']).toUpperCase();
    final months = asInt(order['months']);
    final amountUsd = asString(order['amountUsd']);
    final status = asString(order['status']).toUpperCase();
    final isPaid = status == 'PAID';
    final timeRaw = isPaid && order['paidAt'] != null
        ? order['paidAt']
        : order['createdAt'];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (isPaid ? Colors.green : scheme.primary).withOpacity(.10),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              isPaid
                  ? Icons.check_circle_outline_rounded
                  : Icons.schedule_rounded,
              size: 18,
              color: isPaid ? Colors.green.shade700 : scheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${_localizedPlanName(plan, isEn)} · ${months > 0 ? months : 1} ${AppLocale.tr('个月', 'mo')}',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    _statusPill(
                      isPaid
                          ? AppLocale.tr('已到账', 'Paid')
                          : AppLocale.tr('待支付', 'Pending'),
                      isPaid ? Colors.green.shade700 : Colors.orange.shade800,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${AppLocale.tr('单号', 'Order')}: $orderNo · ${beijingTimeFromRaw(timeRaw)}',
                  style: TextStyle(
                      fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (amountUsd.isNotEmpty) ...[
            Builder(
              builder: (context) {
                final usdVal = double.tryParse(amountUsd);
                if (usdVal == null || usdVal <= 0) {
                  return Text(
                    '\$$amountUsd',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  );
                }
                final localText = AppLocale.formatLocalFromUsd(usdVal);
                final usdtText = AppLocale.formatUsdtAmount(usdVal);
                if (AppLocale.currencyCode == 'USD') {
                  return Text(
                    localText,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      localText,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '$usdtText USDT',
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  /// 方案 A 右侧滑出式内联收银抽屉：展示套餐确认、三项并列支付方式选择与 3 秒到账保障条。
  Future<void> _openPlanACheckoutDrawer({
    required String planKey,
    required int monthsOverride,
    required String displayPrice,
  }) async {
    String selectedMethod = 'CARD';
    bool submitting = false;
    Map<String, dynamic>? createdOrder;

    final planTitle = switch (planKey.toUpperCase()) {
      'ENTERPRISE' => '独立服务器方案（¥10,868/年）',
      'GROWTH' => '云端年付方案（¥2,168/年 · 最推荐）',
      _ => monthsOverride >= 12 ? '云端月付·年缴优惠' : '云端月付方案（¥210/月）',
    };

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭收银台',
      barrierColor: Colors.black.withAlpha(88),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Colors.transparent,
          child: StatefulBuilder(
            builder: (ctx, setDrawerState) {
              final checkoutUrl =
                  createdOrder == null ? '' : asString(createdOrder!['checkoutUrl']);
              final orderNo = createdOrder == null
                  ? ''
                  : firstNonEmpty(
                      asString(createdOrder!['orderNo']),
                      asString(createdOrder!['mchOrderNo']),
                    );

              Widget methodCard({
                required String value,
                required String label,
                required IconData icon,
                required Color accent,
              }) {
                final active = selectedMethod == value;
                return Expanded(
                  child: InkWell(
                    onTap: () => setDrawerState(() => selectedMethod = value),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFFF6F7FF) : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: active
                              ? const Color(0xFF635BFF)
                              : const Color(0xFFE2E7FF),
                          width: active ? 1.8 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: accent.withAlpha(24),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 18, color: accent),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w600,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Container(
                width: MediaQuery.sizeOf(ctx).width > 460
                    ? 430
                    : MediaQuery.sizeOf(ctx).width - 20,
                height: double.infinity,
                margin: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E7FF)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x28131B2E),
                      blurRadius: 32,
                      offset: Offset(-8, 8),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 18, 12, 16),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFEEF1FF)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text(
                            '收银台 · 立即开通',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const Spacer(),
                          const Icon(
                            Icons.verified_user_outlined,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: '关闭收银台',
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          const Text(
                            '订单确认',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF6F7FF),
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xFFE2E7FF)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        planTitle,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      displayPrice,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF635BFF),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  monthsOverride >= 12
                                      ? '按年结算 · 开通即刻生效并支持电子发票'
                                      : '按月灵活订阅 · 随时升级至年付不限坐席',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            '选择支付方式',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              methodCard(
                                value: 'CARD',
                                label: 'Apple Pay /\nGoogle Pay',
                                icon: Icons.credit_card_rounded,
                                accent: const Color(0xFF0F172A),
                              ),
                              const SizedBox(width: 10),
                              methodCard(
                                value: 'USDT',
                                label: 'USDT',
                                icon: Icons.currency_exchange_rounded,
                                accent: const Color(0xFF059669),
                              ),
                              const SizedBox(width: 10),
                              methodCard(
                                value: 'USDC',
                                label: 'USDC',
                                icon: Icons.monetization_on_outlined,
                                accent: const Color(0xFF2563EB),
                              ),
                            ],
                          ),
                          if (createdOrder != null) ...[
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAF8FF),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: const Color(0xFFE2E7FF)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '订单已创建 · 单号 $orderNo',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    '系统已启动每 3 秒自动到账监听，完成支付后套餐将自动生效。',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  if (checkoutUrl.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: FilledButton.icon(
                                            onPressed: () => launchUrl(
                                              Uri.parse(checkoutUrl),
                                              mode: LaunchMode
                                                  .externalApplication,
                                            ),
                                            icon: const Icon(
                                                Icons.north_east_rounded,
                                                size: 16),
                                            label: const Text('前往完成支付'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          onPressed: () async {
                                            await Clipboard.setData(
                                              ClipboardData(text: checkoutUrl),
                                            );
                                            if (mounted) {
                                              _notice('已复制支付链接');
                                            }
                                          },
                                          child: const Text('复制'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RelayTheme.actionGradient,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x38635BFF),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: submitting
                                  ? null
                                  : () async {
                                      setDrawerState(() => submitting = true);
                                      try {
                                        final res = await widget.api.adminWrite(
                                          'POST',
                                          'checkout/create',
                                          {
                                            'plan': planKey,
                                            'months': monthsOverride,
                                            'lang': AppLocale.current.value,
                                            'paymentMethod': selectedMethod,
                                          },
                                        );
                                        if (!mounted) return;
                                        setState(() => _latestCheckout = res);
                                        _startCheckoutPolling(
                                            asString(res['mchOrderNo']));
                                        unawaited(_load());
                                        setDrawerState(() {
                                          createdOrder = res;
                                          submitting = false;
                                        });
                                        final url =
                                            asString(res['checkoutUrl']);
                                        if (url.isNotEmpty) {
                                          unawaited(launchUrl(
                                            Uri.parse(url),
                                            mode: LaunchMode.externalApplication,
                                          ));
                                        }
                                      } on ApiException catch (e) {
                                        setDrawerState(() => submitting = false);
                                        if (mounted) _notice(e.message);
                                      }
                                    },
                              child: submitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      '立即支付 $displayPrice',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.verified_rounded,
                                  size: 16,
                                  color: Color(0xFF059669),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  '支付后 3 秒自动到账开通 · 支持电子发票',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      transitionBuilder: (ctx, anim, _, child) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }

  /// 调用 `POST checkout/create` 生成在线收银台订单并启动自动到账轮询。
  Future<void> _createCheckoutOrder(String planKey,
      {int? monthsOverride}) async {
    setState(() => _creatingCheckoutPlan = planKey);
    try {
      final res = await widget.api.adminWrite('POST', 'checkout/create', {
        'plan': planKey,
        'months': monthsOverride ?? _billingMonths,
        'lang': AppLocale.current.value,
      });
      if (!mounted) return;
      setState(() => _latestCheckout = res);
      _startCheckoutPolling(asString(res['mchOrderNo']));
      await _load();
      if (!mounted) return;
      await _showCheckoutCreatedDialog(res);
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } finally {
      if (mounted) setState(() => _creatingCheckoutPlan = null);
    }
  }

  /// 弹窗展示新建的在线收银台链接与复制按钮。
  Future<void> _showCheckoutCreatedDialog(Map<String, dynamic> order) async {
    final url = asString(order['checkoutUrl']);
    final orderNo = firstNonEmpty(
        asString(order['orderNo']), asString(order['mchOrderNo']));
    final amountUsd = asString(order['amountUsd']);
    final plan = asString(order['plan']);
    final months = asInt(order['months']);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('在线收银台已就绪', 'Checkout Ready')),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_localizedPlanName(plan, AppLocale.isEn)} · $months ${AppLocale.tr('个月', 'mo')} · ${_formatOrderAmountSummary(amountUsd)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '${AppLocale.tr('订单号', 'Order No')}: $orderNo',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant),
              ),
              if (url.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: Theme.of(ctx).colorScheme.outlineVariant),
                  ),
                  child: SelectableText(
                    url,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(ctx).colorScheme.primary),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.22)),
                ),
                child: Text(
                  AppLocale.tr(
                    '正在自动监听链上到账，付款确认后自动开通套餐 · 多付金额自动顺延服务天数',
                    'Listening for on-chain payment automatically · Overpaid amount extends validity',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocale.tr('稍后查看', 'Close')),
          ),
          if (url.isNotEmpty)
            FilledButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.north_east_rounded, size: 16),
              label: Text(AppLocale.tr('前往收银台支付', 'Open Checkout')),
            ),
        ],
      ),
    );
  }

  /// 返回后端下发的套餐目录，若尚未下发则回退至标准三档商业套餐目录。
  List<Map<String, dynamic>> _resolvedPlanCatalog() {
    final catalog = asMapList(_subscription['catalog']);
    if (catalog.isNotEmpty) return catalog;
    return const [
      {
        'plan': 'STARTER',
        'titleZh': '专业月付版',
        'titleEn': 'Pro Monthly Plan',
        'billingCycle': 'monthly',
        'priceUsd': '29',
        'highlightsZh': ['灵活按月订阅 · 不限坐席数量', '网站/H5 实时聊天 + AI 知识库与开放 API', 'Telegram 新消息实时推送与双向回复'],
        'highlightsEn': ['Flexible monthly billing · unlimited seats', 'Web/H5 live chat, AI knowledge base & Open API', 'Instant Telegram notifications & 2-way replies'],
      },
      {
        'plan': 'GROWTH',
        'titleZh': '云托管年付版',
        'titleEn': 'Managed Cloud (Annual)',
        'billingCycle': 'annual',
        'priceUsd': '299',
        'highlightsZh': ['不限坐席数量（免按坐席加收费用）· 折合约 \$24.9/月', 'AI 知识库全天候自动接待 + 坐席助手', 'Telegram 双向实时回复、多渠道引导与 3 个域名'],
        'highlightsEn': ['Unlimited agent seats · \$0 per-agent fee (~\$24.9/mo)', '24/7 AI Knowledge Base Auto-Reply & Agent Copilot', '2-Way Telegram live replies & up to 3 domains'],
      },
      {
        'plan': 'ENTERPRISE',
        'titleZh': '私有化部署版',
        'titleEn': 'Private VPS (Annual)',
        'billingCycle': 'annual',
        'priceUsd': '1499',
        'highlightsZh': ['独立服务器整套部署 · 100% 数据主权', '不限坐席与域名 · 服务端访客 SSO 票据', '全量白标去版权、S3 归档与 1v1 交付运维'],
        'highlightsEn': ['Dedicated Private VPS deployment · 100% data ownership', 'Unlimited seats & domains · Verified Visitor SSO', '100% White-Label, S3 storage & dedicated onboarding'],
      },
    ];
  }

  /// 将套餐标识格式化为当前界面语言的显示名称。
  String _localizedPlanName(String plan, bool isEn) {
    if (!isEn) return planLabel(plan);
    return switch (plan.toUpperCase()) {
      'TRIAL' => AppLocale.tr('体验版', 'Trial'),
      'STARTER' => AppLocale.tr('团队月付版', 'Starter'),
      'GROWTH' => AppLocale.tr('云托管年付版', 'Growth'),
      'ENTERPRISE' => AppLocale.tr('私有化部署版', 'Enterprise'),
      _ => plan,
    };
  }

  /// 按当前界面语言解析套餐亮点文案，并将其中内嵌的美元换算值替换为本地货币。
  List<String> _localizedPlanHighlights(
    Map<String, dynamic> plan, {
    required String localMonthlyEquivText,
  }) {
    final zhList = (plan['highlightsZh'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final enList = (plan['highlightsEn'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final count = zhList.length > enList.length ? zhList.length : enList.length;
    final zeroFeeToken = '${AppLocale.currencySymbol}0';
    final result = <String>[];
    for (var i = 0; i < count; i++) {
      final zhItem = i < zhList.length ? zhList[i] : '';
      final enItem = i < enList.length ? enList[i] : zhItem;
      var text = zhItem.isNotEmpty
          ? AppLocale.tr(zhItem, enItem.isNotEmpty ? enItem : zhItem)
          : enItem;
      text = text.replaceAll(
        RegExp(r'(?:~)?\$(?:333\.25?|24\.9)'),
        localMonthlyEquivText,
      );
      if (AppLocale.currencyCode != 'USD') {
        text = text.replaceAll(r'$0', zeroFeeToken);
      }
      result.add(text);
    }
    return result;
  }

  /// 将订单美元金额格式化为当前界面语言的本地货币与等值稳定币摘要。
  String _formatOrderAmountSummary(String amountUsd) {
    final usdVal = double.tryParse(amountUsd.trim());
    if (usdVal == null || usdVal <= 0) {
      return '$amountUsd USDT/USDC';
    }
    final usdtText = AppLocale.formatUsdtAmount(usdVal);
    if (AppLocale.currencyCode == 'USD') {
      return '$usdtText USDT/USDC';
    }
    final localText = AppLocale.formatLocalFromUsd(usdVal);
    return '$localText（$usdtText USDT/USDC）';
  }

  /// 将订阅状态码格式化为当前界面语言的显示文本。
  String _localizedBillingStatus(String status, bool isEn) {
    if (!isEn) return billingStatusLabel(status);
    return switch (status.toUpperCase()) {
      'ACTIVE' => 'Active',
      'TRIALING' => 'Trialing',
      'PAST_DUE' => 'Past Due',
      'CANCELED' => 'Canceled',
      'EXPIRED' => 'Expired',
      _ => status,
    };
  }

  /// 根据订阅状态码返回语义徽章前景色。
  Color _statusToneColor(String status, ColorScheme scheme) =>
      switch (status.toUpperCase()) {
        'ACTIVE' => Colors.green.shade700,
        'TRIALING' => scheme.primary,
        'PAST_DUE' || 'EXPIRED' || 'CANCELED' => scheme.error,
        _ => scheme.onSurfaceVariant,
      };

  /// 渲染带浅色背景与圆角边框的状态胶囊徽章。
  Widget _statusPill(String text, Color tone) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: tone.withOpacity(.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tone.withOpacity(.28)),
        ),
        child: Text(
          text,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: tone),
        ),
      );

  /// 返回首个非空字符串；均为空时返回空串。
  String firstNonEmpty(String a, String b) => a.trim().isNotEmpty ? a : b;

  Widget _usageRow(String label, int used, int limit) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w500))),
          Text('$used / $limit',
              style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
              value: limit > 0 ? (used / limit).clamp(0, 1).toDouble() : 0,
              minHeight: 6,
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHigh),
        ),
      ]);
  Widget _auditList() {
    final currentAuditPage =
        KsTablePagination.clampPage(_auditPage, _audit.length, _auditPageSize);
    final pagedAudit =
        KsTablePagination.slice(_audit, currentAuditPage, _auditPageSize);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
      const WorkspaceHeading('操作记录', '最近的管理操作与执行人'),
      WorkspaceListCard(
        title: '最近的管理操作',
        icon: Icons.history_rounded,
        children: [
          for (final item in pagedAudit)
            WorkspaceListRow(
              icon: Icons.history_rounded,
              title: asString(item['targetType']).isNotEmpty
                  ? '${auditActionLabel(asString(item['action']))} · ${asString(item['targetType'])}'
                  : auditActionLabel(asString(item['action'])),
              subtitle: () {
                final actor = asString(item['actorName']).isNotEmpty
                    ? asString(item['actorName'])
                    : (item['actorType'] == 'PLATFORM' ? '平台管理员' : '团队成员');
                final detail = item['detail'];
                var summary = '';
                if (detail is Map && detail.isNotEmpty) {
                  if (asString(detail['reason']).trim().isNotEmpty) {
                    summary = asString(detail['reason']).trim();
                  } else if (asString(detail['mchOrderNo']).trim().isNotEmpty) {
                    summary = '订单号：${asString(detail['mchOrderNo'])}';
                  } else if (asString(detail['email']).trim().isNotEmpty) {
                    summary = asString(detail['email']).trim();
                  } else if (asString(detail['name']).trim().isNotEmpty) {
                    summary = asString(detail['name']).trim();
                  }
                }
                final base = '$actor · ${beijingTimeFromRaw(item['createdAt'])}';
                return summary.isEmpty ? base : '$base · $summary';
              }(),
            ),
          KsTablePagination(
            total: _audit.length,
            page: currentAuditPage,
            pageSize: _auditPageSize,
            onPageChanged: (next) => setState(() => _auditPage = next),
            onPageSizeChanged: (nextSize) => setState(() {
              _auditPageSize = nextSize;
              _auditPage = 1;
            }),
          ),
        ],
        empty: const WorkspaceEmptyState(
          icon: Icons.history_rounded,
          title: '还没有管理操作',
          description: '成员、入口和套餐变更会记录在这里。',
          compact: true,
        ),
      ),
    ]);
  }

  /// 当体验版达到坐席或入口上限时弹出 PRO 升级提示，并支持一键跳转「套餐与续费」页签。
  void _showProUpgradePrompt(String title, String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocale.tr('稍后再说', 'Later')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              setState(() => _activeTab = 0);
            },
            child: Text(AppLocale.tr('查看升级方案', 'View Plans')),
          ),
        ],
      ),
    );
  }
}

List<dynamic> asList(dynamic value) => value is List ? value : [];
// 管理 API 严格校验字段，各请求只发送自己的字段，避免对话框复用数据导致保存失败。
Map<String, dynamic> _fields(Map<String, dynamic> data, List<String> keys) => {
      for (final key in keys)
        if (data.containsKey(key)) key: data[key]
    };
String _role(dynamic value) =>
    switch (value) { 'SUPERVISOR' => '客服主管', _ => '客服坐席' };

class _MemberDialog extends StatefulWidget {
  const _MemberDialog(
      {required this.member, required this.inboxes, required this.onSubmit});
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  final Map<String, dynamic>? member;
  final List<Map<String, dynamic>> inboxes;
  @override
  State<_MemberDialog> createState() => _MemberDialogState();
}

class _MemberDialogState extends State<_MemberDialog> {
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;
  late final _name =
      TextEditingController(text: asString(widget.member?['displayName']));
  late final _email =
      TextEditingController(text: asString(widget.member?['email']));
  late final _capacity =
      TextEditingController(text: '${widget.member?['maxConcurrent'] ?? 5}');
  late String _roleValue = asString(widget.member?['role']).isEmpty
      ? 'AGENT'
      : asString(widget.member?['role']);
  late bool _active = widget.member?['status'] != 'DISABLED';
  late final Set<String> _selected =
      asList(widget.member?['inboxIds']).map((e) => e.toString()).toSet();
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _capacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConsoleFormDialog(
        description: widget.member == null
            ? '在席位额度内新建成员，并分配可接待的客服入口。系统将生成初始密码，仅显示一次。成员首次登录后须尽快修改密码。'
            : '管理成员资料、账号状态与可接待的客服入口。',
        busy: _saving,
        error: _error,
        submitLabel: widget.member == null ? '添加成员' : '保存修改',
        onSubmit: _save,
        icon: widget.member == null
            ? Icons.person_add_alt_1_outlined
            : Icons.manage_accounts_outlined,
        title: widget.member == null ? '添加团队成员' : '管理团队成员',
        child: SizedBox(
            width: 500,
            child: SingleChildScrollView(
                child: Form(
                    key: _form,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextFormField(
                              controller: _name,
                              decoration:
                                  const InputDecoration(labelText: '成员姓名'),
                              validator: (v) =>
                                  (v ?? '').trim().isEmpty ? '请输入姓名' : null),
                          const SizedBox(height: 16),
                          TextFormField(
                              controller: _email,
                              enabled: widget.member == null,
                              decoration:
                                  const InputDecoration(labelText: '登录用户名'),
                              validator: (v) => (v ?? '').trim().isNotEmpty
                                  ? null
                                  : '请输入用户名'),
                          const SizedBox(height: 16),
                          LuminousDropdownField<String>(
                              label: '角色',
                              value: _roleValue,
                              options: [
                                LuminousDropdownOption(
                                  value: 'AGENT',
                                  label: _role('AGENT'),
                                  icon: Icons.support_agent_rounded,
                                  palette: KeenChatIconPalettes.inbox,
                                ),
                                LuminousDropdownOption(
                                  value: 'SUPERVISOR',
                                  label: _role('SUPERVISOR'),
                                  icon: Icons.admin_panel_settings_rounded,
                                  palette: KeenChatIconPalettes.enterprise,
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _roleValue = v)),
                          const SizedBox(height: 16),
                          TextFormField(
                              controller: _capacity,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: '同时接待上限（1–100）'),
                              validator: (v) =>
                                  (int.tryParse(v ?? '') ?? -1) < 0
                                      ? '请输入非负整数'
                                      : null),
                          const SizedBox(height: 20),
                          const Text('可接待的客服入口'),
                          if (widget.inboxes.isEmpty)
                            const Text('请先创建客服入口，再分配给成员。'),
                          for (final i in widget.inboxes)
                            Padding(
                                // contentPadding 清零后逐行复选会贴在一起。
                                padding: const EdgeInsets.only(bottom: 6),
                                child: CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(asString(i['name'])),
                                    value: _selected.contains(i['id']),
                                    onChanged: (v) => setState(() {
                                          v == true
                                              ? _selected.add(asString(i['id']))
                                              : _selected.remove(i['id']);
                                        }))),
                          if (widget.member != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text('启用账号'),
                                    value: _active,
                                    onChanged: (v) =>
                                        setState(() => _active = v))),
                          if (widget.member == null)
                            const Text('系统将生成初始密码，仅显示一次。成员首次登录后须尽快修改密码。'),
                        ])))),
      );
  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_selected.isEmpty) {
      setState(() => _error = '至少分配一个客服入口，才能接收客户消息');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit(<String, dynamic>{
        'displayName': _name.text.trim(),
        'email': _email.text.trim(),
        'role': _roleValue,
        'maxConcurrent': int.parse(_capacity.text),
        'inboxIds': _selected.toList(),
        'status': _active ? 'ACTIVE' : 'DISABLED'
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '保存失败，请检查连接后重试。已填写的信息已保留。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _InboxDialog extends StatefulWidget {
  const _InboxDialog(
      {this.inbox,
      required this.members,
      required this.canAI,
      required this.onSubmit});
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  final bool canAI;
  final List<Map<String, dynamic>> members;
  final Map<String, dynamic>? inbox;
  @override
  State<_InboxDialog> createState() => _InboxDialogState();
}

class _InboxDialogState extends State<_InboxDialog> {
  bool _busy = false;
  String? _error;
  final _form = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: asString(widget.inbox?['name']));
  late final _welcome =
      TextEditingController(text: asString(widget.inbox?['welcomeMessage']));
  late final _offline =
      TextEditingController(text: asString(widget.inbox?['offlineMessage']));
  late final _domains = TextEditingController(
      text: asList(widget.inbox?['allowedDomains']).join(', '));
  late final _logo =
      TextEditingController(text: asString(widget.inbox?['logoUrl']));
  late final _avatar =
      TextEditingController(text: asString(widget.inbox?['avatarUrl']));
  late final _font =
      TextEditingController(text: asString(widget.inbox?['fontFamily']));
  late final _radius = TextEditingController(
      text: widget.inbox?['bubbleRadius']?.toString() ?? '');
  late final _css =
      TextEditingController(text: asString(widget.inbox?['customCss']));
  late bool _auto = widget.inbox?['autoAssign'] != false,
      // 默认关闭：分配后仍需点「开始接待」。
      _autoAccept = widget.inbox?['autoAccept'] == true,
      _active = widget.inbox?['status'] != 'DISABLED',
      _ai = widget.inbox?['aiEnabled'] == true;
  late String _strategy =
      asString(asMap(widget.inbox?['routing'])['strategy']).isEmpty
          ? 'LOAD_BALANCED'
          : asString(asMap(widget.inbox?['routing'])['strategy']);
  late final _acceptanceTimeout = TextEditingController(
      text:
          '${asInt(asMap(widget.inbox?['routing'])['acceptanceTimeoutSeconds']) > 0 ? asInt(asMap(widget.inbox?['routing'])['acceptanceTimeoutSeconds']) : 60}');
  late String _fixedAgent =
      asString(asMap(widget.inbox?['routing'])['fixedAgentId']);
  @override
  void dispose() {
    _acceptanceTimeout.dispose();
    _name.dispose();
    _welcome.dispose();
    _offline.dispose();
    _domains.dispose();
    _logo.dispose();
    _avatar.dispose();
    _font.dispose();
    _radius.dispose();
    _css.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.inbox == null ? '创建客服入口' : '配置客服入口'),
          content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                  child: Form(
                      key: _form,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (_error != null)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(_error!,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error))),
                        TextFormField(
                            controller: _name,
                            decoration:
                                const InputDecoration(labelText: '入口名称'),
                            validator: (v) =>
                                (v ?? '').trim().isEmpty ? '请输入入口名称' : null),
                        const SizedBox(height: 16),
                        TextFormField(
                            controller: _welcome,
                            maxLines: 2,
                            decoration:
                                const InputDecoration(labelText: '欢迎语')),
                        const SizedBox(height: 16),
                        TextFormField(
                            controller: _offline,
                            maxLines: 2,
                            decoration:
                                const InputDecoration(labelText: '离线留言提示')),
                        const SizedBox(height: 16),
                        TextFormField(
                            controller: _domains,
                            decoration: const InputDecoration(
                                labelText: '允许的域名（逗号分隔）',
                                helperText: '例如 example.com；留空不限制入口域名')),
                        const SizedBox(height: 16),
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('自动分配给在线成员'),
                            value: _auto,
                            onChanged: (v) => setState(() {
                                  _auto = v;
                                  if (!v) _autoAccept = false;
                                })),
                        const SizedBox(height: 6),
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('分配后自动接单'),
                            subtitle: Text(
                              _auto
                                  ? '开启后：系统分到的会话直接可回复；客服打开待接待会话也会自动接入，无需再点「开始接待」'
                                  : '需先开启「自动分配给在线成员」',
                            ),
                            value: _auto && _autoAccept,
                            onChanged: !_auto
                                ? null
                                : (v) => setState(() => _autoAccept = v)),
                        const SizedBox(height: 16),
                        ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: const Text('外观白标（访客窗口）'),
                            subtitle: const Text('自定义访客端 Logo、头像、字体与圆角'),
                            children: [
                              TextFormField(
                                  controller: _logo,
                                  decoration: const InputDecoration(
                                      labelText: 'Logo 图片地址')),
                              const SizedBox(height: 16),
                              TextFormField(
                                  controller: _avatar,
                                  decoration: const InputDecoration(
                                      labelText: '客服头像地址')),
                              const SizedBox(height: 16),
                              TextFormField(
                                  controller: _font,
                                  decoration: const InputDecoration(
                                      labelText: '字体 font-family',
                                      helperText:
                                          '例如 "PingFang SC", sans-serif')),
                              const SizedBox(height: 16),
                              TextFormField(
                                  controller: _radius,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText: '气泡圆角（0-40 px）')),
                              const SizedBox(height: 16),
                              TextFormField(
                                  controller: _css,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                      labelText: '自定义 CSS',
                                      helperText: '将注入访客窗口 Shadow DOM')),
                              const SizedBox(height: 8),
                            ]),
                        if (widget.inbox != null) ...[
                          LuminousDropdownField<String>(
                              label: '分配方式',
                              value: _strategy,
                              options: const [
                                LuminousDropdownOption(
                                  value: 'LOAD_BALANCED',
                                  label: '优先空闲成员',
                                  icon: Icons.balance_rounded,
                                  palette: KeenChatIconPalettes.groups,
                                ),
                                LuminousDropdownOption(
                                  value: 'ROUND_ROBIN',
                                  label: '轮流分配',
                                  icon: Icons.autorenew_rounded,
                                  palette: KeenChatIconPalettes.overview,
                                ),
                                LuminousDropdownOption(
                                  value: 'FIXED',
                                  label: '指定成员',
                                  icon: Icons.person_pin_rounded,
                                  palette: KeenChatIconPalettes.inbox,
                                ),
                              ],
                              onChanged: (v) => setState(() => _strategy = v)),
                          const SizedBox(height: 16),
                          TextFormField(
                              controller: _acceptanceTimeout,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: '接单超时（秒）',
                                  helperText: '10～600秒；超时自动重新分配，默认60秒'),
                              validator: (v) {
                                final n = int.tryParse(v ?? '');
                                return n == null || n < 10 || n > 600
                                    ? '请输入10到600之间的整数'
                                    : null;
                              }),
                          if (_strategy == 'FIXED')
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: LuminousDropdownField<String>(
                                label: '指定接待成员',
                                value: _fixedAgent.isNotEmpty
                                    ? _fixedAgent
                                    : (widget.members.isNotEmpty
                                        ? asString(widget.members.first['id'])
                                        : ''),
                                options: [
                                  for (final member in widget.members)
                                    LuminousDropdownOption(
                                      value: asString(member['id']),
                                      label: asString(member['displayName']),
                                      icon: Icons.person_outline_rounded,
                                      palette: KeenChatIconPalettes.overview,
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _fixedAgent = v),
                              ),
                            ),
                          if (widget.canAI)
                            SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('知识库 AI 自动接待'),
                                subtitle: const Text('需平台配置可用模型，无法回答时转人工'),
                                value: _ai,
                                onChanged: (v) => setState(() => _ai = v)),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('启用入口'),
                              value: _active,
                              onChanged: (v) => setState(() => _active = v)),
                        ],
                      ])))),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('取消')),
            FilledButton(
                onPressed: _busy
                    ? null
                    : () async {
                        if (!_form.currentState!.validate()) return;
                        setState(() {
                          _busy = true;
                          _error = null;
                        });
                        try {
                          await widget.onSubmit(<String, dynamic>{
                            'name': _name.text.trim(),
                            'welcomeMessage': _welcome.text,
                            'offlineMessage': _offline.text,
                            'allowedDomains': _domains.text
                                .split(RegExp('[,，]'))
                                .map((s) => s.trim())
                                .where((s) => s.isNotEmpty)
                                .toList(),
                            'autoAssign': _auto,
                            'autoAccept': _auto && _autoAccept,
                            'logoUrl': _logo.text.trim(),
                            'avatarUrl': _avatar.text.trim(),
                            'fontFamily': _font.text.trim(),
                            'customCss': _css.text,
                            'bubbleRadius': int.tryParse(_radius.text.trim()),
                            'status': _active ? 'ACTIVE' : 'DISABLED',
                            'aiEnabled': _ai,
                            'confidenceThreshold':
                                widget.inbox?['confidenceThreshold'] ?? 0.35,
                            'strategy': _strategy,
                            'acceptanceTimeoutSeconds':
                                int.parse(_acceptanceTimeout.text),
                            'fixedAgentId':
                                _strategy == 'FIXED' ? _fixedAgent : '',
                            'maxConcurrent': asMap(widget.inbox?['routing'])[
                                    'maxConcurrent'] ??
                                5,
                          });
                          if (mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (mounted)
                            setState(() => _error = '保存失败，请修改后重试：$e');
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                child: Text(_busy ? '保存中…' : '保存'))
          ]);
}

/// 企业租户管理后台单条实时通知记录。
class _TenantNoticeEntry {
  _TenantNoticeEntry({
    required this.id,
    required this.category,
    required this.title,
    required this.summary,
    required this.actorLabel,
    required this.createdAtText,
    required this.targetTab,
    this.read = false,
  });

  final String id;
  final String category;
  final String title;
  final String summary;
  final String actorLabel;
  final String createdAtText;
  final int targetTab;
  bool read;
}

/// 企业租户管理后台顶栏实时通知中心铃铛与详情弹窗组件。
///
/// 定期静默轮询当前租户审计动态，支持按分类筛选、点击查看完整详情弹窗、
/// 直达对应管理页签，并将已读集合与提示音开关持久化到 [SharedPreferences]。
class _TenantNoticeBell extends StatefulWidget {
  const _TenantNoticeBell({
    required this.api,
    required this.onJumpTab,
  });

  final TongYuApi api;
  final ValueChanged<int> onJumpTab;

  @override
  State<_TenantNoticeBell> createState() => _TenantNoticeBellState();
}

class _TenantNoticeBellState extends State<_TenantNoticeBell> {
  static const Duration _pollInterval = Duration(seconds: 20);
  static const int _maxEntries = 60;
  static const String _prefReadIdsKey = 'keenchat.tenant_notice.read_ids';
  static const String _prefSoundKey = 'keenchat.tenant_notice.sound_enabled';
  static const String _prefInitKey = 'keenchat.tenant_notice.initialized';

  Timer? _timer;
  bool _polling = false;
  bool _bootstrapped = false;
  bool _prefsLoaded = false;
  bool _wasInitializedBefore = false;
  bool _soundEnabled = true;
  final Set<String> _seenIds = <String>{};
  final Set<String> _readIds = <String>{};
  final List<_TenantNoticeEntry> _items = <_TenantNoticeEntry>[];

  int get _unreadCount => _items.where((e) => !e.read).length;

  @override
  void initState() {
    super.initState();
    _initAndStart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initAndStart() async {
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
      _readIds.addAll(prefs.getStringList(_prefReadIdsKey) ?? const <String>[]);
    } catch (_) {}
    _prefsLoaded = true;
  }

  Future<void> _persistReadIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _readIds.toList();
      final trimmed =
          list.length > 300 ? list.sublist(list.length - 300) : list;
      await prefs.setStringList(_prefReadIdsKey, trimmed);
      await prefs.setBool(_prefInitKey, true);
    } catch (_) {}
  }

  Future<void> _persistSound(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefSoundKey, enabled);
    } catch (_) {}
  }

  _TenantNoticeEntry _parseEntry(Map<String, dynamic> raw, {required bool read}) {
    final action = asString(raw['action']).trim();
    final lower = action.toLowerCase();
    final category = lower.contains('checkout') ||
            lower.contains('quota') ||
            lower.contains('plan') ||
            lower.contains('subscription')
        ? 'billing'
        : (lower.contains('agent') || lower.contains('member')
            ? 'team'
            : (lower.contains('inbox') || lower.contains('telegram')
                ? 'inbox'
                : 'audit'));
    final targetTab = switch (category) {
      'billing' => 0,
      'team' => 1,
      'inbox' => 2,
      _ => 3,
    };
    final actorName = asString(raw['actorName']).trim();
    final actorLabel = actorName.isNotEmpty
        ? actorName
        : (asString(raw['actorType']) == 'PLATFORM' ? '平台管理员' : '团队成员');
    final detail = raw['detail'];
    var summary = '';
    if (detail is Map && detail.isNotEmpty) {
      if (asString(detail['reason']).trim().isNotEmpty) {
        summary = asString(detail['reason']).trim();
      } else if (asString(detail['mchOrderNo']).trim().isNotEmpty) {
        summary =
            '订单号：${asString(detail['mchOrderNo'])} · 套餐：${planLabel(asString(detail['plan']))}';
      } else {
        try {
          summary = jsonEncode(detail);
        } catch (_) {}
      }
    }
    if (summary.isEmpty) {
      summary = '由 $actorLabel 执行：${auditActionLabel(action)}';
    }
    return _TenantNoticeEntry(
      id: asString(raw['id']),
      category: category,
      title: auditActionLabel(action),
      summary: summary,
      actorLabel: actorLabel,
      createdAtText: beijingTimeFromRaw(raw['createdAt']),
      targetTab: targetTab,
      read: read,
    );
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final res = await widget.api.adminGet('audit');
      final maps = asMapList(res['items'])
          .where((e) => asString(e['id']).isNotEmpty)
          .toList();
      if (!_bootstrapped) {
        final markInitial = !_wasInitializedBefore;
        for (final m in maps.take(_maxEntries)) {
          final id = asString(m['id']);
          _seenIds.add(id);
          if (markInitial) _readIds.add(id);
          _items.add(_parseEntry(m, read: _readIds.contains(id)));
        }
        _bootstrapped = true;
        if (markInitial) {
          _wasInitializedBefore = true;
          unawaited(_persistReadIds());
        }
        if (mounted) setState(() {});
        return;
      }

      final fresh = <_TenantNoticeEntry>[];
      for (final m in maps) {
        final id = asString(m['id']);
        if (_seenIds.add(id)) {
          fresh.add(_parseEntry(m, read: _readIds.contains(id)));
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
      if (_soundEnabled) {
        playClassifiedAlertSound(
            fresh.first.category == 'billing' ? 'ORDER' : 'INFO');
      }
    } catch (_) {
      // 轮询失败时静默保持现状，等待下一周期重试。
    } finally {
      _polling = false;
    }
  }

  Future<void> _openDetail(_TenantNoticeEntry item) async {
    if (!item.read) {
      setState(() {
        item.read = true;
        _readIds.add(item.id);
      });
      unawaited(_persistReadIds());
    }
    if (!mounted) return;
    final tabLabel = switch (item.targetTab) {
      0 => '前往套餐与续费',
      1 => '前往团队成员',
      2 => '前往客服入口',
      _ => '前往操作记录',
    };
    await showDialog<void>(
      context: context,
      builder: (ctx) => LuminousDialog(
        title: item.title,
        subtitle: '${item.createdAtText}（北京时间）',
        asset3d: KeenChat3dAsset.bellNotify,
        width: 480,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('操作人：${item.actorLabel}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('发生时间：${item.createdAtText}（北京时间）',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
            const SizedBox(height: 12),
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
              widget.onJumpTab(item.targetTab);
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(tabLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _openCenter() async {
    await _poll();
    if (!mounted) return;
    var filter = 'all';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final filtered = _items
              .where((e) => filter == 'all' || e.category == filter)
              .toList();
          return LuminousDialog(
            title: AppLocale.tr('企业消息通知中心', 'Organization Notices'),
            subtitle: _unreadCount > 0
                ? AppLocale.tr(
                    '$_unreadCount 条未读动态',
                    '$_unreadCount unread notices',
                  )
                : AppLocale.tr(
                    '实时汇聚套餐续费、成员变更、入口配置与操作记录',
                    'Track billing renewals, team updates, channels, and audit events',
                  ),
            asset3d: KeenChat3dAsset.bellNotify,
            width: 580,
            scrollable: false,
            contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            content: SizedBox(
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFE2E7FF)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final tab in [
                                  ('all', AppLocale.tr('全部', 'All')),
                                  ('billing', AppLocale.tr('套餐账单', 'Billing')),
                                  ('team', AppLocale.tr('团队成员', 'Team')),
                                  ('inbox', AppLocale.tr('客服入口', 'Channels')),
                                ])
                                  InkWell(
                                    onTap: () => refresh(() => filter = tab.$1),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 9),
                                      decoration: BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            color: filter == tab.$1
                                                ? const Color(0xFF635BFF)
                                                : Colors.transparent,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        tab.$2,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: filter == tab.$1
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: filter == tab.$1
                                              ? const Color(0xFF635BFF)
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              AppLocale.tr('声音', 'Sound'),
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569)),
                            ),
                            const SizedBox(width: 6),
                            LuminousLoadingSwitch(
                              value: _soundEnabled,
                              onChanged: (v) {
                                setState(() => _soundEnabled = v);
                                unawaited(_persistSound(v));
                                refresh(() {});
                              },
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
                              child: Text(AppLocale.tr('全部已读', 'Mark all read')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              AppLocale.tr('当前分类暂无动态', 'No notices in this category'),
                              style: const TextStyle(color: Color(0xFF64748B)),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final item = filtered[idx];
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
                                  await _openDetail(item);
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
                                      const SizedBox(height: 4),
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
                                          Text(
                                            item.actorLabel,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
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
    return Tooltip(
      message: AppLocale.tr(
        '企业通知中心 · $_unreadCount 条未读',
        'Notices · $_unreadCount unread',
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('tenant-notifications-open'),
          borderRadius: BorderRadius.circular(8),
          onTap: _openCenter,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 30,
            padding: EdgeInsets.symmetric(horizontal: hasUnread ? 4 : 0),
            decoration: BoxDecoration(
              color: hasUnread ? const Color(0xFFFFF1F2) : Colors.transparent,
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
