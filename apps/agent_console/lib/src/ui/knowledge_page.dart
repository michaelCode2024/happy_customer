import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';
import 'package:tongyu_agent_console/src/ui/support_assets_page.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';

import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';

/// The AI knowledge base.
///
/// This screen is split into two halves on purpose. The left half is the
/// content the AI reads; the right half is a live test bench that answers "what
/// would the AI say to this question?" — first by retrieval alone (free) and
/// then, on demand, through the model. Without that bench a tenant is editing
/// the knowledge base blind.
class KnowledgePage extends StatefulWidget {
  const KnowledgePage({
    super.key,
    required this.session,
    required this.workbench,
    this.canAI = true,
  });

  final SessionController session;
  final WorkbenchController workbench;
  final bool canAI;

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class _KnowledgePageState extends State<KnowledgePage> {
  final _search = TextEditingController();
  final _question = TextEditingController();

  List<Map<String, dynamic>> _categories = [];
  String _categoryFilter = '';
  String _statusFilter = '';
  int _tab = 0;
  int _assetsRefreshTick = 0;
  bool _mobileBench = false;
  String? _expandedEntry;
  int _loadGeneration = 0;
  int _page = 1;
  int _pageSize = 10;
  final List<String> _testHistory = [];
  List<KnowledgeEntry> _entries = const <KnowledgeEntry>[];
  bool _loading = true;
  String? _error;

  List<KnowledgeHit>? _hits;
  KnowledgeAnswer? _answer;
  bool _testing = false;
  String? _testError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _question.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait<Object>([
        widget.workbench.api.knowledge(query: _search.text),
        widget.workbench.api.knowledgeCategories()
      ]);
      final entries = values[0] as List<KnowledgeEntry>;
      if (generation != _loadGeneration) return;
      _categories = values[1] as List<Map<String, dynamic>>;
      if (!mounted) {
        return;
      }
      setState(() {
        _entries = entries;
        _page = KsTablePagination.clampPage(_page, entries.length, _pageSize);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      if (generation != _loadGeneration) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  /// Retrieval only. This is the cheap check: it shows which entries matched and
  /// with what score, so a bad answer can be traced to bad content rather than
  /// blamed on the model.
  Future<void> _runRetrieval() async {
    final question = _question.text.trim();
    if (question.isEmpty) {
      return;
    }
    _rememberQuestion(question);
    setState(() {
      _hits = null;
      _answer = null;
      _testing = true;
      _testError = null;
      _answer = null;
    });
    try {
      final hits = await widget.workbench.api.previewRetrieval(question);
      if (!mounted) {
        return;
      }
      setState(() {
        _hits = hits;
        _testing = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _testError = '$error';
        _testing = false;
      });
    }
  }

  /// A full answer, which spends a model call. Kept behind its own button so a
  /// tenant never burns quota by typing in the box.
  Future<void> _runAnswer() async {
    final question = _question.text.trim();
    if (question.isEmpty) {
      return;
    }
    _rememberQuestion(question);
    setState(() {
      _hits = null;
      _answer = null;
      _testing = true;
      _testError = null;
    });
    try {
      final answer = await widget.workbench.api.previewAnswer(question);
      final hits = answer.reason == 'AI_DISABLED'
          ? await widget.workbench.api.previewRetrieval(question)
          : answer.sources;
      if (!mounted) {
        return;
      }
      setState(() {
        _answer = answer;
        _hits = hits;
        _testing = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _testError = '$error';
        _testing = false;
      });
    }
  }

  Future<bool> _edit(
      {KnowledgeEntry? existing, String initialQuestion = ''}) async {
    List<Map<String, dynamic>> categories;
    try {
      categories = await widget.workbench.api.knowledgeCategories();
    } catch (error) {
      if (mounted) {
        showDeskNotice(context, '读取分类失败：$error',
            icon: Icons.error_outline, accent: const Color(0xFFE03131));
      }
      return false;
    }
    if (!mounted) return false;
    final canManageCategories =
        widget.session.agent?.canManageKnowledge ?? false;
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => _KnowledgeDialog(
            existing: existing,
            initialQuestion: initialQuestion,
            categories: categories,
            // 无分类时引导到「分类与批量导入」；关闭弹窗再切页签，避免叠层。
            onManageCategories: canManageCategories
                ? () {
                    Navigator.of(context).pop(false);
                    setState(() => _tab = 4);
                  }
                : null,
            onSave: (draft) async {
              if (existing == null) {
                await widget.workbench.api.createKnowledge(
                    title: draft.title,
                    content: draft.content,
                    questionExamples: draft.examples,
                    sourceQuestion: initialQuestion,
                    categoryId: draft.categoryId);
              } else {
                await widget.workbench.api.updateKnowledge(
                    id: existing.id,
                    title: draft.title,
                    content: draft.content,
                    questionExamples: draft.examples,
                    categoryId: draft.categoryId);
              }
            }));
    if (saved == true && mounted) await _load();
    return saved == true;
  }

  Future<void> _delete(KnowledgeEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除知识条目'),
        content: Text('确定删除「${entry.title}」？AI 将不再使用这条内容。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    try {
      await widget.workbench.api.deleteKnowledge(entry.id);
      await _load();
    } catch (error) {
      if (!mounted) {
        return;
      }
      showDeskNotice(context, '删除失败：$error',
          icon: Icons.error_outline, accent: const Color(0xFFE03131));
    }
  }

  void _rememberQuestion(String question) {
    _testHistory.remove(question);
    _testHistory.insert(0, question);
    if (_testHistory.length > 5) _testHistory.removeLast();
  }

  List<KnowledgeEntry> get _visibleEntries => _entries
      .where((e) =>
          (_categoryFilter.isEmpty ||
              (_categoryFilter == 'uncategorized'
                  ? e.categoryId.isEmpty
                  : e.categoryId == _categoryFilter)) &&
          (_statusFilter.isEmpty || e.status == _statusFilter))
      .toList();
  String _categoryLabel(String id) {
    for (final c in _categories) {
      if (c['id'] == id) return asString(c['name']);
    }
    return '未分类';
  }

  Future<void> _toggleEntry(KnowledgeEntry e) async {
    try {
      await widget.workbench.api.updateKnowledge(
          id: e.id, status: e.status == 'ACTIVE' ? 'DISABLED' : 'ACTIVE');
      await _load();
    } catch (error) {
      if (mounted) {
        showDeskNotice(context, '更新失败：$error',
            icon: Icons.error_outline, accent: const Color(0xFFE03131));
      }
    }
  }

  Widget _buildKnowledgeHeader(bool canEdit) => WorkspacePageHeader(
          title: MediaQuery.sizeOf(context).width < 650 ? '知识库' : '知识库与话术',
          mobileAsset: 'assets/icons/nav_knowledge.png',
          description: '管理客服知识与快捷回复，测试 AI 能否准确回答。',
          icon: Icons.menu_book_outlined,
          actions: [
            KsRefreshIconButton(
              tooltip: '刷新',
              loading: _tab == 0 && _loading,
              onPressed: _tab == 0
                  ? (_loading ? null : _load)
                  : () => setState(() => _assetsRefreshTick++),
            ),
            if (canEdit) ...[
              if (MediaQuery.sizeOf(context).width >= 350)
                const SizedBox(width: 10),
              LuminousGradientButton(
                label: '新增知识',
                icon: Icons.add_rounded,
                onPressed: () => _edit(),
              ),
            ],
          ]);

  static const _sectionNames = [
    '知识库管理',
    '网址一键抓取',
    '快捷回复与标签',
    '未解决问题',
    '分类与批量导入'
  ];

  Widget _phoneSections(bool canEdit) {
    final index = _tab == 0 ? (_mobileBench ? 1 : 0) : _tab + 1;
    return MobileWorkspaceTabs(
      selectedIndex: !canEdit && index > 1 ? 0 : index,
      onSelected: (i) {
        final reload = _tab != 0 && i < 2;
        setState(() {
          _tab = i < 2 ? 0 : i - 1;
          _mobileBench = i == 1;
        });
        if (reload) _load();
      },
      specs: [
        const LuminousSegmentedTabSpec(
          label: '知识列表',
          icon: Icons.menu_book_rounded,
          glyph: KeenChatGlyph.knowledge,
          palette: KeenChatIconPalettes.inbox,
        ),
        const LuminousSegmentedTabSpec(
          label: 'AI 实测台',
          icon: Icons.auto_awesome_rounded,
          glyph: KeenChatGlyph.aiSparkle,
          palette: KeenChatIconPalettes.ai,
        ),
        if (canEdit) ...const [
          LuminousSegmentedTabSpec(
            label: '网址一键抓取',
            mobileLabel: '网址抓取',
            icon: Icons.language_rounded,
            palette: KeenChatIconPalettes.overview,
          ),
          LuminousSegmentedTabSpec(
            label: '快捷回复与标签',
            mobileLabel: '话术标签',
            icon: Icons.bolt_rounded,
            glyph: KeenChatGlyph.canned,
            palette: KeenChatIconPalettes.knowledge,
          ),
          LuminousSegmentedTabSpec(
            label: '未解决问题',
            mobileLabel: '未解决',
            icon: Icons.help_outline_rounded,
            palette: KeenChatIconPalettes.enterprise,
          ),
          LuminousSegmentedTabSpec(
            label: '分类与批量导入',
            mobileLabel: '分类导入',
            icon: Icons.folder_rounded,
            palette: KeenChatIconPalettes.groups,
          ),
        ],
      ],
    );
  }

  Widget _mobileSections(bool canEdit) {
    const extra = _sectionNames;
    return Row(children: [
      Expanded(
          child: WorkspaceTabs(
        labels: const ['知识列表', 'AI 实测台'],
        selectedIndex: _tab != 0
            ? -1
            : _mobileBench
                ? 1
                : 0,
        onSelected: (i) {
          final reload = _tab != 0;
          setState(() {
            _tab = 0;
            _mobileBench = i == 1;
          });
          if (reload) _load();
        },
      )),
      PopupMenuButton<int>(
        tooltip: '更多',
        onSelected: (i) {
          if (i == -1) {
            if (_tab == 0) {
              _load();
            } else {
              setState(() => _assetsRefreshTick++);
            }
          } else {
            setState(() => _tab = i);
          }
        },
        itemBuilder: (_) => [
          if (canEdit)
            for (int i = 1; i < extra.length; i++)
              PopupMenuItem(value: i, child: Text(extra[i])),
          const PopupMenuItem(value: -1, child: Text('刷新')),
        ],
        child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_tab == 0 ? '更多' : extra[_tab],
                  style: const TextStyle(fontSize: 12)),
              const Icon(Icons.expand_more_rounded, size: 16)
            ])),
      )
    ]);
  }

  /// 构造知识库胶囊切换器与精简状态胶囊条。
  Widget _buildKnowledgeTabAndMetricsBar(bool canEdit) {
    final activeCount = _entries.where((e) => e.status == 'ACTIVE').length;
    final gapCount = _entries.where((e) => e.questionExamples.isEmpty).length;
    final labels = canEdit ? _sectionNames : _sectionNames.take(1).toList();
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: WorkspaceTabs(
                labels: labels,
                selectedIndex: _tab,
                onSelected: (i) {
                  setState(() => _tab = i);
                  if (i == 0) _load();
                })),
        if (_tab == 0)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _metricPill(
                dotColor: const Color(0xFF10B981),
                label: '已生效',
                value: '$activeCount 条',
              ),
              _metricPill(
                dotColor: gapCount > 0
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF68758C),
                label: '缺示例问法',
                value: '$gapCount 条',
              ),
            ],
          ),
      ],
    );
  }

  /// 构造精简状态指标胶囊。
  Widget _metricPill({
    required Color dotColor,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E8FF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(radius: 3.5, backgroundColor: dotColor),
          const SizedBox(width: 6),
          Text(
            '$label ',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canEdit = widget.session.agent?.canManageKnowledge ?? false;
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).scaffoldBackgroundColor
          : const Color(0xFFF6F6FF),
      body: LayoutBuilder(builder: (context, viewport) {
        final twoCol = viewport.maxWidth >= 960;
        final phone = MobileWorkspaceTabs.forPhone(context);
        return Column(children: [
          _buildKnowledgeHeader(canEdit),
          if (phone) _phoneSections(canEdit),
          Expanded(
              child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: viewport.maxWidth < 650 ? 12 : 22, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (twoCol)
                  _buildKnowledgeTabAndMetricsBar(canEdit)
                else if (!phone)
                  _mobileSections(canEdit),
                SizedBox(height: phone ? 6 : 16),
                Expanded(
                  child: _tab == 4 && canEdit
                      ? SupportAssetsPage(
                          key: const ValueKey('knowledge-categories'),
                          api: widget.workbench.api,
                          embedded: true,
                          knowledge: true,
                          refreshTick: _assetsRefreshTick)
                      : _tab == 1
                          ? _UrlCrawlImportPanel(
                              api: widget.workbench.api,
                              onImported: () {
                                _load();
                                setState(() => _tab = 0);
                              },
                            )
                          : _tab == 2
                              ? SupportAssetsPage(
                                  key: const ValueKey('canned-and-tags'),
                                  api: widget.workbench.api,
                                  knowledge: false,
                                  embedded: true,
                                  refreshTick: _assetsRefreshTick,
                                )
                              : _tab == 3
                                  ? SupportAssetsPage(
                                      key: const ValueKey('knowledge-gaps'),
                                      api: widget.workbench.api,
                                      knowledge: true,
                                      embedded: true,
                                      refreshTick: _assetsRefreshTick,
                                      onGapAdd: (q) =>
                                          _edit(initialQuestion: q),
                                      onGapTest: (q) {
                                        setState(() {
                                          _tab = 0;
                                          _mobileBench = true;
                                          _question.text = q;
                                        });
                                        _runRetrieval();
                                      },
                                      initialKnowledgeTab: 1,
                                    )
                                  : !twoCol
                                      ? _mobileBench
                                          ? SingleChildScrollView(
                                              child: _buildBench(theme))
                                          : _buildList(theme, canEdit)
                                      : Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              flex: 7,
                                              child: _buildList(theme, canEdit),
                                            ),
                                            const SizedBox(width: 22),
                                            Expanded(
                                              flex: 5,
                                              child: SingleChildScrollView(
                                                child: _buildBench(theme),
                                              ),
                                            ),
                                          ],
                                        ),
                ),
              ],
            ),
          ))
        ]);
      }),
    );
  }

  /// 按分类索引稳定分配 KeenChat 宝石渐变微立体图标色板。
  KeenChatIconPalette _paletteForCategory(String categoryId) {
    if (categoryId.isEmpty) return KeenChatIconPalettes.knowledge;
    const pool = [
      KeenChatIconPalettes.knowledge,
      KeenChatIconPalettes.overview,
      KeenChatIconPalettes.groups,
      KeenChatIconPalettes.inbox,
      KeenChatIconPalettes.channels,
      KeenChatIconPalettes.analytics,
    ];
    final idx = categoryId.hashCode.abs() % pool.length;
    return pool[idx];
  }

  Widget _filterChip({
    required ThemeData theme,
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF1E9FF) : Colors.white,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? const Color(0xFF641BCF) : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  /// 左侧知识条目列表区：顶部搜索/状态/分类整合卡 + 清晰卡片流。
  Widget _buildList(ThemeData theme, bool canEdit) {
    final totalCount = _entries.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E8FF)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x10635BFF),
                blurRadius: 20,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      style: const TextStyle(fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: '标题、正文或问法',
                        hintStyle: const TextStyle(
                            fontSize: 12, color: Color(0xFF68758C)),
                        prefixIcon: const Icon(Icons.search_rounded,
                            size: 16, color: Color(0xFF68758C)),
                        prefixIconConstraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
                        suffixIcon: _search.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 15),
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  _search.clear();
                                  _load();
                                },
                              )
                            : null,
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFF8F9FF),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE5E8FF)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFF701CEB)),
                        ),
                      ),
                      onSubmitted: (_) => _load(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  LuminousCompactDropdown<String>(
                    value: _statusFilter,
                    tooltip: '按启用状态筛选',
                    options: const [
                      LuminousDropdownOption(
                        value: '',
                        label: '全部状态',
                        icon: Icons.filter_list_rounded,
                        palette: KeenChatIconPalettes.inbox,
                      ),
                      LuminousDropdownOption(
                        value: 'ACTIVE',
                        label: '仅看已启用',
                        icon: Icons.check_circle_outline_rounded,
                        palette: KeenChatIconPalettes.groups,
                      ),
                      LuminousDropdownOption(
                        value: 'DISABLED',
                        label: '仅看已停用',
                        icon: Icons.pause_circle_outline_rounded,
                        palette: KeenChatIconPalettes.warning,
                      ),
                    ],
                    onChanged: (v) => setState(() => _statusFilter = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(
                      theme: theme,
                      label: '全部',
                      count: totalCount,
                      selected: _categoryFilter.isEmpty,
                      onTap: () => setState(() => _categoryFilter = ''),
                    ),
                    for (final c in _categories) ...[
                      const SizedBox(width: 8),
                      _filterChip(
                        theme: theme,
                        label: asString(c['name']),
                        count: _entries
                            .where((e) => e.categoryId == asString(c['id']))
                            .length,
                        selected: _categoryFilter == asString(c['id']),
                        onTap: () {
                          final id = asString(c['id']);
                          setState(() => _categoryFilter =
                              _categoryFilter == id ? '' : id);
                        },
                      ),
                    ],
                    if (_entries.any((e) => e.categoryId.isEmpty)) ...[
                      const SizedBox(width: 8),
                      _filterChip(
                        theme: theme,
                        label: '未分类',
                        count:
                            _entries.where((e) => e.categoryId.isEmpty).length,
                        selected: _categoryFilter == 'uncategorized',
                        onTap: () => setState(() => _categoryFilter =
                            _categoryFilter == 'uncategorized'
                                ? ''
                                : 'uncategorized'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child:
                            Text('加载失败：$_error', textAlign: TextAlign.center),
                      ),
                    )
                  : _visibleEntries.isEmpty
                      ? const WorkspaceEmptyState(
                          icon: Icons.menu_book_outlined,
                          title: '还没有知识条目',
                          description: '添加产品说明和常见问答，作为 AI 推荐回复的参考。',
                        )
                      : Builder(
                          builder: (context) {
                            final allVisible = _visibleEntries;
                            final currentPage = KsTablePagination.clampPage(
                                _page, allVisible.length, _pageSize);
                            final pagedEntries = KsTablePagination.slice(
                                allVisible, currentPage, _pageSize);
                            return Column(
                              children: [
                                Expanded(
                                  child: ListView.separated(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    itemCount: pagedEntries.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, index) {
                                      final entry = pagedEntries[index];
                                      final expanded =
                                          _expandedEntry == entry.id;
                                      final active = entry.status == 'ACTIVE';
                                      final palette =
                                          _paletteForCategory(entry.categoryId);
                                      final missingExamples =
                                          entry.questionExamples.isEmpty;

                                      return Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: expanded
                                                ? const Color(0xFFC7D2FE)
                                                : const Color(0xFFE5E8FF),
                                          ),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x10635BFF),
                                              blurRadius: 20,
                                              offset: Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            InkWell(
                                              onTap: () => setState(() =>
                                                  _expandedEntry = expanded
                                                      ? null
                                                      : entry.id),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(15),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    KeenChatColorBadge(
                                                      icon: Icons
                                                          .menu_book_outlined,
                                                      glyph: KeenChatGlyph
                                                          .knowledge,
                                                      palette: palette,
                                                      size: 36,
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Wrap(
                                                            spacing: 6,
                                                            runSpacing: 4,
                                                            crossAxisAlignment:
                                                                WrapCrossAlignment
                                                                    .center,
                                                            children: [
                                                              Text(
                                                                entry.title,
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize:
                                                                      13.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: Color(
                                                                      0xFF0F172A),
                                                                ),
                                                              ),
                                                              Container(
                                                                padding: const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        7,
                                                                    vertical:
                                                                        2),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: palette
                                                                      .resolvedSoftBg,
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              6),
                                                                ),
                                                                child: Text(
                                                                  _categoryLabel(
                                                                      entry
                                                                          .categoryId),
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w500,
                                                                    color: palette
                                                                        .foregroundOnSoft,
                                                                  ),
                                                                ),
                                                              ),
                                                              Container(
                                                                padding: const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        7,
                                                                    vertical:
                                                                        2),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: missingExamples
                                                                      ? const Color(
                                                                          0xFFFFFBEB)
                                                                      : const Color(
                                                                          0xFFEEF2FF),
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              6),
                                                                ),
                                                                child: Text(
                                                                  missingExamples
                                                                      ? '待补充示例问法'
                                                                      : '${entry.questionExamples.length} 个示例问法',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w500,
                                                                    color: missingExamples
                                                                        ? const Color(
                                                                            0xFFB45309)
                                                                        : const Color(
                                                                            0xFF641BCF),
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(
                                                              height: 6),
                                                          Text(
                                                            entry.content,
                                                            maxLines: expanded
                                                                ? null
                                                                : 2,
                                                            overflow: expanded
                                                                ? TextOverflow
                                                                    .visible
                                                                : TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 12.5,
                                                              height: 1.5,
                                                              color: Color(
                                                                  0xFF475569),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              height: 6),
                                                          Wrap(
                                                            spacing: 12,
                                                            children: [
                                                              Text(
                                                                '检索命中 ${entry.hitCount} 次',
                                                                style: const TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    color: Color(
                                                                        0xFF68758C)),
                                                              ),
                                                              if (entry
                                                                      .updatedAt !=
                                                                  null)
                                                                Text(
                                                                  '更新于 ${entry.updatedAt!.toLocal().toString().split(' ').first}',
                                                                  style: const TextStyle(
                                                                      fontSize:
                                                                          11,
                                                                      color: Color(
                                                                          0xFF68758C)),
                                                                ),
                                                            ],
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    if (canEdit)
                                                      LuminousLoadingSwitch(
                                                        key: ValueKey(
                                                            'knowledge-status-${entry.id}'),
                                                        value: active,
                                                        onChanged: (_) =>
                                                            _toggleEntry(entry),
                                                      )
                                                    else
                                                      Icon(
                                                        expanded
                                                            ? Icons
                                                                .keyboard_arrow_up_rounded
                                                            : Icons
                                                                .keyboard_arrow_down_rounded,
                                                        color: const Color(
                                                            0xFF68758C),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (expanded)
                                              Container(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                        15, 12, 15, 12),
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFFF8F9FF),
                                                  border: Border(
                                                    top: BorderSide(
                                                        color:
                                                            Color(0xFFE5E8FF)),
                                                  ),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    if (entry.questionExamples
                                                        .isNotEmpty) ...[
                                                      const Text(
                                                        '关联的客户常见问法（点选可直接测试）',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color:
                                                              Color(0xFF64748B),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 6,
                                                        children: [
                                                          for (final q in entry
                                                              .questionExamples)
                                                            ActionChip(
                                                              visualDensity:
                                                                  VisualDensity
                                                                      .compact,
                                                              backgroundColor:
                                                                  Colors.white,
                                                              side: const BorderSide(
                                                                  color: Color(
                                                                      0xFFE6E4F6)),
                                                              label: Text(q,
                                                                  style: const TextStyle(
                                                                      fontSize:
                                                                          11.5)),
                                                              onPressed: () =>
                                                                  _fillQuestion(
                                                                      q),
                                                            ),
                                                        ],
                                                      ),
                                                      const SizedBox(
                                                          height: 10),
                                                    ] else ...[
                                                      const Text(
                                                        '尚未填写示例问法，补充 2–3 个客户常问说法可显著提高 AI 命中率。',
                                                        style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: Color(
                                                                0xFFB45309)),
                                                      ),
                                                      const SizedBox(
                                                          height: 10),
                                                    ],
                                                    Wrap(
                                                      alignment:
                                                          WrapAlignment.end,
                                                      runSpacing: 6,
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      children: [
                                                        TextButton.icon(
                                                          onPressed: () =>
                                                              _fillQuestion(
                                                                  entry.title),
                                                          style: TextButton
                                                              .styleFrom(
                                                            foregroundColor:
                                                                const Color(
                                                                    0xFF641BCF),
                                                            backgroundColor:
                                                                const Color(
                                                                    0xFFEEF2FF),
                                                            shape:
                                                                RoundedRectangleBorder(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          8),
                                                            ),
                                                          ),
                                                          icon: const Icon(
                                                              Icons
                                                                  .science_outlined,
                                                              size: 15),
                                                          label: const Text(
                                                              '测试此知识',
                                                              style: TextStyle(
                                                                  fontSize:
                                                                      12)),
                                                        ),
                                                        if (canEdit) ...[
                                                          const SizedBox(
                                                              width: 8),
                                                          OutlinedButton(
                                                            onPressed: () =>
                                                                _edit(
                                                                    existing:
                                                                        entry),
                                                            style:
                                                                OutlinedButton
                                                                    .styleFrom(
                                                              foregroundColor:
                                                                  const Color(
                                                                      0xFF334155),
                                                              backgroundColor:
                                                                  Colors.white,
                                                              side: const BorderSide(
                                                                  color: Color(
                                                                      0xFFE2E8F0)),
                                                              shape:
                                                                  RoundedRectangleBorder(
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            8),
                                                              ),
                                                            ),
                                                            child: const Text(
                                                                '编辑',
                                                                style: TextStyle(
                                                                    fontSize:
                                                                        12)),
                                                          ),
                                                          const SizedBox(
                                                              width: 4),
                                                          TextButton(
                                                            onPressed: () =>
                                                                _delete(entry),
                                                            style: TextButton
                                                                .styleFrom(
                                                              foregroundColor:
                                                                  const Color(
                                                                      0xFFE11D48),
                                                            ),
                                                            child: const Text(
                                                                '删除',
                                                                style: TextStyle(
                                                                    fontSize:
                                                                        12)),
                                                          ),
                                                        ],
                                                      ],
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
                                if (allVisible.length > 10)
                                  KsTablePagination(
                                    total: allVisible.length,
                                    page: currentPage,
                                    pageSize: _pageSize,
                                    pageSizeOptions: const [10, 20, 50, 100],
                                    loading: _loading,
                                    onPageChanged: (p) =>
                                        setState(() => _page = p),
                                    onPageSizeChanged: (s) => setState(() {
                                      _pageSize = s;
                                      _page = 1;
                                    }),
                                  ),
                              ],
                            );
                          },
                        ),
        ),
      ],
    );
  }

  void _fillQuestion(String value) {
    if (_testing) return;
    _question.text = value;
    setState(() {
      _mobileBench = true;
      _hits = null;
      _answer = null;
      _testError = null;
    });
  }

  /// 右侧 AI 效果实测台：支持免费检索命中检查与 AI 完整生成回答预览。
  Widget _buildBench(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E4F6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x074F46E5),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded,
                    size: 22, color: Color(0xff701ceb)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr('AI 效果实测台', 'AI Live Test Bench'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xff131b2e),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppLocale.tr(
                          '改完知识马上测，看 AI 能不能准确命中并回复',
                          'Test right after editing to verify AI retrieval and reply quality',
                        ),
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xFF55607A)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: const Color(0xFFFAF9FF),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('knowledge-question'),
                  controller: _question,
                  enabled: !_testing,
                  onChanged: (_) => setState(() {
                    _answer = null;
                    _hits = null;
                    _testError = null;
                  }),
                  minLines: 2,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: AppLocale.tr(
                      '模拟客户提问，例如：网站嵌入支持手机访问吗？',
                      'Simulate a visitor question, e.g. Does the web widget work on mobile?',
                    ),
                    hintStyle:
                        const TextStyle(fontSize: 12, color: Color(0xFF68758C)),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.all(12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E8FF)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                          color: Color(0xFF701CEB), width: 1.4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: LuminousSecondaryButton(
                        label: AppLocale.tr('仅查命中（免费）', 'Check Match (Free)'),
                        height: 36,
                        block: true,
                        soft: true,
                        onPressed: _testing ? null : _runRetrieval,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LuminousSecondaryButton(
                        label: AppLocale.tr('AI 模拟回答', 'AI Simulated Reply'),
                        busyLabel: AppLocale.tr('生成中…', 'Generating...'),
                        height: 36,
                        block: true,
                        busy: _testing,
                        onPressed:
                            _testing || !widget.canAI ? null : _runAnswer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  widget.canAI
                      ? AppLocale.tr(
                          '仅查命中不消耗模型额度；AI 模拟回答会调用模型生成完整话术。',
                          'Match check uses zero AI quota; AI Simulated Reply generates a full answer.',
                        )
                      : AppLocale.tr(
                          '当前套餐未开放 AI 生成，可以使用免费知识检索。',
                          'AI generation is not enabled on this plan; free knowledge retrieval is available.',
                        ),
                  style:
                      const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
                if (_testHistory.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        '最近测过：',
                        style:
                            TextStyle(fontSize: 11, color: Color(0xFF68758C)),
                      ),
                      for (final q in _testHistory)
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _testing ? null : () => _fillQuestion(q),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: const Color(0xFFE5E8FF)),
                            ),
                            child: Text(
                              q,
                              style: const TextStyle(
                                  fontSize: 11, color: Color(0xFF475569)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (_testError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Text(
                      _testError!,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFE11D48)),
                    ),
                  ),
                ],
                if (_hits == null && !_testing && _answer == null)
                  Container(
                    margin: const EdgeInsets.only(top: 16),
                    padding: const EdgeInsets.symmetric(
                        vertical: 28, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE5E8FF)),
                    ),
                    child: const Column(
                      children: [
                        KeenChatColorBadge(
                          icon: Icons.chat_bubble_outline_rounded,
                          glyph: KeenChatGlyph.messages,
                          palette: KeenChatIconPalettes.inbox,
                          size: 36,
                        ),
                        SizedBox(height: 10),
                        Text(
                          '测试结果将显示在这里',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '输入问题后可查看命中条目、相关度与 AI 生成回复',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11.5, color: Color(0xFF68758C)),
                        ),
                      ],
                    ),
                  ),
                if (_answer != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFC7D2FE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                CircleAvatar(
                                  radius: 3.5,
                                  backgroundColor: Color(0xFF10B981),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'AI 模拟回答结果',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF4338CA),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '置信度 ${_answer!.score.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF047857),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          _answer!.answer.isEmpty
                              ? aiReasonLabel(_answer!.reason)
                              : _answer!.answer,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.55,
                            color: Color(0xFF334155),
                          ),
                        ),
                        if (_answer!.handoff || _answer!.reason.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (_answer!.handoff)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF1F2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    '会转人工',
                                    style: TextStyle(
                                        fontSize: 11, color: Color(0xFFE11D48)),
                                  ),
                                ),
                              if (_answer!.reason.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    aiReasonLabel(_answer!.reason),
                                    style: const TextStyle(
                                        fontSize: 11, color: Color(0xFF475569)),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (_hits != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    '检索命中 ${_hits!.length} 条',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_hits!.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE5E8FF)),
                      ),
                      child: const Text(
                        '没有命中任何条目：AI 会走转人工或兜底话术。',
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ),
                  for (final hit in _hits!)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE5E8FF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  hit.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEF2FF),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '相关度 ${hit.score.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF641BCF),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            hit.content,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The editable fields of a knowledge entry.
