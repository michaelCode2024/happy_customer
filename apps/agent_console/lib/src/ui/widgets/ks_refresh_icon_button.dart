import 'dart:async';

import 'package:flutter/material.dart';

/// 全生态统一的 Luminous 方形旋转加载刷新按钮（默认 `36×36`，`10px` 圆角）。
///
/// 点击触发异步或同步回调期间自动禁用重复点击并播放 `720ms` 线性旋转动画，
/// 确保最短 `280ms` 的视觉反馈；同时支持通过 [loading] 同步外部加载状态。
class KsRefreshIconButton extends StatefulWidget {
  /// 创建一个 Luminous 方形刷新按钮。
  ///
  /// [onPressed] 为点击回调（支持同步或异步返回 [Future]）；[loading] 为外部加载态标志；
  /// [tooltip] 为悬停提示文本；[size] 默认 `36`；[iconSize] 默认 `16`。
  const KsRefreshIconButton({
    super.key,
    required this.onPressed,
    this.loading = false,
    this.tooltip = '刷新',
    this.size = 36,
    this.iconSize = 16,
    this.borderless = false,
  });

  final FutureOr<void> Function()? onPressed;
  final bool loading;
  final String tooltip;
  final double size;
  final double iconSize;
  /// 是否采用方案 A 顶栏极简无框风格（默认透明底无边框，悬停浮浅灰圆角底）。
  final bool borderless;

  @override
  State<KsRefreshIconButton> createState() => _KsRefreshIconButtonState();
}

class _KsRefreshIconButtonState extends State<KsRefreshIconButton>
    with SingleTickerProviderStateMixin {
  static const Duration _spinDuration = Duration(milliseconds: 720);
  static const Duration _minVisualSpin = Duration(milliseconds: 280);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _spinDuration,
  );

  bool _inFlight = false;
  bool _hovered = false;

  bool get _effectiveLoading => _inFlight || widget.loading;

  @override
  void initState() {
    super.initState();
    if (widget.loading) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(KsRefreshIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_effectiveLoading && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!_effectiveLoading && _controller.isAnimating) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    final callback = widget.onPressed;
    if (callback == null || _effectiveLoading) return;

    setState(() => _inFlight = true);
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
    final startedAt = DateTime.now();

    try {
      final result = callback();
      if (result is Future) {
        await result;
      }
    } finally {
      final elapsed = DateTime.now().difference(startedAt);
      if (elapsed < _minVisualSpin) {
        await Future<void>.delayed(_minVisualSpin - elapsed);
      }
      if (mounted) {
        setState(() => _inFlight = false);
        if (!widget.loading) {
          _controller.stop();
          _controller.reset();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final enabled = widget.onPressed != null && !_effectiveLoading;
    final activeHighlight = _effectiveLoading || (_hovered && enabled);

    final bgColor = widget.borderless
        ? (activeHighlight
            ? (dark ? const Color(0xFF232046) : const Color(0xFFF2F3FF))
            : Colors.transparent)
        : (activeHighlight
            ? (dark ? const Color(0xFF232046) : const Color(0xFFF4F5FF))
            : (dark ? scheme.surfaceContainerHigh : const Color(0xFFFFFFFF)));
    final borderColor = widget.borderless
        ? Colors.transparent
        : (activeHighlight
            ? const Color(0xFF635BFF)
            : (dark
                ? scheme.outlineVariant.withAlpha(140)
                : const Color(0xFFE2E7FF)));
    final iconColor = activeHighlight
        ? const Color(0xFF635BFF)
        : (dark ? scheme.onSurfaceVariant : const Color(0xFF475569));
    final radius = widget.borderless ? 9.0 : 10.0;

    final child = MouseRegion(
      cursor: enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: Opacity(
        opacity: (widget.onPressed == null && !_effectiveLoading) ? 0.5 : 1.0,
        child: Semantics(
          button: true,
          enabled: enabled,
          label: widget.tooltip,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: enabled ? _handleTap : null,
              borderRadius: BorderRadius.circular(radius),
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              overlayColor:
                  const WidgetStatePropertyAll<Color>(Colors.transparent),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(color: borderColor, width: 1),
                ),
                alignment: Alignment.center,
                child: RotationTransition(
                  turns: _controller,
                  child: Icon(
                    Icons.refresh_rounded,
                    size: widget.iconSize,
                    color: iconColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip.isEmpty) {
      return child;
    }
    return Tooltip(
      message: widget.tooltip,
      child: child,
    );
  }
}
