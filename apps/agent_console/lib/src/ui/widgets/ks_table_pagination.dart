import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 表格翻页或筛选异步加载时的半透明磨砂旋转加载遮罩容器。
///
/// 在原有数据行之上叠加柔和磨砂玻璃层与紫靛旋转指示器，避免翻页抖动并阻断重复点击。
class KsTableLoadingOverlay extends StatelessWidget {
  /// 构造表格磨砂加载遮罩。
  const KsTableLoadingOverlay({
    super.key,
    required this.loading,
    required this.child,
    this.label,
  });

  final bool loading;
  final Widget child;
  final String? label;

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
                            label ?? AppLocale.tr('正在加载数据…', 'Loading data...'),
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

/// 通用列表与表格分页控件，1:1 对齐 KitSpry UI `KsPagination` 浅色紫靛视觉规范。
///
/// 全部控件统一采用 `32px` 高度、`9px` 圆角与 `#E2E7FF` 描边，宽屏单行两端对齐，
/// 窄栏（`< 560px`）自动收紧为紧凑单行（总数 + 条数切换 + 图标翻页与页码），杜绝错位与折行；
/// 当总条数不超过 10 条时自动隐藏。
class KsTablePagination extends StatefulWidget {
  /// 创建表格分页栏。
  const KsTablePagination({
    super.key,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.onPageChanged,
    this.onPageSizeChanged,
    this.pageSizeOptions = const <int>[10, 20, 50, 100],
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
  static const double _controlHeight = 32;
  static const double _controlRadius = 9;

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
    final busy = widget.loading;

    return Container(
      padding: widget.padding,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E7FF))),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final pages = compact
              ? _compactPages(current, totalPages)
              : _visiblePages(current, totalPages);

          if (compact) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        text: '共 ',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                        children: [
                          TextSpan(
                            text: '${widget.total}',
                            style: const TextStyle(
                              color: Color(0xFF131B2E),
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const TextSpan(text: ' 条'),
                        ],
                      ),
                    ),
                    if (busy) ...<Widget>[
                      const SizedBox(width: 8),
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF635BFF),
                        ),
                      ),
                    ],
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    if (widget.onPageSizeChanged != null) ...<Widget>[
                      _SizeChanger(
                        value: widget.pageSizeOptions.contains(safeSize)
                            ? safeSize
                            : widget.pageSizeOptions.first,
                        options: widget.pageSizeOptions,
                        compact: true,
                        disabled: busy,
                        onChanged: (next) {
                          if (next != safeSize) {
                            widget.onPageSizeChanged!(next);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    _IconNavButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: '上一页',
                      enabled: !busy && current > 1,
                      onTap: () => widget.onPageChanged(current - 1),
                    ),
                    const SizedBox(width: 4),
                    for (final p in pages) ...<Widget>[
                      if (p == -1)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 3),
                          child: Text(
                            '…',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF94A3B8),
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
                      const SizedBox(width: 4),
                    ],
                    _IconNavButton(
                      icon: Icons.chevron_right_rounded,
                      tooltip: '下一页',
                      enabled: !busy && current < totalPages,
                      onTap: () => widget.onPageChanged(current + 1),
                    ),
                  ],
                ),
              ],
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text.rich(
                    TextSpan(
                      text: '共 ',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                      ),
                      children: [
                        TextSpan(
                          text: '${widget.total}',
                          style: const TextStyle(
                            color: Color(0xFF131B2E),
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const TextSpan(text: ' 条'),
                      ],
                    ),
                  ),
                  if (busy) ...<Widget>[
                    const SizedBox(width: 10),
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
              Flexible(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    if (widget.onPageSizeChanged != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: _SizeChanger(
                          value: widget.pageSizeOptions.contains(safeSize)
                              ? safeSize
                              : widget.pageSizeOptions.first,
                          options: widget.pageSizeOptions,
                          compact: false,
                          disabled: busy,
                          onChanged: (next) {
                            if (next != safeSize) {
                              widget.onPageSizeChanged!(next);
                            }
                          },
                        ),
                      ),
                    _NavButton(
                      label: '上一页',
                      enabled: !busy && current > 1,
                      onTap: () => widget.onPageChanged(current - 1),
                    ),
                    for (final p in pages)
                      if (p == -1)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            '…',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF94A3B8),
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
                    _NavButton(
                      label: '下一页',
                      enabled: !busy && current < totalPages,
                      onTap: () => widget.onPageChanged(current + 1),
                    ),
                    if (totalPages > 1) ...<Widget>[
                      const SizedBox(width: 4),
                      const Text(
                        '跳至',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      Container(
                        width: 50,
                        height: _controlHeight,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: busy ? const Color(0xFFF6F7FB) : Colors.white,
                          borderRadius: BorderRadius.circular(_controlRadius),
                          border: Border.all(color: const Color(0xFFE2E7FF)),
                        ),
                        child: TextField(
                          controller: _jumpCtrl,
                          enabled: !busy,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          textAlignVertical: TextAlignVertical.center,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF131B2E),
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          decoration: const InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            filled: false,
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 6, vertical: 0),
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
              ),
            ],
          );
        },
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

  List<int> _compactPages(int current, int totalPages) {
    if (totalPages <= 4) {
      return List<int>.generate(totalPages, (i) => i + 1);
    }
    if (current <= 2) return <int>[1, 2, -1, totalPages];
    if (current >= totalPages - 1) {
      return <int>[1, -1, totalPages - 1, totalPages];
    }
    return <int>[1, -1, current, -1, totalPages];
  }
}

