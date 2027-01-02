import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/format.dart';

/// 手机会话列表。队列切换、未读数和接待数共用一排，列表支持下拉刷新和长按操作。
class MobileConversationListView extends StatefulWidget {
  const MobileConversationListView({
    super.key,
    required this.workbench,
    required this.session,
    this.onOpenKnowledge,
  });

  final WorkbenchController workbench;
  final SessionController session;
  final VoidCallback? onOpenKnowledge;

  @override
  State<MobileConversationListView> createState() =>
      _MobileConversationListViewState();
}

class _MobileConversationListViewState
    extends State<MobileConversationListView> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _searchDebounce;
  int _receptionQueueRequest = 0;
  bool _refreshingQueue = false;
  double _refreshTurns = 0;

  @override
  void initState() {
    super.initState();
    _search.text = widget.workbench.search;
    _receptionQueueRequest = widget.workbench.receptionQueueRequest;
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final remaining =
        _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining < 320 &&
        _scroll.position.maxScrollExtent > 0 &&
        !widget.workbench.loadingList) {
      widget.workbench.refreshConversations(silent: true);
    }
  }

  void _debouncedSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 280), () {
      if (mounted) {
        widget.workbench.setSearch(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.workbench,
      builder: (context, _) {
        final workbench = widget.workbench;
        if (_receptionQueueRequest != workbench.receptionQueueRequest) {
          _receptionQueueRequest = workbench.receptionQueueRequest;
          _searchDebounce?.cancel();
          _search.clear();
        }

        return Container(
          color: theme.colorScheme.surface,
          child: Column(
            children: [
              // 移动端顶部搜索与筛选区
              _buildSearchAndFilters(context, workbench),
              // 会话列表主体
              Expanded(
                child: _buildListBody(context, workbench),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchAndFilters(
      BuildContext context, WorkbenchController workbench) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final phone = MobileWorkspaceTabs.forPhone(context);
    final hasInboxes = widget.session.inboxes.length > 1;
    return Material(
      color: scheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (phone) _mobileQueues(workbench),
          Padding(
            padding: EdgeInsets.fromLTRB(14, 7, 6, phone ? 5 : 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 14),
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark
                        ? scheme.surfaceContainerHighest
                        : const Color(0xFFF3F4F8),
                    constraints: const BoxConstraints(minHeight: 40),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    hintText: '搜索客户或会话',
                    hintStyle:
                        const TextStyle(fontSize: 14, color: RelayTheme.muted),
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 21, color: RelayTheme.muted),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 40, minHeight: 40),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: RelayTheme.blue)),
                    isDense: true,
                    suffixIconConstraints:
                        const BoxConstraints.tightFor(width: 40, height: 40),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空搜索',
                            icon: const Icon(Icons.cancel_rounded, size: 18),
                            color: RelayTheme.muted,
                            onPressed: () {
                              _searchDebounce?.cancel();
                              setState(_search.clear);
                              workbench.setSearch('');
                            },
                          ),
                  ),
                  onSubmitted: (value) {
                    _searchDebounce?.cancel();
                    workbench.setSearch(value.trim());
                  },
                  onChanged: (value) {
                    setState(() {});
                    _debouncedSearch(value);
                  },
                ),
              ),
              if (hasInboxes) _buildInboxFilter(context, workbench),
              IconButton(
                tooltip: '刷新队列',
                constraints:
                    const BoxConstraints.tightFor(width: 44, height: 44),
                onPressed: _refreshingQueue
                    ? null
                    : () => _handleQueueRefresh(workbench),
                icon: AnimatedRotation(
                  turns: _refreshTurns,
                  duration: const Duration(milliseconds: 500),
                  child: const Icon(Icons.refresh_rounded, size: 23),
                ),
              ),
            ]),
          ),
          if (!phone)
            Row(
              children: [
                for (final filter in [
                  QueueFilter.all,
                  QueueFilter.unassigned,
                  QueueFilter.mine,
                  QueueFilter.resolved
                ])
                  _queueTab(workbench, filter),
              ],
            ),
          const Divider(height: 1, thickness: .7, color: Color(0xFFE8EAF1)),
        ],
      ),
    );
  }

  Widget _mobileQueues(WorkbenchController workbench) {
    const filters = [
      QueueFilter.all,
      QueueFilter.unassigned,
      QueueFilter.mine,
      QueueFilter.resolved,
    ];
    return MobileWorkspaceTabs(
      selectedIndex: filters.indexOf(workbench.filter),
      onSelected: (index) {
        FocusScope.of(context).unfocus();
        HapticFeedback.selectionClick();
        if (_scroll.hasClients) _scroll.jumpTo(0);
        workbench.setFilter(filters[index]);
      },
      specs: [
        LuminousSegmentedTabSpec(
          label: QueueFilter.all.label,
          icon: Icons.forum_rounded,
          glyph: KeenChatGlyph.messages,
          palette: KeenChatIconPalettes.inbox,
        ),
        LuminousSegmentedTabSpec(
          label: QueueFilter.unassigned.label,
          icon: Icons.schedule_rounded,
          palette: KeenChatIconPalettes.warning,
          badge: workbench.receptionWaiting > 0 ? '${workbench.receptionWaiting}' : null,
        ),
        LuminousSegmentedTabSpec(
          label: QueueFilter.mine.label,
          icon: Icons.person_rounded,
          glyph: KeenChatGlyph.profile,
          palette: KeenChatIconPalettes.overview,
          badge: workbench.unread > 0 ? '${workbench.unread}' : null,
        ),
        LuminousSegmentedTabSpec(
          label: QueueFilter.resolved.label,
          icon: Icons.check_circle_outline_rounded,
          glyph: KeenChatGlyph.resolve,
          palette: KeenChatIconPalettes.groups,
        ),
      ],
    );
  }

  Widget _queueTab(WorkbenchController workbench, QueueFilter filter) {
    final selected = workbench.filter == filter;
    final count = switch (filter) {
      QueueFilter.unassigned => workbench.receptionWaiting,
      QueueFilter.mine => workbench.unread,
      _ => 0,
    };
    return Expanded(
      flex: filter == QueueFilter.unassigned ? 6 : 5,
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () {
            FocusScope.of(context).unfocus();
            HapticFeedback.selectionClick();
            if (_scroll.hasClients) _scroll.jumpTo(0);
            workbench.setFilter(filter);
          },
          child: SizedBox(
            height: 46,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(filter.label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color:
                                selected ? RelayTheme.blue : RelayTheme.muted,
                          )),
                      if (count > 0) ...[
                        const SizedBox(width: 4),
                        Badge(
                          backgroundColor: filter == QueueFilter.unassigned
                              ? const Color(0xFFDB530C)
                              : RelayTheme.blue,
                          label: Text(count > 99 ? '99+' : '$count'),
                        ),
                      ],
                    ]),
                  ),
                ),
                if (selected)
                  Positioned(
                      bottom: 0,
                      child: Container(
                        width: 26,
                        height: 3,
                        decoration: BoxDecoration(
                            color: RelayTheme.blue,
                            borderRadius: BorderRadius.circular(3)),
                      )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 触发移动端队列刷新并提供至少 280ms 的旋转加载视觉反馈。
  Future<void> _handleQueueRefresh(WorkbenchController workbench) async {
    if (_refreshingQueue) return;
    setState(() {
      _refreshingQueue = true;
      _refreshTurns += 1;
    });
    final startedAt = DateTime.now();
    try {
      await workbench.refreshConversations();
    } finally {
      final elapsed = DateTime.now().difference(startedAt);
      const minSpin = Duration(milliseconds: 280);
      if (elapsed < minSpin) {
        await Future<void>.delayed(minSpin - elapsed);
      }
      if (mounted) {
        setState(() => _refreshingQueue = false);
      }
    }
  }

  Widget _buildInboxFilter(
      BuildContext context, WorkbenchController workbench) {
    final selected = workbench.inboxFilter;
    final active =
        widget.session.inboxes.where((i) => i.id == selected).firstOrNull;
    // PopupMenuButton 把 null 当作关闭，全部入口用空串显式清除筛选。
    return PopupMenuButton<String>(
      initialValue: selected ?? '',
      tooltip: active == null ? '入口筛选' : '当前入口：${active.name}',
      icon: Icon(Icons.filter_alt_outlined,
          color: selected == null ? RelayTheme.muted : RelayTheme.blue),
      onSelected: (val) => workbench.setInboxFilter(val.isEmpty ? null : val),
      itemBuilder: (ctx) => [
        const PopupMenuItem(value: '', child: Text('全部客服入口')),
        for (final inbox in widget.session.inboxes)
          PopupMenuItem(value: inbox.id, child: Text(inbox.name)),
      ],
    );
  }

  Widget _buildListBody(BuildContext context, WorkbenchController workbench) {
    if (workbench.loadingList && workbench.conversations.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          valueColor: AlwaysStoppedAnimation<Color>(RelayTheme.blue),
        ),
      );
    }

    if (workbench.listError != null && workbench.conversations.isEmpty) {
      return _buildEmptyState(
        icon: Icons.cloud_off_rounded,
        title: '无法加载会话',
        message: workbench.listError!,
        actionLabel: '重新加载',
        onAction: () => workbench.refreshConversations(),
      );
    }

    if (workbench.conversations.isEmpty) {
      final canOpenKnowledge = widget.onOpenKnowledge != null &&
          workbench.search.isEmpty &&
          workbench.filter == QueueFilter.mine;
      return _buildEmptyState(
        icon: workbench.search.isNotEmpty
            ? Icons.search_off_rounded
            : Icons.forum_outlined,
        title: workbench.search.isNotEmpty
            ? '未搜索到相关会话'
            : switch (workbench.filter) {
                QueueFilter.mine => '暂无进行中的会话',
                QueueFilter.unassigned => '待接待队列已清空',
                QueueFilter.all => '暂无会话',
                QueueFilter.resolved => '还没有已结束的会话',
              },
        message: workbench.search.isNotEmpty
            ? '可尝试切换搜索词，或点「已结束」查看接待记录。'
            : workbench.filter == QueueFilter.mine
                ? '新客户进线后将出现在待接待列表，接单后即可开始沟通。'
                : workbench.filter == QueueFilter.resolved
                    ? '标记解决的会话会归档在这里，点开可查看完整记录。'
                    : '有新客户接入时会实时通知您。',
        actionLabel: canOpenKnowledge ? '查看知识库' : null,
        onAction: canOpenKnowledge ? widget.onOpenKnowledge : null,
      );
    }

    return RefreshIndicator(
      color: RelayTheme.blue,
      onRefresh: () async {
        HapticFeedback.mediumImpact();
        await workbench.refreshConversations();
      },
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: workbench.conversations.length,
        separatorBuilder: (_, __) => const Divider(
          height: 1,
          thickness: 0.6,
          indent: 72,
          endIndent: 14,
          color: Color(0xFFEDF2F7),
        ),
        itemBuilder: (context, index) {
          final conversation = workbench.conversations[index];
          return _MobileConversationCell(
            conversation: conversation,
            currentAgentId: widget.session.agent?.id ?? '',
            onTap: () {
              HapticFeedback.selectionClick();
              workbench.select(conversation.id);
            },
            onAction: (action) => _handleCellAction(conversation, action),
          );
        },
      ),
    );
  }

  void _handleCellAction(Conversation conversation, String action) {
    switch (action) {
      case 'resolve':
        widget.workbench.select(conversation.id);
        widget.workbench.setStatus('RESOLVED');
      case 'priority':
        final next = conversation.priority >= 2 ? 0 : 2;
        widget.workbench.select(conversation.id);
        widget.workbench.setPriority(next);
      case 'copy_id':
        Clipboard.setData(ClipboardData(text: conversation.id));
        showDeskNotice(context, '已复制会话 ID', icon: Icons.check_rounded);
    }
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: isDark
                    ? theme.colorScheme.surfaceContainerHighest
                    : const Color(0xFFEBF1FF),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: RelayTheme.blue),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: isDark ? theme.colorScheme.onSurface : RelayTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: isDark ? theme.colorScheme.outline : RelayTheme.muted,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: RelayTheme.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
                child: Text(actionLabel, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 移动端专属会话单元格（Cell）：
/// 契合手机触摸屏高频点击习惯，高信息辨识度，支持长按菜单。
class _MobileConversationCell extends StatelessWidget {
  const _MobileConversationCell({
    required this.conversation,
    required this.currentAgentId,
    required this.onTap,
    required this.onAction,
  });

  final Conversation conversation;
  final String currentAgentId;
  final VoidCallback onTap;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final unread = conversation.agentUnread > 0;
    final isWaiting = conversation.isUnassigned;

    final lastMessage = conversation.lastMessagePreview.isEmpty
        ? '暂无消息'
        : conversation.lastMessagePreview;

    return Material(
      color: isDark ? theme.colorScheme.surface : Colors.white,
      child: InkWell(
        onTap: onTap,
        onLongPress: () => _showActionSheet(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 头像与来源渠道指示
              _buildAvatar(context),
              const SizedBox(width: 12),
              // 主体内容
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 第一行：客户名称 + 优先级旗帜 + 发送时间
                    Row(
                      children: [
                        if (conversation.priority > 0) ...[
                          Icon(
                            Icons.flag_rounded,
                            size: 14,
                            color: conversation.priority >= 2
                                ? const Color(0xFFEF4444)
                                : const Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 3),
                        ],
                        Expanded(
                          child: Text(
                            conversation.title.isNotEmpty
                                ? conversation.title
                                : '访客 ${conversation.id.substring(0, 4)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w600,
                              color: isDark
                                  ? theme.colorScheme.onSurface
                                  : RelayTheme.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          relativeTime(conversation.lastMessageAt ??
                              conversation.updatedAt),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: unread
                                ? RelayTheme.blue
                                : (isDark
                                    ? theme.colorScheme.outline
                                    : RelayTheme.muted),
                            fontWeight:
                                unread ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    // 第二行：状态标签 + 消息预览 + 未读角标
                    Row(
                      children: [
                        if (isWaiting) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1.5),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF4E5),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: const Color(0xFFFFD8A8),
                                width: 0.6,
                              ),
                            ),
                            child: const Text(
                              '待接待',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFD97706),
                              ),
                            ),
                          ),
                        ] else if (conversation.isResolved) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1.5),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6FAF3),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: const Color(0xFF96F2D7),
                                width: 0.6,
                              ),
                            ),
                            child: const Text(
                              '已结束',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: RelayTheme.teal,
                              ),
                            ),
                          ),
                        ] else if (conversation.assigneeId != currentAgentId &&
                            conversation.assigneeName.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1.5),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? theme.colorScheme.surfaceContainerHighest
                                  : const Color(0xFFF1F3F7),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              conversation.assigneeName,
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark
                                    ? theme.colorScheme.outline
                                    : RelayTheme.muted,
                              ),
                            ),
                          ),
                        ],
                        Expanded(
                          child: Text(
                            lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: unread
                                  ? (isDark
                                      ? theme.colorScheme.onSurface
                                      : const Color(0xFF2C3E55))
                                  : (isDark
                                      ? theme.colorScheme.outline
                                      : RelayTheme.muted),
                            ),
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: 8),
                          _buildUnreadBadge(conversation.agentUnread),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(BuildContext context) {
    final name = conversation.visitorName.trim();
    final letter = name.isNotEmpty
        ? name.characters.first
        : (conversation.title.isNotEmpty
            ? conversation.title.characters.first
            : '客');

    // 来源渠道小图标
    final sourceIcon = switch (conversation.source.toLowerCase()) {
      'wechat' || 'wx' => Icons.chat_bubble_outline_rounded,
      'app' || 'mobile' => Icons.phone_android_rounded,
      _ => Icons.language_rounded,
    };

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFE9F0FF), Color(0xFFD4E2FF)],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: RelayTheme.blue.withAlpha(25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            letter,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: RelayTheme.blue,
            ),
          ),
        ),
        // 来源图标胶囊
        Positioned(
          right: -3,
          bottom: -3,
          child: Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(20),
                  blurRadius: 3,
                ),
              ],
            ),
            child: Icon(
              sourceIcon,
              size: 11,
              color: RelayTheme.blue,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnreadBadge(int count) {
    final text = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFFF3B30),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF3B30).withAlpha(80),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  void _showActionSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  conversation.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              const Divider(height: 1),
              if (!conversation.isResolved)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline,
                      color: RelayTheme.teal),
                  title: const Text('标记解决'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onAction('resolve');
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.flag_outlined,
                  color: conversation.priority >= 2
                      ? const Color(0xFFEF4444)
                      : const Color(0xFFF59E0B),
                ),
                title: Text(conversation.priority >= 2 ? '取消高优先' : '设为高优先'),
                onTap: () {
                  Navigator.pop(ctx);
                  onAction('priority');
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('复制会话 ID'),
                onTap: () {
                  Navigator.pop(ctx);
                  onAction('copy_id');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
