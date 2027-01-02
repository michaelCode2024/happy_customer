import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';

/// 超管台「平台营收与订阅订单」多维分析看板与跨租户全量付款订单分页总表。
///
/// 全部数据由 `/api/v1/platform/revenue` 实时聚合真实结账与注册审计记录返回，
/// 涵盖累计/本月/今日实收趋势、29U/299U/1499U 套餐占比、7 天试用转付费率与注册渠道分布。
class PlatformRevenuePage extends StatefulWidget {
  const PlatformRevenuePage({super.key, required this.controller});

  final PlatformController controller;

  @override
  State<PlatformRevenuePage> createState() => _PlatformRevenuePageState();
}

class _PlatformRevenuePageState extends State<PlatformRevenuePage> {
  int _days = 30;
  bool _monthlyMode = false;
  String _statusFilter = 'ALL';
  String _planFilter = 'ALL';
  String _query = '';
  int _page = 1;
  int _pageSize = 10;

  bool _loading = true;
  bool _ordersLoading = false;
  String? _error;
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _dailyTrend = const [];
  List<Map<String, dynamic>> _monthlyTrend = const [];
  List<Map<String, dynamic>> _planBreakdown = const [];
  List<Map<String, dynamic>> _signupChannels = const [];
  List<Map<String, dynamic>> _orders = const [];
  int _ordersTotal = 0;