/// 精简纯白条数选择器，对齐 `KsPagination.vue` 的 `32px` 高度与 `9px` 圆角无图标触发器。
class _SizeChanger extends StatelessWidget {
  const _SizeChanger({
    required this.value,
    required this.options,
    required this.compact,
    required this.disabled,
    required this.onChanged,
  });

  final int value;
  final List<int> options;
  final bool compact;
  final bool disabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.55 : 1.0,
      child: PopupMenuButton<int>(
        enabled: !disabled,
        tooltip: '选择每页展示条数',
        initialValue: value,
        offset: const Offset(0, 38),
        elevation: 10,
        shadowColor: const Color(0x26131B2E),
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: const BorderSide(color: Color(0xFFE2E7FF)),
        ),
        menuPadding: const EdgeInsets.all(6),
        onSelected: onChanged,
        itemBuilder: (context) => [
          for (final size in options)
            PopupMenuItem<int>(
              value: size,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: size == value
                      ? const Color(0x17635BFF)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$size 条/页',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            size == value ? FontWeight.w600 : FontWeight.w500,
                        color: size == value
                            ? const Color(0xFF635BFF)
                            : const Color(0xFF131B2E),
                      ),
                    ),
                    if (size == value)
                      const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: Color(0xFF635BFF),
                      ),
                  ],
                ),
              ),
            ),
        ],
        child: Container(
          height: 32,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: const Color(0xFFE2E7FF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                compact ? '$value/页' : '$value 条/页',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF131B2E),
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 15,
                color: Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 分页文字导航按钮（`32px` 高度、`9px` 圆角）。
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(9),
        hoverColor: const Color(0xFFF2F3FF),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: enabled ? Colors.white : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: enabled
                  ? const Color(0xFFE2E7FF)
                  : const Color(0xFFEEF1FA),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: enabled
                  ? const Color(0xFF475569)
                  : const Color(0xFFA0A8B8),
            ),
          ),
        ),
      ),
    );
  }
}

/// 窄栏紧凑分页图标按钮（`32×32`、`9px` 圆角）。
class _IconNavButton extends StatelessWidget {
  const _IconNavButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(9),
          hoverColor: const Color(0xFFF2F3FF),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: enabled ? Colors.white : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: enabled
                    ? const Color(0xFFE2E7FF)
                    : const Color(0xFFEEF1FA),
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 17,
              color: enabled
                  ? const Color(0xFF475569)
                  : const Color(0xFFA0A8B8),
            ),
          ),
        ),
      ),
    );
  }
}

/// 单个页码胶囊按钮（`32×32`、`9px` 圆角），当前页使用 Luminous 紫靛渐变高亮。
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: (active || !enabled) ? null : onTap,
        borderRadius: BorderRadius.circular(9),
        hoverColor: const Color(0xFFF2F3FF),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(minWidth: 32),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[Color(0xFF6B63FF), Color(0xFF584EF2)],
                  )
                : null,
            color: active ? null : Colors.white,
            borderRadius: BorderRadius.circular(9),
            border: active ? null : Border.all(color: const Color(0xFFE2E7FF)),
            boxShadow: active
                ? const [
                    BoxShadow(
                      color: Color(0x40635BFF),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            '$page',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : const Color(0xFF475569),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
