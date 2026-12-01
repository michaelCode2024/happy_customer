import 'package:flutter/material.dart';

/// 彩色微立体图标配色方案。
///
/// 用于 KeenChat 工作台侧边导航、工作台 KPI 卡片、移动端工具抽屉与消息栏，
/// 统一提供浅底渐变、高亮边框、图标主色与柔和阴影，避免大面积单色灰图标。
class KeenChatIconPalette {
  /// 构造一套彩色图标色板。
  ///
  /// [gradientStart] 与 [gradientEnd] 定义微立体底色渐变，
  /// [iconColor] 为前景图标色，[borderColor] 为细高光边，[glowColor] 为轻弥散阴影色。
  const KeenChatIconPalette({
    required this.gradientStart,
    required this.gradientEnd,
    required this.iconColor,
    required this.borderColor,
    required this.glowColor,
    this.softBackground,
  });

  final Color gradientStart;
  final Color gradientEnd;
  final Color iconColor;
  final Color borderColor;
  final Color glowColor;
  final Color? softBackground;

  /// 用于轻量化按钮的浅底背景色。
  Color get resolvedSoftBg => softBackground ?? gradientStart.withAlpha(38);
}

/// KeenChat 全局功能语义彩色图标色板集合。
///
/// 按业务域分配高辨识度宝石渐变色（电光紫、翠绿、晴空蓝、琥珀橙、玫瑰红、青碧、紫粉、靛蓝），
/// 同时支持根据侧栏栏目 ID 自动匹配对应色板。
abstract final class KeenChatIconPalettes {
  /// 客户消息 / 品牌主色（紫靛渐变）。
  static const inbox = KeenChatIconPalette(
    gradientStart: Color(0xFF6E67FF),
    gradientEnd: Color(0xFF4F46E5),
    iconColor: Colors.white,
    borderColor: Color(0xFF918BFF),
    glowColor: Color(0x385850EC),
    softBackground: Color(0xFFEEF0FF),
  );

  /// 群聊协同（翠绿渐变）。
  static const groups = KeenChatIconPalette(
    gradientStart: Color(0xFF10B981),
    gradientEnd: Color(0xFF059669),
    iconColor: Colors.white,
    borderColor: Color(0xFF6EE7B7),
    glowColor: Color(0x33059669),
    softBackground: Color(0xFFECFDF5),
  );

  /// 工作台概览（晴空蓝渐变）。
  static const overview = KeenChatIconPalette(
    gradientStart: Color(0xFF38BDF8),
    gradientEnd: Color(0xFF2563EB),
    iconColor: Colors.white,
    borderColor: Color(0xFF7DD3FC),
    glowColor: Color(0x332563EB),
    softBackground: Color(0xFFEFF6FF),
  );

  /// 知识库（琥珀橙渐变）。
  static const knowledge = KeenChatIconPalette(
    gradientStart: Color(0xFFFBBF24),
    gradientEnd: Color(0xFFD97706),
    iconColor: Colors.white,
    borderColor: Color(0xFFFDE68A),
    glowColor: Color(0x33D97706),
    softBackground: Color(0xFFFFFBEB),
  );

  /// 自动回复 / AI 辅助（紫粉渐变）。
  static const ai = KeenChatIconPalette(
    gradientStart: Color(0xFFA855F7),
    gradientEnd: Color(0xFFEC4899),
    iconColor: Colors.white,
    borderColor: Color(0xFFD8B4FE),
    glowColor: Color(0x33A855F7),
    softBackground: Color(0xFFFAF5FF),
  );

  /// 数据统计（海洋青蓝渐变）。
  static const analytics = KeenChatIconPalette(
    gradientStart: Color(0xFF2DD4BF),
    gradientEnd: Color(0xFF0284C7),
    iconColor: Colors.white,
    borderColor: Color(0xFF99F6E4),
    glowColor: Color(0x330284C7),
    softBackground: Color(0xFFF0FDFA),
  );

  /// 接入管理 / 开发者（钴蓝靛青渐变）。
  static const integration = KeenChatIconPalette(
    gradientStart: Color(0xFF60A5FA),
    gradientEnd: Color(0xFF4338CA),
    iconColor: Colors.white,
    borderColor: Color(0xFFBFDBFE),
    glowColor: Color(0x334338CA),
    softBackground: Color(0xFFEFF6FF),
  );

  /// 渠道管理（碧绿青色渐变）。
  static const channels = KeenChatIconPalette(
    gradientStart: Color(0xFF34D399),
    gradientEnd: Color(0xFF0D9488),
    iconColor: Colors.white,
    borderColor: Color(0xFFA7F3D0),
    glowColor: Color(0x330D9488),
    softBackground: Color(0xFFECFDF5),
  );

