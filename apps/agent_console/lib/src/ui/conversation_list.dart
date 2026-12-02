import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';

import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';

/// The left pane of the workbench: which conversations to work on.
///
/// The order the server returns is deliberate and preserved here — priority
/// first, then most recent activity — because that is the order an agent should
/// work in. The console never re-sorts the queue on the client.
class ConversationListPanel extends StatefulWidget {
  const ConversationListPanel({
    super.key,
    required this.workbench,
    required this.session,
    this.onOpenKnowledge,
  });

  final WorkbenchController workbench;
  final SessionController session;

  /// 空态「打开知识库」：仅在有真实工作台分区时传入。
  final VoidCallback? onOpenKnowledge;

  @override
  State<ConversationListPanel> createState() => _ConversationListPanelState();
}

class _ConversationListPanelState extends State<ConversationListPanel> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _searchDebounce;
  Timer? _queueFlashTimer;
  int _receptionQueueRequest = 0;
  bool _queueFlash = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _queueFlashTimer?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 切到待接待时给一次看得见的反馈：滚回顶部 + 列表底色闪一下。
  /// 「全部」和「待接待」的内容经常一模一样，只换 tab 高亮的话，点「查看待接待」
  /// 和什么都没发生没区别。
  void _flashQueueChange() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(0);
    });
    _queueFlashTimer?.cancel();
    _queueFlash = true;
    _queueFlashTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _queueFlash = false);
    });
  }

  /// Pulls the next page when the agent nears the bottom. The queue is capped at
  /// the requested page size server-side, so scrolling is what turns "the newest
  /// fifty" into "the whole backlog".
  void _onScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    final remaining =
        _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining < 320 && !widget.workbench.loadingList) {
      // The controller's fetch is already idempotent and de-duplicated; asking
      // again near the bottom is cheaper than tracking a page cursor here.
      widget.workbench.refreshConversations(silent: true);
    }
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
          _flashQueueChange();
        }
        final multiInbox = widget.session.inboxes.length > 1;
        final dark = theme.brightness == Brightness.dark;
        return ColoredBox(
          color: dark ? theme.colorScheme.surface : Colors.white,
          child: Column(
            children: <Widget>[
              // 顶部胶囊分段筛选与刷新操作。
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: dark
                              ? theme.colorScheme.surfaceContainerHighest
                              : RelayTheme.surfaceLavender,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final entry in const [
                                (QueueFilter.all, '全部'),
                                (QueueFilter.unassigned, '待接待'),
                                (QueueFilter.mine, '我的'),
                                (QueueFilter.resolved, '已结束'),
                              ])
                                _InboxFilterTab(
                                  label: entry.$2,
                                  selected: workbench.filter == entry.$1,
                                  onTap: () => workbench.setFilter(entry.$1),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (workbench.receptionWaiting > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Tooltip(
                          message: '待领取或派给你尚未确认的会话',
                          child: InkWell(
                            onTap: workbench.showReceptionQueue,
                            borderRadius: BorderRadius.circular(8),
                            child: _QueueChip(count: workbench.receptionWaiting),
                          ),
                        ),
                      ),
                    if (workbench.unread > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Tooltip(
                          message: '未读消息 ${workbench.unread} 条',
                          child: _CountPill(count: workbench.unread),
                        ),
                      ),
                    IconButton(
                      tooltip: '刷新',
                      iconSize: 17,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () => workbench.refreshConversations(),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(fontSize: 12.5),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 8),
                          hintText: '搜索客户、内容',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 16),
                          prefixIconConstraints:
                              const BoxConstraints(minWidth: 32, minHeight: 32),
                          filled: true,
                          fillColor: dark
                              ? theme.colorScheme.surfaceContainerLow
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11),
                            borderSide: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11),
                            borderSide: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清除',
                                  iconSize: 16,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _searchDebounce?.cancel();
                                    _search.clear();
                                    widget.workbench.setSearch('');
                                    setState(() {});
                                  },
                                ),
                        ),
                        onSubmitted: (value) {
                          _searchDebounce?.cancel();
                          widget.workbench.setSearch(value.trim());
                        },
                        onChanged: (value) {
                          setState(() {});
                          _debouncedSearch(value);
                        },
                      ),
                    ),
                    if (multiInbox) ...[
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 108,
                        child: DropdownButtonFormField<String?>(
                          value: workbench.inboxFilter,
                          isDense: true,
                          isExpanded: true,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: dark
                                ? theme.colorScheme.surfaceContainerLow
                                : Colors.white,
                            prefixIcon:
                                const Icon(Icons.inbox_outlined, size: 16),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                          ),
                          items: <DropdownMenuItem<String?>>[
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text(
                                '全部客服入口',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final inbox in widget.session.inboxes)
                              DropdownMenuItem<String?>(
                                value: inbox.id,
                                child: Text(
                                  inbox.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) => workbench.setInboxFilter(value),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  color: _queueFlash
                      ? const Color(0xFFFFF6E9)
                      : Colors.transparent,
                  child: _body(theme),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// A short debounce: the server searches, so one request per keystroke would
  /// be wasteful, but the agent should still see results while typing.
  void _debouncedSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) {
        widget.workbench.setSearch(value);
      }
    });
  }

  @override
  void deactivate() {
    _searchDebounce?.cancel();
    super.deactivate();
  }

  Widget _body(ThemeData theme) {
    final workbench = widget.workbench;
    if (workbench.loadingList && workbench.conversations.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (workbench.listError != null && workbench.conversations.isEmpty) {
      return _Notice(
        icon: Icons.cloud_off_outlined,
        title: '无法加载会话',
        message: workbench.listError!,
        actionLabel: '重试',
        onAction: () => workbench.refreshConversations(),
      );
    }
    if (workbench.conversations.isEmpty) {
      final canOpenKnowledge = widget.onOpenKnowledge != null &&
          workbench.search.isEmpty &&
          workbench.filter == QueueFilter.mine;
      return _Notice(
        icon: Icons.inbox_outlined,
        title: workbench.search.isNotEmpty
            ? '没有找到相关会话'
            : switch (workbench.filter) {
                QueueFilter.mine => '暂无进行中的会话',
                QueueFilter.unassigned => '待接待队列是空的',
                QueueFilter.all => '没有符合条件的会话',
                QueueFilter.resolved => '还没有已结束的会话',
              },
        message: workbench.search.isNotEmpty
            ? '搜索只覆盖当前这一档。要查已经结束的接待，点「已结束」。'
            : workbench.filter == QueueFilter.mine
                ? '新客户进线后会出现在待接待列表。也可以先整理知识库。'
                : workbench.filter == QueueFilter.resolved
                    ? '标记解决的会话会归档在这里，点开可查看完整记录。'
                    : '有新会话时会实时出现在这里。',
        actionLabel: canOpenKnowledge ? '打开知识库' : null,
        onAction: canOpenKnowledge ? widget.onOpenKnowledge : null,
      );
    }
    return RefreshIndicator(
      onRefresh: () => workbench.refreshConversations(),
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        itemCount: workbench.conversations.length,
        itemBuilder: (context, index) {
          final conversation = workbench.conversations[index];
          return Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: _ConversationRow(
                conversation: conversation,
                selected: conversation.id == workbench.selectedId,
                agentId: widget.session.agent?.id ?? '',
                onTap: () => workbench.select(conversation.id),
              ));
        },
      ),
    );
  }
}

