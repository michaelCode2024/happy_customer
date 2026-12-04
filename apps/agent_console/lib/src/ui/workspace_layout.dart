import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';

/// KitSpry Luminous 控制台的通用表面与间距参数。
///
/// 集中约束 16px 圆角、柔和弥散阴影与留白，保证全部功能页视觉一致。
abstract final class WbTokens {
  static const double cardRadius = 16;
  static const double controlRadius = 12;
  static const EdgeInsets pagePadding = EdgeInsets.fromLTRB(24, 16, 24, 28);
  static const EdgeInsets cardPadding = EdgeInsets.all(18);

  static Color border(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant;

  static Color surface(BuildContext context) =>
      Theme.of(context).colorScheme.surface;

  static Color canvas(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;

  static Color muted(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;

  static Color tint(BuildContext context, Color color, [double alpha = .10]) =>
      color.withOpacity(alpha);

  static List<BoxShadow> softShadow(BuildContext context) =>
      RelayTheme.softShadow(Theme.of(context).brightness);

  static List<BoxShadow> cardShadow(BuildContext context) =>
      RelayTheme.cardShadow(Theme.of(context).brightness);
}

/// 页内工具条。外层已经有「企业 / 页面」路径，这里只留一行标题和操作，
/// 避免再叠一块大图标标题。
class WorkspaceAppBar extends StatelessWidget implements PreferredSizeWidget {
  const WorkspaceAppBar(
      {super.key,
      required this.title,
      required this.description,
      required this.icon,
      this.actions = const [],
      this.bottom});
  final String title, description;
  final IconData icon;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  @override
  Size get preferredSize =>
      Size.fromHeight(52 + (bottom?.preferredSize.height ?? 0));
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 被 Navigator.push 打开时显示返回；嵌在底栏 section 里时 canPop 为 false，不画多余箭头。
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    return AppBar(
      toolbarHeight: 52,
      titleSpacing: canPop ? 0 : 16,
      automaticallyImplyLeading: canPop,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      bottom: bottom,
      title: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 360;
          return Row(children: [
            KeenChatColorBadge(
              icon: icon,
              palette: KeenChatIconPalettes.inbox,
              size: 30,
              iconSize: 16,
              radius: 9,
              elevated: false,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface)),
                  if (!isNarrow)
                    Text(description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            fontWeight: FontWeight.w400,
                            color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ]);
        },
      ),
      actions: [...actions, const SizedBox(width: 8)],
    );
  }
}

/// 页面标题与操作。窄屏把操作换到下一行，避免和标题挤在同一行。
class WorkspacePageHeader extends StatelessWidget {
  const WorkspacePageHeader(
      {super.key,
      required this.title,
      required this.description,
      required this.icon,
      this.actions = const []});
  final String title, description;
  final IconData icon;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final heading = Row(children: [
      KeenChatColorBadge(
        icon: icon,
        palette: KeenChatIconPalettes.inbox,
        size: 36,
        iconSize: 18,
        radius: 11,
      ),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
            )),
        const SizedBox(height: 2),
        Text(description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant, height: 1.35)),
      ])),
    ]);
    return Container(
        color: Colors.transparent,
        padding: EdgeInsets.fromLTRB(
            24, 16 + MediaQuery.paddingOf(context).top, 24, 12),
        child: LayoutBuilder(
            builder: (context, box) => box.maxWidth < 660
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        heading,
                        if (actions.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, runSpacing: 8, children: actions)
                        ]
                      ])
                : Row(children: [
                    Expanded(child: heading),
                    const SizedBox(width: 20),
                    Wrap(spacing: 8, runSpacing: 8, children: actions)
                  ])));
  }
}

