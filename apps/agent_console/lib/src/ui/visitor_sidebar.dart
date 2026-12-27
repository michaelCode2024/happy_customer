import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/ui/ai_assist_panel.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';

/// The right pane: everything known about the person on the other side.
///
/// Context is what turns a reply into a good reply, and it is exactly what a
/// chat widget cannot show. This panel deliberately leads with the facts an
/// agent needs to identify the customer (name, contact, source) and keeps notes
/// at the bottom, where they are read and written during the conversation.
class VisitorSidebar extends StatefulWidget {
  const VisitorSidebar(
      {super.key,
      required this.workbench,
      this.onAdopt,
      this.showHeader = true});

  final WorkbenchController workbench;
  final ValueChanged<AssistResult>? onAdopt;
  final bool showHeader;

  @override
  State<VisitorSidebar> createState() => _VisitorSidebarState();
}

class _VisitorSidebarState extends State<VisitorSidebar> {
  final _note = TextEditingController();
  final _displayName = TextEditingController();
  final Map<String, String> _noteDrafts = {};
  String? _draftVisitorId;
  List<VisitorNote> _notes = const <VisitorNote>[];
  List<Conversation> _history = const <Conversation>[];
  VisitorProfile? _profile;

  bool get _watchingOnly {
    final conversation = widget.workbench.selected;
    if (conversation == null) {
      return false;
    }
    return conversation.isHeldByOther(widget.workbench.selfId) &&
        !widget.workbench.seesTeam;
  }
  int _loadRevision = 0;
  bool _loading = false;
  bool _savingNote = false;
  String? _loadedVisitorId;
  String? _error;
  bool _sawSessionRating = false;
  String? _sessionRatingKey;
  bool _journeyExpanded = true;
  int _lastPageviewRevision = 0;

  /// 解析浏览器 User-Agent 为简明的中文操作系统与浏览器标签。
  static String _formatDeviceSummary(String ua) {
    final lower = ua.toLowerCase();
    if (lower.isEmpty) return '—';
    final os = lower.contains('iphone') || lower.contains('ipad')
        ? 'iOS'
        : lower.contains('android')
            ? 'Android'
            : lower.contains('mac os') || lower.contains('macintosh')
                ? 'macOS'
                : lower.contains('windows')
                    ? 'Windows'
                    : lower.contains('linux')
                        ? 'Linux'
                        : '桌面/移动设备';
    final browser = lower.contains('edg/')
        ? 'Edge'
        : lower.contains('chrome/') && !lower.contains('edg/')
            ? 'Chrome'
            : lower.contains('safari/') && !lower.contains('chrome/')
                ? 'Safari'
                : lower.contains('firefox/')
                    ? 'Firefox'
                    : lower.contains('micromessenger')
                        ? '微信内置浏览器'
                        : '浏览器';
    return '$os · $browser';
  }

