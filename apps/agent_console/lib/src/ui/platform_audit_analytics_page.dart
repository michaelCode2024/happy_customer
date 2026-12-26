import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';

/// 平台超管端「安全与运营日志分析」页面。
///
/// 采用 Luminous 浅色紫靛风格呈现跨租户安全风控拦截、认证登录、Webhook 异常告警及
/// 平台运营操作明细，支持 24 小时 / 近 7 天 / 近 30 天时间窗切换、高频来源 IP 排行、
/// 分类胶囊筛选与关键词搜索。
class PlatformAuditAnalyticsPage extends StatefulWidget {
  /// 构造日志分析页。
  ///
  /// [controller] 为当前平台运营控制器，页面通过其内部 API 客户端拉取聚合分析数据。
  const PlatformAuditAnalyticsPage({
    super.key,
    required this.controller,
  });

  /// 平台运营控制器实例。
  final PlatformController controller;

  @override
  State<PlatformAuditAnalyticsPage> createState() =>
      _PlatformAuditAnalyticsPageState();
}

class _PlatformAuditAnalyticsPageState
    extends State<PlatformAuditAnalyticsPage> {
  int _days = 7;
  String _category = 'all';
  String _query = '';
  bool _loading = true;
  String? _error;
  int _requestSeq = 0;
  Timer? _searchDebounce;
  final TextEditingController _searchController = TextEditingController();

  Map<String, dynamic> _kpis = const <String, dynamic>{};
  List<Map<String, dynamic>> _topSources = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _items = const <Map<String, dynamic>>[];

  /// 跨租户事件明细当前页码（从 1 开始）。
  int _page = 1;

  /// 跨租户事件明细每页展示条数，默认 10 条。
  int _pageSize = 10;

  int _lastRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    _lastRefreshTick = widget.controller.refreshTick;
    widget.controller.addListener(_onControllerChanged);
    _load();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _requestSeq++;
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (widget.controller.refreshTick != _lastRefreshTick) {
      _lastRefreshTick = widget.controller.refreshTick;
      _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.controller.api.auditAnalytics(
        days: _days,
        category: _category == 'all' ? '' : _category,
        query: _query,
      );
      if (!mounted || seq != _requestSeq) {
        return;
      }
      final rawKpis = res['kpis'];
      final kpis = rawKpis is Map
          ? Map<String, dynamic>.from(rawKpis)
          : const <String, dynamic>{};
      final rawSources = res['topSources'];
      final sources = rawSources is List
          ? rawSources
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];
      final rawItems = res['items'];
      final items = rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      setState(() {
        _kpis = kpis;
        _topSources = sources;
        _items = items;
        _page = 1;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _requestSeq) {
        return;
      }
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) {
        return;
      }
      setState(() {
        _error = '加载日志分析失败：$e';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _query = value.trim();
      });
      _load();
    });
  }

  void _selectDays(int days) {
    if (_days == days) {
      return;
    }
    setState(() {
      _days = days;
    });
    _load();
  }

  void _selectCategory(String category) {
    if (_category == category) {
      return;
    }
    setState(() {
      _category = category;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: WbTokens.canvas(context),
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: WbTokens.pagePadding,
          children: [
            _buildHeader(context),
            const SizedBox(height: 16),
            if (_error != null) _buildErrorCard(context, _error!),
            _buildKpiGrid(context),
            const SizedBox(height: 16),
            _buildTopSourcesCard(context),
            const SizedBox(height: 16),
            _buildFilterToolbar(context),
            const SizedBox(height: 12),
            _buildAuditListSection(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Row(
      children: [
        const KeenChatColorBadge(
          icon: Icons.shield_outlined,
          palette: KeenChatIconPalettes.ai,
          size: 40,
          iconSize: 20,
          radius: 12,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '安全与运营日志分析',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF131B2E),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '跨租户风控拦截、登录鉴权、Webhook 异常与平台运维实时聚合',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: WbTokens.muted(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final controls = _TimeWindowPillBar(
      selectedDays: _days,
      onSelect: _selectDays,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 680) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: 12),
              controls,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            const SizedBox(width: 16),
            controls,
          ],
        );
      },
    );
  }

  Widget _buildErrorCard(BuildContext context, String message) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const KeenChatColorBadge(
            icon: Icons.error_outline_rounded,
            palette: KeenChatIconPalettes.warning,
            size: 28,
            iconSize: 16,
            radius: 8,
            elevated: false,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid(BuildContext context) {
    final riskBlocks = _intVal(_kpis['riskBlocks']);
    final authEvents = _intVal(_kpis['authEvents']);
    final anomalies = _intVal(_kpis['anomalies']);
    final adminOps = _intVal(_kpis['adminOps']);

    final cards = [
      _AuditKpiCard(
        title: '风控拦截',
        value: '$riskBlocks',
        subtitle: '限流、无效邮箱、人机与越权',
        icon: Icons.gpp_bad_outlined,
        palette: const KeenChatIconPalette(
          gradientStart: Color(0xFFF43F5E),
          gradientEnd: Color(0xFFDC2626),
          iconColor: Colors.white,
          borderColor: Color(0xFFFDA4AF),
          glowColor: Color(0xFFEF4444),
        ),
      ),
      _AuditKpiCard(
        title: '认证登录',
        value: '$authEvents',
        subtitle: '坐席登录、失败与超管 SSO',
        icon: Icons.verified_user_outlined,
        palette: KeenChatIconPalettes.inbox,
      ),
      _AuditKpiCard(
        title: '异常告警',
        value: '$anomalies',
        subtitle: 'Webhook 投递失败等异常',
        icon: Icons.warning_amber_rounded,
        palette: KeenChatIconPalettes.warning,
      ),
      _AuditKpiCard(
        title: '运营管理',
        value: '$adminOps',
        subtitle: '开通、额度调整与订阅成单',
        icon: Icons.admin_panel_settings_outlined,
        palette: KeenChatIconPalettes.enterprise,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 960
            ? 4
            : width >= 560
                ? 2
                : 1;
        const gap = 12.0;
        final itemWidth = (width - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map((c) => SizedBox(width: itemWidth, child: c))
              .toList(),
        );
      },
    );
  }

  Widget _buildTopSourcesCard(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: WbTokens.cardPadding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WbTokens.cardRadius),
        border: Border.all(color: const Color(0xFFE2E7FF)),
        boxShadow: WbTokens.cardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const KeenChatColorBadge(
                icon: Icons.radar_outlined,
                palette: KeenChatIconPalettes.analytics,
                size: 32,
                iconSize: 17,
                radius: 9,
                elevated: false,
              ),
              const SizedBox(width: 10),
              Text(
                '高频来源 IP 排行（Top 6）',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF131B2E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_topSources.isEmpty)
            Text(
              '当前时间窗暂无带来源 IP 的审计事件。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: WbTokens.muted(context),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _topSources.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                final ip = (row['ip'] ?? '-').toString();
                final count = _intVal(row['count']);
                final riskCount = _intVal(row['riskCount']);
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF8FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E7FF)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${idx + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SelectableText(
                        ip,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$count 次',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF475569),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (riskCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '风险 $riskCount',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFB91C1C),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterToolbar(BuildContext context) {
    const categories = [
      ('all', '全部'),
      ('risk', '风控拦截'),
      ('auth', '认证登录'),
      ('anomaly', '异常告警'),
      ('admin', '运营管理'),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WbTokens.cardRadius),
        border: Border.all(color: const Color(0xFFE2E7FF)),
        boxShadow: WbTokens.softShadow(context),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: categories.map((cat) {
              final selected = _category == cat.$1;
              return InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _selectCategory(cat.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: selected
                        ? const LinearGradient(
                            colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                          )
                        : null,
                    color: selected ? null : const Color(0xFFF4F3FF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selected
                          ? Colors.transparent
                          : const Color(0xFFE2E7FF),
                    ),
                  ),
                  child: Text(
                    cat.$2,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索租户、IP、账号、动作或摘要...',
                hintStyle: const TextStyle(fontSize: 12.5),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                          _load();
                        },
                      ),
                filled: true,
                fillColor: const Color(0xFFFAF8FF),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFE2E7FF)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFE2E7FF)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                      color: Color(0xFF635BFF), width: 1.4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuditListSection(BuildContext context) {
    if (_loading && _items.isEmpty) {
      return Container(
        height: 220,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(WbTokens.cardRadius),
          border: Border.all(color: const Color(0xFFE2E7FF)),
        ),
        child: const CircularProgressIndicator(strokeWidth: 2.2),
      );
    }

    if (_items.isEmpty) {
      return _FrostedAuditEmptyCard(
        onReset: () {
          _searchController.clear();
          setState(() {
            _category = 'all';
            _query = '';
            _page = 1;
          });
          _load();
        },
      );
    }

    final currentPage = KsTablePagination.clampPage(_page, _items.length, _pageSize);
    final pagedItems = KsTablePagination.slice(_items, currentPage, _pageSize);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WbTokens.cardRadius),
        border: Border.all(color: const Color(0xFFE2E7FF)),
        boxShadow: WbTokens.cardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Row(
              children: [
                const Text(
                  '跨租户事件明细（最新 200 条）',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF131B2E),
                  ),
                ),
                const Spacer(),
                Text(
                  '共 ${_items.length} 条',
                  style: TextStyle(
                    fontSize: 12,
                    color: WbTokens.muted(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E7FF)),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: pagedItems.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: Color(0xFFF1F3FA)),
            itemBuilder: (context, index) => _AuditLogRow(item: pagedItems[index]),
          ),
          KsTablePagination(
            total: _items.length,
            page: currentPage,
            pageSize: _pageSize,
            onPageChanged: (next) => setState(() => _page = next),
            onPageSizeChanged: (nextSize) => setState(() {
              _pageSize = nextSize;
              _page = 1;
            }),
          ),
        ],
      ),
    );
  }

  int _intVal(dynamic v) => (v as num?)?.toInt() ?? 0;
}