class WorkspaceTabs extends StatelessWidget {
  const WorkspaceTabs(
      {super.key,
      required this.labels,
      required this.selectedIndex,
      required this.onSelected});
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  /// 构建页面级胶囊分段标签栏。
  ///
  /// 采用浅薰衣草底轨与纯白悬浮选中胶囊，替代旧版下划线页签，
  /// 与客户消息和右侧 AI 面板的交互语言保持一致。
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
        decoration: BoxDecoration(
            color: dark ? scheme.surface : RelayTheme.pageBg,
            border: Border(
                bottom: BorderSide(
                    color: scheme.outlineVariant.withAlpha(150)))),
        child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: dark
                    ? scheme.surfaceContainerHighest
                    : RelayTheme.surfaceLavender,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < labels.length; i++)
                  Semantics(
                      button: true,
                      selected: i == selectedIndex,
                      child: InkWell(
                          onTap: () => onSelected(i),
                          borderRadius: BorderRadius.circular(9),
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          focusColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                          child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: i == selectedIndex
                                    ? (dark
                                        ? const Color(0xFF283148)
                                        : Colors.white)
                                    : (dark
                                        ? const Color(0x00283148)
                                        : const Color(0x00FFFFFF)),
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: i == selectedIndex && !dark
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF131B2E)
                                              .withAlpha(14),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Text(labels[i],
                                  style: TextStyle(
                                      fontSize: 13,
                                      height: 1.2,
                                      fontWeight: i == selectedIndex
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: i == selectedIndex
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant)))))
              ]),
            )));
  }
}

/// 统一的面板容器：白底、16 圆角、1px 描边，可选彩色微立体图标标题行与右侧操作。
class WorkspaceCard extends StatelessWidget {
  const WorkspaceCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.icon,
    this.glyph,
    this.palette,
    this.actions = const [],
    this.padding = WbTokens.cardPadding,
    this.headerPadding,
    this.clip = true,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final IconData? icon;
  final KeenChatGlyph? glyph;
  final KeenChatIconPalette? palette;
  final List<Widget> actions;
  final EdgeInsets padding;
  final EdgeInsets? headerPadding;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasHeader = title != null || actions.isNotEmpty;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasHeader)
          Container(
            padding: headerPadding ?? const EdgeInsets.fromLTRB(16, 12, 14, 10),
            decoration: BoxDecoration(
              border: Border(
                bottom:
                    BorderSide(color: scheme.outlineVariant.withOpacity(.7)),
              ),
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  KeenChatColorBadge(
                    icon: icon!,
                    glyph: glyph,
                    palette: palette ?? _paletteForIcon(icon!),
                    size: 28,
                    iconSize: 15,
                    radius: 8,
                    elevated: false,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (title != null)
                        Text(title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13,
                                height: 1.3,
                                fontWeight: FontWeight.w600)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11.5,
                                height: 1.35,
                                color: scheme.onSurfaceVariant)),
                      ],
                    ],
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Wrap(spacing: 6, children: actions),
                ],
              ],
            ),
          ),
        Padding(padding: padding, child: child),
      ],
    );
    final dark = theme.brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(WbTokens.cardRadius),
        border: Border.all(
          color: dark
              ? scheme.outlineVariant.withAlpha(120)
              : const Color(0xFFECEFFA),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF131B2E).withAlpha(10),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      child: body,
    );
  }
}

/// KPI 仅展示调用方提供的真实指标；没有比较数据时不生成变化率。
class WorkspaceKpiCard extends StatelessWidget {
  const WorkspaceKpiCard(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      this.glyph,
      this.palette,
      this.tone,
      this.caption,
      this.trend,
      this.onTap});
  final String label, value;
  final IconData icon;
  final KeenChatGlyph? glyph;
  final KeenChatIconPalette? palette;
  final Color? tone;
  final String? caption;
  final String? trend;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final resolvedPalette =
        palette ?? _paletteForTone(tone) ?? _paletteForIcon(icon);
    final color = tone ?? resolvedPalette.gradientEnd;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant))),
              KeenChatColorBadge(
                icon: icon,
                glyph: glyph,
                palette: resolvedPalette,
                size: 34,
                iconSize: 17,
                radius: 10,
              ),
            ]),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: 23,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4)),
                if (trend != null) ...[
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: WorkspaceTag(text: trend!, tone: color, dense: true),
                  ),
                ],
              ],
            ),
            if (caption != null) ...[
              const SizedBox(height: 6),
              Text(caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(fontSize: 11, color: scheme.onSurfaceVariant)),
            ],
          ]),
    );
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface.withOpacity(0.96),
        borderRadius: BorderRadius.circular(WbTokens.cardRadius),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.95)),
        boxShadow: WbTokens.cardShadow(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -18,
            bottom: -28,
            child: IgnorePointer(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      color.withOpacity(0.28),
                      color.withOpacity(0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child:
                onTap == null ? content : InkWell(onTap: onTap, child: content),
          ),
        ],
      ),
    );
  }
}