class _KnowledgeDraft {
  const _KnowledgeDraft({
    required this.title,
    this.categoryId = '',
    required this.content,
    required this.examples,
  });

  final String title, categoryId;
  final String content;
  final List<String> examples;
}

class _KnowledgeDialog extends StatefulWidget {
  const _KnowledgeDialog({
    this.existing,
    this.initialQuestion = '',
    required this.onSave,
    required this.categories,
    this.onManageCategories,
  });
  final String initialQuestion;
  final List<Map<String, dynamic>> categories;
  final Future<void> Function(_KnowledgeDraft) onSave;

  /// 企业尚无分类时，跳转到知识库「分类与批量导入」。
  final VoidCallback? onManageCategories;

  final KnowledgeEntry? existing;

  @override
  State<_KnowledgeDialog> createState() => _KnowledgeDialogState();
}

class _KnowledgeDialogState extends State<_KnowledgeDialog> {
  bool _busy = false;
  String? _error;
  late String _category = widget.existing?.categoryId ?? '';
  late final TextEditingController _title;
  late final TextEditingController _content;
  late final TextEditingController _examples;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(
        text: widget.existing?.title ?? widget.initialQuestion);
    _content = TextEditingController(text: widget.existing?.content ?? '');
    _examples = TextEditingController(
      text: widget.existing == null
          ? widget.initialQuestion
          : widget.existing!.questionExamples.join('\n'),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _examples.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNew = widget.existing == null;
    return LuminousDialog(
      title: isNew ? '新增知识条目' : '编辑知识条目',
      subtitle: '用于 AI 智能回复与客服快捷引用',
      icon: Icons.menu_book_rounded,
      palette: KeenChatIconPalettes.knowledge,
      width: 540,
      busy: _busy,
      error: _error,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LuminousDropdownField<String>(
              label: '知识分类',
              value: widget.categories.any((c) => c['id'] == _category)
                  ? _category
                  : '',
              options: [
                const LuminousDropdownOption(
                  value: '',
                  label: '未分类',
                  icon: Icons.folder_open_rounded,
                  palette: KeenChatIconPalettes.settings,
                ),
                for (final c in widget.categories)
                  LuminousDropdownOption(
                    value: c['id'].toString(),
                    label: c['name'].toString(),
                    icon: Icons.menu_book_rounded,
                    palette: KeenChatIconPalettes.knowledge,
                  ),
              ],
              onChanged: (v) => setState(() => _category = v)),
          if (widget.categories.isEmpty) ...[
            const SizedBox(height: 6),
            if (widget.onManageCategories != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : widget.onManageCategories,
                  icon: const Icon(Icons.category_outlined, size: 16),
                  label: const Text('还没有分类，去添加'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              )
            else
              Text(
                '还没有知识分类。分类由主管在知识库中添加。',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
          const SizedBox(height: 14),
          LuminousFormField(
            label: '标题',
            required: true,
            child: TextField(
              key: const ValueKey('knowledge-title'),
              controller: _title,
              decoration: const InputDecoration(
                hintText: '例如：发货时间说明',
              ),
            ),
          ),
          const SizedBox(height: 14),
          LuminousFormField(
            label: '内容',
            required: true,
            child: TextField(
              controller: _content,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: '写清楚事实与口径。AI 会基于这段内容回答，越具体越准确。',
              ),
            ),
          ),
          const SizedBox(height: 14),
          LuminousFormField(
            label: '客户可能的问法（每行一条）',
            helper: '标题在同一个企业内唯一，重复标题请编辑原条目。',
            child: TextField(
              controller: _examples,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: '什么时候发货\n多久能到',
              ),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        OutlinedButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        LuminousPrimaryButton(
          label: '保存',
          busy: _busy,
          onPressed: () async {
            final title = _title.text.trim();
            final content = _content.text.trim();
            if (title.isEmpty || content.isEmpty) {
              setState(() => _error = '请填写标题和内容');
              return;
            }
            setState(() {
              _busy = true;
              _error = null;
            });
            try {
              await widget.onSave(
                _KnowledgeDraft(
                  title: title,
                  categoryId: _category,
                  content: content,
                  examples: _examples.text
                      .split('\n')
                      .map((line) => line.trim())
                      .where((line) => line.isNotEmpty)
                      .toList(growable: false),
                ),
              );
              if (context.mounted) Navigator.of(context).pop(true);
            } catch (e) {
              if (mounted) {
                setState(() {
                  _busy = false;
                  _error = '保存失败，请修改后重试：$e';
                });
              }
            }
          },
        ),
      ],
    );
  }
}

/// 网址一键抓取与批量导入知识库面板。
///
/// 支持输入官网/帮助中心/定价页 URL 及抓取深度（1～5 页），调用服务端抓取预览接口，
/// 勾选所需结构化草稿条目后一键批量导入至企业知识库。
class _UrlCrawlImportPanel extends StatefulWidget {
  /// 构造网址一键抓取面板。
  const _UrlCrawlImportPanel({
    required this.api,
    required this.onImported,
  });

  /// 控制台接口客户端。
  final TongYuApi api;

  /// 导入成功后的回调，用于刷新知识库列表并切回主视图。
  final VoidCallback onImported;

  @override
  State<_UrlCrawlImportPanel> createState() => _UrlCrawlImportPanelState();
}

class _UrlCrawlImportPanelState extends State<_UrlCrawlImportPanel> {
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _categoryCtrl =
      TextEditingController(text: '官网抓取');

  int _maxPages = 2;
  bool _crawling = false;
  bool _importing = false;
  String? _error;
  CrawlPreviewResult? _result;
  final Set<int> _selected = <int>{};

  @override
  void dispose() {
    _urlCtrl.dispose();
    _categoryCtrl.dispose();
    super.dispose();
  }

  Future<void> _startCrawl() async {
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '请输入以 http:// 或 https:// 开头的公开网页地址');
      return;
    }
    setState(() {
      _crawling = true;
      _error = null;
      _result = null;
      _selected.clear();
    });
    try {
      final res = await widget.api.crawlKnowledgePreview(
        url: raw,
        maxPages: _maxPages,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _selected.addAll(List<int>.generate(res.entries.length, (i) => i));
        _crawling = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _crawling = false;
      });
    }
  }

  Future<void> _importSelected() async {
    final res = _result;
    if (res == null || _selected.isEmpty || _importing) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final entries = <Map<String, dynamic>>[];
      for (final idx in _selected.toList()..sort()) {
        if (idx >= 0 && idx < res.entries.length) {
          final item = res.entries[idx];
          entries.add({
            'title': item.title,
            'content': item.content,
            if (item.questionExamples.isNotEmpty)
              'questionExamples': item.questionExamples
                  .split('\n')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList(growable: false),
          });
        }
      }
      final resp = await widget.api.adminWrite(
        'POST',
        'knowledge/import',
        {
          'category': _categoryCtrl.text.trim().isEmpty
              ? '官网抓取'
              : _categoryCtrl.text.trim(),
          'entries': entries,
        },
      );
      if (!mounted) return;
      final count = resp['imported'] ?? entries.length;
      showDeskNotice(context, '成功导入 $count 条网页知识，AI 客服即刻生效',
          icon: Icons.check_rounded);
      widget.onImported();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '批量导入失败：$error';
        _importing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = _result;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        WorkspaceCard(
          title: '网址一键抓取入库',
          subtitle: '输入官网、帮助中心或产品定价页地址，自动解析标题与正文并生成可勾选的知识草稿',
          icon: Icons.language_rounded,
          palette: KeenChatIconPalettes.overview,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final url = LuminousFormField(
                    label: '目标网页地址',
                    required: true,
                    child: TextField(
                      controller: _urlCtrl,
                      decoration: const InputDecoration(
                        hintText: '例如 https://example.com/faq 或产品介绍页',
                      ),
                    ),
                  );
                  final limit = LuminousDropdownField<int>(
                    label: '最多抓取页数',
                    value: _maxPages,
                    options: const [
                      LuminousDropdownOption(value: 1, label: '仅当前页 (1)'),
                      LuminousDropdownOption(value: 2, label: '最多 2 页'),
                      LuminousDropdownOption(value: 3, label: '最多 3 页'),
                      LuminousDropdownOption(value: 5, label: '最多 5 页'),
                    ],
                    onChanged: (v) => setState(() => _maxPages = v),
                  );
                  final category = LuminousFormField(
                    label: '导入归属分类',
                    child: TextField(
                      controller: _categoryCtrl,
                      decoration: const InputDecoration(hintText: '官网抓取'),
                    ),
                  );
                  final preview = LuminousPrimaryButton(
                    label: '开始抓取预览',
                    busy: _crawling,
                    busyLabel: '抓取解析中…',
                    onPressed: _crawling ? null : _startCrawl,
                  );
                  if (constraints.maxWidth < 680) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        url,
                        const SizedBox(height: 12),
                        limit,
                        const SizedBox(height: 12),
                        category,
                        const SizedBox(height: 12),
                        preview,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: url),
                      const SizedBox(width: 12),
                      SizedBox(width: 140, child: limit),
                      const SizedBox(width: 12),
                      SizedBox(width: 150, child: category),
                      const SizedBox(width: 12),
                      preview,
                    ],
                  );
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFFE11D48),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (res != null) ...[
          const SizedBox(height: 14),
          WorkspaceCard(
            title:
                '解析结果预览（共 ${res.entries.length} 条 · 已抓取 ${res.pagesCrawled.length} 页）',
            subtitle: '勾选需要保留的知识条目，点击右侧按钮一键批量导入',
            icon: Icons.fact_check_outlined,
            palette: KeenChatIconPalettes.groups,
            actions: [
              TextButton(
                onPressed: () {
                  setState(() {
                    if (_selected.length == res.entries.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(
                        List<int>.generate(res.entries.length, (i) => i),
                      );
                    }
                  });
                },
                child: Text(
                  _selected.length == res.entries.length ? '取消全选' : '全选',
                ),
              ),
              LuminousPrimaryButton(
                label: '批量导入已选 (${_selected.length})',
                busy: _importing,
                busyLabel: '导入中…',
                onPressed:
                    _selected.isEmpty || _importing ? null : _importSelected,
              ),
            ],
            child: res.entries.isEmpty
                ? const WorkspaceEmptyState(
                    icon: Icons.search_off_rounded,
                    title: '未提取到有效正文段落',
                    description: '请确认目标网址为公开可访问的静态或服务端渲染网页。',
                    compact: true,
                  )
                : Column(
                    children: [
                      for (var i = 0; i < res.entries.length; i++)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: _selected.contains(i)
                                ? const Color(0xFFF6F7FF)
                                : const Color(0xFFF6F6FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _selected.contains(i)
                                  ? const Color(0xFF701CEB).withAlpha(110)
                                  : const Color(0xFFE6E4F6),
                            ),
                          ),
                          child: CheckboxListTile(
                            value: _selected.contains(i),
                            onChanged: (checked) {
                              setState(() {
                                if (checked == true) {
                                  _selected.add(i);
                                } else {
                                  _selected.remove(i);
                                }
                              });
                            },
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              res.entries[i].title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text(
                                  res.entries[i].content,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '来源：${res.entries[i].sourceUrl}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}
