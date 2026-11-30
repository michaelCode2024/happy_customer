import 'package:tongyu_agent_console/src/ui/design_a.dart';
import 'package:flutter/material.dart';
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

/// KeenChat Logo 图形：双对话气泡，与官网使用相同的轮廓和品牌色。
class TongYuLogoMark extends StatelessWidget {
  const TongYuLogoMark({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _TongYuMarkPainter()),
    );
  }
}

class _TongYuMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 36, size.height / 36);
    final blue = Paint()..color = const Color(0xFF635BFF);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 3, 25, 23), const Radius.circular(9)),
        blue);
    canvas.drawPath(
        Path()
          ..moveTo(8, 23)
          ..lineTo(8, 31)
          ..lineTo(17, 24)
          ..close(),
        blue);
    canvas.drawPath(
        Path()
          ..moveTo(14, 12)
          ..lineTo(30, 12)
          ..lineTo(30, 27)
          ..lineTo(24, 24)
          ..lineTo(14, 24),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round);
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

class WorkspaceNavItem {
  const WorkspaceNavItem(
    this.label,
    this.icon, {
    this.count = 0,
    this.group = '',
  });

  final String label;
  final IconData icon;
  final int count;

  /// 侧栏分组标题；相邻项相同则只显示一次，空串表示不分组。
  final String group;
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

/// 客服工作台左侧图标轨：对齐 Stitch B 规范（w-14 / 58px 高密图标轨、左侧 3px 竖条指示、极浅底色）。
///
/// 宽屏只留图标和短标题，把横向空间留给会话；窄屏仍走底部 NavigationBar。
class ConsoleIconRail extends StatelessWidget {
  const ConsoleIconRail({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.avatar,
    this.footer,
    this.expanded = true,
    this.showBrand = true,
  });

  final List<WorkspaceNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? avatar;
  final Widget? footer;

  /// true：图标旁显示菜单名；false：仅图标（兼容极窄布局）。
  final bool expanded;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    // Stitch B：#f2f3ff 浅底色与 #e2e7ff 细边框
    final rail = dark ? const Color(0xFF151922) : const Color(0xFFF2F3FF);
    final border = dark ? const Color(0xFF283142) : const Color(0xFFE2E7FF);
    final activeBg = dark ? const Color(0xFF1E283D) : const Color(0xFFEDF2FF);
    final primary = dark ? const Color(0xFF5BA3FF) : const Color(0xFF3263FF);

    return Container(
      width: 78,
      decoration: BoxDecoration(
        gradient: dark
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xC7FFFFFF), Color(0xEBF2F4FF)],
              ),
        color: dark ? rail : null,
        border: Border(right: BorderSide(color: border.withOpacity(0.85))),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF3263FF).withOpacity(0.03),
                  blurRadius: 24,
                  offset: const Offset(4, 0),
                ),
              ],
      ),
      child: SafeArea(
        child: Column(children: [
          const SizedBox(height: 12),
          if (showBrand)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: TongYuLogoMark(size: 32),
            ),
          const SizedBox(height: 10),
          Expanded(
              child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (var i = 0; i < items.length; i++)
                Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Tooltip(
                        message: items[i].label,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => onSelected(i),
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 58,
                              padding: const EdgeInsets.only(top: 9, bottom: 6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                gradient: i == selectedIndex && !dark
                                    ? const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFFE8EFFF),
                                          Color(0xFFDFE8FF)
                                        ],
                                      )
                                    : null,
                                color: i == selectedIndex
                                    ? (dark ? activeBg : null)
                                    : Colors.transparent,
                                boxShadow: i == selectedIndex && !dark
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF3263FF)
                                              .withOpacity(0.10),
                                          blurRadius: 18,
                                          offset: const Offset(0, 8),
                                        ),
                                      ]
                                    : null,
                                border: i == selectedIndex && !dark
                                    ? Border.all(
                                        color: Colors.white.withOpacity(0.6))
                                    : null,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                clipBehavior: Clip.none,
                                children: [
                                  Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(items[i].icon,
                                            size: 17,
                                            color: i == selectedIndex
                                                ? primary
                                                : const Color(0xFF637B9E)),
                                        const SizedBox(height: 3),
                                        Text(_railLabel(items[i].label),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 10,
                                                height: 1.2,
                                                fontWeight: i == selectedIndex
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: i == selectedIndex
                                                    ? primary
                                                    : const Color(0xFF637B9E))),
                                      ]),
                                  if (items[i].count > 0)
                                    Positioned(
                                        top: -2,
                                        right: 2,
                                        child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 5, vertical: 1),
                                            decoration: BoxDecoration(
                                                gradient: const LinearGradient(
                                                  colors: [
                                                    Color(0xFFFF7A9A),
                                                    Color(0xFFE64980)
                                                  ],
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color:
                                                        const Color(0xFFE64980)
                                                            .withOpacity(0.28),
                                                    blurRadius: 8,
                                                    offset: const Offset(0, 3),
                                                  ),
                                                ]),
                                            child: Text(
                                                items[i].count > 99
                                                    ? '99+'
                                                    : '${items[i].count}',
                                                style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight:
                                                        FontWeight.w600)))),
                                ],
                              ),
                            ),
                          ),
                        ))),
            ],
          )),
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: LanguageSwitchButton(compact: true),
          ),
          if (footer != null)
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: border)),
              ),
              padding: const EdgeInsets.only(top: 4),
              child: footer!,
            ),
          if (avatar != null)
            Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 2),
                child: avatar!),
        ]),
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