/// 小徽标：状态、计数、标签共用。
class WorkspaceTag extends StatelessWidget {
  const WorkspaceTag(
      {super.key,
      required this.text,
      this.tone,
      this.dense = false,
      this.solid = false});
  final String text;
  final Color? tone;
  final bool dense;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tone ?? scheme.primary;
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: dense ? 5 : 7, vertical: dense ? 1 : 2.5),
      decoration: BoxDecoration(
        color: solid ? color : color.withOpacity(.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: dense ? 10 : 10.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: solid ? Colors.white : color)),
    );
  }
}

/// 空状态：统一留白与图标层级，避免各页各写一段灰色小字。
class WorkspaceEmptyState extends StatelessWidget {
  const WorkspaceEmptyState({
    super.key,
    required this.title,
    required this.description,
    this.icon = Icons.inbox_outlined,
    this.action,
    this.compact = false,
  });
  final String title, description;
  final IconData icon;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final decoSize = compact ? 72.0 : 110.0;
    return Center(
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: 24, vertical: compact ? 16 : 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: decoSize,
              height: decoSize * 0.85,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: decoSize * 0.22,
                    top: decoSize * 0.18,
                    child: Container(
                      width: decoSize * 0.52,
                      height: decoSize * 0.52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF817BFF), Color(0xFF635BFF)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF635BFF).withOpacity(0.28),
                            blurRadius: 22,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: decoSize * 0.06,
                    top: decoSize * 0.04,
                    child: Container(
                      width: decoSize * 0.30,
                      height: decoSize * 0.30,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFFB197FC), Color(0xFF845EF7)],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: decoSize * 0.08,
                    bottom: decoSize * 0.12,
                    child: Container(
                      width: decoSize * 0.24,
                      height: decoSize * 0.24,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF63E6BE), Color(0xFF12B886)],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: decoSize * 0.14,
                    right: decoSize * 0.14,
                    bottom: 2,
                    child: Transform(
                      transform: Matrix4.skewX(-0.2),
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0x885B8CFF),
                              Color(0x88845EF7),
                              Color(0x8812B886),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Icon(icon,
                      size: compact ? 18 : 20,
                      color: Colors.white.withOpacity(0.92)),
                ],
              ),
            ),
            SizedBox(height: compact ? 12 : 16),
            Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: compact ? 14 : 15,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: scheme.onSurface)),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(description,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.75,
                      color: scheme.onSurfaceVariant)),
            ),
            if (action != null) ...[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// 列表行：左侧彩色微立体图标块 + 主副标题 + 尾部内容。
class WorkspaceListRow extends StatelessWidget {
  const WorkspaceListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.glyph,
    this.palette,
    this.iconTone,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final KeenChatGlyph? glyph;
  final KeenChatIconPalette? palette;
  final Color? iconTone;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Container(
      color: selected ? scheme.primary.withOpacity(.05) : Colors.transparent,
      padding: padding,
      child: Row(children: [
        if (leading != null)
          leading!
        else if (icon != null)
          KeenChatColorBadge(
            icon: icon!,
            glyph: glyph,
            palette:
                palette ?? _paletteForTone(iconTone) ?? _paletteForIcon(icon!),
            size: 32,
            iconSize: 16,
            radius: 9,
            elevated: false,
          ),
        if (leading != null || icon != null) const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, height: 1.4, fontWeight: FontWeight.w500)),
              if (subtitle != null) ...[
                const SizedBox(height: 1),
                Text(subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ]),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

/// 列表容器：把多行内容包成一张标准面板。
class WorkspaceListCard extends StatelessWidget {
  const WorkspaceListCard({
    super.key,
    required this.children,
    this.title,
    this.subtitle,
    this.icon,
    this.glyph,
    this.palette,
    this.actions = const [],
    this.empty,
    this.padded = false,
  });
  final List<Widget> children;
  final String? title;
  final String? subtitle;
  final IconData? icon;
  final KeenChatGlyph? glyph;
  final KeenChatIconPalette? palette;
  final List<Widget> actions;
  final Widget? empty;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return WorkspaceCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      glyph: glyph,
      palette: palette,
      actions: actions,
      padding: padded ? WbTokens.cardPadding : EdgeInsets.zero,
      child: children.isEmpty
          ? (empty ?? const SizedBox.shrink())
          : Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                        height: 1,
                        color: scheme.outlineVariant.withOpacity(.75)),
                  children[i],
                ],
              ],
            ),
    );
  }
}

