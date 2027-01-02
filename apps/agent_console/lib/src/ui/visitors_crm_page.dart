import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/groups_page.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:url_launcher/url_launcher.dart';

/// 客户与群聊统一页面。
///
/// 通过分段标签聚合三个客户协同视图：
/// - `0` 实时在线访客：展示最近 5 分钟活跃访客及其当前浏览页面；
/// - `1` 历史客户名录：支持关键词检索与 10 条/页后端真分页；
/// - `2` 群聊协同：复用意图完整的内部/外部群聊组件。
class VisitorsCrmPage extends StatefulWidget {
  /// 构造客户与群聊页面。
  const VisitorsCrmPage({
    super.key,
    required this.session,
    required this.workbench,
    this.showGroups = true,
    this.onOpenConversation,
  });

  /// 当前登录会话控制器。
  final SessionController session;

  /// 工作台全局状态控制器，用于监听访客实时轨迹事件。
  final WorkbenchController workbench;

  /// 当前套餐是否开放群聊标签页。
  final bool showGroups;

  /// 点击访客关联会话时的跳转回调。
  final ValueChanged<String>? onOpenConversation;

  @override
  State<VisitorsCrmPage> createState() => _VisitorsCrmPageState();
}

class _VisitorsCrmPageState extends State<VisitorsCrmPage> {
  final TextEditingController _searchCtrl = TextEditingController();

  int _tab = 0;
  List<ConsoleVisitorItem> _items = const <ConsoleVisitorItem>[];
  int _total = 0;
  int _page = 1;
  int _pageSize = 10;
  bool _loading = true;
  String? _error;
  int _lastPageviewRev = 0;

  @override
  void initState() {
    super.initState();
    _lastPageviewRev = widget.workbench.pageviewRevision;
    widget.workbench.addListener(_onWorkbenchChanged);
    unawaited(_loadVisitors());
  }