  /// 一键将当前会话转化为客服工单，便于跨班次持续跟进。
  Future<void> _convertConversationToTicket(VisitorProfile visitor) async {
    final conv = widget.workbench.selected;
    if (conv == null) return;
    final subjectCtrl = TextEditingController(
      text: conv.subject.trim().isNotEmpty
          ? conv.subject.trim()
          : '${visitor.label} 的咨询工单',
    );
    final descCtrl = TextEditingController(
      text: widget.workbench.messages
          .where((m) => m.isFromVisitor && !m.isPrivate && !m.isDeleted)
          .take(3)
          .map((m) => m.content)
          .join('\n'),
    );
    String priority = 'NORMAL';
    bool submitting = false;

    final created = await showDialog<SupportTicket>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => LuminousDialog(
          title: '转为工单',
          subtitle: '将当前会话沉淀为结构化工单，关联访客联系方式与对话记录',
          icon: Icons.confirmation_number_rounded,
          palette: KeenChatIconPalettes.groups,
          width: 480,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LuminousFormField(
                label: '工单主题',
                required: true,
                child: TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(hintText: '概括客户核心诉求'),
                ),
              ),
              const SizedBox(height: 12),
              LuminousFormField(
                label: '问题描述',
                child: TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(hintText: '补充关键背景信息…'),
                ),
              ),
              const SizedBox(height: 12),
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
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            LuminousPrimaryButton(
              label: '确认转为工单',
              busy: submitting,
              busyLabel: '提交中…',
              onPressed: submitting
                  ? null
                  : () async {
                      final subject = subjectCtrl.text.trim();
                      if (subject.isEmpty) {
                        showDeskNotice(ctx, '请填写工单主题');
                        return;
                      }
                      setDlgState(() => submitting = true);
                      try {
                        final ticket = await widget.workbench.api.createTicket(
                          conversationId: conv.id,
                          subject: subject,
                          description: descCtrl.text.trim(),
                          priority: priority,
                          contactName: visitor.displayName,
                          contactEmail: visitor.email,
                          contactPhone: visitor.phone,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(ticket);
                      } catch (error) {
                        setDlgState(() => submitting = false);
                        if (ctx.mounted) {
                          showDeskNotice(ctx, '转工单失败：$error',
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

    if (created != null && mounted) {
      showDeskNotice(
        context,
        '已生成工单 ${created.ticketNo}，可在「工单中心」跟进',
        icon: Icons.check_rounded,
      );
    }
  }

  @override
  void dispose() {
    _note.dispose();
    _displayName.dispose();
    super.dispose();
  }

  /// Loads the visitor record, notes and history whenever the open conversation
  /// changes to a different person.
  Future<void> _ensureLoaded(String visitorId) async {
    if (_loadedVisitorId == visitorId) {
      return;
    }
    final revision = ++_loadRevision;
    // 草稿按客户保留，切换后不能把上一位客户的订单信息带到当前客户。
    if (_draftVisitorId != visitorId) {
      if (_draftVisitorId != null) _noteDrafts[_draftVisitorId!] = _note.text;
      _draftVisitorId = visitorId;
      _note.text = _noteDrafts[visitorId] ?? '';
      _displayName.clear();
    }
    _savingNote = false;
    _loadedVisitorId = visitorId;
    _sawSessionRating = false;
    _sessionRatingKey = null;
    _profile = null;
    _notes = const <VisitorNote>[];
    _history = const <Conversation>[];
    _loading = true;
    _error = null;
    try {
      final api = widget.workbench.api;
      final results = await Future.wait(<Future<Object>>[
        api.visitor(visitorId),
        api.notes(visitorId),
        api.visitorConversations(visitorId),
      ]);
      if (!mounted || revision != _loadRevision) {
        return;
      }
      setState(() {
        final profile = results[0] as VisitorProfile;
        // 使用完整客户接口返回的会话数，切换客户时忽略旧请求结果。
        _profile = profile;
        _displayName.text = profile.displayName;
        _notes = results[1] as List<VisitorNote>;
        _history = results[2] as List<Conversation>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || revision != _loadRevision) {
        return;
      }
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<void> _addNote() async {
    final content = _note.text.trim();
    final visitorId = _loadedVisitorId;
    if (content.isEmpty ||
        visitorId == null ||
        _savingNote ||
        widget.workbench.detail?.visitor?.id != visitorId) {
      return;
    }
    final revision = _loadRevision;
    setState(() => _savingNote = true);
    try {
      final note = await widget.workbench.api.addNote(visitorId, content);
      // 已切换客户的回包不能插入当前列表，也不能清除当前正在填写的新草稿。
      if (!mounted ||
          revision != _loadRevision ||
          widget.workbench.detail?.visitor?.id != visitorId) {
        if (_noteDrafts[visitorId]?.trim() == content) {
          _noteDrafts.remove(visitorId);
        }
        return;
      }
      setState(() {
        _notes = <VisitorNote>[note, ..._notes];
        if (_note.text.trim() == content) {
          _note.clear();
          _noteDrafts.remove(visitorId);
        }
        _savingNote = false;
      });
    } catch (error) {
      if (!mounted ||
          revision != _loadRevision ||
          widget.workbench.detail?.visitor?.id != visitorId) {
        return;
      }
      setState(() {
        _error = '$error';
        _savingNote = false;
      });
    }
  }

  Future<void> _saveDisplayName() async {
    final visitorId = _loadedVisitorId;
    final name = _displayName.text.trim();
    if (visitorId == null || name.isEmpty) {
      return;
    }
    try {
      await widget.workbench.api
          .updateVisitor(id: visitorId, displayName: name);
      if (!mounted) {
        return;
      }
      setState(() {
        _loadedVisitorId = null;
        _profile = null;
      });
      await widget.workbench.refreshConversations(silent: true);
      if (!mounted) return;
      showDeskNotice(context, '客户名称已更新', icon: Icons.check_rounded);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.workbench,
      builder: (context, _) {
        final detailVisitor = widget.workbench.detail?.visitor;
        final visitor =
            _profile?.id == detailVisitor?.id ? _profile : detailVisitor;
        if (visitor == null) {
          return const Center(child: Text('暂无可用的客户资料'));
        }
        if (_loadedVisitorId != visitor.id) {
          // Loading is triggered from build so the panel is complete the moment
          // it appears, without the parent having to know this pane exists.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _ensureLoaded(visitor.id),
          );
        } else {
          if (_profile?.id == visitor.id) {
            _noteSessionRating(visitor.id);
          }
          if (widget.workbench.pageviewRevision != _lastPageviewRevision) {
            _lastPageviewRevision = widget.workbench.pageviewRevision;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _refreshAverage(visitor.id),
            );
          }
        }
        final scheme = Theme.of(context).colorScheme;
        final dark = scheme.brightness == Brightness.dark;

        /// 构造客户资料侧栏的 16px 悬浮白卡容器。
        Widget infoCard(Widget child) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF1A202E) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: dark
                      ? scheme.outlineVariant.withAlpha(110)
                      : const Color(0xFFECEFFA),
                ),
                boxShadow: dark
                    ? null
                    : [
                        BoxShadow(
                          color: const Color(0xFF131B2E).withAlpha(10),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: child,
            );

        return ColoredBox(
          color: dark ? scheme.surface : RelayTheme.pageBg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showHeader)
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: dark ? scheme.surface : Colors.white,
                    border: Border(
                        bottom: BorderSide(color: scheme.outlineVariant)),
                  ),
                  child: Text(
                    '客户资料',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                  children: <Widget>[
                    infoCard(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _header(context, visitor),
                          if (widget.workbench.selected?.tags.isNotEmpty ??
                              false) ...[
                            const SizedBox(height: 12),
                            Wrap(spacing: 6, runSpacing: 6, children: [
                              for (final tag in widget.workbench.selected!.tags)
                                Chip(
                                    label: Text(tag),
                                    visualDensity: VisualDensity.compact),
                            ]),
                          ],
                          const SizedBox(height: 12),
                          _facts(context, visitor),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: LuminousPrimaryButton(
                              label: '转为工单',
                              onPressed: _watchingOnly
                                  ? null
                                  : () => unawaited(
                                        _convertConversationToTicket(visitor),
                                      ),
                            ),
                          ),
                          if (widget.workbench.detail?.conversation.id ==
                                  widget.workbench.selectedId &&
                              widget.workbench.detail?.rating != null) ...[
                            const SizedBox(height: 12),
                            _sessionRating(
                                context, widget.workbench.detail!.rating!),
                          ],
                        ],
                      ),
                    ),
                    _buildJourneyCard(context, visitor, infoCard),
                    if (_filteredBusinessAttributes(visitor).isNotEmpty)
                      infoCard(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _sectionTitle(
                              context,
                              '业务扩展字段',
                              icon: Icons.tune_rounded,
                              palette: KeenChatIconPalettes.analytics,
                            ),
                            const SizedBox(height: 8),
                            for (final entry
                                in _filteredBusinessAttributes(visitor).entries)
                              _factRow(
                                context,
                                Icons.label_outline_rounded,
                                entry.key,
                                _renderValue(entry.value),
                              ),
                          ],
                        ),
                      ),
                    infoCard(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionTitle(
                            context,
                            '显示名称',
                            icon: Icons.badge_outlined,
                            palette: KeenChatIconPalettes.overview,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _displayName,
                            readOnly: _watchingOnly,
                            decoration: InputDecoration(
                              labelText: '昵称',
                              suffixIcon: IconButton(
                                tooltip: '保存',
                                icon: const Icon(Icons.check_rounded),
                                onPressed:
                                    _watchingOnly ? null : _saveDisplayName,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    infoCard(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionTitle(
                            context,
                            '内部备注',
                            count: _notes.length,
                            icon: Icons.sticky_note_2_outlined,
                            palette: KeenChatIconPalettes.warning,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _note,
                            readOnly: _watchingOnly,
                            minLines: 2,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText: _watchingOnly
                                  ? '已交给其他客服，只能查看'
                                  : '记录只有同事可见的信息：订单号、承诺、投诉背景…',
                              suffixIcon: IconButton(
                                tooltip: '添加备注',
                                icon: _savingNote
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.add_comment_outlined),
                                onPressed: _watchingOnly ? null : _addNote,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                _error!,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color:
                                          Theme.of(context).colorScheme.error,
                                    ),
                              ),
                            ),
                          if (_loading && _notes.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            ),
                          for (final note in _notes) _NoteRow(note: note),
                        ],
                      ),
                    ),
                    if (widget.onAdopt != null &&
                        widget.workbench.messages.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: AiAssistPanel(
                          api: widget.workbench.api,
                          conversationId: widget.workbench.selected!.id,
                          messages: widget.workbench.messages,
                          onAdopt: widget.onAdopt!,
                        ),
                      ),
                    infoCard(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionTitle(
                            context,
                            '历史会话',
                            count: _history.length,
                            icon: Icons.history_rounded,
                            palette: KeenChatIconPalettes.inbox,
                          ),
                          const SizedBox(height: 6),
                          for (final conversation in _history)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: Text(
                                conversation.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${relativeTime(conversation.lastMessageAt ?? conversation.createdAt)} · '
                                '${_statusLabel(conversation.status)}',
                              ),
                              onTap: conversation.id ==
                                      widget.workbench.selectedId
                                  ? null
                                  : () =>
                                      widget.workbench.select(conversation.id),
                              trailing: conversation.id ==
                                      widget.workbench.selectedId
                                  ? const Icon(Icons.arrow_left, size: 16)
                                  : null,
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
    );
  }

  /// 资料已经打开后才到达的评分，要重新取平均分。打开当下已有的分数由客户接口带上。
  void _noteSessionRating(String visitorId) {
    if (_profile?.id != visitorId) {
      return;
    }
    final detail = widget.workbench.detail;
    final rating = detail?.rating;
    final key = detail?.conversation.id == widget.workbench.selectedId &&
            rating != null
        ? '${detail!.conversation.id}:${rating.score}:${rating.createdAt?.millisecondsSinceEpoch}'
        : null;
    if (!_sawSessionRating) {
      _sawSessionRating = true;
      _sessionRatingKey = key;
      return;
    }
    if (key == null || key == _sessionRatingKey) {
      return;
    }
    _sessionRatingKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _loadedVisitorId == visitorId) {
        unawaited(_refreshAverage(visitorId));
      }
    });
  }

