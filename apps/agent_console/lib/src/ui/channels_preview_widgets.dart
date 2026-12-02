import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 渠道聊天窗口的实时效果预览舞台，支持桌面端与移动端视图切换。
///
/// 预览区根据左侧编辑中的窗口标题、服务说明、快捷方式、欢迎图文卡片与底部菜单实时刷新，
/// 让管理员在保存前直观核对访客端展示效果。
class ChannelLivePreviewStage extends StatefulWidget {
  const ChannelLivePreviewStage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.quickLinks,
    required this.cards,
    required this.menuItems,
  });

  /// 聊天窗口标题。
  final String title;

  /// 聊天窗口服务副标题。
  final String subtitle;

  /// 输入框上方的快捷方式列表。
  final List<Map<String, dynamic>> quickLinks;

  /// 欢迎区展示的图文卡片列表。
  final List<Map<String, dynamic>> cards;

  /// 聊天底部自定义菜单列表。
  final List<Map<String, dynamic>> menuItems;

  @override
  State<ChannelLivePreviewStage> createState() =>
      _ChannelLivePreviewStageState();
}

class _ChannelLivePreviewStageState extends State<ChannelLivePreviewStage> {
  bool _mobileMode = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final displayTitle = widget.title.trim().isEmpty
        ? AppLocale.tr('在线客服', 'Live Support')
        : widget.title.trim();
    final displaySubtitle = widget.subtitle.trim().isEmpty
        ? AppLocale.tr('通常 1 分钟内回复', 'Typically replies in a minute')
        : widget.subtitle.trim();

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.55)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF635BFF).withOpacity(0.05),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                AppLocale.tr('实时效果预览', 'Live Preview'),
                style: RelayTheme.uiText(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4FA),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _modePill(
                      label: AppLocale.tr('桌面端', 'Desktop'),
                      active: !_mobileMode,
                      onTap: () => setState(() => _mobileMode = false),
                    ),
                    _modePill(
                      label: AppLocale.tr('移动端', 'Mobile'),
                      active: _mobileMode,
                      onTap: () => setState(() => _mobileMode = true),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF7EFEF),
                  Color(0xFFEBE8FF),
                  Color(0xFFE8F1FF),
                ],
              ),
            ),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: _mobileMode ? 286 : 340,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(_mobileMode ? 24 : 16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF312E81).withOpacity(0.14),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _widgetHeader(displayTitle, displaySubtitle),
                    Container(
                      color: const Color(0xFFFAF9FF),
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Text(
                              AppLocale.tr('今日', 'Today'),
                              style: RelayTheme.uiText(
                                fontSize: 10.5,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _welcomeBubble(),
                          if (widget.quickLinks.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final item
                                    in widget.quickLinks.take(4))
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFFD9DDFF),
                                      ),
                                    ),
                                    child: Text(
                                      asString(item['title']),
                                      style: RelayTheme.uiText(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFF4F46E5),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          if (widget.cards.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _previewRichCard(widget.cards.first),
                          ],
                        ],
                      ),
                    ),
                    _composerPreview(),
                    if (widget.menuItems.isNotEmpty) _menuBarPreview(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modePill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: RelayTheme.uiText(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? const Color(0xFF1E293B) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  Widget _widgetHeader(String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.22),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.support_agent_rounded,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RelayTheme.uiText(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF4ADE80),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RelayTheme.uiText(
                          fontSize: 11,
                          color: Colors.white.withOpacity(0.88),
                        ),
                      ),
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

  Widget _welcomeBubble() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF635BFF).withOpacity(0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.chat_bubble_rounded,
            size: 13,
            color: Color(0xFF635BFF),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
              border: Border.all(color: const Color(0xFFECEEF8)),
            ),
            child: Text(
              AppLocale.tr(
                '您好！欢迎咨询，请问有什么可以帮您？',
                'Hi there! How can we help you today?',
              ),
              style: RelayTheme.uiText(
                fontSize: 11.5,
                height: 1.5,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewRichCard(Map<String, dynamic> card) {
    final title = asString(card['title']);
    final desc = asString(card['description']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7F5)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFF1EFFF),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.article_outlined,
              size: 17,
              color: Color(0xFF635BFF),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? AppLocale.tr('服务卡片', 'Service Card') : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RelayTheme.uiText(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RelayTheme.uiText(
                      fontSize: 10.5,
                      height: 1.4,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Icon(
            Icons.arrow_forward_rounded,
            size: 14,
            color: Color(0xFF635BFF),
          ),
        ],
      ),
    );
  }

  Widget _composerPreview() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF1F3F9))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              AppLocale.tr('输入消息...', 'Write a message...'),
              style: RelayTheme.uiText(
                fontSize: 11.5,
                color: const Color(0xFF94A3B8),
              ),
            ),
          ),
          const Icon(Icons.sentiment_satisfied_outlined,
              size: 16, color: Color(0xFF94A3B8)),
          const SizedBox(width: 8),
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.send_rounded, size: 13, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _menuBarPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FD),
        border: Border(top: BorderSide(color: Color(0xFFECEEF8))),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final item in widget.menuItems.take(3))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE2E7FF)),
              ),
              child: Text(
                asString(item['title']),
                style: RelayTheme.uiText(
                  fontSize: 10.5,
                  color: const Color(0xFF475569),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 入口历史会话弹窗，用于查看指定客服入口最近 100 条会话及单条会话完整消息。
class ChannelHistoryDialog extends StatefulWidget {
  const ChannelHistoryDialog({
    super.key,
    required this.api,
    required this.inboxId,
    required this.inboxName,
  });

  final TongYuApi api;
  final String inboxId;
  final String inboxName;

  @override
  State<ChannelHistoryDialog> createState() => _ChannelHistoryDialogState();
}

class _ChannelHistoryDialogState extends State<ChannelHistoryDialog> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result =
          await widget.api.adminGet('inboxes/${widget.inboxId}/conversations');
      if (mounted) {
        setState(() {
          _items = asMapList(result['items']);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              AppLocale.tr(
                '${widget.inboxName} · 历史会话',
                '${widget.inboxName} · Conversations',
              ),
            ),
          ),
          IconButton(
            tooltip: AppLocale.tr('刷新', 'Refresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        height: 460,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Text(_error!, style: TextStyle(color: scheme.error)))
                : _items.isEmpty
                    ? Center(
                        child: Text(
                          AppLocale.tr('此渠道还没有访客会话', 'No conversations yet'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final m = _items[index];
                          final name = asString(m['visitorName']);
                          final preview = asString(m['lastMessagePreview']);
                          final assignee = asString(m['assigneeName']);
                          final statusText = m['status'] == 'RESOLVED'
                              ? AppLocale.tr('已结束', 'Resolved')
                              : AppLocale.tr('进行中', 'Active');
                          return Material(
                            color: scheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: scheme.outlineVariant),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (_) => _ConversationTranscriptDialog(
                                  api: widget.api,
                                  inboxId: widget.inboxId,
                                  conversationId: asString(m['id']),
                                  visitorName: name,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Icon(Icons.person_outline_rounded,
                                        size: 18,
                                        color: scheme.onSurfaceVariant),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name.isEmpty
                                                ? AppLocale.tr('访客', 'Visitor')
                                                : name,
                                            style: RelayTheme.uiText(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (preview.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              preview,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: RelayTheme.uiText(
                                                fontSize: 12,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                          Text(
                                            '${m['source']} · ${assignee.isEmpty ? AppLocale.tr('待分配', 'Unassigned') : assignee} · $statusText',
                                            style: RelayTheme.uiText(
                                              fontSize: 11,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded,
                                        size: 18,
                                        color: scheme.onSurfaceVariant),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocale.tr('关闭', 'Close')),
        ),
      ],
    );
  }
}

/// 单条会话的历史消息详情弹窗，支持按游标分页加载。
class _ConversationTranscriptDialog extends StatefulWidget {
  const _ConversationTranscriptDialog({
    required this.api,
    required this.inboxId,
    required this.conversationId,
    required this.visitorName,
  });

  final TongYuApi api;
  final String inboxId;
  final String conversationId;
  final String visitorName;

  @override
  State<_ConversationTranscriptDialog> createState() =>
      _ConversationTranscriptDialogState();
}

class _ConversationTranscriptDialogState
    extends State<_ConversationTranscriptDialog> {
  final List<ChatMessage> _messages = [];
  bool _loading = false;
  bool _hasMore = true;
  int _cursor = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.channelMessages(
        widget.inboxId,
        widget.conversationId,
        after: _cursor,
      );
      if (!mounted) return;
      setState(() {
        final ids = _messages.map((m) => m.id).toSet();
        _messages.addAll(page.items.where((m) => !ids.contains(m.id)));
        _cursor = page.lastSequence;
        _hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleName = widget.visitorName.trim().isEmpty
        ? AppLocale.tr('访客', 'Visitor')
        : widget.visitorName.trim();
    return AlertDialog(
      title: Text(AppLocale.tr('$titleName 的消息', '$titleName Messages')),
      content: SizedBox(
        width: 620,
        height: 460,
        child: Column(
          children: [
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Expanded(
              child: ListView(
                children: [
                  for (final m in _messages)
                    ListTile(
                      dense: true,
                      title: Text(
                        m.deletedAt != null
                            ? AppLocale.tr('消息已撤回', 'Message recalled')
                            : m.content.isNotEmpty
                                ? m.content
                                : '[${m.messageType}]',
                      ),
                      subtitle: Text(
                        '${m.senderType == 'VISITOR' ? AppLocale.tr('访客', 'Visitor') : m.senderName.isEmpty ? AppLocale.tr('客服助手', 'Assistant') : m.senderName}${m.isPrivate ? AppLocale.tr(' · 内部备注', ' · Internal Note') : ''} · ${m.createdAt}',
                      ),
                    ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (!_loading && _messages.isEmpty && _error == null)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(AppLocale.tr('还没有消息', 'No messages yet')),
                      ),
                    ),
                ],
              ),
            ),
            if (!_loading && (_hasMore || _error != null))
              TextButton(
                onPressed: _load,
                child: Text(
                  _error == null
                      ? AppLocale.tr('加载更多消息', 'Load More')
                      : AppLocale.tr('重试', 'Retry'),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocale.tr('关闭', 'Close')),
        ),
      ],
    );
  }
}
