import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/design_a.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/product_brand.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 品牌字号档位：侧栏用紧凑，登录英雄区放大，保证第一眼先看到产品名。
enum TongYuBrandSize { compact, regular, large, hero }

/// 展示品牌「KeenChat」。协议头、存储键和模块名同为 TongYu / tongyu。
class TongYuBrand extends StatelessWidget {
  const TongYuBrand({
    super.key,
    this.compact = false,
    this.size = TongYuBrandSize.regular,
    this.showEnglish = false,
  });

  /// 兼容旧调用；与 [size] 同时传入时以 [size] 为准，除非仍是默认 regular。
  final bool compact;
  final TongYuBrandSize size;

  /// 横排 Logo 是否显示 TongYu 副标；紧凑图标轨始终只显示标记。
  final bool showEnglish;

  TongYuBrandSize get _resolved {
    if (size != TongYuBrandSize.regular) return size;
    return compact ? TongYuBrandSize.compact : TongYuBrandSize.regular;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resolved = _resolved;
    final mark = switch (resolved) {
      TongYuBrandSize.compact => 32.0,
      TongYuBrandSize.regular => 36.0,
      TongYuBrandSize.large => 44.0,
      TongYuBrandSize.hero => 56.0,
    };
    final titleStyle = switch (resolved) {
      TongYuBrandSize.compact => Theme.of(context).textTheme.titleMedium,
      TongYuBrandSize.regular => Theme.of(context).textTheme.titleLarge,
      TongYuBrandSize.large => Theme.of(context).textTheme.headlineSmall,
      TongYuBrandSize.hero => Theme.of(context).textTheme.headlineMedium,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TongYuLogoMark(size: mark),
        if (resolved != TongYuBrandSize.compact) ...[
          SizedBox(width: mark * 0.28),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ProductBrand.displayName,
                style: titleStyle?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  height: 1.05,
                  color: scheme.onSurface,
                ),
              ),
              if (showEnglish)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    ProductBrand.nameEn,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.8,
                          height: 1.1,
                        ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// KeenChat 品牌 Logo 图形（方案 B 圆环 3D 水晶耳麦气泡正圆图标）。
///
/// 优先加载版本化高分辨率透明正圆资源 `assets/brand/keenchat_logo_v2.png`，
/// 在无资源包的测试环境下自动回退至轻量矢量标记。
class TongYuLogoMark extends StatelessWidget {
  const TongYuLogoMark({super.key, this.size = 36});

  /// 图标渲染宽高（逻辑像素）。
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Image.asset(
          'assets/brand/keenchat_logo_v2.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => CustomPaint(painter: _TongYuMarkPainter()),
        ),
      ),
    );
  }
}

