import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';

/// 共用素材在企业内管理，消息编辑器使用同一份常用回复与标签数据。
///
/// 当 [knowledge] 为真时承载知识库的「分类与批量导入」与「未解决问题」两个运营视图；
/// 外部可通过递增 [refreshTick] 在保留当前筛选态的前提下触发数据刷新。
class SupportAssetsPage extends StatefulWidget {
  const SupportAssetsPage(
      {super.key,
      required this.api,
      this.knowledge = false,
      this.embedded = false,
      this.initialKnowledgeTab = 0,
      this.refreshTick = 0,
      this.onGapAdd,
      this.onGapTest});
  final TongYuApi api;
  final bool knowledge;
  final bool embedded;
  final int initialKnowledgeTab;
  final int refreshTick;
  final Future<bool> Function(String)? onGapAdd;
  final ValueChanged<String>? onGapTest;
  @override
  State<SupportAssetsPage> createState() => _SupportAssetsPageState();
}

class _SupportAssetsPageState extends State<SupportAssetsPage> {
  List<CannedResponse> _replies = [];
  List<TagInfo> _tags = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _gaps = [];
  bool _loading = true;
  bool _showResolved = false;
  Map<String, dynamic> _feedback = {};
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SupportAssetsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.knowledge) {
        final values = await Future.wait([
          widget.api.adminGet('knowledge-categories'),
          widget.api.adminGet(
              'knowledge-gaps${_showResolved ? '?status=RESOLVED' : ''}'),
          widget.api.assistFeedbackSummary(),
        ]);
        if (!mounted) return;
        _categories = asMapList(values[0]['items']);
        _gaps = asMapList(values[1]['items']);
        _feedback = values[2];
      } else {
        final replies = await widget.api.cannedResponses();
        final tags = await widget.api.tags();
        if (!mounted) return;
        _replies = replies;
        _tags = tags;
      }
    } catch (error) {
      if (mounted) _error = '$error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _notice(String text) {
    if (mounted) {
      showDeskNotice(context, text);
    }
  }

  Future<void> _edit(String kind,
      {String? id, String title = '', String content = ''}) async {
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _AssetEditor(
            kind: kind,
            title: title,
            content: content,
            onSave: (fields) async {
              if (kind == '常用回复') {
                if (id == null) {
                  await widget.api.createCannedResponse(
                      title: fields[0], content: fields[1]);
                } else {
                  await widget.api.updateCannedResponse(
                      id: id, title: fields[0], content: fields[1]);
                }
              } else if (kind == '标签') {
                await widget.api.adminWrite(
                    id == null ? 'POST' : 'PATCH',
                    id == null ? 'tags' : 'tags/$id',
                    {'name': fields[0], 'color': '#078579'});
              } else if (kind == '知识分类') {
                await widget.api.adminWrite('POST', 'knowledge-categories',
                    {'name': fields[0], 'sortOrder': 0});
              } else {
                final entries =
                    fields[1].split(RegExp(r'\n\s*---\s*\n')).map((block) {
                  final lines = block.trim().split('\n');
                  return {
                    'title': lines.first.trim(),
                    'content': lines.skip(1).join('\n').trim()
                  };
                }).toList();
                if (entries.any((entry) =>
                    entry['title']!.isEmpty || entry['content']!.isEmpty)) {
                  throw Exception('每条知识需要标题和正文，条目之间使用单独一行 --- 分隔。');
                }
                final result = await widget.api.adminWrite(
                    'POST',
                    'knowledge/import',
                    {'category': fields[0], 'entries': entries});
                _notice('知识导入成功：${result['imported'] ?? entries.length} 条');
              }
            }));
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(String kind, String id) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
                title: Text('删除$kind？'),
                content: const Text('删除后无法恢复，请确认不再需要。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('确认删除'))
                ]));
    if (ok != true) return;
    try {
      if (kind == '常用回复') {
        await widget.api.deleteCannedResponse(id);
      } else {
        await widget.api.adminWrite('DELETE',
            kind == '标签' ? 'tags/$id' : 'knowledge-categories/$id', {});
      }
      await _load();
    } catch (error) {
      _notice('删除失败：$error');
    }
  }

  Widget _list(String title, String description, List<Widget> rows,
          VoidCallback create) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        WorkspaceHeading(title, description),
        Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: Text('添加$title'))),
        const SizedBox(height: 20),
        if (rows.isEmpty)
          const Padding(
              padding: EdgeInsets.all(32), child: Text('暂无内容，添加后即可在团队中使用。'))
        else
          ...rows,
      ]);
  Widget _row(String kind, String id, String title, String content) => Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
          leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                  kind == '标签'
                      ? Icons.sell_outlined
                      : Icons.quickreply_outlined,
                  color: Theme.of(context).colorScheme.primary)),
          title: Text(title),
          subtitle: content.isEmpty
              ? null
              : Text(content, maxLines: 3, overflow: TextOverflow.ellipsis),
          trailing: PopupMenuButton<String>(
              tooltip: '管理$kind',
              onSelected: (value) => value == 'delete'
                  ? _delete(kind, id)
                  : _edit(kind, id: id, title: title, content: content),
              itemBuilder: (_) => [
                    if (kind != '知识分类')
                      const PopupMenuItem(value: 'edit', child: Text('编辑')),
                    const PopupMenuItem(value: 'delete', child: Text('删除'))
                  ])));
  /// 嵌入知识库时由外层页签与顶栏刷新按钮统一控制正文与重载，避免出现重复刷新条。
  Widget _content(List<Widget> pages) => widget.knowledge && widget.embedded
      ? pages[widget.initialKnowledgeTab]
      : TabBarView(children: pages);

  /// 渲染「分类与批量导入」知识运营页签。
  ///
  /// 复用统一圆角卡片、计数徽标与空状态组件，并在窄屏下将操作按钮移入正文区防止标题挤压。
  Widget _buildCategoriesTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 600;
      final actions = [
        OutlinedButton.icon(
          onPressed: () => _edit('批量导入'),
          icon: const Icon(Icons.upload_outlined, size: 16),
          label: const Text('批量导入知识'),
        ),
        FilledButton.icon(
          onPressed: () => _edit('知识分类'),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('添加分类'),
        ),
      ];
      return ListView(
        padding: compact
            ? const EdgeInsets.fromLTRB(16, 12, 16, 24)
            : WbTokens.pagePadding,
        children: [
          WorkspaceCard(
            icon: Icons.category_outlined,
            title: '分类与批量导入',
            subtitle: '按业务整理知识，批量导入常见问题与答案',
            actions: compact ? const [] : actions,
            padding: _categories.isEmpty && !compact
                ? const EdgeInsets.all(18)
                : EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ),
                if (compact && _categories.isNotEmpty)
                  Divider(
                      height: 1, color: scheme.outlineVariant.withOpacity(.6)),
                if (_categories.isEmpty)
                  WorkspaceEmptyState(
                    icon: Icons.folder_open_outlined,
                    title: '还没有知识分类',
                    description: '按业务模块建立分类后，团队录入和批量导入知识会更清晰。',
                    action: FilledButton.icon(
                      onPressed: () => _edit('知识分类'),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('新建第一个分类'),
                    ),
                  )
                else
                  for (var i = 0; i < _categories.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: scheme.outlineVariant.withOpacity(.55)),
                    _buildCategoryRow(context, _categories[i]),
                  ],
              ],
            ),
          ),
        ],
      );
    });
  }

  /// 渲染单条知识分类列表行，展示分类名称、关联知识数量与删除操作。
  Widget _buildCategoryRow(BuildContext context, Map<String, dynamic> cat) {
    final id = asString(cat['id']);
    final name = asString(cat['name']);
    final count = cat['entryCount'] ?? 0;
    return WorkspaceListRow(
      icon: Icons.folder_outlined,
      title: name,
      subtitle: '用于归类与筛选对应业务的知识条目',
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          WorkspaceTag(text: '$count 条知识'),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            tooltip: '管理知识分类',
            onSelected: (value) {
              if (value == 'delete') _delete('知识分类', id);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('删除')),
            ],
          ),
        ],
      ),
    );
  }

  /// 渲染「未解决问题」运营页签。
  ///
  /// 顶部以 4 张实时指标卡展示近 30 天 AI 推荐回复与客服反馈，下方配口径说明条
  /// 及主列表卡片（支持待补充 / 已补充切换与空状态引导），全量字段均来源于接口真实数据。
  Widget _buildUnresolvedTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final generated = _feedback['generated'] ?? 0;
    final adopted = _feedback['adopted'] ?? 0;
    final sent = _feedback['sent'] ?? 0;
    final edited = _feedback['edited'] ?? 0;
    final helpful = _feedback['helpful'] ?? 0;
    final needsWork = _feedback['needsWork'] ?? 0;

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 600;
      final kpiCards = [
        WorkspaceKpiCard(
          label: '近 30 天推荐生成',
          value: '$generated',
          icon: Icons.auto_awesome_rounded,
          tone: const Color(0xFF635BFF),
          caption: '插入 $adopted · 已发送 $sent',
        ),
        WorkspaceKpiCard(
          label: '修改后发送',
          value: '$edited',
          icon: Icons.edit_note_rounded,
          tone: const Color(0xFF3B82F6),
          caption: '客服人工润色后采用',
        ),
        WorkspaceKpiCard(
          label: '客服反馈 · 有用',
          value: '$helpful',
          icon: Icons.thumb_up_alt_rounded,
          tone: const Color(0xFF12B886),
          caption: '推荐回复获得正向认可',
        ),
        WorkspaceKpiCard(
          label: '客服反馈 · 需改进',
          value: '$needsWork',
          icon: Icons.flag_rounded,
          tone: const Color(0xFFF59F00),
          caption: '建议优先补充知识库',
        ),
      ];

      final switcher = _GapFilterSegment(
        showResolved: _showResolved,
        currentCount: _gaps.length,
        onChanged: (resolved) {
          if (_showResolved == resolved) return;
          setState(() => _showResolved = resolved);
          _load();
        },
      );

      return ListView(
        padding: compact
            ? const EdgeInsets.fromLTRB(16, 12, 16, 24)
            : WbTokens.pagePadding,
        children: [
          _buildKpiGrid(kpiCards, width),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: dark
                  ? scheme.surfaceContainerHighest.withOpacity(.55)
                  : const Color(0xFFF4F3FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: dark
                    ? scheme.outlineVariant.withOpacity(.6)
                    : const Color(0xFFE7E5FF),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(Icons.info_outline_rounded,
                      size: 16, color: scheme.primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '统计说明：近 30 天推荐回复的插入和发送均不代表问题已解决，需结合客服反馈持续补充知识。',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: dark ? scheme.onSurfaceVariant : const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          WorkspaceCard(
            icon: Icons.live_help_outlined,
            title: '未解决问题',
            subtitle: '近 30 天未被 AI 解决的问题，帮助团队补充知识',
            actions: compact ? const [] : [switcher],
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: switcher,
                    ),
                  ),
                  Divider(
                      height: 1, color: scheme.outlineVariant.withOpacity(.6)),
                ],
                if (_gaps.isEmpty)
                  WorkspaceEmptyState(
                    icon: _showResolved
                        ? Icons.inventory_2_outlined
                        : Icons.fact_check_outlined,
                    title: _showResolved ? '暂无已补充的问题' : '当前暂无未解决问题',
                    description: _showResolved
                        ? '通过未解决问题补充的新知识会自动关联到这里，方便团队随时验证 AI 检索是否命中。'
                        : '近 30 天内暂无待补充的知识盲区。后续 AI 未能答复或客服标记需改进的问题会自动汇总到这里。',
                    action: OutlinedButton.icon(
                      onPressed: () {
                        setState(() => _showResolved = !_showResolved);
                        _load();
                      },
                      icon: Icon(
                        _showResolved
                            ? Icons.arrow_back_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: Text(_showResolved ? '返回待补充列表' : '查看已补充的问题'),
                    ),
                  )
                else
                  for (var i = 0; i < _gaps.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1,
                          indent: 18,
                          endIndent: 18,
                          color: scheme.outlineVariant.withOpacity(.55)),
                    _buildGapRow(context, _gaps[i], compact),
                  ],
              ],
            ),
          ),
        ],
      );
    });
  }

  /// 按当前视口宽度排布 4 张指标卡：宽屏 4 列、中屏 2x2、窄屏单列。
  Widget _buildKpiGrid(List<Widget> cards, double width) {
    if (width >= 960) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 14),
            Expanded(child: cards[i]),
          ],
        ],
      );
    }
    if (width >= 520) {
      return Column(
        children: [
          Row(children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 12),
            Expanded(child: cards[3]),
          ]),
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
  }

  /// 渲染单条未解决或已补充问题记录，提供「补充知识」或「验证检索」操作入口。
  Widget _buildGapRow(
      BuildContext context, Map<String, dynamic> gap, bool compact) {
    final scheme = Theme.of(context).colorScheme;
    final question = asString(gap['question']);
    final tone = _showResolved
        ? const Color(0xFF12B886)
        : const Color(0xFFF59F00);
    final actionButton = _showResolved
        ? OutlinedButton.icon(
            onPressed: widget.onGapTest == null
                ? null
                : () => widget.onGapTest!(question),
            icon: const Icon(Icons.manage_search_rounded, size: 16),
            label: const Text('验证检索'),
          )
        : widget.onGapAdd == null
            ? null
            : FilledButton.tonalIcon(
                onPressed: () async {
                  final saved = await widget.onGapAdd!(question);
                  if (saved && mounted) {
                    _notice('知识已保存，原问题已关联。可在已补充列表验证检索。');
                    await _load();
                  }
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                label: const Text('补充知识'),
              );

    final tags = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: _showResolved
          ? [
              WorkspaceTag(
                text: '已补充：${gap['knowledgeTitle'] ?? ''}',
                tone: const Color(0xFF12B886),
              ),
              Text(
                '可前往回答测试验证是否命中',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ]
          : [
              WorkspaceTag(
                text: '出现 ${gap['count'] ?? 0} 次',
                tone: const Color(0xFFF59F00),
              ),
              WorkspaceTag(
                text: aiReasonLabel(asString(gap['reason'])),
                tone: scheme.primary,
              ),
            ],
    );

    return Padding(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 16 : 18, vertical: compact ? 12 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: tone.withOpacity(.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _showResolved
                  ? Icons.check_circle_outline_rounded
                  : Icons.help_outline_rounded,
              size: 18,
              color: tone,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                tags,
                if (compact && actionButton != null) ...[
                  const SizedBox(height: 10),
                  actionButton,
                ],
              ],
            ),
          ),
          if (!compact && actionButton != null) ...[
            const SizedBox(width: 16),
            actionButton,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
      length: 2,
      initialIndex: widget.knowledge ? widget.initialKnowledgeTab : 0,
      child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: widget.knowledge && widget.embedded
              ? null
              : AppBar(
                  toolbarHeight: widget.embedded ? 0 : kToolbarHeight,
                  title: Text(widget.knowledge ? '知识运营' : '团队素材'),
                  actions: [
                    IconButton(
                        tooltip: '刷新',
                        onPressed: _load,
                        icon: const Icon(Icons.refresh))
                  ],
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(48),
                    child: Row(children: [
                      Expanded(
                          child: TabBar(
                              tabs: widget.knowledge
                                  ? const [
                                      Tab(text: '分类与导入'),
                                      Tab(text: '未解决问题')
                                    ]
                                  : const [
                                      Tab(text: '常用回复'),
                                      Tab(text: '会话标签')
                                    ])),
                      if (widget.embedded)
                        IconButton(
                            tooltip: '刷新素材',
                            onPressed: _load,
                            icon: const Icon(Icons.refresh)),
                    ]),
                  )),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!),
                      OutlinedButton(onPressed: _load, child: const Text('重试'))
                    ]))
                  : _content(widget.knowledge
                      ? [
                          _buildCategoriesTab(context),
                          _buildUnresolvedTab(context),
                        ]
                      : [
                          _list(
                              '常用回复',
                              '保存常见回答，在聊天输入框一键引用',
                              [
                                for (final reply in _replies)
                                  _row('常用回复', reply.id, reply.title,
                                      reply.content)
                              ],
                              () => _edit('常用回复')),
                          _list(
                              '会话标签',
                              '统一会话分类，方便团队筛选与跟进',
                              [
                                for (final tag in _tags)
                                  _row('标签', tag.id, tag.name, '')
                              ],
                              () => _edit('标签')),
                        ])));
}