/// 页内分段筛选条。
class WorkspaceFilterBar extends StatelessWidget {
  const WorkspaceFilterBar({super.key, required this.children, this.padding});
  final List<Widget> children;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding ?? const EdgeInsets.fromLTRB(20, 10, 20, 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: children),
      );
}

/// 宽屏让独立设置卡片并排，窄屏保留正常阅读顺序和自然高度。
class WorkspaceGrid extends StatelessWidget {
  const WorkspaceGrid(
      {super.key,
      required this.children,
      this.padding = const EdgeInsets.all(20)});
  final List<Widget> children;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth - padding.horizontal;
        final columns = width >= 880 ? 2 : 1;
        return SingleChildScrollView(
            padding: padding,
            child: Wrap(spacing: 14, runSpacing: 14, children: [
              for (final child in children)
                if (child is! SizedBox)
                  SizedBox(
                      width: (width - (columns - 1) * 14) / columns,
                      child: child)
            ]));
      });
}

class WorkspaceHeading extends StatelessWidget {
  const WorkspaceHeading(this.title, this.description, {super.key});
  final String title;
  final String description;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]));
}

/// 平台信息面板避免在手机上被一条横向布局挤压。
class WorkspacePair extends StatelessWidget {
  const WorkspacePair({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final panels = [
          for (final child in children)
            if (child is Expanded) child.child
        ];
        return constraints.maxWidth < 680
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final panel in panels)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 14), child: panel)
              ])
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children);
      });
}

/// 根据图标语义自动映射对应的 [KeenChatIconPalette]，供公共卡片与列表行复用。
KeenChatIconPalette _paletteForIcon(IconData icon) {
  final glyph = KeenChatIconPalettes.glyphForIconData(icon);
  switch (glyph) {
    case KeenChatGlyph.messages:
      return KeenChatIconPalettes.inbox;
    case KeenChatGlyph.groups:
      return KeenChatIconPalettes.groups;
    case KeenChatGlyph.overview:
      return KeenChatIconPalettes.overview;
    case KeenChatGlyph.knowledge:
      return KeenChatIconPalettes.knowledge;
    case KeenChatGlyph.stats:
      return KeenChatIconPalettes.analytics;
    case KeenChatGlyph.integrations:
      return KeenChatIconPalettes.integration;
    case KeenChatGlyph.automation:
    case KeenChatGlyph.aiSparkle:
      return KeenChatIconPalettes.ai;
    case KeenChatGlyph.channels:
      return KeenChatIconPalettes.channels;
    case KeenChatGlyph.enterprise:
    case KeenChatGlyph.crownPro:
      return KeenChatIconPalettes.enterprise;
    case KeenChatGlyph.settings:
      return KeenChatIconPalettes.settings;
    default:
      if (icon == Icons.history_rounded ||
          icon == Icons.schedule_rounded ||
          icon == Icons.receipt_long_outlined) {
        return KeenChatIconPalettes.overview;
      }
      if (icon == Icons.lightbulb_outline_rounded ||
          icon == Icons.inbox_outlined ||
          icon == Icons.notifications_active_outlined) {
        return KeenChatIconPalettes.warning;
      }
      if (icon == Icons.people_outline_rounded ||
          icon == Icons.people_alt_outlined ||
          icon == Icons.group_outlined) {
        return KeenChatIconPalettes.groups;
      }
      if (icon == Icons.show_chart_rounded ||
          icon == Icons.leaderboard_outlined ||
          icon == Icons.bar_chart_rounded) {
        return KeenChatIconPalettes.analytics;
      }
      if (icon == Icons.security_outlined ||
          icon == Icons.shield_outlined ||
          icon == Icons.lock_outline) {
        return KeenChatIconPalettes.enterprise;
      }
      return KeenChatIconPalettes.inbox;
  }
}