  Future<void> _refreshAverage(String visitorId) async {
    try {
      final profile = await widget.workbench.api.visitor(visitorId);
      if (!mounted || _loadedVisitorId != visitorId) {
        return;
      }
      setState(() => _profile = profile);
    } catch (_) {
      // 平均分刷新失败时保留已显示的资料，本次评分仍在会话详情里。
    }
  }

  Widget _sessionRating(BuildContext context, ConversationRating rating) {
    final theme = Theme.of(context);
    final comment = rating.comment?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sectionTitle(context, '本次评价'),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            for (var star = 1; star <= 5; star++)
              Icon(
                star <= rating.score
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                size: 18,
                color: const Color(0xFFF59E0B),
              ),
            const SizedBox(width: 8),
            Text('${rating.score} 星', style: theme.textTheme.bodyMedium),
          ],
        ),
        if (comment != null && comment.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(comment, style: theme.textTheme.bodySmall),
        ],
        if (rating.createdAt != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            relativeTime(rating.createdAt),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// 渲染访客资料顶部头像、名称与客户编号，在卡片全宽内水平居中对齐。
  Widget _header(BuildContext context, VisitorProfile visitor) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      RelayTheme.avatarTray(visitor.id),
                      Color.lerp(
                          RelayTheme.avatarTray(visitor.id), Colors.white, 0.12)!,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF635BFF).withAlpha(28),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]),
              child: Text(initials(visitor.label),
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: RelayTheme.avatarInk(visitor.id)))),
          const SizedBox(height: 10),
          Text(
            visitor.label,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
              visitor.externalId.isEmpty
                  ? '客户编号 · ${shortId(visitor.id)}'
                  : 'ID · ${visitor.externalId}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: dark
                ? theme.colorScheme.outlineVariant.withAlpha(110)
                : const Color(0xFFEEF1FF),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  /// 过滤掉系统内部技术字段，仅保留租户自定义业务属性。
  static Map<String, dynamic> _filteredBusinessAttributes(
      VisitorProfile visitor) {
    const technicalKeys = <String>{
      'lastip',
      'cfcountry',
      'country',
      'useragent',
      'pageurl',
      'pagetitle',
      'referrer',
      'referer',
      'locale',
      'language',
      'email',
      'phone',
      'source',
    };
    return Map<String, dynamic>.fromEntries(
      visitor.attributes.entries.where(
        (e) => !technicalKeys.contains(e.key.trim().toLowerCase()),
      ),
    );
  }

  /// 构建可折叠的访客浏览轨迹时间轴卡片。
  Widget _buildJourneyCard(
    BuildContext context,
    VisitorProfile visitor,
    Widget Function(Widget child) infoCard,
  ) {
    final pages = visitor.recentPages;
    final currentUrl = visitor.currentPageUrl.isNotEmpty
        ? visitor.currentPageUrl
        : asString(visitor.attributes['pageUrl']);
    if (pages.isEmpty && currentUrl.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return infoCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _journeyExpanded = !_journeyExpanded),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                Expanded(
                  child: _sectionTitle(
                    context,
                    '浏览轨迹',
                    count: pages.isNotEmpty ? pages.length : 1,
                    icon: Icons.route_rounded,
                    palette: KeenChatIconPalettes.channels,
                  ),
                ),
                Icon(
                  _journeyExpanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
          if (_journeyExpanded) ...[
            const SizedBox(height: 10),
            if (pages.isEmpty)
              _journeyStepRow(
                context,
                title: visitor.currentPageTitle.isNotEmpty
                    ? visitor.currentPageTitle
                    : currentUrl,
                url: currentUrl,
                time: relativeTime(visitor.lastSeenAt),
                isLatest: true,
                isLast: true,
              )
            else
              for (var i = 0; i < pages.length && i < 8; i++)
                _journeyStepRow(
                  context,
                  title: pages[pages.length - 1 - i].title.isNotEmpty
                      ? pages[pages.length - 1 - i].title
                      : pages[pages.length - 1 - i].url,
                  url: pages[pages.length - 1 - i].url,
                  time: relativeTime(pages[pages.length - 1 - i].viewedAt),
                  isLatest: i == 0,
                  isLast: i == pages.length - 1 || i == 7,
                ),
          ],
        ],
      ),
    );
  }

  Widget _journeyStepRow(
    BuildContext context, {
    required String title,
    required String url,
    required String time,
    required bool isLatest,
    required bool isLast,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: isLatest
                        ? const Color(0xFF635BFF)
                        : const Color(0xFFCBD5E1),
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: const Color(0xFFE2E7FF),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () {
                  final uri = Uri.tryParse(url);
                  if (uri != null) {
                    unawaited(
                        launchUrl(uri, mode: LaunchMode.externalApplication));
                  }
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            isLatest ? FontWeight.w700 : FontWeight.w500,
                        color: isLatest ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _facts(BuildContext context, VisitorProfile visitor) {
    final theme = Theme.of(context);
    final country = visitor.country.isNotEmpty
        ? visitor.country
        : asString(visitor.attributes['cfCountry']);
    final device = _formatDeviceSummary(
      asString(visitor.attributes['userAgent']),
    );
    final referrer = asString(visitor.attributes['referrer']).isNotEmpty
        ? asString(visitor.attributes['referrer'])
        : (visitor.recentPages.isNotEmpty
            ? visitor.recentPages.first.referrer
            : '');
    final currentUrl = visitor.currentPageUrl.isNotEmpty
        ? visitor.currentPageUrl
        : asString(visitor.attributes['pageUrl']);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: <Widget>[
          _factRow(context, Icons.public_rounded, '国家/地区', country),
          _factRow(context, Icons.devices_rounded, '系统与浏览器', device),
          _factRow(
            context,
            Icons.north_east_rounded,
            '访问来源',
            referrer.isEmpty ? '官网直达' : referrer,
          ),
          if (currentUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Icon(Icons.link_rounded,
                      size: 15, color: theme.colorScheme.outline),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 74,
                    child: Text(
                      '当前页面',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        final uri = Uri.tryParse(currentUrl);
                        if (uri != null) {
                          unawaited(launchUrl(uri,
                              mode: LaunchMode.externalApplication));
                        }
                      },
                      child: Text(
                        visitor.currentPageTitle.isNotEmpty
                            ? visitor.currentPageTitle
                            : currentUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _factRow(context, Icons.mail_outline, '邮箱', visitor.email),
          _factRow(context, Icons.phone_outlined, '电话', visitor.phone),
          _factRow(
            context,
            Icons.schedule_outlined,
            '最后活跃',
            relativeTime(visitor.lastSeenAt),
          ),
          _factRow(
            context,
            Icons.forum_outlined,
            '历史会话',
            '${visitor.conversationCount} 次',
          ),
          _factRow(
            context,
            Icons.star_outline,
            '平均评分',
            visitor.ratingAverage == null
                ? '暂无评分'
                : visitor.ratingAverage!.toStringAsFixed(1),
          ),
        ],
      ),
    );
  }

  Widget _factRow(
      BuildContext context, IconData icon, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 15, color: theme.colorScheme.outline),
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建客户资料分组标题行，可选附带彩色微立体图标与数量角标。
  Widget _sectionTitle(
    BuildContext context,
    String title, {
    int? count,
    IconData? icon,
    KeenChatIconPalette? palette,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        if (icon != null && palette != null) ...[
          KeenChatColorBadge(
            icon: icon,
            palette: palette,
            size: 22,
            iconSize: 12.5,
            radius: 6.5,
            elevated: false,
          ),
          const SizedBox(width: 7),
        ],
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (count != null && count > 0) ...<Widget>[
          const SizedBox(width: 6),
          Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// Renders a JSON attribute value without assuming its shape: tenant-defined
  /// attributes are arbitrary, and a nested object still has to render.
  static String _renderValue(Object? value) {
    if (value == null) {
      return '—';
    }
    if (value is String || value is num || value is bool) {
      return '$value';
    }
    if (value is List) {
      return value.map(_renderValue).join('、');
    }
    if (value is Map) {
      return value.entries
          .map((entry) => '${entry.key}=${_renderValue(entry.value)}')
          .join(', ');
    }
    return '$value';
  }

  static String _statusLabel(String status) => switch (status) {
        'OPEN' => '进行中',
        'PENDING' => '等待中',
        'RESOLVED' => '已结束',
        _ => status,
      };
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note});

  final VisitorNote note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                note.authorName.isEmpty ? '同事' : note.authorName,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                relativeTime(note.createdAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          SelectableText(note.content, style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          Divider(
              height: 1,
              color: theme.colorScheme.outlineVariant.withAlpha(120)),
        ],
      ),
    );
  }
}