class _AssetEditor extends StatefulWidget {
  const _AssetEditor(
      {required this.kind,
      this.title = '',
      this.content = '',
      required this.onSave});
  final String kind, title, content;
  final Future<void> Function(List<String>) onSave;
  @override
  State<_AssetEditor> createState() => _AssetEditorState();
}

class _AssetEditorState extends State<_AssetEditor> {
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;
  late final _title = TextEditingController(text: widget.title);
  late final _content = TextEditingController(text: widget.content);
  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.kind),
          content: SizedBox(
              width: 520,
              child: Form(
                  key: _form,
                  child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (_error != null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(_error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    TextFormField(
                        controller: _title,
                        decoration: InputDecoration(
                            labelText:
                                widget.kind == '批量导入' ? '分类名称（可选）' : '名称 / 标题'),
                        validator: (v) =>
                            widget.kind != '批量导入' && (v ?? '').trim().isEmpty
                                ? '请输入名称'
                                : null),
                    if (widget.kind == '常用回复' || widget.kind == '批量导入') ...[
                      const SizedBox(height: 16),
                      TextFormField(
                          controller: _content,
                          minLines: 5,
                          maxLines: 12,
                          decoration: InputDecoration(
                              labelText:
                                  widget.kind == '批量导入' ? '知识内容' : '回复内容',
                              hintText: widget.kind == '批量导入'
                                  ? '每条第一行为标题，后续为答案；条目用单独一行 --- 分隔。'
                                  : null),
                          validator: (v) =>
                              (v ?? '').trim().isEmpty ? '请输入内容' : null)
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
                          await widget.onSave(
                              [_title.text.trim(), _content.text.trim()]);
                          if (mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (mounted)
                            setState(() {
                              _busy = false;
                              _error = '保存失败，请修改后重试：$e';
                            });
                        }
                      },
                child: const Text('保存'))
          ]);
}

/// 未解决问题列表的胶囊分段切换器，用于在「待补充」与「已补充」两种视图之间切换。
///
/// 当前选中项附带列表条数 [currentCount]，浅色模式下沿用浅薰衣草底轨与纯白悬浮胶囊样式。
class _GapFilterSegment extends StatelessWidget {
  const _GapFilterSegment({
    required this.showResolved,
    required this.currentCount,
    required this.onChanged,
  });

  final bool showResolved;
  final int currentCount;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark
            ? scheme.surfaceContainerHighest
            : RelayTheme.surfaceLavender,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildItem(
            context,
            label: showResolved ? '待补充' : '待补充 ($currentCount)',
            selected: !showResolved,
            onTap: () => onChanged(false),
          ),
          _buildItem(
            context,
            label: showResolved ? '已补充 ($currentCount)' : '已补充',
            selected: showResolved,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }

  /// 构建单个胶囊切换按钮。
  Widget _buildItem(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? (dark ? const Color(0xFF283148) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(17),
            boxShadow: selected && !dark
                ? [
                    BoxShadow(
                      color: const Color(0xFF131B2E).withAlpha(14),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.2,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