  /// 企业与套餐（珊瑚玫红渐变）。
  static const enterprise = KeenChatIconPalette(
    gradientStart: Color(0xFFFB7185),
    gradientEnd: Color(0xFFE11D48),
    iconColor: Colors.white,
    borderColor: Color(0xFFFDA4AF),
    glowColor: Color(0x33E11D48),
    softBackground: Color(0xFFFFF1F2),
  );

  /// 个人设置（石板蓝紫渐变）。
  static const settings = KeenChatIconPalette(
    gradientStart: Color(0xFF818CF8),
    gradientEnd: Color(0xFF475569),
    iconColor: Colors.white,
    borderColor: Color(0xFFC7D2FE),
    glowColor: Color(0x2E475569),
    softBackground: Color(0xFFF1F5F9),
  );

  /// 警示 / 锁定提示（暖金琥珀色）。
  static const warning = KeenChatIconPalette(
    gradientStart: Color(0xFFF59E0B),
    gradientEnd: Color(0xFFEA580C),
    iconColor: Colors.white,
    borderColor: Color(0xFFFCD34D),
    glowColor: Color(0x33EA580C),
    softBackground: Color(0xFFFFF7ED),
  );

  /// 按工作台侧栏栏目 ID 返回匹配的彩色微立体色板。
  static KeenChatIconPalette forSectionId(String id) {
    switch (id) {
      case 'inbox':
        return inbox;
      case 'groups':
        return groups;
      case 'overview':
        return overview;
      case 'knowledge':
        return knowledge;
      case 'automation':
        return ai;
      case 'analytics':
        return analytics;
      case 'widget':
        return integration;
      case 'channels':
        return channels;
      case 'org':
      case 'billing':
        return enterprise;
      case 'settings':
      default:
        return settings;
    }
  }
}

/// 彩色微立体圆角图标徽章。
///
/// 采用双色渐变底座、顶部玻璃柔光叠加与彩色弥散阴影，
/// 用于侧边栏导航项、工作台 KPI 图标与移动端快捷工具抽屉。
class KeenChatColorBadge extends StatelessWidget {
  /// 创建一个彩色微立体图标徽章。
  ///
  /// [icon] 为前景图标，[palette] 控制渐变与阴影配色，
  /// [size] 默认 32px，[iconSize] 默认随 [size] 按比例计算。
  const KeenChatColorBadge({
    super.key,
    required this.icon,
    required this.palette,
    this.size = 32,
    this.iconSize,
    this.radius,
    this.elevated = true,
  });

  final IconData icon;
  final KeenChatIconPalette palette;
  final double size;
  final double? iconSize;
  final double? radius;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius ?? (size * 0.30).clamp(8.0, 14.0);
    final effectiveIconSize = iconSize ?? (size * 0.54).clamp(15.0, 24.0);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.gradientStart, palette.gradientEnd],
        ),
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(
          color: palette.borderColor.withAlpha(140),
          width: 0.9,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: palette.glowColor,
                  blurRadius: size * 0.34,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 顶部柔和玻璃反光层，增强立体光泽感。
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: size * 0.48,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(effectiveRadius),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withAlpha(78),
                    Colors.white.withAlpha(0),
                  ],
                ),
              ),
            ),
          ),
          Icon(
            icon,
            size: effectiveIconSize,
            color: palette.iconColor,
          ),
        ],
      ),
    );
  }
}

/// 轻量化彩色柔底图标按钮。
///
/// 适用于输入栏工具按钮、悬浮消息操作胶囊与右侧卡片小标题，
/// 保持色彩区分度的同时不抢占正文阅读视线。
class KeenChatSoftIconButton extends StatelessWidget {
  /// 创建一个彩色柔底图标按钮。
  ///
  /// [active] 为 true 时切换为实心渐变高亮态，[onPressed] 为空时显示禁用态。
  const KeenChatSoftIconButton({
    super.key,
    required this.icon,
    required this.palette,
    required this.tooltip,
    required this.onPressed,
    this.size = 30,
    this.iconSize = 16,
    this.active = false,
  });

  final IconData icon;
  final KeenChatIconPalette palette;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = active
        ? Colors.white
        : (enabled
            ? palette.gradientEnd
            : palette.gradientEnd.withAlpha(110));

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(9),
          child: Ink(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: active
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [palette.gradientStart, palette.gradientEnd],
                    )
                  : null,
              color: active
                  ? null
                  : (enabled
                      ? palette.resolvedSoftBg
                      : palette.resolvedSoftBg.withAlpha(110)),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: active
                    ? palette.borderColor.withAlpha(170)
                    : palette.gradientEnd.withAlpha(enabled ? 36 : 16),
              ),
            ),
            child: Icon(icon, size: iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}
