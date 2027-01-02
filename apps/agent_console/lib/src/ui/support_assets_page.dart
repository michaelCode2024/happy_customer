import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';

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
  int _activeTab = 0;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.knowledge ? widget.initialKnowledgeTab : 0;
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

  Widget _list(String title, String description, List<Widget> rows) => ListView(
          padding: EdgeInsets.fromLTRB(
              widget.embedded ? 0 : 20, 10, widget.embedded ? 0 : 20, 24),
          children: [
            Text(description,
                style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              WorkspaceEmptyState(
                icon: title == '会话标签'
                    ? Icons.sell_outlined
                    : Icons.quickreply_outlined,
                title: '暂无$title',
                description: '添加后即可在团队会话中一键选用。',
                compact: true,
              )
            else
              ...rows,
          ]);

  Widget _row(String kind, String id, String title, String content) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? Theme.of(context).colorScheme.outlineVariant.withAlpha(120)
                : const Color(0xFFE5E8FF),
          ),
          boxShadow: Theme.of(context).brightness == Brightness.dark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x0F635BFF),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: ListTile(
          leading: KeenChatColorBadge(
            icon:
                kind == '标签' ? Icons.sell_outlined : Icons.quickreply_outlined,
            glyph: kind == '标签' ? null : KeenChatGlyph.canned,
            palette: kind == '标签'
                ? KeenChatIconPalettes.channels
                : KeenChatIconPalettes.inbox,
            size: 34,
            iconSize: 17,
            radius: 10,
            elevated: false,
          ),
          title: Text(
            title,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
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
            ],
          ),
        ),
      );

  /// 嵌入知识库时由外层页签与顶栏刷新按钮统一控制正文与重载，避免出现重复刷新条。
  Widget _content(List<Widget> pages) => widget.knowledge && widget.embedded
      ? pages[widget.initialKnowledgeTab]
      : IndexedStack(index: _activeTab, children: pages);

  /// 构造统一风格的 Luminous 纯白圆角悬浮卡片容器。
  Widget _luminousCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E8FF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14635BFF),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  /// 渲染「分类与批量导入」知识运营页签，延续 KeenChat 彩色微立体图标与 Luminous 卡片体系。
  Widget _buildCategoriesTab(BuildContext context) {
    final edgePadding = widget.embedded
        ? const EdgeInsets.only(bottom: 20)
        : WbTokens.pagePadding;
    return LayoutBuilder(builder: (context, constraints) {
      final twoCol = constraints.maxWidth >= 880;
      final categoriesCard = _luminousCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const KeenChatColorBadge(
                  icon: Icons.folder_copy_outlined,
                  glyph: KeenChatGlyph.channels,
                  palette: KeenChatIconPalettes.channels,
                  size: 36,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '知识分类',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '按业务主题分组管理知识条目',
                        style:
                            TextStyle(fontSize: 11.5, color: Color(0xFF68758C)),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _edit('知识分类'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0D9488),
                    backgroundColor: const Color(0xFFF0FDFA),
                    side: const BorderSide(color: Color(0xFF99F6E4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('新建分类', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_categories.isEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5E8FF)),
                ),
                child: Column(
                  children: [
                    const KeenChatColorBadge(
                      icon: Icons.folder_open_outlined,
                      glyph: KeenChatGlyph.channels,
                      palette: KeenChatIconPalettes.channels,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '还没有知识分类',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '按业务模块建立分类后，团队录入与筛选知识会更清晰。',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 11.5, color: Color(0xFF68758C)),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _edit('知识分类'),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('新建第一个分类'),
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < _categories.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _buildCategoryRow(context, _categories[i], i),
              ],
          ],
        ),
      );

      final importCard = _luminousCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                KeenChatColorBadge(
                  icon: Icons.upload_file_outlined,
                  glyph: KeenChatGlyph.file,
                  palette: KeenChatIconPalettes.analytics,
                  size: 36,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '批量导入知识',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '一次粘贴多组问答，快速建立企业标准知识库',
                        style:
                            TextStyle(fontSize: 11.5, color: Color(0xFF68758C)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E8FF)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '导入格式说明',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    '每条知识第一行为标题、其余行为正文，多条知识之间用单独一行 --- 分隔，并可指定归属分类一键入库。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: LuminousGradientButton(
                  label: '打开批量导入',
                  icon: Icons.upload_rounded,
                  onPressed: () => _edit('批量导入')),
            ),
          ],
        ),
      );

      if (twoCol) {
        return SingleChildScrollView(
          padding: edgePadding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: categoriesCard),
              const SizedBox(width: 20),
              Expanded(flex: 5, child: importCard),
            ],
          ),
        );
      }

      return ListView(
        padding: edgePadding,
        children: [
          categoriesCard,
          const SizedBox(height: 16),
          importCard,
        ],
      );
    });
  }

  /// 渲染单条知识分类行卡片，配 KeenChat 彩色微立体图标与条目计数。
  Widget _buildCategoryRow(
      BuildContext context, Map<String, dynamic> cat, int index) {
    final id = asString(cat['id']);
    final name = asString(cat['name']);
    final count = cat['entryCount'] ?? 0;
    const palettes = [
      KeenChatIconPalettes.knowledge,
      KeenChatIconPalettes.overview,
      KeenChatIconPalettes.groups,
      KeenChatIconPalettes.inbox,
      KeenChatIconPalettes.channels,
    ];
    final palette = palettes[index % palettes.length];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E8FF)),
      ),
      child: Row(
        children: [
          KeenChatColorBadge(
            icon: Icons.folder_outlined,
            glyph: KeenChatGlyph.knowledge,
            palette: palette,
            size: 30,
            radius: 8,
            elevated: false,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFE5E8FF)),
            ),
            child: Text(
              '$count 条',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF641BCF),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '删除分类',
            icon: const Icon(Icons.delete_outline,
                size: 18, color: Color(0xFF68758C)),
            onPressed: () => _delete('知识分类', id),
          ),
        ],
      ),
    );
  }

  /// 渲染「未解决问题」运营页签。
  ///
  /// 渲染「未解决问题」运营页签，延续 Luminous 卡片与 KeenChat 彩色微立体图标体系。
  Widget _buildUnresolvedTab(BuildContext context) {
    final generated = _feedback['generated'] ?? 0;
    final adopted = _feedback['adopted'] ?? 0;
    final sent = _feedback['sent'] ?? 0;
    final edited = _feedback['edited'] ?? 0;
    final helpful = _feedback['helpful'] ?? 0;
    final needsWork = _feedback['needsWork'] ?? 0;
    final edgePadding = widget.embedded
        ? const EdgeInsets.only(bottom: 20)
        : WbTokens.pagePadding;

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 600;
      final kpiCards = [
        _buildColorKpiCard(
          label: '近 30 天推荐生成',
          value: '$generated',
          caption: '插入 $adopted · 已发送 $sent',
          icon: Icons.auto_awesome_rounded,
          glyph: KeenChatGlyph.aiSparkle,
          palette: KeenChatIconPalettes.ai,
        ),
        _buildColorKpiCard(
          label: '修改后发送',
          value: '$edited',
          caption: '客服人工润色后采用',
          icon: Icons.edit_note_rounded,
          glyph: KeenChatGlyph.edit,
          palette: KeenChatIconPalettes.overview,
        ),
        _buildColorKpiCard(
          label: '客服反馈 · 有用',
          value: '$helpful',
          caption: '推荐回复获得正向认可',
          icon: Icons.thumb_up_alt_rounded,
          glyph: KeenChatGlyph.resolve,
          palette: KeenChatIconPalettes.groups,
        ),
        _buildColorKpiCard(
          label: '客服反馈 · 需改进',
          value: '$needsWork',
          caption: '建议优先补充知识库',
          icon: Icons.flag_rounded,
          glyph: KeenChatGlyph.bellInbox,
          palette: KeenChatIconPalettes.knowledge,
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
        padding: edgePadding,
        children: [
          _buildKpiGrid(kpiCards, width),
          const SizedBox(height: 16),
          _luminousCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KeenChatColorBadge(
                          icon: _showResolved
                              ? Icons.check_circle_outline_rounded
                              : Icons.help_outline_rounded,
                          glyph: _showResolved
                              ? KeenChatGlyph.resolve
                              : KeenChatGlyph.bellInbox,
                          palette: _showResolved
                              ? KeenChatIconPalettes.groups
                              : KeenChatIconPalettes.enterprise,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        const Flexible(
                            child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '客户问过但 AI 没答上来的问题',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '将近 30 天的常见问题补充到知识库。',
                              style: TextStyle(
                                  fontSize: 11.5, color: Color(0xFF68758C)),
                            ),
                          ],
                        )),
                      ],
                    ),
                    switcher,
                  ],
                ),
                const SizedBox(height: 16),
                if (_gaps.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 30, horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F9FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5E8FF)),
                    ),
                    child: Column(
                      children: [
                        KeenChatColorBadge(
                          icon: _showResolved
                              ? Icons.inventory_2_outlined
                              : Icons.fact_check_outlined,
                          glyph: KeenChatGlyph.resolve,
                          palette: KeenChatIconPalettes.groups,
                          size: 38,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _showResolved ? '暂无已补充的问题' : '当前暂无未解决问题',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _showResolved
                              ? '通过未解决问题补充的新知识会自动关联到这里，方便随时验证 AI 命中效果。'
                              : '近 30 天内暂无待补充的知识盲区，后续 AI 未能答复的问题会自动汇总到这里。',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFF68758C)),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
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
                      ],
                    ),
                  )
                else
                  for (var i = 0; i < _gaps.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _buildGapRow(context, _gaps[i], compact),
                  ],
              ],
            ),
          ),
        ],
      );
    });
  }

  /// 构造带 KeenChat 微立体彩色图标的 KPI 指标卡。
  Widget _buildColorKpiCard({
    required String label,
    required String value,
    required String caption,
    required IconData icon,
    required KeenChatIconPalette palette,
    KeenChatGlyph? glyph,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E8FF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10635BFF),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          KeenChatColorBadge(
            icon: icon,
            glyph: glyph,
            palette: palette,
            size: 38,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF68758C),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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

  /// 渲染单条未解决或已补充问题记录，提供「一键补录」或「验证检索」操作入口。
  Widget _buildGapRow(
      BuildContext context, Map<String, dynamic> gap, bool compact) {
    final question = asString(gap['question']);
    final actionButton = _showResolved
        ? OutlinedButton.icon(
            onPressed: widget.onGapTest == null
                ? null
                : () => widget.onGapTest!(question),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF4338CA),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFC7D2FE)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.manage_search_rounded, size: 16),
            label: const Text('验证检索', style: TextStyle(fontSize: 12)),
          )
        : widget.onGapAdd == null
            ? null
            : LuminousGradientButton(
                label: '一键补录',
                icon: Icons.add_rounded,
                compact: true,
                onPressed: () async {
                  final saved = await widget.onGapAdd!(question);
                  if (saved && mounted) {
                    _notice('知识已保存，原问题已关联。可在已补充列表验证检索。');
                    await _load();
                  }
                });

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
              const Text(
                '可前往 AI 实测台验证是否命中',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF68758C)),
              ),
            ]
          : [
              WorkspaceTag(
                text: '出现 ${gap['count'] ?? 0} 次',
                tone: const Color(0xFFF59F00),
              ),
              WorkspaceTag(
                text: aiReasonLabel(asString(gap['reason'])),
                tone: const Color(0xFF701CEB),
              ),
            ],
    );

    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 16, vertical: compact ? 12 : 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E8FF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KeenChatColorBadge(
            icon: _showResolved
                ? Icons.check_circle_outline_rounded
                : Icons.help_outline_rounded,
            glyph:
                _showResolved ? KeenChatGlyph.resolve : KeenChatGlyph.bellInbox,
            palette: _showResolved
                ? KeenChatIconPalettes.groups
                : KeenChatIconPalettes.enterprise,
            size: 34,
            radius: 10,
            elevated: false,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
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
            const SizedBox(width: 14),
            actionButton,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const knowledgeTabs = [
      LuminousSegmentedTabSpec(
        label: '分类与导入',
        icon: Icons.folder_outlined,
        glyph: KeenChatGlyph.file,
        palette: KeenChatIconPalettes.knowledge,
      ),
      LuminousSegmentedTabSpec(
        label: '未解决问题',
        icon: Icons.help_outline_rounded,
        glyph: KeenChatGlyph.bellInbox,
        palette: KeenChatIconPalettes.enterprise,
      ),
    ];
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!),
                const SizedBox(height: 10),
                LuminousActionPill(
                  label: '重试',
                  icon: Icons.refresh_rounded,
                  palette: KeenChatIconPalettes.overview,
                  onPressed: _load,
                ),
              ]))
            : _content(widget.knowledge
                ? [
                    _buildCategoriesTab(context),
                    _buildUnresolvedTab(context),
                  ]
                : [
                    _list('常用回复', '保存常见回答，在聊天输入框一键引用', [
                      for (final reply in _replies)
                        _row('常用回复', reply.id, reply.title, reply.content)
                    ]),
                    _list('会话标签', '统一会话分类，方便团队筛选与跟进', [
                      for (final tag in _tags) _row('标签', tag.id, tag.name, '')
                    ]),
                  ]);

    if (widget.knowledge && widget.embedded) {
      return Scaffold(backgroundColor: Colors.transparent, body: body);
    }
    final refresh = KsRefreshIconButton(
      tooltip: '刷新素材',
      loading: _loading,
      onPressed: _loading ? null : _load,
    );
    void select(int index) => setState(() => _activeTab = index);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.knowledge)
            Padding(
              padding: widget.embedded
                  ? EdgeInsets.zero
                  : const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: _ReplyTagBar(
                selectedIndex: _activeTab,
                onSelected: select,
                onAdd: _loading || _error != null
                    ? null
                    : () => _edit(_activeTab == 0 ? '常用回复' : '标签'),
                refresh: widget.embedded ? null : refresh,
              ),
            )
          else if (MobileWorkspaceTabs.forPhone(context))
            Row(children: [
              Expanded(
                child: MobileWorkspaceTabs(
                  specs: knowledgeTabs,
                  selectedIndex: _activeTab,
                  onSelected: select,
                ),
              ),
              refresh,
            ])
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  LuminousSegmentedTabs(
                    specs: knowledgeTabs,
                    selectedIndex: _activeTab,
                    onSelected: select,
                  ),
                  refresh,
                ],
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// 快捷回复下的二级切换。选中项用浅色底轨上的白色胶囊，避免重复主导航的下划线。
class _ReplyTagBar extends StatelessWidget {
  const _ReplyTagBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.onAdd,
    this.refresh,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback? onAdd;
  final Widget? refresh;