  @override
  void dispose() {
    widget.workbench.removeListener(_onWorkbenchChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onWorkbenchChanged() {
    if (widget.workbench.pageviewRevision != _lastPageviewRev && _tab == 0) {
      _lastPageviewRev = widget.workbench.pageviewRevision;
      unawaited(_loadVisitors(silent: true));
    }
  }

  Future<void> _loadVisitors({bool silent = false}) async {
    if (_tab == 2) return;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await widget.workbench.api.visitors(
        onlineOnly: _tab == 0,
        query: _searchCtrl.text.trim(),
        page: _page,
        pageSize: _pageSize,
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

  Future<void> _openVisitorDetail(ConsoleVisitorItem visitor) async {
    List<Conversation> conversations = const <Conversation>[];
    try {
      conversations =
          await widget.workbench.api.visitorConversations(visitor.id);
    } catch (_) {}
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => LuminousDialog(
        title: visitor.label,
        subtitle: visitor.isOnline ? '当前在线 · 最近 5 分钟内活跃' : '历史访客档案',
        icon: Icons.person_outline_rounded,
        palette: KeenChatIconPalettes.overview,
        width: 560,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _infoChip(
                    '地区', visitor.country.isEmpty ? '未知' : visitor.country),
                _infoChip('邮箱', visitor.email.isEmpty ? '未留存' : visitor.email),
                _infoChip('电话', visitor.phone.isEmpty ? '未留存' : visitor.phone),
                _infoChip('会话数', '${visitor.conversationCount} 次'),
              ],
            ),
            if (visitor.currentPageUrl.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('当前浏览页面',
                  style:
                      TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              InkWell(
                onTap: () {
                  final uri = Uri.tryParse(visitor.currentPageUrl);
                  if (uri != null) {
                    unawaited(
                        launchUrl(uri, mode: LaunchMode.externalApplication));
                  }
                },
                child: Text(
                  visitor.currentPageTitle.isNotEmpty
                      ? '${visitor.currentPageTitle} (${visitor.currentPageUrl})'
                      : visitor.currentPageUrl,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(ctx).colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
            if (visitor.recentPages.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('近期浏览轨迹 (${visitor.recentPages.length})',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: visitor.recentPages.length,
                  itemBuilder: (_, idx) {
                    final pv = visitor
                        .recentPages[visitor.recentPages.length - 1 - idx];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF701CEB),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              pv.title.isNotEmpty ? pv.title : pv.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          if (pv.viewedAt != null)
                            Text(
                              relativeTime(pv.viewedAt),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            if (conversations.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('关联会话 (${conversations.length})',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              for (final conv in conversations.take(4))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(conv.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle:
                      Text(relativeTime(conv.lastMessageAt ?? conv.createdAt)),
                  trailing: widget.onOpenConversation == null
                      ? null
                      : TextButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            widget.onOpenConversation!(conv.id);
                          },
                          child: const Text('打开会话'),
                        ),
                ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7FF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE6E4F6)),
      ),
      child: Text(
        '$label：$value',
        style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final labels = <String>[
      '实时在线访客',
      '历史客户名录',
      if (widget.showGroups) '群聊',
    ];
    void select(int index) {
      setState(() {
        _tab = index;
        _page = 1;
      });
      if (index < 2) unawaited(_loadVisitors());
    }

    if (_tab >= labels.length) {
      _tab = 0;
    }

    return ColoredBox(
      color: dark ? scheme.surface : RelayTheme.pageBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspacePageHeader(
              title: '客户与群聊',
              description: '查看实时访客与客户档案，跟进会话。',
              icon: Icons.people_alt_outlined,
              actions: [
                if (_tab != 2)
                  KsRefreshIconButton(
                      tooltip: '刷新列表',
                      loading: _loading,
                      onPressed:
                          _loading ? null : () => unawaited(_loadVisitors()))
              ]),
          if (MobileWorkspaceTabs.forPhone(context))
            MobileWorkspaceTabs(
              selectedIndex: _tab,
              onSelected: select,
              specs: [
                LuminousSegmentedTabSpec(
                  label: labels[0],
                  icon: Icons.person_pin_circle_outlined,
                  glyph: KeenChatGlyph.profile,
                  palette: KeenChatIconPalettes.groups,
                ),
                LuminousSegmentedTabSpec(
                  label: labels[1],
                  icon: Icons.history_rounded,
                  palette: KeenChatIconPalettes.overview,
                ),
                if (widget.showGroups)
                  LuminousSegmentedTabSpec(
                    label: labels[2],
                    icon: Icons.groups_rounded,
                    glyph: KeenChatGlyph.groups,
                    palette: KeenChatIconPalettes.ai,
                  ),
              ],
            )
          else
            WorkspaceTabs(labels: labels, selectedIndex: _tab, onSelected: select),
          Expanded(
            child: _tab == 2
                ? GroupsPage(session: widget.session)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildToolbar(dark),
                        const SizedBox(height: 12),
                        Expanded(
                            child: LayoutBuilder(
                                builder: (_, box) => _buildVisitorTable(
                                    dark, box.maxWidth < 640))),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(bool dark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? const Color(0xFF283142) : const Color(0xFFE6E4F6),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (_tab == 0)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '当前在线 $_total 位访客',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ])
          else
            Text(
              '共 $_total 位客户档案',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          SizedBox(
            width: 240,
            height: 36,
            child: TextField(
              controller: _searchCtrl,
              onSubmitted: (_) {
                _page = 1;
                unawaited(_loadVisitors());
              },
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: '姓名、邮箱、电话或页面',
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded, size: 17),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 15),
                        onPressed: () {
                          _searchCtrl.clear();
                          _page = 1;
                          unawaited(_loadVisitors());
                        },
                      ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisitorTable(bool dark, bool small) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A202E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? const Color(0xFF283142) : const Color(0xFFE6E4F6),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!small)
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
              child: const Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text('客户与状态',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  SizedBox(
                    width: 90,
                    child: Text('地区',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text('当前 / 最近访问页面',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  SizedBox(
                    width: 80,
                    child: Text('会话数',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569))),
                  ),
                  SizedBox(
                    width: 116,
                    child: Text('最近活跃',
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
              label: '正在加载客户数据…',
              child: _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('加载失败：$_error'),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: () => unawaited(_loadVisitors()),
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : _items.isEmpty
                      ? Center(
                          child: WorkspaceEmptyState(
                            icon: _tab == 0
                                ? Icons.sensors_rounded
                                : Icons.people_outline_rounded,
                            title: _tab == 0 ? '当前暂无在线访客' : '暂无客户档案',
                            description: _tab == 0
                                ? '当网站访客打开挂件或浏览接入页面时，将实时出现在这里。'
                                : '访客发起咨询或提交工单后，系统会自动沉淀客户档案。',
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
                            return InkWell(
                              onTap: () => unawaited(_openVisitorDetail(item)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                child: small
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                            Row(children: [
                                              Icon(Icons.circle,
                                                  size: 9,
                                                  color: item.isOnline
                                                      ? RelayTheme.teal
                                                      : RelayTheme.tertiary),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                  child: Text(item.label,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontWeight: FontWeight
                                                              .w600))),
                                              Text(
                                                  relativeTime(
                                                      item.lastSeenAt ??
                                                          item.createdAt),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall),
                                            ]),
                                            const SizedBox(height: 4),
                                            Text(
                                                [
                                                  item.email,
                                                  item.phone,
                                                  item.country
                                                ]
                                                    .where((s) => s.isNotEmpty)
                                                    .join(' · '),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            Text(
                                                item.currentPageTitle.isEmpty
                                                    ? item.currentPageUrl
                                                    : item.currentPageTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall)
                                          ])
                                    : Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    color: item.isOnline
                                                        ? const Color(
                                                            0xFF10B981)
                                                        : const Color(
                                                            0xFF68758C),
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        item.label,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                      if (item.email
                                                              .isNotEmpty ||
                                                          item.phone.isNotEmpty)
                                                        Text(
                                                          [
                                                            if (item.email
                                                                .isNotEmpty)
                                                              item.email,
                                                            if (item.phone
                                                                .isNotEmpty)
                                                              item.phone,
                                                          ].join(' · '),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: scheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          SizedBox(
                                            width: 90,
                                            child: Text(
                                              item.country.isEmpty
                                                  ? '—'
                                                  : item.country,
                                              textAlign: TextAlign.center,
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ),
                                          Expanded(
                                            flex: 3,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.currentPageTitle
                                                          .isNotEmpty
                                                      ? item.currentPageTitle
                                                      : (item.currentPageUrl
                                                              .isNotEmpty
                                                          ? item.currentPageUrl
                                                          : '暂无页面记录'),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                                if (item.currentPageUrl
                                                        .isNotEmpty &&
                                                    item.currentPageTitle
                                                        .isNotEmpty)
                                                  Text(
                                                    item.currentPageUrl,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          SizedBox(
                                            width: 80,
                                            child: Text(
                                              '${item.conversationCount}',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 116,
                                            child: Text(
                                              relativeTime(item.lastSeenAt ??
                                                  item.createdAt),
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
              unawaited(_loadVisitors());
            },
            onPageSizeChanged: (nextSize) {
              setState(() {
                _pageSize = nextSize;
                _page = 1;
              });
              unawaited(_loadVisitors());
            },
          ),
        ],
      ),
    );
  }
}