/// 时间窗胶囊切换控件（24小时 / 近7天 / 近30天）。
class _TimeWindowPillBar extends StatelessWidget {
  const _TimeWindowPillBar({
    required this.selectedDays,
    required this.onSelect,
  });

  final int selectedDays;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const options = [
      (1, '24小时'),
      (7, '近7天'),
      (30, '近30天'),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE2E7FF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final active = selectedDays == opt.$1;
          return InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => onSelect(opt.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: active
                    ? const LinearGradient(
                        colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                      )
                    : null,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                opt.$2,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Luminous 风格审计 KPI 统计卡片。
class _AuditKpiCard extends StatelessWidget {
  const _AuditKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.palette,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final KeenChatIconPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WbTokens.cardRadius),
        border: Border.all(color: const Color(0xFFE2E7FF)),
        boxShadow: WbTokens.cardShadow(context),
      ),
      child: Row(
        children: [
          KeenChatColorBadge(
            icon: icon,
            palette: palette,
            size: 42,
            iconSize: 20,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF131B2E),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
        ],
      ),
    );
  }
}

/// 跨租户日志明细单行展示组件。
class _AuditLogRow extends StatelessWidget {
  const _AuditLogRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final category = (item['category'] ?? 'admin').toString();
    final rawAction = (item['action'] ?? '').toString();
    final action = _humanizeAuditAction(rawAction);
    final actor = (item['actorLabel'] ?? '').toString();
    final actorType = (item['actorType'] ?? '').toString();
    final tenantName = (item['tenantName'] ?? '').toString();
    final ip = (item['ip'] ?? '').toString();
    final summary = (item['summary'] ?? '').toString();
    final createdAt = _formatTime(item['createdAt']);