  static const _items = [
    ('常用回复', Icons.bolt_rounded),
    ('会话标签', Icons.sell_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final addLabel = '添加${_items[selectedIndex].$1}';
    if (MobileWorkspaceTabs.forPhone(context)) {
      return Material(
        color: scheme.surface,
        child: Row(children: [
          Expanded(
            child: MobileWorkspaceTabs(
              specs: [
                for (var i = 0; i < _items.length; i++)
                  LuminousSegmentedTabSpec(
                    label: _items[i].$1,
                    icon: _items[i].$2,
                    palette: i == 0
                        ? KeenChatIconPalettes.knowledge
                        : KeenChatIconPalettes.overview,
                  ),
              ],
              selectedIndex: selectedIndex,
              onSelected: onSelected,
            ),
          ),
          if (refresh != null) refresh!,
          IconButton(
            tooltip: addLabel,
            icon: const Icon(Icons.add_circle_rounded),
            color: scheme.primary,
            onPressed: onAdd,
          ),
        ]),
      );
    }
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 440;
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Material(
            color:
                dark ? scheme.surfaceContainerHighest : const Color(0xFFECEBFA),
            shape: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < _items.length; i++)
                  Flexible(
                    child: Semantics(
                      selected: selectedIndex == i,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          shape: const StadiumBorder(),
                          visualDensity: VisualDensity.standard,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: Size(0, compact ? 40 : 34),
                          padding: EdgeInsets.symmetric(
                              horizontal: compact ? 9 : 15),
                          backgroundColor: selectedIndex == i
                              ? scheme.surface
                              : Colors.transparent,
                          foregroundColor: selectedIndex == i
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          textStyle: RelayTheme.uiText(
                              fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        icon: Icon(_items[i].$2, size: 16),
                        label: Text(_items[i].$1),
                        onPressed: () => onSelected(i),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (refresh != null) ...[refresh!, const SizedBox(width: 8)],
            Tooltip(
              message: addLabel,
              child: LuminousSecondaryButton(
                label: compact ? '添加' : addLabel,
                icon: Icons.add_rounded,
                height: compact ? 40 : 34,
                onPressed: onAdd,
              ),
            ),
          ]),
        ],
      );
    });
  }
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
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              _busy = false;
                              _error = '保存失败，请修改后重试：$e';
                            });
                          }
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
        color:
            dark ? scheme.surfaceContainerHighest : RelayTheme.surfaceLavender,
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
