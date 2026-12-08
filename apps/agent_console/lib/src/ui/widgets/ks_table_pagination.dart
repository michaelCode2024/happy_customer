import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 通用列表与表格分页控件，遵循 Luminous 浅色紫靛视觉规范。
///
/// 当总条数不超过 10 条时自动隐藏，超过 10 条时展示总条数、每页条数切换与页码导航。
class KsTablePagination extends StatelessWidget {
  /// 创建表格分页栏。
  const KsTablePagination({
    super.key,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.onPageChanged,
    this.onPageSizeChanged,
    this.pageSizeOptions = const <int>[10, 20, 50],
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
  });

  /// 数据总条数。
  final int total;

  /// 当前页码（从 1 开始）。
  final int page;

  /// 当前每页展示条数，默认 10 条。
  final int pageSize;

  /// 页码切换回调。
  final ValueChanged<int> onPageChanged;

  /// 每页条数切换回调；为空时不渲染每页条数选择器。
  final ValueChanged<int>? onPageSizeChanged;

  /// 可选每页条数档位。
  final List<int> pageSizeOptions;

  /// 分页栏内边距。
  final EdgeInsetsGeometry padding;

  /// 将页码安全钳制在合法范围内，防止数据筛选缩短后越界。
  static int clampPage(int page, int total, int pageSize) {
    final safeSize = math.max(1, pageSize);
    final totalPages = math.max(1, (total / safeSize).ceil());
    if (page < 1) return 1;
    if (page > totalPages) return totalPages;
    return page;
  }

  /// 按当前页码与每页条数截取当前页数据子集。
  static List<T> slice<T>(List<T> items, int page, int pageSize) {
    if (items.isEmpty) return const [];
    final safeSize = math.max(1, pageSize);
    final safePage = clampPage(page, items.length, safeSize);
    final start = (safePage - 1) * safeSize;
    if (start >= items.length) return const [];
    final end = math.min(items.length, start + safeSize);
    return items.sublist(start, end);
  }

  @override
  Widget build(BuildContext context) {
    if (total <= 10) {
      return const SizedBox.shrink();
    }
    final safeSize = math.max(1, pageSize);
    final totalPages = math.max(1, (total / safeSize).ceil());
    final current = clampPage(page, total, safeSize);
    final pages = _visiblePages(current, totalPages);

    return Container(
      padding: padding,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFE2E7FF))),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '共 $total 条 · 第 $current / $totalPages 页',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF5B647A),
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (onPageSizeChanged != null) ...<Widget>[
                const SizedBox(width: 12),
                Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E7FF)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: pageSizeOptions.contains(safeSize)
                          ? safeSize
                          : pageSizeOptions.first,
                      isDense: true,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF131B2E),
                        fontWeight: FontWeight.w600,
                      ),
                      items: pageSizeOptions
                          .map(
                            (size) => DropdownMenuItem<int>(
                              value: size,
                              child: Text('$size 条/页'),
                            ),
                          )
                          .toList(),
                      onChanged: (next) {
                        if (next != null && next != safeSize) {
                          onPageSizeChanged!(next);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _NavButton(
                label: '上一页',
                enabled: current > 1,
                onTap: () => onPageChanged(current - 1),
              ),
              const SizedBox(width: 6),
              for (final p in pages)
                if (p == -1)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '…',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF8A94A8),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _PagePill(
                      page: p,
                      active: p == current,
                      onTap: () => onPageChanged(p),
                    ),
                  ),
              const SizedBox(width: 6),
              _NavButton(
                label: '下一页',
                enabled: current < totalPages,
                onTap: () => onPageChanged(current + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<int> _visiblePages(int current, int totalPages) {
    if (totalPages <= 7) {
      return List<int>.generate(totalPages, (i) => i + 1);
    }
    final out = <int>[1];
    final start = math.max(2, current - 1);
    final end = math.min(totalPages - 1, current + 1);
    if (start > 2) out.add(-1);
    for (int p = start; p <= end; p++) {
      out.add(p);
    }
    if (end < totalPages - 1) out.add(-1);
    out.add(totalPages);
    return out;
  }
}

/// 分页前后翻页按钮。
class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? Colors.white : const Color(0xFFF6F7FB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled ? const Color(0xFFE2E7FF) : const Color(0xFFECEFF8),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: enabled ? const Color(0xFF131B2E) : const Color(0xFFA0A8B8),
          ),
        ),
      ),
    );
  }
}

/// 单个页码胶囊按钮，当前页使用 Luminous 紫靛渐变高亮。
class _PagePill extends StatelessWidget {
  const _PagePill({
    required this.page,
    required this.active,
    required this.onTap,
  });

  final int page;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: active ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: active
              ? const LinearGradient(
                  colors: <Color>[Color(0xFF635BFF), Color(0xFF7928CA)],
                )
              : null,
          color: active ? null : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: active ? null : Border.all(color: const Color(0xFFE2E7FF)),
        ),
        child: Text(
          '$page',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : const Color(0xFF131B2E),
          ),
        ),
      ),
    );
  }
}