    final badgeStyle = _categoryBadge(category);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _CategoryChip(
                      label: badgeStyle.$1,
                      bgColor: badgeStyle.$2,
                      fgColor: badgeStyle.$3,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        action,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Color(0xFF131B2E),
                        ),
                      ),
                    ),
                    Text(
                      createdAt,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (summary.isNotEmpty)
                  Text(
                    summary,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF334155),
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (tenantName.isNotEmpty)
                      Text('租户: $tenantName',
                          style: const TextStyle(
                              fontSize: 11.5, color: Color(0xFF64748B))),
                    if (actor.isNotEmpty || actorType.isNotEmpty)
                      Text(
                        '主体: ${actor.isNotEmpty ? actor : actorType}',
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                    if (ip.isNotEmpty)
                      Text('IP: $ip',
                          style: const TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                              color: Color(0xFF64748B))),
                  ],
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 124,
                child: Text(
                  createdAt,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
              SizedBox(
                width: 90,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _CategoryChip(
                    label: badgeStyle.$1,
                    bgColor: badgeStyle.$2,
                    fgColor: badgeStyle.$3,
                  ),
                ),
              ),
              SizedBox(
                width: 175,
                child: Text(
                  action,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              SizedBox(
                width: 145,
                child: Text(
                  tenantName.isNotEmpty ? tenantName : '平台级',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
              SizedBox(
                width: 150,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      actor.isNotEmpty ? actor : actorType,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF334155),
                      ),
                    ),
                    if (ip.isNotEmpty)
                      Text(
                        ip,
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  summary.isNotEmpty ? summary : '-',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static String _humanizeAuditAction(String rawAction) {
    final a = rawAction.trim().toLowerCase();
    return switch (a) {
      'checkout.created' => '新建订阅收银订单',
      'checkout.paid' => '订阅订单已支付到账',
      'agent.sso_signup' => '授权注册新企业租户',
      'tenant.self_signup' => '邮箱自助注册新租户',
      'tenant.create' => '开通新企业租户',
      'tenant.update' => '企业资料或配置变更',
      'tenant.owner_reset' => '重置企业管理员密码',
      'tenant.telegram.update' => '更新 Telegram 客服配置',
      'quota.adjust' || 'quota.set' => '调整企业套餐与额度',
      'quota.add' => '一次性追加企业额度',
      'webhook.failed' => 'Webhook 回调投递失败',
      'signup.rate_limited' => '高频注册限流拦截',
      'signup.invalid_email' => '无效或测试邮箱拦截',
      'turnstile.blocked' => '人机校验拦截请求',
      'platform.sso_login' => '超管登录控制台',
      'platform.sso_forbidden' => '非授权访问超管台被拒',
      'platform.login' => '超管账密登录',
      'platform.login_failed' => '超管登录校验失败',
      'agent.sso_login' || 'agent.login' => '坐席登录工作台',
      'agent.login_failed' => '坐席登录校验失败',
      _ => a.contains('checkout') || a.contains('order') || a.contains('renew')
          ? '订阅订单状态更新'
          : a.contains('signup') || a.contains('tenant')
              ? '企业租户状态变更'
              : a.contains('quota')
                  ? '企业服务额度变更'
                  : a.contains('webhook')
                      ? 'Webhook 投递动态'
                      : a.contains('login') || a.contains('sso')
                          ? '账号登录认证动态'
                          : a.contains('rate_limited') ||
                                  a.contains('blocked') ||
                                  a.contains('forbidden')
                              ? '安全风控拦截告警'
                              : a.contains('failed') || a.contains('error')
                                  ? '系统异常告警'
                                  : '平台运营操作记录',
    };
  }

  static (String, Color, Color) _categoryBadge(String category) {
    switch (category) {
      case 'risk':
        return ('风控拦截', const Color(0xFFFEE2E2), const Color(0xFFB91C1C));
      case 'auth':
        return ('认证登录', const Color(0xFFE0E7FF), const Color(0xFF3730A3));
      case 'anomaly':
        return ('异常告警', const Color(0xFFFEF3C7), const Color(0xFFB45309));
      default:
        return ('运营管理', const Color(0xFFF3E8FF), const Color(0xFF6B21A8));
    }
  }

  static String _formatTime(dynamic raw) {
    final dt = DateTime.tryParse('${raw ?? ''}')?.toLocal();
    if (dt == null) {
      return '-';
    }
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }
}

/// 日志分类徽章标签。
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.bgColor,
    required this.fgColor,
  });

  final String label;
  final Color bgColor;
  final Color fgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fgColor,
        ),
      ),
    );
  }
}

/// 方案 A 磨砂层叠空状态卡片（无原生 Emoji）。
class _FrostedAuditEmptyCard extends StatelessWidget {
  const _FrostedAuditEmptyCard({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xF5FFFFFF), Color(0xEAF4F2FF)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E7FF)),
            boxShadow: WbTokens.cardShadow(context),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const KeenChatColorBadge(
                icon: Icons.verified_outlined,
                palette: KeenChatIconPalettes.ai,
                size: 52,
                iconSize: 26,
                radius: 14,
              ),
              const SizedBox(height: 14),
              const Text(
                '当前筛选条件下暂无安全或运营日志',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF131B2E),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '可尝试切换更长时间窗或清空筛选条件重新检索。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                label: const Text('重置筛选条件'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