  int _generation = 0;
  int _lastRefreshTick = 0;
  Timer? _debounce;
  final TextEditingController _searchCtrl = TextEditingController();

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
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (widget.controller.refreshTick != _lastRefreshTick) {
      _lastRefreshTick = widget.controller.refreshTick;
      _load();
    }
  }

  Future<void> _load({bool ordersOnly = false}) async {
    final gen = ++_generation;
    final useOrdersOnly = ordersOnly && _summary.isNotEmpty;
    setState(() {
      if (useOrdersOnly) {
        _ordersLoading = true;
      } else {
        _loading = true;
      }
      _error = null;
    });
    try {
      final res = await widget.controller.api.revenue(
        days: _days,
        status: _statusFilter,
        plan: _planFilter,
        query: _query,
        limit: _pageSize,
        offset: (_page - 1) * _pageSize,
        ordersOnly: useOrdersOnly,
      );
      if (!mounted || gen != _generation) return;
      final ordersBlock =
          (res['orders'] as Map?)?.cast<String, dynamic>() ?? const {};
      setState(() {
        if (!useOrdersOnly) {
          _summary =
              (res['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
          _dailyTrend = _asMapList(res['dailyTrend']);
          _monthlyTrend = _asMapList(res['monthlyTrend']);
          _planBreakdown = _asMapList(res['planBreakdown']);
          _signupChannels = _asMapList(res['signupChannels']);
        }
        _orders = _asMapList(ordersBlock['items']);
        _ordersTotal = (ordersBlock['total'] as num?)?.toInt() ?? _orders.length;
        _loading = false;
        _ordersLoading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e is ApiException ? e.message : '加载营收与订单数据失败，请重试';
        _loading = false;
        _ordersLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> _asMapList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  double _numVal(Map<String, dynamic> map, String key) =>
      (map[key] as num?)?.toDouble() ?? 0.0;

  int _intVal(Map<String, dynamic> map, String key) =>
      (map[key] as num?)?.toInt() ?? 0;

  /// 将美元计价实收换算为人民币展示，保持超管中文台金额口径统一。
  String _cny(double usdValue) => '¥${(usdValue * 7.25).toStringAsFixed(2)}';

  Widget _card({required Widget child}) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E4F6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0E635BFF),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalRevenue = _numVal(_summary, 'totalRevenueUsd');
    final monthRevenue = _numVal(_summary, 'monthRevenueUsd');
    final todayRevenue = _numVal(_summary, 'todayRevenueUsd');
    final paidOrders = _intVal(_summary, 'paidOrdersCount');
    final pendingOrders = _intVal(_summary, 'pendingOrdersCount');
    final totalTenants = _intVal(_summary, 'totalTenants');
    final convertedTenants = _intVal(_summary, 'convertedTenants');
    final conversionRate = _numVal(_summary, 'trialConversionRate');

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // 顶栏标题与周期控制
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeenChatColorBadge(
                  icon: Icons.payments_outlined,
                  glyph: KeenChatGlyph.stats,
                  palette: KeenChatIconPalettes.enterprise,
                  size: 40,
                ),
                SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '平台营收与订阅订单',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '基于真实收银到账与租户注册审计汇总全平台实收趋势、套餐占比与转化率',
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 6,
              children: [
                for (final d in const [7, 30, 90, 365])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('近 $d 天'),
                      selected: _days == d,
                      onSelected: (_) {
                        if (_days == d) return;
                        setState(() => _days = d);
                        _load();
                      },
                    ),
                  ),
                KsRefreshIconButton(
                  tooltip: '刷新营收数据',
                  loading: _loading,
                  onPressed: _loading ? null : _load,
                ),
              ],
            ),
          ],
        ),
        if (_loading) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECDD3)),
            ),
            child: Text(
              _error!,
              style: const TextStyle(color: Color(0xFFBE123C), fontSize: 13),
            ),
          ),
        ],
        const SizedBox(height: 18),

        // KPI 指标卡片
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 1000
                ? 5
                : constraints.maxWidth >= 640
                    ? 3
                    : 2;
            final cardWidth =
                (constraints.maxWidth - 12 * (cols - 1)) / cols;
            final metrics = [
              ('累计实收（人民币）', _cny(totalRevenue), '全周期已到账订单汇总', const Color(0xFF701CEB)),
              ('本月实收（人民币）', _cny(monthRevenue), '按北京时间自然月统计', const Color(0xFF059669)),
              ('今日实收（人民币）', _cny(todayRevenue), '今日实时链上到账', const Color(0xFF0284C7)),
              ('成交 / 待付订单', '$paidOrders / $pendingOrders', '已确认到账 vs 待支付', const Color(0xFF7C3AED)),
              (
                '试用转付费率',
                '${conversionRate.toStringAsFixed(1)}%',
                '已付费 $convertedTenants / 总租户 $totalTenants',
                const Color(0xFFD97706),
              ),
            ];
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final m in metrics)
                  SizedBox(
                    width: cardWidth,
                    child: _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.$1,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            m.$2,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: m.$4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            m.$3,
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
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // 实收趋势图（按日 / 按月切换）
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _monthlyMode ? '近 12 个月实收趋势' : '近 $_days 天按日实收趋势',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          '仅统计真实已到账订单金额（折合人民币），无成交日期显示为 0',
                          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(value: false, label: Text('按日')),
                      ButtonSegment<bool>(value: true, label: Text('按月')),
                    ],
                    selected: {_monthlyMode},
                    onSelectionChanged: (s) =>
                        setState(() => _monthlyMode = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildTrendChart(_monthlyMode ? _monthlyTrend : _dailyTrend),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 套餐占比 & 注册渠道分布
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 860;
            final planCard = _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '商业套餐成交占比',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '按 ¥210/月 · ¥2,168/年 · ¥10,868/年 三档套餐统计实收与订单数',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 14),
                  for (final item in _planBreakdown)
                    _buildProgressRow(
                      label: '${item['label'] ?? item['plan'] ?? ''}',
                      trailing:
                          '${_cny(_numVal(item, 'revenueUsd'))} · ${_intVal(item, 'orders')} 单 (${_numVal(item, 'sharePct').toStringAsFixed(1)}%)',
                      pct: _numVal(item, 'sharePct') / 100,
                      color: switch ('${item['plan']}') {
                        'STARTER' => const Color(0xFF701CEB),
                        'GROWTH' => const Color(0xFF059669),
                        _ => const Color(0xFFD97706),
                      },
                    ),
                ],
              ),
            );
            final channelCard = _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '企业租户注册渠道分布',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '精准区分 Google 一键注册、Telegram 一键注册、邮箱自助与超管开通',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 14),
                  for (final ch in _signupChannels)
                    _buildProgressRow(
                      label: '${ch['label'] ?? ch['channel'] ?? ''}',
                      trailing:
                          '${_intVal(ch, 'tenants')} 家 (${_numVal(ch, 'sharePct').toStringAsFixed(1)}%)',
                      pct: _numVal(ch, 'sharePct') / 100,
                      color: switch ('${ch['channel']}') {
                        'google' => const Color(0xFF641BCF),
                        'telegram' => const Color(0xFF0284C7),
                        'email' => const Color(0xFF059669),
                        _ => const Color(0xFF64748B),
                      },
                    ),
                ],
              ),
            );
            if (stacked) {
              return Column(
                children: [planCard, const SizedBox(height: 14), channelCard],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: planCard),
                const SizedBox(width: 14),
                Expanded(child: channelCard),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // 跨租户全量付款订单分页总表
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  Text(
                    '全平台订阅订单总表（共 $_ordersTotal 条）',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final st in const [
                        ('ALL', '全部状态'),
                        ('PAID', '已支付'),
                        ('PENDING', '待支付'),
                      ])
                        ChoiceChip(
                          label: Text(st.$2),
                          selected: _statusFilter == st.$1,
                          onSelected: (_) {
                            if (_statusFilter == st.$1) return;
                            setState(() {
                              _statusFilter = st.$1;
                              _page = 1;
                            });
                            _load();
                          },
                        ),
                      for (final pl in const [
                        ('ALL', '全部套餐'),
                        ('STARTER', '¥210/月'),
                        ('GROWTH', '¥2,168/年'),
                        ('ENTERPRISE', '¥10,868/年'),
                      ])
                        ChoiceChip(
                          label: Text(pl.$2),
                          selected: _planFilter == pl.$1,
                          onSelected: (_) {
                            if (_planFilter == pl.$1) return;
                            setState(() {
                              _planFilter = pl.$1;
                              _page = 1;
                            });
                            _load();
                          },
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchCtrl,
                onChanged: (v) {
                  _query = v;
                  _page = 1;
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300),
                      () => _load(ordersOnly: true));
                },
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 18),
                  hintText: '搜索订单号、企业名称、标识或链上交易哈希',
                ),
              ),
              const SizedBox(height: 10),
              if (_ordersLoading || _loading)
                const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 4),
              if (_orders.isEmpty && !_loading && !_ordersLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      '当前筛选条件下暂无订阅订单记录',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minWidth: constraints.maxWidth),
                        child: DataTable(
                          columnSpacing: 18,
                          headingRowHeight: 42,
                          dataRowMinHeight: 54,
                          dataRowMaxHeight: 68,
                          columns: const [
                            DataColumn(label: Text('商户订单号')),
                            DataColumn(label: Text('企业租户')),
                            DataColumn(label: Text('套餐与时长')),
                            DataColumn(label: Text('金额')),
                            DataColumn(label: Text('状态')),
                            DataColumn(label: Text('下单时间（北京）')),
                            DataColumn(label: Text('到账时间（北京）')),
                            DataColumn(label: Text('链上哈希')),
                          ],
                          rows: _orders.map((ord) {
                            final paid = ord['status'] == 'PAID';
                            final mchNo = '${ord['mchOrderNo'] ?? ord['orderNo'] ?? ''}';
                            final txHash = '${ord['txHash'] ?? ''}'.trim();
                            final months = _intVal(ord, 'months');
                            final coin = '${ord['coin'] ?? 'USDT'}';
                            final amt = _numVal(ord, 'amountUsd');
                            return DataRow(
                              cells: [
                                DataCell(
                                  InkWell(
                                    onTap: mchNo.isEmpty
                                        ? null
                                        : () {
                                            Clipboard.setData(
                                                ClipboardData(text: mchNo));
                                            showDeskNotice(
                                                context, '已复制订单号：$mchNo');
                                          },
                                    child: Text(
                                      mchNo.isEmpty ? '—' : mchNo,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${ord['tenantName'] ?? '未知企业'}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                      if ('${ord['tenantSlug'] ?? ''}'.isNotEmpty)
                                        Text(
                                          '${ord['tenantSlug']}',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                  color:
                                                      const Color(0xFF64748B)),
                                        ),
                                    ],
                                  ),
                                ),
                                DataCell(Text(
                                  '${planLabel('${ord['plan'] ?? ''}')} · ${months > 0 ? '$months 个月' : '—'}',
                                )),
                                DataCell(Text(
                                  '${_cny(amt)} ($coin)',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                )),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: paid
                                          ? const Color(0xFFECFDF5)
                                          : const Color(0xFFFFFBEB),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      paid ? '已支付' : '待支付',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: paid
                                            ? const Color(0xFF059669)
                                            : const Color(0xFFD97706),
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(Text(
                                    beijingTimeFromRaw(ord['createdAt']))),
                                DataCell(
                                    Text(beijingTimeFromRaw(ord['paidAt']))),
                                DataCell(
                                  txHash.isEmpty
                                      ? const Text('—')
                                      : InkWell(
                                          onTap: () {
                                            Clipboard.setData(
                                                ClipboardData(text: txHash));
                                            showDeskNotice(
                                                context, '已复制链上交易哈希');
                                          },
                                          child: Text(
                                            txHash.length > 16
                                                ? '${txHash.substring(0, 8)}...${txHash.substring(txHash.length - 6)}'
                                                : txHash,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 11.5,
                                              color: Color(0xFF641BCF),
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 8),
              KsTablePagination(
                total: _ordersTotal,
                page: KsTablePagination.clampPage(_page, _ordersTotal, _pageSize),
                pageSize: _pageSize,
                loading: _ordersLoading || _loading,
                onPageChanged: (next) {
                  setState(() => _page = next);
                  _load(ordersOnly: true);
                },
                onPageSizeChanged: (nextSize) {
                  setState(() {
                    _pageSize = nextSize;
                    _page = 1;
                  });
                  _load(ordersOnly: true);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProgressRow({
    required String label,
    required String trailing,
    required double pct,
    required Color color,
  }) {
    final clamped = pct.isNaN ? 0.0 : pct.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                trailing,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: clamped,
              minHeight: 8,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrendChart(List<Map<String, dynamic>> points) {
    if (points.isEmpty) {
      return const SizedBox(
        height: 150,
        child: Center(
          child: Text('暂无趋势数据', style: TextStyle(color: Color(0xFF68758C))),
        ),
      );
    }
    final maxVal = points.fold<double>(
      0.0,
      (prev, item) => math.max(prev, _numVal(item, 'revenueUsd')),
    );
    final displayPoints = points.length > 30
        ? points.sublist(points.length - 30)
        : points;
    return SizedBox(
      height: 170,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final item in displayPoints)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Tooltip(
                  message:
                      '${item['bucket']} · ${_cny(_numVal(item, 'revenueUsd'))} (${_intVal(item, 'orders')} 单)',
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: maxVal <= 0
                                ? 0.03
                                : math.max(
                                    0.04,
                                    _numVal(item, 'revenueUsd') / maxVal,
                                  ),
                            child: Container(
                              width: double.infinity,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: _numVal(item, 'revenueUsd') > 0
                                      ? const [
                                          Color(0xFF701CEB),
                                          Color(0xFF8B5CF6),
                                        ]
                                      : const [
                                          Color(0xFFE2E8F0),
                                          Color(0xFFE2E8F0),
                                        ],
                                ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _shortBucket('${item['bucket'] ?? ''}'),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: Color(0xFF68758C),
                        ),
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

  String _shortBucket(String raw) {
    if (raw.length >= 10) {
      return raw.substring(5, 10);
    }
    if (raw.length >= 7) {
      return raw.substring(2, 7);
    }
    return raw;
  }
}