class _TongYuMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 36, size.height / 36);
    final bgRect = const Rect.fromLTWH(2, 2, 32, 32);
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFAF8FF), Color(0xFFEEF0FF)],
      ).createShader(bgRect);
    canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(8)), bgPaint);
    final wingPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF635BFF), Color(0xFF00D4FF)],
      ).createShader(bgRect);
    canvas.drawCircle(const Offset(18, 18), 9.5, wingPaint);
    canvas.drawCircle(const Offset(18, 18), 4.0, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 标准四色 Google "G" 矢量图标（24×24 坐标系原生绘制，兼容 Web/桌面/移动端）。
class GoogleLogoMark extends StatelessWidget {
  const GoogleLogoMark({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);

    final bluePath = Path()
      ..moveTo(23.49, 12.27)
      ..cubicTo(23.49, 11.48, 23.42, 10.73, 23.29, 10.00)
      ..lineTo(12.00, 10.00)
      ..lineTo(12.00, 14.51)
      ..lineTo(18.47, 14.51)
      ..cubicTo(18.18, 15.99, 17.33, 17.24, 16.07, 18.09)
      ..lineTo(16.07, 21.09)
      ..lineTo(19.93, 21.09)
      ..cubicTo(22.19, 19.00, 23.49, 15.92, 23.49, 12.27)
      ..close();
    canvas.drawPath(bluePath, Paint()..color = const Color(0xFF4285F4));

    final greenPath = Path()
      ..moveTo(12.00, 24.00)
      ..cubicTo(15.24, 24.00, 17.95, 22.92, 19.93, 21.09)
      ..lineTo(16.07, 18.09)
      ..cubicTo(14.99, 18.81, 13.62, 19.25, 12.00, 19.25)
      ..cubicTo(8.87, 19.25, 6.22, 17.14, 5.27, 14.29)
      ..lineTo(1.29, 14.29)
      ..lineTo(1.29, 17.38)
      ..cubicTo(3.26, 21.30, 7.31, 24.00, 12.00, 24.00)
      ..close();
    canvas.drawPath(greenPath, Paint()..color = const Color(0xFF34A853));

    final yellowPath = Path()
      ..moveTo(5.27, 14.29)
      ..cubicTo(5.02, 13.57, 4.89, 12.80, 4.89, 12.00)
      ..cubicTo(4.89, 11.20, 5.03, 10.43, 5.27, 9.71)
      ..lineTo(5.27, 6.62)
      ..lineTo(1.29, 6.62)
      ..cubicTo(0.47, 8.24, 0.00, 10.06, 0.00, 12.00)
      ..cubicTo(0.00, 13.94, 0.47, 15.76, 1.29, 17.38)
      ..lineTo(5.27, 14.29)
      ..close();
    canvas.drawPath(yellowPath, Paint()..color = const Color(0xFFFBBC05));

    final redPath = Path()
      ..moveTo(12.00, 4.75)
      ..cubicTo(13.77, 4.75, 15.35, 5.36, 16.60, 6.55)
      ..lineTo(20.02, 3.13)
      ..cubicTo(17.95, 1.19, 15.24, 0.00, 12.00, 0.00)
      ..cubicTo(7.31, 0.00, 3.26, 2.70, 1.29, 6.62)
      ..lineTo(5.27, 9.71)
      ..cubicTo(6.22, 6.86, 8.87, 4.75, 12.00, 4.75)
      ..close();
    canvas.drawPath(redPath, Paint()..color = const Color(0xFFEA4335));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 侧栏导航项数据模型。
///
/// [id] 用于匹配彩色微立体图标色板，[group] 用于分组标题展示，
/// [badgeText] 可用于展示如 PRO 等短标签。
class WorkspaceNavItem {
  const WorkspaceNavItem(
    this.label,
    this.icon, {
    this.id = '',
    this.count = 0,
    this.group = '',
    this.badgeText,
  });

  final String id;
  final String label;
  final IconData icon;
  final int count;

  /// 侧栏分组标题；相邻项相同则只显示一次，空串表示不分组。
  final String group;

  /// 右侧辅助文字角标（如 PRO）。
  final String? badgeText;
}

/// 同一套导航覆盖平台、企业后台；分组 + 左侧色条选中，降低「菜单很多」的压迫感。
class WorkspaceSidebar extends StatelessWidget {
  const WorkspaceSidebar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.subtitle,
    this.leading,
    this.footer,
  });

  final List<WorkspaceNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final String subtitle;
  final Widget? leading;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    // 左侧导航纯白/深色贴边，与腾讯云控制台侧栏一致，不做灰渐变。
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF151922) : Colors.white,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TongYuBrand(),
                    LanguageSwitchButton(compact: true),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (leading != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: dark
                      ? scheme.surfaceContainerHighest.withOpacity(0.45)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: scheme.outlineVariant.withOpacity(0.8)),
                ),
                child: leading!,
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (items[i].group.isNotEmpty &&
                      (i == 0 || items[i].group != items[i - 1].group))
                    Padding(
                      padding: EdgeInsets.fromLTRB(10, i == 0 ? 4 : 14, 8, 6),
                      child: Text(
                        items[i].group,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: scheme.outline,
                        ),
                      ),
                    ),
                  Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Semantics(
                        button: true,
                        selected: i == selectedIndex,
                        label: items[i].label,
                        onTap: () => onSelected(i),
                        excludeSemantics: true,
                        child: Material(
                          color: i == selectedIndex
                              ? scheme.primaryContainer.withOpacity(0.85)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => onSelected(i),
                            child: Ink(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: i == selectedIndex
                                    ? Border(
                                        left: BorderSide(
                                          color: scheme.primary,
                                          width: 3,
                                        ),
                                      )
                                    : null,
                              ),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  i == selectedIndex ? 9 : 12,
                                  11,
                                  12,
                                  11,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      items[i].icon,
                                      size: 20,
                                      color: i == selectedIndex
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        items[i].label,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: i == selectedIndex
                                              ? scheme.primary
                                              : scheme.onSurface,
                                          fontWeight: i == selectedIndex
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                    if (items[i].count > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: i == selectedIndex
                                              ? scheme.primary
                                              : const Color(0xFFE11D48),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '${items[i].count}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      )),
                ],
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).height >= 960)
            Container(
                margin: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: scheme.primaryContainer.withOpacity(.5),
                    borderRadius: BorderRadius.circular(14)),
                child: const Row(children: [
                  TongYuArtwork(ai: true, size: 50),
                  SizedBox(width: 8),
                  Expanded(
                      child: Text('让每一次咨询，\n都有温暖的回应。',
                          style: TextStyle(fontSize: 11, height: 1.8)))
                ])),
          if (footer != null)
            Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                child: footer!),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 16, 16),
            child: Text(
              ProductBrand.displayConsoleTitle,
              style:
                  TextStyle(fontSize: 11, color: scheme.outline, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// 客服工作台桌面端左侧分组彩标侧栏。
///
/// 支持宽屏 204px 分组展开态与 76px 紧凑图标轨态平滑切换，
/// 内置微立体彩色图标、选中态左侧色条与底部紧凑工具行。
/// 桌面端左侧磨砂导航侧栏，对齐 `@kitspry/ui` `KsAdminShell` 可独立展开纯白圆角分组卡与底部 46px 折叠条标准。
///
/// 展开态将同分组菜单收拢于可独立开关的纯白圆角卡片（`13px` 圆角、`1px #E2E7FF` 描边）内，
/// 点击任一分组仅切换该组自身展开/收起状态，不自动收起周围其他分组；
/// 顶部未分组项（如总览）保持独立置顶；收起态切换为 `68px` 图标轨并配悬浮提示，
/// 底部固定 `46px` 无框「收起侧栏」区域且不堆放额外入口。
class ConsoleIconRail extends StatefulWidget {
  /// 构造桌面端左侧导航侧栏。
  ///
  /// [collapsed] 控制是否收起为 68px 图标轨，[onToggleCollapse] 用于触发折叠切换，
  /// [brandSubtitle] 指定品牌区副标题，未传入时默认展示智能客服工作台文案。
  const ConsoleIconRail({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.avatar,
    this.footer,
    this.expanded = true,
    this.collapsed = false,
    this.onToggleCollapse,
    this.showBrand = true,
    this.brandSubtitle,
  });

  final List<WorkspaceNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? avatar;
  final Widget? footer;

  /// 兼容历史参数；为 false 时强制折叠为紧凑图标轨。
  final bool expanded;

  /// 是否收起为 68px 紧凑图标轨。
  final bool collapsed;

  /// 点击折叠/展开按钮时的回调。
  final VoidCallback? onToggleCollapse;
  final bool showBrand;

  /// 品牌标题下方显示的控制台副标题。
  final String? brandSubtitle;

  @override
  State<ConsoleIconRail> createState() => _ConsoleIconRailState();
}

class _ConsoleIconRailState extends State<ConsoleIconRail> {
  /// 当前处于展开状态的分组名称集合（各分组独立开关，互不排斥收起）。
  final Set<String> _openGroups = <String>{};

  /// 已初始化登记过的分组名称集合，首次出现的分组默认展开。
  final Set<String> _seenGroups = <String>{};

  @override
  void initState() {
    super.initState();
    _syncOpenGroupWithSelection();
  }

  @override
  void didUpdateWidget(ConsoleIconRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.items.length != widget.items.length) {
      _syncOpenGroupWithSelection();
    }
  }

  /// 首次挂载时默认展开全部分组；外部选中子项变更时仅确保所属分组处于展开态，不收起周围分组。
  void _syncOpenGroupWithSelection() {
    for (final item in widget.items) {
      if (item.group.isNotEmpty && _seenGroups.add(item.group)) {
        _openGroups.add(item.group);
      }
    }
    if (widget.selectedIndex >= 0 &&
        widget.selectedIndex < widget.items.length) {
      final grp = widget.items[widget.selectedIndex].group;
      if (grp.isNotEmpty) {
        _openGroups.add(grp);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final isCollapsed = widget.collapsed || !widget.expanded;
    final targetWidth = isCollapsed
        ? RelayTheme.agentRailWidth
        : RelayTheme.agentSidebarWidth;
    final surface = dark ? const Color(0xFF151922) : const Color(0xFFF7F8FC);
    final border = dark ? const Color(0xFF283142) : const Color(0xFFE2E7FF);
    final activeBg = dark ? const Color(0xFF1F2740) : const Color(0xFFEEF0FF);
    final primary = dark ? const Color(0xFF8B84FF) : RelayTheme.indigo;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: targetWidth,
      decoration: BoxDecoration(
        color: surface,
        border: Border(right: BorderSide(color: border)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildBrandHeader(context, dark, isCollapsed, border),
            Expanded(
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context)
                    .copyWith(scrollbars: false),
                child: ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCollapsed ? 8 : 10,
                    vertical: 8,
                  ),
                  children: isCollapsed
                      ? [
                          for (var i = 0; i < widget.items.length; i++)
                            _buildNavItem(
                              context: context,
                              item: widget.items[i],
                              index: i,
                              selected: i == widget.selectedIndex,
                              isCollapsed: true,
                              dark: dark,
                              activeBg: activeBg,
                              primary: primary,
                            ),
                        ]
                      : _buildExpandedSections(
                          context: context,
                          dark: dark,
                          activeBg: activeBg,
                          primary: primary,
                          border: border,
                        ),
                ),
              ),
            ),
            if (widget.onToggleCollapse != null)
              _buildFooterArea(context, dark, isCollapsed, border),
          ],
        ),
      ),
    );
  }

  /// 构建展开态菜单结构：未分组项独立置顶，分组项采用手风琴单开内嵌纯白圆角子卡。
  List<Widget> _buildExpandedSections({
    required BuildContext context,
    required bool dark,
    required Color activeBg,
    required Color primary,
    required Color border,
  }) {
    final widgets = <Widget>[];
    var i = 0;
    while (i < widget.items.length) {
      final item = widget.items[i];
      if (item.group.isEmpty) {
        widgets.add(
          _buildNavItem(
            context: context,
            item: item,
            index: i,
            selected: i == widget.selectedIndex,
            isCollapsed: false,
            dark: dark,
            activeBg: activeBg,
            primary: primary,
          ),
        );
        i++;
        continue;
      }

      final groupName = item.group;
      final groupIndices = <int>[];
      while (i < widget.items.length && widget.items[i].group == groupName) {
        groupIndices.add(i);
        i++;
      }

      final isOpen = _openGroups.contains(groupName);
      final firstItem = widget.items[groupIndices.first];
      final groupPalette = KeenChatIconPalettes.forSectionId(firstItem.id);
      final groupGlyph = KeenChatIconPalettes.glyphForSectionId(firstItem.id);
      final groupUnread = groupIndices.fold<int>(
        0,
        (sum, idx) => sum + widget.items[idx].count,
      );
      final openCardBg = dark ? const Color(0xFF1B2234) : Colors.white;
      final closedCardBg =
          dark ? const Color(0x001B2234) : const Color(0x00FFFFFF);
      final openBorderColor = dark ? const Color(0xFF2B354C) : border;

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: isOpen ? openCardBg : closedCardBg,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: isOpen ? openBorderColor : openBorderColor.withAlpha(0),
              ),
              boxShadow: dark
                  ? null
                  : [
                      BoxShadow(
                        color: isOpen
                            ? const Color(0x0D131B2E)
                            : const Color(0x00131B2E),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        if (_openGroups.contains(groupName)) {
                          _openGroups.remove(groupName);
                        } else {
                          _openGroups.add(groupName);
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(12),
                    splashFactory: NoSplash.splashFactory,
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    hoverColor: dark
                        ? const Color(0x12FFFFFF)
                        : const Color(0x0A635BFF),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          KeenChatColorBadge(
                            icon: firstItem.icon,
                            glyph: groupGlyph,
                            palette: groupPalette,
                            size: 26,
                            iconSize: 14,
                            radius: 8,
                            filled: true,
                            elevated: false,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: isOpen
                                    ? (dark
                                        ? Colors.white
                                        : const Color(0xFF131B2E))
                                    : (dark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF475569)),
                              ),
                            ),
                          ),
                          if (!isOpen && groupUnread > 0) ...[
                            _buildCountBadge(groupUnread),
                            const SizedBox(width: 4),
                          ],
                          AnimatedRotation(
                            turns: isOpen ? 0.5 : 0,
                            duration: const Duration(milliseconds: 160),
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: isOpen
                                  ? primary
                                  : (dark
                                      ? const Color(0xFF64748B)
                                      : const Color(0xFF94A3B8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                ClipRect(
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 170),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    heightFactor: isOpen ? 1.0 : 0.0,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                      child: Column(
                        children: [
                          for (final idx in groupIndices)
                            _buildSubItem(
                              context: context,
                              item: widget.items[idx],
                              index: idx,
                              selected: idx == widget.selectedIndex,
                              dark: dark,
                              activeBg: activeBg,
                              primary: primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  /// 构建手风琴白卡内的二级子菜单项（选中态采用浅紫胶囊 + 左侧 3px 圆头竖条 + 右侧细微箭头）。
  Widget _buildSubItem({
    required BuildContext context,
    required WorkspaceNavItem item,
    required int index,
    required bool selected,
    required bool dark,
    required Color activeBg,
    required Color primary,
  }) {
    final palette = KeenChatIconPalettes.forSectionId(item.id);
    final glyph = KeenChatIconPalettes.glyphForSectionId(item.id);
    final labelColor = selected
        ? primary
        : (dark ? const Color(0xFFCBD5E1) : const Color(0xFF3A435C));
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onSelected(index),
          borderRadius: BorderRadius.circular(10),
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          focusColor: Colors.transparent,
          hoverColor:
              dark ? const Color(0x12FFFFFF) : const Color(0x0D635BFF),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? activeBg : activeBg.withAlpha(0),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 3,
                  height: selected ? 16 : 0,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: primary,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                KeenChatColorBadge(
                  icon: item.icon,
                  glyph: glyph,
                  palette: palette,
                  size: 22,
                  iconSize: 12,
                  radius: 6,
                  filled: true,
                  elevated: false,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                ),
                if (item.count > 0) ...[
                  const SizedBox(width: 6),
                  _buildCountBadge(item.count),
                ] else if (selected) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: primary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandHeader(
    BuildContext context,
    bool dark,
    bool isCollapsed,
    Color border,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 52,
      padding: EdgeInsets.symmetric(
        horizontal: isCollapsed ? 8 : 14,
      ),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border.withAlpha(180))),
      ),
      child: isCollapsed
          ? Center(
              child: widget.showBrand
                  ? const TongYuLogoMark(size: 32)
                  : const SizedBox(height: 32),
            )
          : Row(
              children: [
                if (widget.showBrand) const TongYuLogoMark(size: 32),
                if (widget.showBrand) const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ProductBrand.nameEn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        widget.brandSubtitle ??
                            AppLocale.tr('智能客服工作台', 'AI Service Desk'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required WorkspaceNavItem item,
    required int index,
    required bool selected,
    required bool isCollapsed,
    required bool dark,
    required Color activeBg,
    required Color primary,
  }) {
    final palette = KeenChatIconPalettes.forSectionId(item.id);
    final glyph = KeenChatIconPalettes.glyphForSectionId(item.id);
    final labelColor = selected
        ? primary
        : (dark ? const Color(0xFFCBD5E1) : const Color(0xFF3A435C));

    if (isCollapsed) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Tooltip(
          message: item.label,
          preferBelow: false,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => widget.onSelected(index),
              borderRadius: BorderRadius.circular(12),
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              focusColor: Colors.transparent,
              hoverColor:
                  dark ? const Color(0x12FFFFFF) : const Color(0x0D635BFF),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? activeBg : activeBg.withAlpha(0),
                  borderRadius: BorderRadius.circular(12),
                  border: selected
                      ? Border.all(
                          color: primary.withAlpha(dark ? 90 : 48),
                        )
                      : null,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    KeenChatColorBadge(
                      icon: item.icon,
                      glyph: glyph,
                      palette: palette,
                      size: 32,
                      iconSize: 16,
                      radius: 9,
                      filled: true,
                      elevated: selected,
                    ),
                    if (item.count > 0)
                      Positioned(
                        top: -4,
                        right: -4,
                        child: _buildCountBadge(item.count),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onSelected(index),
          borderRadius: BorderRadius.circular(12),
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          focusColor: Colors.transparent,
          hoverColor:
              dark ? const Color(0x12FFFFFF) : const Color(0x0D635BFF),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? activeBg : activeBg.withAlpha(0),
              borderRadius: BorderRadius.circular(10),
              border: selected
                  ? Border.all(color: primary.withAlpha(dark ? 95 : 36))
                  : null,
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 3,
                  height: selected ? 16 : 0,
                  margin: const EdgeInsets.only(right: 7),
                  decoration: BoxDecoration(
                    color: primary,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                KeenChatColorBadge(
                  icon: item.icon,
                  glyph: glyph,
                  palette: palette,
                  size: 26,
                  iconSize: 14,
                  radius: 8,
                  filled: true,
                  elevated: selected,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                ),
                if (item.count > 0) ...[
                  const SizedBox(width: 6),
                  _buildCountBadge(item.count),
                ] else if (item.badgeText != null &&
                    item.badgeText!.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                      ),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const KeenChatVectorIcon(
                          glyph: KeenChatGlyph.crownPro,
                          color: Color(0xFFFDE68A),
                          size: 9.5,
                          strokeWidth: 2,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          item.badgeText!,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Color(0xFFFDE68A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCountBadge(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        gradient: RelayTheme.actionGradient,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// 构建侧栏底部固定 46px 无框「收起侧栏」独立区域（底部纯净无多余入口）。
  Widget _buildFooterArea(
    BuildContext context,
    bool dark,
    bool isCollapsed,
    Color border,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 46,
      padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 8 : 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: border.withAlpha(180))),
      ),
      child: Tooltip(
        message: isCollapsed
            ? AppLocale.tr('展开侧栏', 'Expand sidebar')
            : AppLocale.tr('收起侧栏', 'Collapse sidebar'),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onToggleCollapse,
            borderRadius: BorderRadius.circular(9),
            splashFactory: NoSplash.splashFactory,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            focusColor: Colors.transparent,
            hoverColor: dark
                ? const Color(0x14FFFFFF)
                : const Color(0x12635BFF),
            child: Container(
              height: 34,
              padding: EdgeInsets.symmetric(
                horizontal: isCollapsed ? 0 : 10,
              ),
              alignment:
                  isCollapsed ? Alignment.center : Alignment.centerLeft,
              child: Row(
                mainAxisSize:
                    isCollapsed ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Icon(
                    isCollapsed
                        ? Icons.last_page_rounded
                        : Icons.first_page_rounded,
                    size: 18,
                    color: dark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                  if (!isCollapsed) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        AppLocale.tr('收起侧栏', 'Collapse sidebar'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: dark
                              ? const Color(0xFF94A3B8)
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 侧轨宽度有限：优先保留定稿里的短名，长名截到前两字。
/// 图标下方只放得下四个字；长名称收成导航里已经在用的短名。
String _railLabel(String label) {
  if (AppLocale.isEn) {
    switch (label) {
      case 'Conversations':
        return 'Chats';
      case 'Workspace':
        return 'Home';
      case 'Knowledge':
        return 'KB';
      case 'Analytics':
        return 'Stats';
      case 'Integrations':
        return 'API';
      case 'Automation':
        return 'Bot';
      case 'Organization':
        return 'Admin';
      default:
        return label.length <= 7 ? label : label.substring(0, 6);
    }
  }
  switch (label) {
    case '今天待办':
    case '工作概览':
      return '工作台';
    case '我的设置':
    case '个人设置':
      return '设置';
    case '接入网站':
    case '应用接入':
    case '接入管理':
      return '接入';
    case '渠道与接入':
    case '渠道入口':
    case '渠道管理':
      return '渠道';
    case '同事账号':
    case '企业管理':
      return '企业';
    case '自动接待':
    case '自动回复':
      return '自动';
    case '收件箱':
      return '消息';
    case '数据统计':
      return '统计';
    case '平台概览':
      return '概览';
    case '企业与账号':
      return '企业';
    case '套餐与额度':
      return '额度';
    case '操作记录':
      return '记录';
    case '平台设置':
      return '设置';
    default:
      return label.length <= 4 ? label : label.substring(0, 2);
  }
}
