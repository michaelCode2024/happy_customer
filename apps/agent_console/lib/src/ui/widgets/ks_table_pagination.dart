import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';

/// 表格翻页或筛选异步加载时的半透明磨砂旋转加载遮罩容器。
///
/// 在原有数据行之上叠加柔和磨砂玻璃层与紫靛旋转指示器，避免翻页抖动并阻断重复点击。
class KsTableLoadingOverlay extends StatelessWidget {
  /// 构造表格磨砂加载遮罩。
  const KsTableLoadingOverlay({
    super.key,
    required this.loading,
    required this.child,
    this.label = '正在加载数据…',
  });

  final bool loading;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (loading)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 3.5, sigmaY: 3.5),
                child: ColoredBox(
                  color: const Color(0xB8FAF8FF),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFE2E7FF)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x18635BFF),
                            blurRadius: 16,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.1,
                              color: Color(0xFF635BFF),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF5347EE),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 通用列表与表格分页控件，遵循 Luminous 浅色紫靛视觉规范。
///
/// 当总条数不超过 10 条时自动隐藏，超过 10 条时展示总条数、每页条数切换、页码导航与页码直达跳转；
/// 支持在异步加载期间展示局部加载指示并禁用翻页交互。
class KsTablePagination extends StatefulWidget {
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
    this.loading = false,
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

  /// 是否处于分页请求加载中；为 true 时禁用分页控件并展示加载提示。
  final bool loading;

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
  State<KsTablePagination> createState() => _KsTablePaginationState();
}

class _KsTablePaginationState extends State<KsTablePagination> {
  late final TextEditingController _jumpCtrl =
      TextEditingController(text: '${math.max(1, widget.page)}');

  @override
  void didUpdateWidget(KsTablePagination oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clamped = KsTablePagination.clampPage(
        widget.page, widget.total, widget.pageSize);
    if (_jumpCtrl.text != '$clamped') {
      _jumpCtrl.text = '$clamped';
    }
  }

  @override
  void dispose() {
    _jumpCtrl.dispose();
    super.dispose();
  }

  void _submitJump(int totalPages, int current) {
    if (widget.loading) return;
    final parsed = int.tryParse(_jumpCtrl.text.trim());
    if (parsed == null) {
      _jumpCtrl.text = '$current';
      return;
    }
    final target = parsed.clamp(1, totalPages);
    _jumpCtrl.text = '$target';
    if (target != current) {
      widget.onPageChanged(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.total <= 10) {
      return const SizedBox.shrink();
    }
    final safeSize = math.max(1, widget.pageSize);
    final totalPages = math.max(1, (widget.total / safeSize).ceil());
    final current =
        KsTablePagination.clampPage(widget.page, widget.total, safeSize);
    final pages = _visiblePages(current, totalPages);
    final busy = widget.loading;

    return Container(
      padding: widget.padding,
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
                '共 ${widget.total} 条 · 第 $current / $totalPages 页',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF5B647A),
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (widget.onPageSizeChanged != null) ...<Widget>[
                const SizedBox(width: 12),
                IgnorePointer(
                  ignoring: busy,
                  child: Opacity(
                    opacity: busy ? 0.55 : 1.0,
                    child: LuminousCompactDropdown<int>(
                      value: widget.pageSizeOptions.contains(safeSize)
                          ? safeSize
                          : widget.pageSizeOptions.first,
                      tooltip: '选择每页展示条数',
                      options: widget.pageSizeOptions
                          .map(
                            (size) => LuminousDropdownOption<int>(
                              value: size,
                              label: '$size 条/页',
                              icon: Icons.view_list_rounded,
                              palette: KeenChatIconPalettes.inbox,
                            ),
                          )
                          .toList(),
                      onChanged: (next) {
                        if (next != safeSize) {
                          widget.onPageSizeChanged!(next);
                        }
                      },
                    ),
                  ),
                ),
              ],
              if (busy) ...<Widget>[
                const SizedBox(width: 12),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF635BFF),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  '正在加载…',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF635BFF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 6,
            children: <Widget>[
              _NavButton(
                label: '上一页',
                enabled: !busy && current > 1,
                onTap: () => widget.onPageChanged(current - 1),
              ),
              const SizedBox(width: 2),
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
                  _PagePill(
                    page: p,
                    active: p == current,
                    enabled: !busy,
                    onTap: () => widget.onPageChanged(p),
                  ),
              const SizedBox(width: 2),
              _NavButton(
                label: '下一页',
                enabled: !busy && current < totalPages,
                onTap: () => widget.onPageChanged(current + 1),
              ),
              if (totalPages > 1) ...<Widget>[
                const SizedBox(width: 6),
                const Text(
                  '跳至',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF5B647A),
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 30,
                  child: TextField(
                    controller: _jumpCtrl,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF131B2E),
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 6),
                      filled: true,
                      fillColor: busy ? const Color(0xFFF6F7FB) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: Color(0xFFE2E7FF)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: Color(0xFFE2E7FF)),
                      ),
                    ),
                    onSubmitted: (_) => _submitJump(totalPages, current),
                  ),
                ),
                _NavButton(
                  label: '直达',
                  enabled: !busy,
                  onTap: () => _submitJump(totalPages, current),
                ),
              ],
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
        decoration: BoxDecoration(
          color: enabled ? Colors.white : const Color(0xFFF6F7FB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled ? const Color(0xFFE2E7FF) : const Color(0xFFECEFF8),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: enabled ? const Color(0xFF131B2E) : const Color(0xFFA0A8B8),
              ),
            ),
          ],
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
    this.enabled = true,
    required this.onTap,
  });

  final int page;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: (active || !enabled) ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$page',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : const Color(0xFF131B2E),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