/// 根据调用方传入的强调色匹配最接近的 [KeenChatIconPalette]。
KeenChatIconPalette? _paletteForTone(Color? tone) {
  if (tone == null) return null;
  final hex = tone.value & 0xFFFFFF;
  if (hex == 0xF97316 || hex == 0xF59F00 || hex == 0xF59E0B || hex == 0xEA580C) {
    return KeenChatIconPalettes.warning;
  }
  if (hex == 0x31977C || hex == 0x12B886 || hex == 0x10B981 || hex == 0x059669) {
    return KeenChatIconPalettes.groups;
  }
  if (hex == 0x0EA5E9 || hex == 0x38BDF8 || hex == 0x2563EB || hex == 0x0284C7) {
    return KeenChatIconPalettes.overview;
  }
  if (hex == 0x7C5CFC || hex == 0xA855F7 || hex == 0x9333EA) {
    return KeenChatIconPalettes.ai;
  }
  if (hex == 0xEC4899 || hex == 0xE11D48 || hex == 0xFB7185) {
    return KeenChatIconPalettes.enterprise;
  }
  if (hex == 0x635BFF || hex == 0x4F46E5) {
    return KeenChatIconPalettes.inbox;
  }
  return null;
}

/// Luminous 彩色微立体图标胶囊按钮。
///
/// 视觉与分段胶囊页签保持同款高度、圆角与 20px 彩色微立体小图标，
/// 用于替代旧版单色线条 `OutlinedButton.icon`（如接口文档、刷新、新窗口预览、退出登录等）。
class LuminousActionPill extends StatelessWidget {
  /// 创建一个 Luminous 彩色微立体胶囊按钮。
  ///
  /// [icon] 为兜底图标，[glyph] 为可选自研矢量图形，[palette] 指定微立体徽章色板；
  /// [trailingIcon] 可选右侧轻量尾标（如外链箭头），[danger] 为 true 时采用浅玫红警示底色。
  const LuminousActionPill({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.glyph,
    this.palette,
    this.trailingIcon,
    this.danger = false,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final KeenChatGlyph? glyph;
  final KeenChatIconPalette? palette;
  final IconData? trailingIcon;
  final bool danger;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final enabled = onPressed != null;
    final resolvedPalette = palette ??
        (danger ? KeenChatIconPalettes.enterprise : _paletteForIcon(icon));
    final bgColor = danger
        ? (dark ? const Color(0xFF331822) : const Color(0xFFFFF1F2))
        : (dark ? const Color(0xFF1F273B) : Colors.white);
    final borderColor = danger
        ? (dark ? const Color(0xFF7F1D3A) : const Color(0xFFFECDD3))
        : (dark
            ? scheme.outlineVariant.withAlpha(140)
            : const Color(0xFFE2E7FF));
    final textColor = danger
        ? (dark ? const Color(0xFFFDA4AF) : const Color(0xFFE11D48))
        : (dark ? scheme.onSurface : const Color(0xFF334155));

    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: danger
              ? (dark
                  ? const Color(0x1AFDA4AF)
                  : const Color(0x0FE11D48))
              : (dark
                  ? const Color(0x14FFFFFF)
                  : const Color(0x0A635BFF)),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 6 : 8,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
              boxShadow: dark || danger
                  ? null
                  : [
                      BoxShadow(
                        color: const Color(0xFF635BFF).withAlpha(14),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeenChatColorBadge(
                  icon: icon,
                  glyph: glyph,
                  palette: resolvedPalette,
                  size: compact ? 18 : 20,
                  iconSize: compact ? 11 : 12,
                  radius: 6,
                  elevated: false,
                ),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: RelayTheme.uiText(
                    fontSize: compact ? 12 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
                if (trailingIcon != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    trailingIcon,
                    size: 13,
                    color: textColor.withAlpha(160),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Luminous 紫靛渐变主操作按钮。
///
/// 采用 `#635BFF → #7928CA` 品牌紫靛渐变与柔和弥散光晕，
/// 禁用或加载中自动切换为低饱和灰底，用于各页面主提交、新建与保存动作。
class LuminousGradientButton extends StatelessWidget {
  /// 创建一个紫靛渐变主操作按钮。
  ///
  /// [loading] 为 true 时展示轻量进度指示器并禁用点击；[compact] 适配卡片内工具区。
  const LuminousGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: disabled
            ? null
            : const LinearGradient(
                colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
              ),
        color: disabled
            ? (dark ? const Color(0xFF283148) : const Color(0xFFE2E8F0))
            : null,
        borderRadius: BorderRadius.circular(compact ? 10 : 12),
        boxShadow: disabled
            ? null
            : const [
                BoxShadow(
                  color: Color(0x44635BFF),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: BorderRadius.circular(compact ? 10 : 12),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 14,
              vertical: compact ? 8 : 10,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading) ...[
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: disabled
                          ? const Color(0xFF64748B)
                          : Colors.white,
                    ),
                  ),
                  const SizedBox(width: 7),
                ] else if (icon != null) ...[
                  Icon(
                    icon,
                    size: compact ? 15 : 16,
                    color: disabled ? const Color(0xFF64748B) : Colors.white,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: RelayTheme.uiText(
                    fontSize: compact ? 12 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: disabled ? const Color(0xFF64748B) : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [LuminousSegmentedTabs] 的单个分段页签配置模型。
class LuminousSegmentedTabSpec {
  /// 构造单个彩色胶囊页签项。
  const LuminousSegmentedTabSpec({
    required this.label,
    required this.icon,
    required this.palette,
    this.glyph,
    this.badge,
    this.pro = false,
  });

  final String label;
  final IconData icon;
  final KeenChatIconPalette palette;
  final KeenChatGlyph? glyph;
  final String? badge;
  final bool pro;
}

/// Luminous 彩色微立体图标胶囊分段切换器。
///
/// 统一采用浅薰衣草底轨（`#F1F2FF`）与纯白悬浮选中胶囊，
/// 每一项配备 `20×20` 彩色微立体徽章，用于替代旧版下划线 `TabBar` 与各页手写分段器。
class LuminousSegmentedTabs extends StatelessWidget {
  /// 创建一个彩色微立体图标胶囊分段切换器。
  const LuminousSegmentedTabs({
    super.key,
    required this.specs,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<LuminousSegmentedTabSpec> specs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1A2236) : const Color(0xFFF1F2FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: dark
                ? scheme.outlineVariant.withAlpha(120)
                : const Color(0xFFE5E8FF),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
          for (var i = 0; i < specs.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Semantics(
              button: true,
              selected: selectedIndex == i,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => onSelected(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: selectedIndex == i
                          ? (dark ? const Color(0xFF283148) : Colors.white)
                          : (dark
                              ? const Color(0x00283148)
                              : const Color(0x00FFFFFF)),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: dark
                          ? null
                          : [
                              BoxShadow(
                                color: selectedIndex == i
                                    ? const Color(0xFF635BFF).withAlpha(36)
                                    : const Color(0x00635BFF),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KeenChatColorBadge(
                          icon: specs[i].icon,
                          glyph: specs[i].glyph,
                          palette: specs[i].palette,
                          size: 20,
                          iconSize: 12,
                          radius: 6,
                          elevated: false,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          specs[i].label,
                          style: RelayTheme.uiText(
                            fontSize: 12.5,
                            fontWeight: selectedIndex == i
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selectedIndex == i
                                ? (dark
                                    ? Colors.white
                                    : const Color(0xFF4F46E5))
                                : (dark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B)),
                          ),
                        ),
                        if (specs[i].badge != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: selectedIndex == i
                                  ? const Color(0xFFEEF2FF)
                                  : const Color(0xFFE2E8F0).withAlpha(150),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              specs[i].badge!,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: selectedIndex == i
                                    ? const Color(0xFF4F46E5)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                        if (specs[i].pro) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'PRO',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFFCD34D),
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
          ],
        ],
      ),
      ),
    );
  }
}