/// 会话队列悬浮卡片行。
///
/// 采用 14px 圆角纯白卡片与柔和阴影呈现会话摘要，选中态使用薰衣草底色与左侧品牌色条突出。
class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.conversation,
    required this.selected,
    required this.agentId,
    required this.onTap,
  });

  final Conversation conversation;
  final bool selected;
  final String agentId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final unread = conversation.agentUnread > 0;
    final preview = conversation.lastMessagePreview.isEmpty
        ? '暂无消息'
        : conversation.lastMessagePreview;
    final sub = [
      if (conversation.isUnassigned)
        '待接待'
      else if (conversation.assigneeId != agentId &&
          conversation.assigneeName.isNotEmpty)
        conversation.assigneeName,
      if (conversation.isResolved) '已结束',
      preview,
    ].join(' · ');

    final cardBg = selected
        ? (dark ? const Color(0xFF1F2740) : const Color(0xFFF2F3FF))
        : (dark ? const Color(0xFF1A202E) : Colors.white);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? scheme.primary.withAlpha(dark ? 110 : 72)
                  : (dark
                      ? scheme.outlineVariant.withAlpha(90)
                      : const Color(0xFFECEFFA)),
            ),
            boxShadow: dark
                ? null
                : [
                    BoxShadow(
                      color: selected
                          ? scheme.primary.withAlpha(18)
                          : const Color(0xFF131B2E).withAlpha(8),
                      blurRadius: selected ? 14 : 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: selected ? 3.5 : 0,
                    color: scheme.primary,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(11, 11, 11, 11),
                      child: Row(
                        children: <Widget>[
                          _Avatar(
                            name: conversation.visitorName,
                            seed: conversation.visitorId,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    if (conversation.priority > 0) ...<Widget>[
                                      Icon(
                                        Icons.flag_rounded,
                                        size: 13,
                                        color: conversation.priority >= 2
                                            ? scheme.error
                                            : const Color(0xFFF97316),
                                      ),
                                      const SizedBox(width: 3),
                                    ],
                                    Expanded(
                                      child: Text(
                                        conversation.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.bodyMedium?.copyWith(
                                          fontWeight: unread || selected
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          fontSize: 13,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      // 归档行看的是「什么时候结束的」，最后一条消息时间已在预览里。
                                      relativeTime(conversation.closedAt ??
                                          conversation.lastMessageAt ??
                                          conversation.updatedAt),
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: conversation.isUnassigned
                                              ? const Color(0xFFFFF4E5)
                                              : conversation.isResolved
                                                  ? const Color(0xFFF1F5F9)
                                                  : const Color(0xFFEEF0FF),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          conversation.isUnassigned
                                              ? '待接待'
                                              : conversation.isResolved
                                                  ? '已结束'
                                                  : conversation.tags.isNotEmpty
                                                      ? conversation.tags.first
                                                      : conversationSourceLabel(
                                                          conversation.source,
                                                        ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: conversation.isUnassigned
                                                ? const Color(0xFFC2410C)
                                                : conversation.isResolved
                                                    ? const Color(0xFF64748B)
                                                    : RelayTheme.indigo,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (unread)
                                      _CountPill(
                                          count: conversation.agentUnread),
                                  ],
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
            ),
          ),
        ),
      ),
    );
  }
}

/// 国内 IM 常用圆角方形头像（非大圆形）。
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.seed});

  final String name;
  final String seed;

  static const double size = 38;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            RelayTheme.avatarTray(seed),
            Color.lerp(RelayTheme.avatarTray(seed), Colors.white, 0.15)!,
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withOpacity(0.5),
            blurRadius: 0,
            spreadRadius: 1,
            offset: Offset.zero,
          ),
        ],
      ),
      child: Text(
        initials(name),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: RelayTheme.avatarInk(seed),
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onError,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 待接待入口：带文案，避免被误认成未读红点。
class _QueueChip extends StatelessWidget {
  const _QueueChip({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '待接待 $count',
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onTertiaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 收件箱胶囊分段筛选标签。
class _InboxFilterTab extends StatelessWidget {
  const _InboxFilterTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? (dark ? const Color(0xFF283148) : Colors.white)
              : (dark ? const Color(0x00283148) : const Color(0x00FFFFFF)),
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected && !dark
              ? [
                  BoxShadow(
                    color: const Color(0xFF131B2E).withAlpha(12),
                    blurRadius: 6,
                    offset: const Offset(0, 1.5),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// An empty or failed pane. Empty states in a support tool are read hundreds of
/// times a day, so they say what to do next rather than only what is missing.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return WorkspaceEmptyState(
      title: title,
      description: message,
      icon: icon,
      compact: true,
      action: (actionLabel != null && onAction != null)
          ? FilledButton(onPressed: onAction, child: Text(actionLabel!))
          : null,
    );
  }
}
