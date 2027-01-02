import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/console_form_dialog.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/format.dart';

/// 工单中心主页面。
///
/// 统一承接离线留言工单与会话转化工单的分页检索、状态与优先级筛选、新建工单，
/// 以及右侧滑出式工单详情与跟进评论抽屉。
class TicketsPage extends StatefulWidget {
  /// 构造工单中心页面。
  const TicketsPage({
    super.key,
    required this.session,
    required this.workbench,
    this.onOpenConversation,
  });

  /// 当前登录会话控制器。
  final SessionController session;

  /// 工作台全局状态控制器，用于读取坐席列表与订阅实时工单事件。
  final WorkbenchController workbench;

  /// 点击「查看关联会话」时跳转至对应客户会话的回调。
  final ValueChanged<String>? onOpenConversation;

  @override
  State<TicketsPage> createState() => _TicketsPageState();
}

class _TicketsPageState extends State<TicketsPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _commentCtrl = TextEditingController();

  List<SupportTicket> _items = const <SupportTicket>[];
  int _total = 0;
  int _page = 1;
  int _pageSize = 10;
  String _statusFilter = '';
  String _priorityFilter = '';
  bool _loading = true;
  String? _error;

  SupportTicket? _selected;
  TicketDetail? _detail;
  bool _loadingDetail = false;
  bool _savingDetail = false;
  bool _commentInternal = false;
  bool _submittingComment = false;
  int _lastTicketRevision = 0;

  @override
  void initState() {
    super.initState();
    _lastTicketRevision = widget.workbench.ticketRevision;
    widget.workbench.addListener(_onWorkbenchChanged);
    unawaited(_loadTickets());
    final pendingId = widget.workbench.consumePendingOpenTicketId();
    if (pendingId != null && pendingId.isNotEmpty) {
      unawaited(_openTicketById(pendingId));
    }
  }

  @override
  void dispose() {
    widget.workbench.removeListener(_onWorkbenchChanged);
    _searchCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  void _onWorkbenchChanged() {
    final pendingId = widget.workbench.consumePendingOpenTicketId();
    if (pendingId != null && pendingId.isNotEmpty) {
      unawaited(_openTicketById(pendingId));
    }
    if (widget.workbench.ticketRevision != _lastTicketRevision) {
      _lastTicketRevision = widget.workbench.ticketRevision;
      unawaited(_loadTickets(silent: true));
      final openId = _selected?.id;
      if (openId != null) {
        unawaited(_loadTicketDetail(openId, silent: true));
      }
    }
  }

  Future<void> _loadTickets({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await widget.workbench.api.tickets(
        page: _page,
        pageSize: _pageSize,
        status: _statusFilter.isEmpty ? null : _statusFilter,
        priority: _priorityFilter.isEmpty ? null : _priorityFilter,
        query: _searchCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _total = result.total;
        _page = result.page;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<void> _loadTicketDetail(String id, {bool silent = false}) async {
    if (!silent) {
      setState(() => _loadingDetail = true);
    }
    try {
      final detail = await widget.workbench.api.ticketDetail(id);
      if (!mounted || _selected?.id != id) return;
      setState(() {
        _detail = detail;
        _selected = detail.ticket;
        _loadingDetail = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingDetail = false);
      showDeskNotice(context, '加载工单详情失败：$error',
          icon: Icons.error_outline, accent: const Color(0xFFE11D48));
    }
  }

  /// 根据工单 ID 直接拉取工单详情并展开右侧跟进抽屉，用于承接通知中心、右下角浮层与系统推送点击直达。
  Future<void> _openTicketById(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    final matched = _items.where((item) => item.id == trimmed);
    if (matched.isNotEmpty) {
      _openTicket(matched.first);
      return;
    }
    setState(() {
      _loadingDetail = true;
      _detail = null;
      _commentCtrl.clear();
      _commentInternal = false;
    });
    try {
      final detail = await widget.workbench.api.ticketDetail(trimmed);
      if (!mounted) return;
      setState(() {
        _selected = detail.ticket;
        _detail = detail;
        _loadingDetail = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingDetail = false);
      showDeskNotice(context, '加载工单详情失败：$error',
          icon: Icons.error_outline, accent: const Color(0xFFE11D48));
    }
  }

  void _openTicket(SupportTicket ticket) {
    setState(() {
      _selected = ticket;
      _detail = null;
      _commentCtrl.clear();
      _commentInternal = false;
    });
    unawaited(_loadTicketDetail(ticket.id));
  }

  Future<void> _patchSelected({
    String? status,
    String? priority,
    String? assigneeId,
  }) async {
    final target = _selected;
    if (target == null || _savingDetail) return;
    setState(() => _savingDetail = true);
    try {
      final updated = await widget.workbench.api.updateTicket(
        target.id,
        status: status,
        priority: priority,
        assigneeId: assigneeId,
      );
      if (!mounted) return;
      setState(() {
        _selected = updated;
        if (_detail != null) {
          _detail = TicketDetail(ticket: updated, comments: _detail!.comments);
        }
        _items = _items
            .map((item) => item.id == updated.id ? updated : item)
            .toList(growable: false);
        _savingDetail = false;
      });
      unawaited(widget.workbench.refreshOpenTicketCount());
      showDeskNotice(context, '工单状态已更新', icon: Icons.check_rounded);
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingDetail = false);
      showDeskNotice(context, '更新失败：$error',
          icon: Icons.error_outline, accent: const Color(0xFFE11D48));
    }
  }

  Future<void> _submitComment() async {
    final target = _selected;
    final text = _commentCtrl.text.trim();
    if (target == null || text.isEmpty || _submittingComment) return;
    setState(() => _submittingComment = true);
    try {
      final comment = await widget.workbench.api.addTicketComment(
        target.id,
        bodyText: text,
        isInternal: _commentInternal,
      );
      if (!mounted) return;
      setState(() {
        _commentCtrl.clear();
        _submittingComment = false;
        if (_detail != null) {
          _detail = TicketDetail(
            ticket: _detail!.ticket,
            comments: <TicketComment>[..._detail!.comments, comment],
          );
        }
      });
      showDeskNotice(
        context,
        _commentInternal ? '内部备注已添加' : '跟进回复已记录',
        icon: Icons.check_rounded,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submittingComment = false);
      showDeskNotice(context, '提交失败：$error',
          icon: Icons.error_outline, accent: const Color(0xFFE11D48));
    }
  }

  Future<void> _showCreateTicketDialog() async {
    final subjectCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String priority = 'NORMAL';
    String assigneeId = widget.session.agent?.id ?? '';
    bool submitting = false;

    final created = await showDialog<SupportTicket>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => LuminousDialog(
          title: '新建工单',
          subtitle: '创建内部跟进工单并指派负责人',
          icon: Icons.confirmation_number_rounded,
          palette: KeenChatIconPalettes.groups,
          width: 520,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LuminousFormField(
                label: '工单主题',
                required: true,
                child: TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(
                    hintText: '简明描述客户问题或待办事项',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LuminousFormField(
                label: '详细描述',
                child: TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: '补充复现步骤、订单号或客户诉求…',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ConsoleFormGrid(
                children: [
                  LuminousDropdownField<String>(
                    label: '优先级',
                    value: priority,
                    options: const [
                      LuminousDropdownOption(value: 'LOW', label: '低'),
                      LuminousDropdownOption(value: 'NORMAL', label: '普通'),
                      LuminousDropdownOption(value: 'HIGH', label: '高'),
                      LuminousDropdownOption(value: 'URGENT', label: '紧急'),
                    ],
                    onChanged: (v) => setDlgState(() => priority = v),
                  ),
                  LuminousDropdownField<String>(
                    label: '负责人',
                    value: assigneeId,
                    options: [
                      const LuminousDropdownOption(value: '', label: '默认指派给我'),
                      for (final a in widget.workbench.agents)
                        LuminousDropdownOption(
                          value: a.id,
                          label: a.displayName,
                        ),
                    ],
                    onChanged: (v) => setDlgState(() => assigneeId = v),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: LuminousFormField(
                      label: '客户姓名',
                      child: TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(hintText: '选填'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LuminousFormField(
                      label: '联系邮箱',
                      child: TextField(
                        controller: emailCtrl,
                        decoration: const InputDecoration(hintText: '选填'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LuminousFormField(
                label: '联系电话',
                child: TextField(
                  controller: phoneCtrl,
                  decoration: const InputDecoration(hintText: '选填'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            LuminousPrimaryButton(
              label: '创建工单',
              busy: submitting,
              busyLabel: '创建中…',
              onPressed: submitting
                  ? null
                  : () async {
                      final subject = subjectCtrl.text.trim();
                      if (subject.isEmpty) {
                        showDeskNotice(ctx, '请填写工单主题',
                            icon: Icons.warning_amber_rounded);
                        return;
                      }
                      setDlgState(() => submitting = true);
                      try {
                        final ticket = await widget.workbench.api.createTicket(
                          subject: subject,
                          description: descCtrl.text.trim(),
                          priority: priority,
                          assigneeId: assigneeId.isEmpty ? null : assigneeId,
                          contactName: nameCtrl.text.trim(),
                          contactEmail: emailCtrl.text.trim(),
                          contactPhone: phoneCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(ticket);
                      } catch (error) {
                        setDlgState(() => submitting = false);
                        if (ctx.mounted) {
                          showDeskNotice(ctx, '创建失败：$error',
                              icon: Icons.error_outline,
                              accent: const Color(0xFFE11D48));
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    );
    subjectCtrl.dispose();
    descCtrl.dispose();
    nameCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();

    if (created != null && mounted) {
      showDeskNotice(context, '工单 ${created.ticketNo} 已创建',
          icon: Icons.check_rounded);
      _page = 1;
      await _loadTickets();
      _openTicket(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;

    return ColoredBox(
      color: dark ? scheme.surface : RelayTheme.pageBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showInlineDrawer =
              _selected != null && constraints.maxWidth >= 1120;
          final width = constraints.maxWidth -
              (showInlineDrawer ? 430 : 0) -
              (constraints.maxWidth < 650 ? 24 : 40);
          final mobile = constraints.maxWidth < 650;
          final phone = MobileWorkspaceTabs.forPhone(context);
          return Stack(
            children: [
              Column(children: [
                WorkspacePageHeader(
                    title: '工单中心',
                    mobileAsset: 'assets/icons/nav_tickets.png',
                    icon: Icons.confirmation_number_outlined,
                    description: '集中处理客户留言，跟进工单与协作进度。',
                    actions: [
                      if (width >= 315)
                        KsRefreshIconButton(
                          tooltip: '刷新工单',
                          loading: _loading,
                          onPressed:
                              _loading ? null : () => unawaited(_loadTickets()),
                        ),
                      LuminousPrimaryButton(
                        label: '新建工单',
                        height: mobile ? 40 : 34,
                        icon: Icons.add_rounded,
                        onPressed: _showCreateTicketDialog,
                      ),
                    ]),
                if (phone) _mobileStatusTabs(),
                if (phone) const SizedBox(height: 8),
                Expanded(
                    child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                            mobile ? 12 : 20, 0, mobile ? 12 : 20, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildFilterToolbar(width),
                            const SizedBox(height: 14),
                            Expanded(child: _buildTicketTableCard(dark, width)),
                          ],
                        ),
                      ),
                    ),
                    if (showInlineDrawer) ...[
                      Container(
                        width: 410,
                        margin: const EdgeInsets.fromLTRB(0, 0, 20, 12),
                        child: _buildDetailDrawer(dark),
                      ),
                    ],
                  ],
                ))
              ]),
              if (_selected != null && !showInlineDrawer)
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => setState(() => _selected = null),
                    child: Container(
                      color: Colors.black.withAlpha(70),
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        onTap: () {},
                        child: Container(
                          width: constraints.maxWidth > 460
                              ? 420
                              : constraints.maxWidth - 24,
                          margin: const EdgeInsets.all(12),
                          child: _buildDetailDrawer(dark),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  static const _statusOptions = <(String, String)>[
    ('', '全部状态'),
    ('OPEN', '待处理'),
    ('IN_PROGRESS', '处理中'),
    ('RESOLVED', '已解决'),
  ];

  void _setStatus(int index) {
    setState(() {
      _statusFilter = _statusOptions[index].$1;
      _page = 1;
    });
    unawaited(_loadTickets());
  }

  int get _statusIndex => _statusOptions.indexWhere((o) => o.$1 == _statusFilter);

  Widget _mobileStatusTabs() {
    const icons = [
      (Icons.confirmation_number_rounded, KeenChatIconPalettes.inbox),
      (Icons.schedule_rounded, KeenChatIconPalettes.warning),
      (Icons.pending_actions_rounded, KeenChatIconPalettes.overview),
      (Icons.check_circle_outline_rounded, KeenChatIconPalettes.groups),
    ];
    return MobileWorkspaceTabs(
      selectedIndex: _statusIndex,
      onSelected: _setStatus,
      specs: [
        for (var i = 0; i < _statusOptions.length; i++)
          LuminousSegmentedTabSpec(
            label: _statusOptions[i].$2,
            icon: icons[i].$1,
            palette: icons[i].$2,
          ),
      ],
    );
  }

  Widget _buildFilterToolbar(double width) {
    final search = TextField(
      controller: _searchCtrl,
      onSubmitted: (_) {
        _page = 1;
        unawaited(_loadTickets());
      },
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        hintText: width < 370 ? '搜索工单' : '编号、主题或联系人',
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded, size: 17),
        suffixIcon: _searchCtrl.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 15),
                onPressed: () {
                  _searchCtrl.clear();
                  _page = 1;
                  unawaited(_loadTickets());
                },
              ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 8,
        ),
      ),
    );
    final priority = LuminousCompactDropdown<String>(
      value: _priorityFilter,
      tooltip: '按优先级筛选',
      options: const [
        LuminousDropdownOption(value: '', label: '全部优先级'),
        LuminousDropdownOption(value: 'URGENT', label: '紧急'),
        LuminousDropdownOption(value: 'HIGH', label: '高'),
        LuminousDropdownOption(value: 'NORMAL', label: '普通'),
        LuminousDropdownOption(value: 'LOW', label: '低'),
      ],
      onChanged: (v) {
        setState(() {
          _priorityFilter = v;
          _page = 1;
        });
        unawaited(_loadTickets());
      },
    );
    final status = WorkspaceTabs(
      labels: [for (final option in _statusOptions) option.$2],
      selectedIndex: _statusIndex,
      onSelected: _setStatus,
    );
    final tools = Row(children: [
      Expanded(child: SizedBox(height: 36, child: search)),
      const SizedBox(width: 8),
      priority,
      if (width < 315)
        KsRefreshIconButton(
            tooltip: '刷新工单',
            loading: _loading,
            onPressed: _loading ? null : () => unawaited(_loadTickets())),
    ]);
    return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: RelayTheme.borderLight)),
        child: MobileWorkspaceTabs.forPhone(context)
            ? tools
            : width < 740
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [tools, const SizedBox(height: 4), status])
            : Row(children: [
                Expanded(child: status),
                SizedBox(width: 350, child: tools)
              ]));
  }

  Widget _buildTicketTableCard(bool dark, double width) {
    final compact = width < 630;
    final separateNumber = width >= 815;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? const Color(0xFF283142) : const Color(0xFFE6E4F6),
        ),
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A131B2E),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF1F2638) : const Color(0xFFF2F3FF),
                border: Border(
                  bottom: BorderSide(
                    color: dark
                        ? const Color(0xFF283142)
                        : const Color(0xFFE6E4F6),
                  ),
                ),
              ),
              child: Row(
                children: [
                  if (separateNumber)
                    const SizedBox(
                      width: 132,
                      child: Text('工单编号',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF475569))),
                    ),
                  const Expanded(
                    flex: 3,
                    child: Text('主题与客户',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  const SizedBox(
                    width: 82,
                    child: Text('状态',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  const SizedBox(
                    width: 72,
                    child: Text('优先级',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  const SizedBox(
                    width: 96,
                    child: Text('负责人',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  const SizedBox(
                    width: 112,
                    child: Text('创建时间',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                ],
              ),
            ),
          Expanded(
            child: KsTableLoadingOverlay(
              loading: _loading,
              label: '正在加载工单…',
              child: _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('加载工单失败：$_error'),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: () => unawaited(_loadTickets()),
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : _items.isEmpty
                      ? const Center(
                          child: WorkspaceEmptyState(
                            icon: Icons.confirmation_number_outlined,
                            title: '暂无符合条件的工单',
                            description: '访客提交离线工单或坐席在会话中一键「转为工单」后，将在此集中跟进。',
                            compact: true,
                          ),
                        )
                      : ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: scheme.outlineVariant.withAlpha(120),
                          ),
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            final selected = _selected?.id == item.id;
                            return InkWell(
                              onTap: () => _openTicket(item),
                              child: Container(
                                color: selected
                                    ? (dark
                                        ? const Color(0xFF232C45)
                                        : const Color(0xFFF5F4FF))
                                    : Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                child: compact
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                            Row(children: [
                                              Expanded(
                                                  child: Text(item.subject,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          fontSize: 15))),
                                              const SizedBox(width: 6),
                                              _statusBadge(item.status),
                                            ]),
                                            const SizedBox(height: 5),
                                            Text(_contactSummary(item),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall),
                                            const SizedBox(height: 8),
                                            Wrap(
                                                spacing: 10,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(item.ticketNo,
                                                      style: TextStyle(
                                                          color: scheme.primary,
                                                          fontSize: 12)),
                                                  _priorityBadge(item.priority),
                                                  Text(
                                                      relativeTime(
                                                          item.createdAt),
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall),
                                                ]),
                                          ])
                                    : Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          if (separateNumber)
                                            SizedBox(
                                              width: 132,
                                              child: Text(
                                                item.ticketNo,
                                                style: RelayTheme.codeText(
                                                  fontSize: 12,
                                                  color: scheme.primary,
                                                ).copyWith(
                                                    fontWeight:
                                                        FontWeight.w700),
                                              ),
                                            ),
                                          Expanded(
                                            flex: 3,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.subject,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (!separateNumber)
                                                  Text(item.ticketNo,
                                                      style: TextStyle(
                                                          color: scheme.primary,
                                                          fontSize: 11.5)),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _contactSummary(item),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          SizedBox(
                                            width: 82,
                                            child: Center(
                                              child: _statusBadge(item.status),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 72,
                                            child: Center(
                                              child:
                                                  _priorityBadge(item.priority),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 96,
                                            child: Text(
                                              item.assigneeName.isEmpty
                                                  ? '未指派'
                                                  : item.assigneeName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 112,
                                            child: Text(
                                              relativeTime(item.createdAt),
                                              textAlign: TextAlign.right,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            );
                          },
                        ),
            ),
          ),
          KsTablePagination(
            total: _total,
            page: _page,
            pageSize: _pageSize,
            loading: _loading,
            onPageChanged: (next) {
              setState(() => _page = next);
              unawaited(_loadTickets());
            },
            onPageSizeChanged: (nextSize) {
              setState(() {
                _pageSize = nextSize;
                _page = 1;
              });
              unawaited(_loadTickets());
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDetailDrawer(bool dark) {
    final ticket = _detail?.ticket ?? _selected!;
    final comments = _detail?.comments ?? const <TicketComment>[];
    final scheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? const Color(0xFF283142) : const Color(0xFFE6E4F6),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18131B2E),
            blurRadius: 24,
            offset: Offset(-4, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                    child: Text(
                  ticket.ticketNo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RelayTheme.codeText(
                    fontSize: 13,
                    color: scheme.primary,
                  ).copyWith(fontWeight: FontWeight.w800),
                )),
                const SizedBox(width: 8),
                _statusBadge(ticket.status),
                if (ticket.conversationId != null &&
                    ticket.conversationId!.isNotEmpty &&
                    widget.onOpenConversation != null)
                  TextButton.icon(
                    onPressed: () =>
                        widget.onOpenConversation!(ticket.conversationId!),
                    icon: const Icon(Icons.forum_outlined, size: 15),
                    label: const Text('原会话'),
                  ),
                IconButton(
                  tooltip: '关闭详情',
                  onPressed: () => setState(() => _selected = null),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingDetail && _detail == null
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        ticket.subject,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (ticket.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF141A26)
                                : const Color(0xFFF6F6FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: scheme.outlineVariant.withAlpha(140),
                            ),
                          ),
                          child: SelectableText(
                            ticket.description,
                            style: const TextStyle(fontSize: 13, height: 1.55),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: LuminousDropdownField<String>(
                              label: '处理状态',
                              value: ticket.status,
                              options: const [
                                LuminousDropdownOption(
                                    value: 'OPEN', label: '待处理'),
                                LuminousDropdownOption(
                                    value: 'IN_PROGRESS', label: '处理中'),
                                LuminousDropdownOption(
                                    value: 'RESOLVED', label: '已解决'),
                              ],
                              onChanged: (v) =>
                                  unawaited(_patchSelected(status: v)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LuminousDropdownField<String>(
                              label: '优先级',
                              value: ticket.priority,
                              options: const [
                                LuminousDropdownOption(
                                    value: 'LOW', label: '低'),
                                LuminousDropdownOption(
                                    value: 'NORMAL', label: '普通'),
                                LuminousDropdownOption(
                                    value: 'HIGH', label: '高'),
                                LuminousDropdownOption(
                                    value: 'URGENT', label: '紧急'),
                              ],
                              onChanged: (v) =>
                                  unawaited(_patchSelected(priority: v)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LuminousDropdownField<String>(
                        label: '负责人',
                        value: ticket.assigneeId ?? '',
                        options: [
                          const LuminousDropdownOption(value: '', label: '未指派'),
                          for (final a in widget.workbench.agents)
                            LuminousDropdownOption(
                              value: a.id,
                              label: a.displayName,
                            ),
                        ],
                        onChanged: (v) =>
                            unawaited(_patchSelected(assigneeId: v)),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: dark
                              ? const Color(0xFF141A26)
                              : const Color(0xFFF8F9FE),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _metaLine('联系人', ticket.contactName),
                            _metaLine('邮箱', ticket.contactEmail),
                            _metaLine('电话', ticket.contactPhone),
                            _metaLine(
                              '来源',
                              ticket.source == 'OFFLINE_FORM'
                                  ? '离线留言表单'
                                  : '会话转工单',
                            ),
                            _metaLine('创建时间', relativeTime(ticket.createdAt)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Text(
                            '跟进记录',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '(${comments.length})',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (comments.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text(
                            '暂无跟进记录，可在下方添加内部备注或公开跟进回复。',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        for (final c in comments)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: c.isInternal
                                  ? (dark
                                      ? const Color(0xFF2B2418)
                                      : const Color(0xFFFFFBEB))
                                  : (dark
                                      ? const Color(0xFF1F2638)
                                      : const Color(0xFFF6F7FF)),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: c.isInternal
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFFE6E4F6),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      c.authorName.isEmpty
                                          ? '系统'
                                          : c.authorName,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (c.isInternal) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF59E0B)
                                              .withAlpha(32),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: const Text(
                                          '内部备注',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFFB45309),
                                          ),
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    Text(
                                      relativeTime(c.createdAt),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  c.body,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _commentCtrl,
                  minLines: 2,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText:
                        _commentInternal ? '记录仅团队可见的内部处理备注…' : '输入工单跟进回复内容…',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Checkbox(
                      value: _commentInternal,
                      onChanged: (v) =>
                          setState(() => _commentInternal = v ?? false),
                      visualDensity: VisualDensity.compact,
                    ),
                    const Text('内部备注', style: TextStyle(fontSize: 12)),
                    const Spacer(),
                    LuminousPrimaryButton(
                      label: '提交记录',
                      busy: _submittingComment,
                      busyLabel: '提交中…',
                      onPressed: _submittingComment ? null : _submitComment,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  String _contactSummary(SupportTicket item) {
    final parts = <String>[
      if (item.contactName.isNotEmpty) item.contactName,
      if (item.contactEmail.isNotEmpty) item.contactEmail,
      if (item.contactPhone.isNotEmpty) item.contactPhone,
    ];
    return parts.isEmpty ? '匿名客户' : parts.join(' · ');
  }

  Widget _statusBadge(String status) {
    final (label, bg, fg) = switch (status) {
      'IN_PROGRESS' => (
          '处理中',
          const Color(0xFFEFF6FF),
          const Color(0xFF2563EB)
        ),
      'RESOLVED' => ('已解决', const Color(0xFFECFDF5), const Color(0xFF059669)),
      _ => ('待处理', const Color(0xFFFFF7ED), const Color(0xFFD97706)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  Widget _priorityBadge(String priority) {
    final (label, bg, fg) = switch (priority) {
      'URGENT' => ('紧急', const Color(0xFFFFF1F2), const Color(0xFFE11D48)),
      'HIGH' => ('高', const Color(0xFFFFF7ED), const Color(0xFFEA580C)),
      'LOW' => ('低', const Color(0xFFF1F5F9), const Color(0xFF64748B)),
      _ => ('普通', const Color(0xFFF2EFFF), const Color(0xFF641BCF)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
