import 'dart:math' as math;

import 'package:flutter/material.dart';

/// KeenChat 全局自研双色调精细矢量图标枚举。
///
/// 采用 24×24 标准画布配合圆头笔触与浅色局部填充绘制，
/// 替代默认字体图标，确保在 Web CanvasKit、桌面端与移动端呈现一致的商业 SaaS 质感。
enum KeenChatGlyph {
  /// 客户消息：双层对话气泡与实时在线指示点。
  messages,

  /// 群聊协同：多坐席协作节点气泡。
  groups,

  /// 工作台概览：非对称四宫格工作台矩阵。
  overview,

  /// 知识库：精装知识典籍与 AI 星芒。
  knowledge,

  /// 数据统计：阶梯柱状与平滑上升趋势线。
  stats,

  /// 接入管理：代码尖括号与模块化连接插槽。
  integrations,

  /// 自动回复：智能体流转核心与星芒。
  automation,

  /// 渠道管理：多端分发纸飞机与路由弧线。
  channels,

  /// 企业管理：企业盾牌与商业皇冠底座。
  enterprise,

  /// 个人设置：精密双滑轨旋钮。
  settings,

  /// 更多枢纽：四圆角模块矩阵。
  more,

  /// 快捷表情：双色调笑脸。
  emoji,

  /// 发送图片：双色调山峰与朝阳相框。
  image,

  /// 现场拍照：专业取景相机。
  camera,

  /// 发送文件：折角文档与文本线条。
  file,

  /// 语音输入：胶囊麦克风与声波底座。
  voice,

  /// 切换键盘：圆角键盘与键帽矩阵。
  keyboard,

  /// 快捷话术：高能闪电。
  canned,

  /// AI 助手：四芒星与星尘。
  aiSparkle,

  /// 搜索消息：双色调放大镜。
  search,

  /// 关闭搜索：带斜杠放大镜。
  searchOff,

  /// 客户资料：名片轮廓与头像。
  profile,

  /// 转交会话：双向流转箭头。
  transfer,

  /// 标记解决：圆环对勾。
  resolve,

  /// 引用回复：折向引用箭头。
  quote,

  /// 添加回应：带加号的微笑气泡。
  react,

  /// 置顶消息：倾斜图钉。
  pin,

  /// 转发消息：弧形转发箭头。
  forward,

  /// 编辑消息：斜切钢笔与底线。
  edit,

  /// 撤回/删除：精致垃圾桶与盖柄。
  recall,

  /// 菜单配置：三轨滑块调音台。
  menuTune,

  /// 手机端下载：圆角智能手机与状态栏。
  mobileApp,

  /// 商业版皇冠：三峰皇冠徽记。
  crownPro,

  /// 消息通知铃铛：微斜响铃与铃舌。
  bellInbox,

  /// 声音提醒已开启：扬声器与双层声波弧线。
  soundOn,

  /// 声音提醒已静音：扬声器与醒目斜杠。
  soundMuted,
}

/// 彩色微立体图标配色方案。
///
/// 为工作台侧栏导航、KPI 卡片、移动端工具抽屉与输入栏按钮提供统一的语义色板，
/// 兼顾浅柔底色、主图标色、微立体渐变与高光边框。
class KeenChatIconPalette {
  /// 构造一套彩色图标色板。
  ///
  /// [gradientStart] 与 [gradientEnd] 定义微立体底色渐变，
  /// [iconColor] 为实心底上的前景图标色，[borderColor] 为细高光边，
  /// [glowColor] 为弥散阴影色，[softBackground] 为浅色容器底色。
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
  Color get resolvedSoftBg => softBackground ?? gradientStart.withAlpha(32);

  /// 浅底模式下前景色，优先采用饱和度适中的渐变深端色。
  Color get foregroundOnSoft => gradientEnd;
}

/// KeenChat 全局功能语义彩色图标色板及路由映射集合。
///
/// 按业务域分配高辨识度宝石色调（电光紫、翠绿、晴空蓝、琥珀橙、玫瑰红、青碧、紫粉、石板蓝），
/// 并统一维护侧栏 ID、IconData 到 [KeenChatGlyph] 的映射关系。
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
    gradientStart: Color(0xFFF59E0B),
    gradientEnd: Color(0xFFD97706),
    iconColor: Colors.white,
    borderColor: Color(0xFFFDE68A),
    glowColor: Color(0x33D97706),
    softBackground: Color(0xFFFFFBEB),
  );

  /// 自动回复 / AI 辅助（紫粉渐变）。
  static const ai = KeenChatIconPalette(
    gradientStart: Color(0xFFA855F7),
    gradientEnd: Color(0xFF9333EA),
    iconColor: Colors.white,
    borderColor: Color(0xFFD8B4FE),
    glowColor: Color(0x339333EA),
    softBackground: Color(0xFFFAF5FF),
  );

  /// 数据统计（海洋青蓝渐变）。
  static const analytics = KeenChatIconPalette(
    gradientStart: Color(0xFF14B8A6),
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
    softBackground: Color(0xFFEEF2FF),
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

  /// 个人账户与设置（亮紫靛渐变，避免旧版暗灰滑块发闷）。
  static const settings = KeenChatIconPalette(
    gradientStart: Color(0xFF818CF8),
    gradientEnd: Color(0xFF4F46E5),
    iconColor: Colors.white,
    borderColor: Color(0xFFC7D2FE),
    glowColor: Color(0x384F46E5),
    softBackground: Color(0xFFEEF2FF),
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

  /// 按工作台侧栏或平台栏目 ID 返回匹配的语义色板，确保各模块托盘分色鲜明。
  static KeenChatIconPalette forSectionId(String id) {
    switch (id) {
      case 'messages':
      case 'inbox':
        return inbox;
      case 'tickets':
      case 'groups':
      case 'revenue':
        return groups;
      case 'visitors':
      case 'overview':
        return overview;
      case 'knowledge':
      case 'plans':
        return knowledge;
      case 'automation':
      case 'admins':
        return ai;
      case 'stats':
      case 'analytics':
      case 'auditAnalytics':
        return analytics;
      case 'integrations':
      case 'widget':
      case 'history':
        return integration;
      case 'channels':
        return channels;
      case 'enterprise':
      case 'tenants':
      case 'org':
      case 'billing':
        return enterprise;
      case 'settings':
      case 'about':
      default:
        return settings;
    }
  }

  /// 按工作台侧栏或平台栏目 ID 返回匹配的精细矢量图标枚举。
  static KeenChatGlyph? glyphForSectionId(String id) {
    switch (id) {
      case 'messages':
      case 'inbox':
        return KeenChatGlyph.messages;
      case 'tickets':
        return KeenChatGlyph.file;
      case 'visitors':
      case 'groups':
        return KeenChatGlyph.groups;
      case 'overview':
        return KeenChatGlyph.overview;
      case 'knowledge':
        return KeenChatGlyph.knowledge;
      case 'plans':
        return KeenChatGlyph.crownPro;
      case 'revenue':
        return KeenChatGlyph.stats;
      case 'stats':
      case 'analytics':
      case 'auditAnalytics':
        return KeenChatGlyph.stats;
      case 'integrations':
      case 'widget':
        return KeenChatGlyph.integrations;
      case 'history':
        return KeenChatGlyph.file;
      case 'automation':
        return KeenChatGlyph.automation;
      case 'admins':
        return KeenChatGlyph.profile;
      case 'channels':
        return KeenChatGlyph.channels;
      case 'enterprise':
      case 'tenants':
      case 'org':
      case 'billing':
        return KeenChatGlyph.enterprise;
      case 'settings':
      case 'about':
        return KeenChatGlyph.settings;
      default:
        return null;
    }
  }

  /// 将常见 Material [IconData] 映射为对应的自研 [KeenChatGlyph] 矢量图形。
  static KeenChatGlyph? glyphForIconData(IconData? icon) {
    if (icon == null) return null;
    final code = icon.codePoint;
    if (code == Icons.forum_outlined.codePoint ||
        code == Icons.forum.codePoint ||
        code == Icons.forum_rounded.codePoint ||
        code == Icons.chat_bubble_outline.codePoint ||
        code == Icons.chat_bubble_rounded.codePoint ||
        code == Icons.chat_bubble_outline_rounded.codePoint ||
        code == Icons.mark_chat_unread_rounded.codePoint) {
      return KeenChatGlyph.messages;
    }
    if (code == Icons.groups_outlined.codePoint ||
        code == Icons.groups.codePoint ||
        code == Icons.groups_2_outlined.codePoint ||
        code == Icons.people_outline.codePoint ||
        code == Icons.people_alt_rounded.codePoint) {
      return KeenChatGlyph.groups;
    }
    if (code == Icons.grid_view_outlined.codePoint ||
        code == Icons.grid_view_rounded.codePoint ||
        code == Icons.dashboard_outlined.codePoint ||
        code == Icons.dashboard_rounded.codePoint ||
        code == Icons.layers_outlined.codePoint) {
      return KeenChatGlyph.overview;
    }
    if (code == Icons.menu_book_outlined.codePoint ||
        code == Icons.menu_book.codePoint ||
        code == Icons.menu_book_rounded.codePoint) {
      return KeenChatGlyph.knowledge;
    }
    if (code == Icons.insights_outlined.codePoint ||
        code == Icons.insights.codePoint ||
        code == Icons.analytics_outlined.codePoint ||
        code == Icons.payments_outlined.codePoint ||
        code == Icons.radar_outlined.codePoint) {
      return KeenChatGlyph.stats;
    }
    if (code == Icons.code_rounded.codePoint ||
        code == Icons.code.codePoint ||
        code == Icons.integration_instructions_outlined.codePoint) {
      return KeenChatGlyph.integrations;
    }
    if (code == Icons.smart_toy_outlined.codePoint ||
        code == Icons.smart_toy.codePoint ||
        code == Icons.auto_awesome_rounded.codePoint ||
        code == Icons.auto_awesome_outlined.codePoint) {
      return KeenChatGlyph.automation;
    }
    if (code == Icons.devices_outlined.codePoint ||
        code == Icons.devices.codePoint ||
        code == Icons.hub_outlined.codePoint) {
      return KeenChatGlyph.channels;
    }
    if (code == Icons.domain_outlined.codePoint ||
        code == Icons.domain_rounded.codePoint ||
        code == Icons.apartment_outlined.codePoint ||
        code == Icons.apartment_rounded.codePoint ||
        code == Icons.business_outlined.codePoint ||
        code == Icons.verified_rounded.codePoint ||
        code == Icons.dns_outlined.codePoint ||
        code == Icons.shield_outlined.codePoint ||
        code == Icons.gpp_bad_outlined.codePoint ||
        code == Icons.warning_amber_rounded.codePoint ||
        code == Icons.workspace_premium_outlined.codePoint) {
      return KeenChatGlyph.enterprise;
    }
    if (code == Icons.verified_user_outlined.codePoint ||
        code == Icons.admin_panel_settings_outlined.codePoint) {
      return KeenChatGlyph.profile;
    }
    if (code == Icons.receipt_long_outlined.codePoint) {
      return KeenChatGlyph.file;
    }
    if (code == Icons.settings_outlined.codePoint ||
        code == Icons.settings.codePoint) {
      return KeenChatGlyph.settings;
    }
    if (code == Icons.sentiment_satisfied_alt_rounded.codePoint ||
        code == Icons.sentiment_satisfied_alt_outlined.codePoint) {
      return KeenChatGlyph.emoji;
    }
    if (code == Icons.image_rounded.codePoint ||
        code == Icons.photo_library_rounded.codePoint ||
        code == Icons.photo_outlined.codePoint) {
      return KeenChatGlyph.image;
    }
    if (code == Icons.photo_camera_rounded.codePoint ||
        code == Icons.photo_camera_outlined.codePoint) {
      return KeenChatGlyph.camera;
    }
    if (code == Icons.attach_file_rounded.codePoint ||
        code == Icons.attach_file.codePoint ||
        code == Icons.folder_rounded.codePoint) {
      return KeenChatGlyph.file;
    }
    if (code == Icons.mic_rounded.codePoint ||
        code == Icons.mic_none_outlined.codePoint) {
      return KeenChatGlyph.voice;
    }
    if (code == Icons.keyboard_outlined.codePoint) {
      return KeenChatGlyph.keyboard;
    }
    if (code == Icons.bolt_rounded.codePoint ||
        code == Icons.bolt_outlined.codePoint ||
        code == Icons.flash_on_rounded.codePoint) {
      return KeenChatGlyph.canned;
    }
    if (code == Icons.search_rounded.codePoint ||
        code == Icons.search.codePoint) {
      return KeenChatGlyph.search;
    }
    if (code == Icons.search_off.codePoint) {
      return KeenChatGlyph.searchOff;
    }
    if (code == Icons.reply_rounded.codePoint) {
      return KeenChatGlyph.quote;
    }
    if (code == Icons.add_reaction_outlined.codePoint) {
      return KeenChatGlyph.react;
    }
    if (code == Icons.push_pin_outlined.codePoint) {
      return KeenChatGlyph.pin;
    }
    if (code == Icons.forward_outlined.codePoint) {
      return KeenChatGlyph.forward;
    }
    if (code == Icons.edit_outlined.codePoint) {
      return KeenChatGlyph.edit;
    }
    if (code == Icons.delete_outline_rounded.codePoint) {
      return KeenChatGlyph.recall;
    }
    if (code == Icons.sticky_note_2_rounded.codePoint) {
      return KeenChatGlyph.quote;
    }
    if (code == Icons.support_agent_rounded.codePoint) {
      return KeenChatGlyph.profile;
    }
    if (code == Icons.summarize_rounded.codePoint) {
      return KeenChatGlyph.file;
    }
    if (code == Icons.translate_rounded.codePoint) {
      return KeenChatGlyph.channels;
    }
    return null;
  }
}

/// 自研双色调精细矢量图标组件。
///
/// 基于 24×24 坐标系绘制线性轮廓与局部柔光填色，支持通过 [duotoneOpacity]
/// 控制双色层浓度，以适配纯白底、柔色底与深色渐变底。
class KeenChatVectorIcon extends StatelessWidget {
  /// 创建一个自研双色调矢量图标。
  ///
  /// [glyph] 指定图形类型，[color] 指定主线条与柔光填色基准色，
  /// [size] 默认 18px，[strokeWidth] 默认 1.85px，[duotoneOpacity] 默认 0.18。
  const KeenChatVectorIcon({
    super.key,
    required this.glyph,
    required this.color,
    this.size = 18,
    this.strokeWidth = 1.85,
    this.duotoneOpacity = 0.18,
  });

  final KeenChatGlyph glyph;
  final Color color;
  final double size;
  final double strokeWidth;
  final double duotoneOpacity;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _KeenChatVectorPainter(
          glyph: glyph,
          color: color,
          strokeWidth: strokeWidth,
          duotoneOpacity: duotoneOpacity,
        ),
      ),
    );
  }
}

class _KeenChatVectorPainter extends CustomPainter {
  const _KeenChatVectorPainter({
    required this.glyph,
    required this.color,
    required this.strokeWidth,
    required this.duotoneOpacity,
  });

  final KeenChatGlyph glyph;
  final Color color;
  final double strokeWidth;
  final double duotoneOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);

    final isSolidTray = color == Colors.white && duotoneOpacity >= 0.45;
    if (isSolidTray) {
      // 独立透明图层以支持内部细节真镂空，1:1 对齐组件库 KsIconTray SVG Mask 质感。
      canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    }

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final boostedOpacity = color == Colors.white
        ? (duotoneOpacity >= 0.40
            ? math.max(duotoneOpacity, 0.92).clamp(0.0, 1.0)
            : math.max(duotoneOpacity, 0.56).clamp(0.0, 1.0))
        : duotoneOpacity.clamp(0.0, 1.0);
    final fill = Paint()
      ..color = color.withValues(alpha: boostedOpacity)
      ..style = PaintingStyle.fill;

    final solidFill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // 实心白底托盘内部五官与线条采用真镂空画笔，避免白底画白线糊成白块。
    final detailStroke = isSolidTray
        ? (Paint()
          ..blendMode = BlendMode.dstOut
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth + 0.15
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round)
        : stroke;
    final detailFill = isSolidTray
        ? (Paint()
          ..blendMode = BlendMode.dstOut
          ..color = Colors.black
          ..style = PaintingStyle.fill)
        : solidFill;

    switch (glyph) {
      case KeenChatGlyph.messages:
        final back = RRect.fromRectAndRadius(
            const Rect.fromLTWH(9, 4, 12, 9), const Radius.circular(3.5));
        canvas.drawRRect(
          back,
          isSolidTray
              ? (Paint()
                ..color = color.withValues(alpha: 0.56)
                ..style = PaintingStyle.fill)
              : fill,
        );
        if (!isSolidTray) canvas.drawRRect(back, stroke);
        final front = Path()
          ..moveTo(3, 9.5)
          ..quadraticBezierTo(3, 7.5, 5, 7.5)
          ..lineTo(14.5, 7.5)
          ..quadraticBezierTo(16.5, 7.5, 16.5, 9.5)
          ..lineTo(16.5, 15.5)
          ..quadraticBezierTo(16.5, 17.5, 14.5, 17.5)
          ..lineTo(8.2, 17.5)
          ..lineTo(4.5, 20.5)
          ..lineTo(5.2, 17.5)
          ..lineTo(5, 17.5)
          ..quadraticBezierTo(3, 17.5, 3, 15.5)
          ..close();
        canvas.drawPath(front, fill);
        canvas.drawPath(front, stroke);
        canvas.drawCircle(const Offset(7.2, 12.5), 1.1, detailFill);
        canvas.drawCircle(const Offset(10.0, 12.5), 1.1, detailFill);
        canvas.drawCircle(const Offset(12.8, 12.5), 1.1, detailFill);
        break;

      case KeenChatGlyph.groups:
        canvas.drawCircle(const Offset(9.5, 8.5), 3.2, fill);
        canvas.drawCircle(const Offset(9.5, 8.5), 3.2, stroke);
        canvas.drawCircle(const Offset(16.5, 9.5), 2.3, stroke);
        final mainArc = Path()
          ..moveTo(3.5, 19.5)
          ..quadraticBezierTo(4.2, 14.5, 9.5, 14.5)
          ..quadraticBezierTo(14.8, 14.5, 15.5, 19.5);
        canvas.drawPath(mainArc, fill);
        canvas.drawPath(mainArc, stroke);
        final sideArc = Path()
          ..moveTo(16.2, 14.8)
          ..quadraticBezierTo(20, 15.1, 20.8, 19.2);
        canvas.drawPath(sideArc, stroke);
        break;

      case KeenChatGlyph.overview:
        final r1 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 3.5, 7.5, 9.5), const Radius.circular(2.5));
        final r2 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 3.5, 7.5, 5.5), const Radius.circular(2.5));
        final r3 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 11, 7.5, 9.5), const Radius.circular(2.5));
        final r4 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 15, 7.5, 5.5), const Radius.circular(2.5));
        canvas.drawRRect(r1, fill);
        canvas.drawRRect(r3, fill);
        canvas.drawRRect(r1, stroke);
        canvas.drawRRect(r2, stroke);
        canvas.drawRRect(r3, stroke);
        canvas.drawRRect(r4, stroke);
        break;

      case KeenChatGlyph.knowledge:
        final left = Path()
          ..moveTo(12, 6.2)
          ..quadraticBezierTo(8.5, 4.5, 4, 5.5)
          ..lineTo(4, 18.2)
          ..quadraticBezierTo(8.5, 17.2, 12, 19)
          ..close();
        final right = Path()
          ..moveTo(12, 6.2)
          ..quadraticBezierTo(15.5, 4.5, 20, 5.5)
          ..lineTo(20, 18.2)
          ..quadraticBezierTo(15.5, 17.2, 12, 19)
          ..close();
        canvas.drawPath(left, fill);
        canvas.drawPath(right, fill);
        canvas.drawPath(left, stroke);
        canvas.drawPath(right, stroke);
        if (isSolidTray) {
          canvas.drawLine(const Offset(12, 6.2), const Offset(12, 19), detailStroke);
        }
        canvas.drawLine(const Offset(6.5, 9.5), const Offset(9.5, 9.5), detailStroke);
        canvas.drawLine(const Offset(6.5, 12.8), const Offset(9.5, 12.8), detailStroke);
        canvas.drawLine(const Offset(14.5, 9.5), const Offset(17.5, 9.5), detailStroke);
        break;

      case KeenChatGlyph.stats:
        final b1 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 13.5, 3.5, 6.5), const Radius.circular(1.2));
        final b2 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(10.2, 9.5, 3.5, 10.5), const Radius.circular(1.2));
        final b3 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(16.5, 5.5, 3.5, 14.5), const Radius.circular(1.2));
        canvas.drawRRect(b1, fill);
        canvas.drawRRect(b2, fill);
        canvas.drawRRect(b3, fill);
        canvas.drawRRect(b1, stroke);
        canvas.drawRRect(b2, stroke);
        canvas.drawRRect(b3, stroke);
        final trend = Path()
          ..moveTo(4.2, 9.5)
          ..lineTo(9.5, 5.8)
          ..lineTo(13.5, 7.2)
          ..lineTo(19.5, 3.2);
        canvas.drawPath(trend, stroke);
        break;

      case KeenChatGlyph.integrations:
        final frame = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 4.5, 17, 15), const Radius.circular(3.5));
        canvas.drawRRect(frame, fill);
        canvas.drawRRect(frame, stroke);
        final leftBracket = Path()
          ..moveTo(9.5, 9.5)
          ..lineTo(7, 12)
          ..lineTo(9.5, 14.5);
        final rightBracket = Path()
          ..moveTo(14.5, 9.5)
          ..lineTo(17, 12)
          ..lineTo(14.5, 14.5);
        canvas.drawPath(leftBracket, detailStroke);
        canvas.drawPath(rightBracket, detailStroke);
        canvas.drawLine(const Offset(13, 8.8), const Offset(11, 15.2), detailStroke);
        break;

      case KeenChatGlyph.automation:
        final head = RRect.fromRectAndRadius(
            const Rect.fromLTWH(4.5, 7, 15, 12), const Radius.circular(4));
        canvas.drawRRect(head, fill);
        canvas.drawRRect(head, stroke);
        canvas.drawLine(const Offset(12, 3.5), const Offset(12, 7), stroke);
        canvas.drawCircle(const Offset(12, 3), 1.3, solidFill);
        canvas.drawCircle(const Offset(9.2, 12.0), 1.35, detailFill);
        canvas.drawCircle(const Offset(14.8, 12.0), 1.35, detailFill);
        final smile = Path()
          ..moveTo(9.3, 15.3)
          ..quadraticBezierTo(12, 17.1, 14.7, 15.3);
        canvas.drawPath(smile, detailStroke);
        break;

      case KeenChatGlyph.channels:
        final plane = Path()
          ..moveTo(20.5, 4.2)
          ..lineTo(3.5, 10.6)
          ..lineTo(10.2, 13.5)
          ..lineTo(14.8, 20.2)
          ..close();
        canvas.drawPath(plane, fill);
        canvas.drawPath(plane, stroke);
        canvas.drawLine(
            const Offset(19.8, 4.9), const Offset(10.2, 13.5), detailStroke);
        break;

      case KeenChatGlyph.enterprise:
        final shield = Path()
          ..moveTo(12, 3.2)
          ..lineTo(19.2, 6.2)
          ..lineTo(19.2, 11.8)
          ..quadraticBezierTo(19.2, 17.5, 12, 20.8)
          ..quadraticBezierTo(4.8, 17.5, 4.8, 11.8)
          ..lineTo(4.8, 6.2)
          ..close();
        canvas.drawPath(shield, fill);
        canvas.drawPath(shield, stroke);
        final crown = Path()
          ..moveTo(8.2, 14.4)
          ..lineTo(8.2, 9.8)
          ..lineTo(10.3, 11.6)
          ..lineTo(12, 8.6)
          ..lineTo(13.7, 11.6)
          ..lineTo(15.8, 9.8)
          ..lineTo(15.8, 14.4)
          ..close();
        if (isSolidTray) {
          canvas.drawPath(crown, detailFill);
        } else {
          canvas.drawPath(crown, stroke);
        }
        break;

      case KeenChatGlyph.settings:
        canvas.drawLine(const Offset(4, 7.5), const Offset(20, 7.5), stroke);
        canvas.drawLine(const Offset(4, 16.5), const Offset(20, 16.5), stroke);
        canvas.drawCircle(const Offset(9, 7.5), 2.5, fill);
        canvas.drawCircle(const Offset(9, 7.5), 2.5, stroke);
        canvas.drawCircle(const Offset(15, 16.5), 2.5, fill);
        canvas.drawCircle(const Offset(15, 16.5), 2.5, stroke);
        break;

      case KeenChatGlyph.more:
        for (final pos in const [
          Offset(4.2, 4.2),
          Offset(13.3, 4.2),
          Offset(4.2, 13.3),
          Offset(13.3, 13.3),
        ]) {
          final rr = RRect.fromRectAndRadius(
              Rect.fromLTWH(pos.dx, pos.dy, 6.5, 6.5),
              const Radius.circular(2.2));
          canvas.drawRRect(rr, fill);
          canvas.drawRRect(rr, stroke);
        }
        break;

      case KeenChatGlyph.emoji:
        canvas.drawCircle(const Offset(12, 12), 8.5, fill);
        canvas.drawCircle(const Offset(12, 12), 8.5, stroke);
        canvas.drawCircle(const Offset(9.2, 10), 1.1, detailFill);
        canvas.drawCircle(const Offset(14.8, 10), 1.1, detailFill);
        final smile = Path()
          ..moveTo(8.6, 14.2)
          ..quadraticBezierTo(12, 17.2, 15.4, 14.2);
        canvas.drawPath(smile, detailStroke);
        break;

      case KeenChatGlyph.image:
        final frame = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 4.5, 17, 15), const Radius.circular(3.5));
        canvas.drawRRect(frame, fill);
        canvas.drawRRect(frame, stroke);
        canvas.drawCircle(const Offset(8.5, 9), 1.4, detailFill);
        final mountain = Path()
          ..moveTo(4.2, 17.8)
          ..lineTo(9.8, 12.2)
          ..lineTo(13.4, 15.4)
          ..lineTo(16.2, 12.8)
          ..lineTo(19.8, 17.2);
        canvas.drawPath(mountain, detailStroke);
        break;

      case KeenChatGlyph.camera:
        final body = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 7, 17, 12.5), const Radius.circular(3.2));
        canvas.drawRRect(body, fill);
        canvas.drawRRect(body, stroke);
        final top = Path()
          ..moveTo(8.2, 7)
          ..lineTo(9.8, 4.5)
          ..lineTo(14.2, 4.5)
          ..lineTo(15.8, 7);
        canvas.drawPath(top, stroke);
        canvas.drawCircle(const Offset(12, 13.2), 3.1, detailStroke);
        break;

      case KeenChatGlyph.file:
        final doc = Path()
          ..moveTo(6, 3.8)
          ..lineTo(14.5, 3.8)
          ..lineTo(18.5, 7.8)
          ..lineTo(18.5, 20.2)
          ..lineTo(6, 20.2)
          ..close();
        canvas.drawPath(doc, fill);
        canvas.drawPath(doc, stroke);
        final fold = Path()
          ..moveTo(14.5, 3.8)
          ..lineTo(14.5, 7.8)
          ..lineTo(18.5, 7.8);
        canvas.drawPath(fold, detailStroke);
        canvas.drawLine(
            const Offset(9, 12), const Offset(15.2, 12), detailStroke);
        canvas.drawLine(
            const Offset(9, 15.5), const Offset(13.5, 15.5), detailStroke);
        break;

      case KeenChatGlyph.voice:
        final capsule = RRect.fromRectAndRadius(
            const Rect.fromLTWH(9, 3.5, 6, 10.5), const Radius.circular(3));
        canvas.drawRRect(capsule, fill);
        canvas.drawRRect(capsule, stroke);
        final arc = Path()
          ..moveTo(6.2, 11.5)
          ..arcToPoint(const Offset(17.8, 11.5),
              radius: const Radius.circular(5.8), clockwise: false);
        canvas.drawPath(arc, stroke);
        canvas.drawLine(const Offset(12, 17.3), const Offset(12, 20.5), stroke);
        canvas.drawLine(const Offset(8.5, 20.5), const Offset(15.5, 20.5), stroke);
        break;

      case KeenChatGlyph.keyboard:
        final kb = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 6, 18, 12), const Radius.circular(3));
        canvas.drawRRect(kb, fill);
        canvas.drawRRect(kb, stroke);
        for (final x in const [7.0, 10.3, 13.7, 17.0]) {
          canvas.drawCircle(Offset(x, 10), 0.95, detailFill);
        }
        canvas.drawLine(
            const Offset(7.5, 14.2), const Offset(16.5, 14.2), detailStroke);
        break;

      case KeenChatGlyph.canned:
        final bolt = Path()
          ..moveTo(13.2, 3.2)
          ..lineTo(6, 13)
          ..lineTo(11.6, 13)
          ..lineTo(10.6, 20.8)
          ..lineTo(18, 10.8)
          ..lineTo(12.4, 10.8)
          ..close();
        canvas.drawPath(bolt, fill);
        canvas.drawPath(bolt, stroke);
        break;

      case KeenChatGlyph.aiSparkle:
        final star = Path()
          ..moveTo(12, 3.5)
          ..quadraticBezierTo(12.8, 11.2, 20.5, 12)
          ..quadraticBezierTo(12.8, 12.8, 12, 20.5)
          ..quadraticBezierTo(11.2, 12.8, 3.5, 12)
          ..quadraticBezierTo(11.2, 11.2, 12, 3.5)
          ..close();
        canvas.drawPath(star, fill);
        canvas.drawPath(star, stroke);
        canvas.drawCircle(const Offset(18.2, 5.8), 1.1, solidFill);
        break;

      case KeenChatGlyph.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6.2, fill);
        canvas.drawCircle(const Offset(10.5, 10.5), 6.2, stroke);
        canvas.drawLine(const Offset(15.2, 15.2), const Offset(20, 20), stroke);
        break;

      case KeenChatGlyph.searchOff:
        canvas.drawCircle(const Offset(10.5, 10.5), 6.2, fill);
        canvas.drawCircle(const Offset(10.5, 10.5), 6.2, stroke);
        canvas.drawLine(const Offset(15.2, 15.2), const Offset(20, 20), stroke);
        canvas.drawLine(const Offset(4.5, 4.5), const Offset(19.5, 19.5), stroke);
        break;

      case KeenChatGlyph.profile:
        final card = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 4.5, 17, 15), const Radius.circular(3.2));
        canvas.drawRRect(card, fill);
        canvas.drawRRect(card, stroke);
        canvas.drawCircle(const Offset(9.2, 10), 2.1, detailStroke);
        final bodyArc = Path()
          ..moveTo(6.2, 15.8)
          ..quadraticBezierTo(9.2, 13.4, 12.2, 15.8);
        canvas.drawPath(bodyArc, detailStroke);
        canvas.drawLine(
            const Offset(14.5, 10), const Offset(17.8, 10), detailStroke);
        canvas.drawLine(
            const Offset(14.5, 13.5), const Offset(17.8, 13.5), detailStroke);
        break;

      case KeenChatGlyph.transfer:
        final top = Path()
          ..moveTo(4.5, 8.5)
          ..lineTo(19.5, 8.5)
          ..lineTo(15.8, 5);
        final bot = Path()
          ..moveTo(19.5, 15.5)
          ..lineTo(4.5, 15.5)
          ..lineTo(8.2, 19);
        canvas.drawPath(top, stroke);
        canvas.drawPath(bot, stroke);
        break;

      case KeenChatGlyph.resolve:
        canvas.drawCircle(const Offset(12, 12), 8.5, fill);
        canvas.drawCircle(const Offset(12, 12), 8.5, stroke);
        final tick = Path()
          ..moveTo(8.2, 12.2)
          ..lineTo(10.9, 14.9)
          ..lineTo(16.2, 9.4);
        canvas.drawPath(tick, detailStroke);
        break;

      case KeenChatGlyph.quote:
        final arrow = Path()
          ..moveTo(9, 7)
          ..lineTo(4.5, 11.5)
          ..lineTo(9, 16);
        canvas.drawPath(arrow, stroke);
        final tail = Path()
          ..moveTo(4.5, 11.5)
          ..lineTo(14.5, 11.5)
          ..quadraticBezierTo(19.5, 11.5, 19.5, 16.5)
          ..lineTo(19.5, 18.5);
        canvas.drawPath(tail, stroke);
        break;

      case KeenChatGlyph.react:
        canvas.drawCircle(const Offset(11.5, 12.5), 7.5, fill);
        canvas.drawCircle(const Offset(11.5, 12.5), 7.5, stroke);
        canvas.drawCircle(const Offset(9, 10.8), 0.95, detailFill);
        canvas.drawCircle(const Offset(14, 10.8), 0.95, detailFill);
        final arc = Path()
          ..moveTo(8.8, 14.3)
          ..quadraticBezierTo(11.5, 16.6, 14.2, 14.3);
        canvas.drawPath(arc, detailStroke);
        canvas.drawLine(const Offset(18, 4), const Offset(18, 8.2), stroke);
        canvas.drawLine(const Offset(15.9, 6.1), const Offset(20.1, 6.1), stroke);
        break;

      case KeenChatGlyph.pin:
        final head = Path()
          ..moveTo(14.5, 4.2)
          ..lineTo(19.8, 9.5)
          ..lineTo(16.5, 12.2)
          ..lineTo(15.2, 16.5)
          ..lineTo(7.5, 8.8)
          ..lineTo(11.8, 7.5)
          ..close();
        canvas.drawPath(head, fill);
        canvas.drawPath(head, stroke);
        canvas.drawLine(const Offset(11.2, 12.8), const Offset(5, 19), stroke);
        break;

      case KeenChatGlyph.forward:
        final fwd = Path()
          ..moveTo(14.5, 6.5)
          ..lineTo(20, 11.5)
          ..lineTo(14.5, 16.5);
        canvas.drawPath(fwd, stroke);
        final arc = Path()
          ..moveTo(20, 11.5)
          ..lineTo(10.5, 11.5)
          ..quadraticBezierTo(4.5, 11.5, 4.5, 17.5);
        canvas.drawPath(arc, stroke);
        break;

      case KeenChatGlyph.edit:
        final pen = Path()
          ..moveTo(15.5, 4.5)
          ..lineTo(19.5, 8.5)
          ..lineTo(9.2, 18.8)
          ..lineTo(4.8, 19.2)
          ..lineTo(5.2, 14.8)
          ..close();
        canvas.drawPath(pen, fill);
        canvas.drawPath(pen, stroke);
        canvas.drawLine(const Offset(13.5, 19.5), const Offset(19.5, 19.5), stroke);
        break;

      case KeenChatGlyph.recall:
        final bin = RRect.fromRectAndCorners(
          const Rect.fromLTWH(6.2, 7.8, 11.6, 12.2),
          bottomLeft: const Radius.circular(2.5),
          bottomRight: const Radius.circular(2.5),
        );
        canvas.drawRRect(bin, fill);
        canvas.drawRRect(bin, stroke);
        canvas.drawLine(const Offset(4.5, 7.8), const Offset(19.5, 7.8), stroke);
        canvas.drawLine(const Offset(9.2, 4.8), const Offset(14.8, 4.8), stroke);
        canvas.drawLine(
            const Offset(10.2, 11.5), const Offset(10.2, 16.5), detailStroke);
        canvas.drawLine(
            const Offset(13.8, 11.5), const Offset(13.8, 16.5), detailStroke);
        break;

      case KeenChatGlyph.menuTune:
        canvas.drawLine(const Offset(4, 6.5), const Offset(20, 6.5), stroke);
        canvas.drawLine(const Offset(4, 12), const Offset(20, 12), stroke);
        canvas.drawLine(const Offset(4, 17.5), const Offset(20, 17.5), stroke);
        canvas.drawCircle(const Offset(8.5, 6.5), 2, fill);
        canvas.drawCircle(const Offset(8.5, 6.5), 2, stroke);
        canvas.drawCircle(const Offset(15.5, 12), 2, fill);
        canvas.drawCircle(const Offset(15.5, 12), 2, stroke);
        canvas.drawCircle(const Offset(10, 17.5), 2, fill);
        canvas.drawCircle(const Offset(10, 17.5), 2, stroke);
        break;

      case KeenChatGlyph.mobileApp:
        final phone = RRect.fromRectAndRadius(
            const Rect.fromLTWH(6.5, 3, 11, 18), const Radius.circular(2.8));
        canvas.drawRRect(phone, fill);
        canvas.drawRRect(phone, stroke);
        canvas.drawLine(
            const Offset(10.2, 6), const Offset(13.8, 6), detailStroke);
        canvas.drawCircle(const Offset(12, 18), 1.05, detailFill);
        break;

      case KeenChatGlyph.crownPro:
        final crown = Path()
          ..moveTo(3.8, 17.5)
          ..lineTo(5.2, 7.5)
          ..lineTo(9.4, 11.5)
          ..lineTo(12, 5.5)
          ..lineTo(14.6, 11.5)
          ..lineTo(18.8, 7.5)
          ..lineTo(20.2, 17.5)
          ..close();
        canvas.drawPath(crown, fill);
        canvas.drawPath(crown, stroke);
        canvas.drawLine(const Offset(5, 19.5), const Offset(19, 19.5), stroke);
        break;

      case KeenChatGlyph.bellInbox:
        final bell = Path()
          ..moveTo(6.5, 15.5)
          ..lineTo(6.5, 10.5)
          ..arcToPoint(const Offset(17.5, 10.5),
              radius: const Radius.circular(5.5))
          ..lineTo(17.5, 15.5)
          ..lineTo(19.5, 17.5)
          ..lineTo(4.5, 17.5)
          ..close();
        canvas.drawPath(bell, fill);
        canvas.drawPath(bell, stroke);
        canvas.drawLine(const Offset(12, 3.5), const Offset(12, 5), stroke);
        final clapper = Path()
          ..moveTo(10, 17.8)
          ..arcToPoint(const Offset(14, 17.8),
              radius: const Radius.circular(2.1), clockwise: false);
        canvas.drawPath(clapper, stroke);
        break;

      case KeenChatGlyph.soundOn:
        final spk = Path()
          ..moveTo(3.8, 9.5)
          ..lineTo(7.8, 9.5)
          ..lineTo(13, 5.2)
          ..lineTo(13, 18.8)
          ..lineTo(7.8, 14.5)
          ..lineTo(3.8, 14.5)
          ..close();
        canvas.drawPath(spk, fill);
        canvas.drawPath(spk, stroke);
        final w1 = Path()
          ..addArc(const Rect.fromLTWH(13.2, 8.6, 4.4, 6.8), -math.pi * 0.36,
              math.pi * 0.72);
        final w2 = Path()
          ..addArc(const Rect.fromLTWH(14.5, 6.0, 6.4, 12.0), -math.pi * 0.36,
              math.pi * 0.72);
        canvas.drawPath(w1, stroke);
        canvas.drawPath(w2, stroke);
        break;

      case KeenChatGlyph.soundMuted:
        final spk = Path()
          ..moveTo(3.8, 9.5)
          ..lineTo(7.8, 9.5)
          ..lineTo(13, 5.2)
          ..lineTo(13, 18.8)
          ..lineTo(7.8, 14.5)
          ..lineTo(3.8, 14.5)
          ..close();
        canvas.drawPath(spk, fill);
        canvas.drawPath(spk, stroke);
        canvas.drawLine(const Offset(16, 9.2), const Offset(20.2, 14.8), stroke);
        canvas.drawLine(const Offset(20.2, 9.2), const Offset(16, 14.8), stroke);
        break;
    }

    if (isSolidTray) {
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KeenChatVectorPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.duotoneOpacity != duotoneOpacity;
}

/// 彩色微立体圆角图标徽章。
///
/// 采用自研双色调矢量图标配合商业 SaaS 柔底/渐变激活态容器，
/// 用于侧边栏导航项、工作台 KPI 图标、页面标题栏与移动端工具抽屉。
class KeenChatColorBadge extends StatelessWidget {
  /// 创建一个彩色微立体图标徽章。
  ///
  /// 优先绘制 [glyph]；未显式传入时自动依据 [icon] 映射，无匹配时回退系统图标。
  /// [filled] 为 true 时展示高饱和微立体渐变底配纯白图标（不叠加外圈彩色弥散阴影，保持界面干净利落）；
  /// 为 false 时展示清透柔底配主色图标。[elevated] 保留入参以兼容既有调用方。
  const KeenChatColorBadge({
    super.key,
    required this.icon,
    required this.palette,
    this.glyph,
    this.size = 32,
    this.iconSize,
    this.radius,
    this.elevated = false,
    this.filled = true,
  });

  final IconData icon;
  final KeenChatIconPalette palette;
  final KeenChatGlyph? glyph;
  final double size;
  final double? iconSize;
  final double? radius;
  final bool elevated;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius ?? (size * 0.30).clamp(8.0, 14.0);
    final effectiveIconSize = iconSize ?? (size * 0.54).clamp(15.0, 24.0);
    final resolvedGlyph = glyph ?? KeenChatIconPalettes.glyphForIconData(icon);
    final fg = filled ? palette.iconColor : palette.foregroundOnSoft;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: filled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [palette.gradientStart, palette.gradientEnd],
              )
            : null,
        color: filled ? null : palette.resolvedSoftBg,
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(
          color: filled
              ? palette.borderColor.withAlpha(140)
              : palette.gradientEnd.withAlpha(36),
          width: 0.9,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (filled)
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
          if (resolvedGlyph != null)
            KeenChatVectorIcon(
              glyph: resolvedGlyph,
              color: fg,
              size: effectiveIconSize,
              strokeWidth: size >= 36 ? 1.95 : 1.75,
              duotoneOpacity: filled ? 0.88 : 0.16,
            )
          else
            Icon(
              icon,
              size: effectiveIconSize,
              color: fg,
            ),
        ],
      ),
    );
  }
}

/// 轻量化彩色柔底图标按钮。
///
/// 适用于输入栏工具按钮、悬浮消息操作胶囊与右侧卡片操作区，
/// 默认保持干净精致的浅色微描边底座，激活或悬停时呈现主色高亮。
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
    this.glyph,
    this.size = 30,
    this.iconSize = 16,
    this.active = false,
  });

  final IconData icon;
  final KeenChatIconPalette palette;
  final String tooltip;
  final VoidCallback? onPressed;
  final KeenChatGlyph? glyph;
  final double size;
  final double iconSize;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = active
        ? Colors.white
        : (enabled
            ? palette.foregroundOnSoft
            : palette.foregroundOnSoft.withAlpha(105));
    final resolvedGlyph = glyph ?? KeenChatIconPalettes.glyphForIconData(icon);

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
            child: Center(
              child: resolvedGlyph != null
                  ? KeenChatVectorIcon(
                      glyph: resolvedGlyph,
                      color: fg,
                      size: iconSize,
                      strokeWidth: 1.75,
                      duotoneOpacity: active ? 0.24 : 0.16,
                    )
                  : Icon(icon, size: iconSize, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// KeenChat 3D 彩色磨砂玻璃高频功能图标枚举。
///
/// 对应 `assets/icons/` 下的透明圆角方章资源，用于顶栏与会话工作区高频操作按钮。
enum KeenChat3dAsset {
  /// 消息通知铃铛。
  bellNotify('assets/icons/bell_notify.png', KeenChatGlyph.bellInbox,
      KeenChatIconPalettes.knowledge),

  /// 声音提醒扬声器。
  soundAlert('assets/icons/sound_alert.png', KeenChatGlyph.soundOn,
      KeenChatIconPalettes.overview),

  /// 客户资料名片。
  visitorProfile('assets/icons/visitor_profile.png', KeenChatGlyph.profile,
      KeenChatIconPalettes.overview),

  /// 会话搜索放大镜。
  searchGlass('assets/icons/search_glass.png', KeenChatGlyph.search,
      KeenChatIconPalettes.inbox),

  /// 更多操作菜单。
  moreActions('assets/icons/more_actions.png', KeenChatGlyph.more,
      KeenChatIconPalettes.ai),

  /// AI 智能助手星芒。
  aiSparkle('assets/icons/ai_sparkle.png', KeenChatGlyph.aiSparkle,
      KeenChatIconPalettes.ai);

  const KeenChat3dAsset(this.assetPath, this.fallbackGlyph, this.palette);

  final String assetPath;
  final KeenChatGlyph fallbackGlyph;
  final KeenChatIconPalette palette;
}

/// 3D 彩色磨砂玻璃圆角方章图标组件。
///
/// 采用深饱和彩色渐变托盘、顶部半透明玻璃高光与白色双色调矢量图形，
/// 与侧栏和页头图标保持完全一致的视觉规范，并在白底与浅紫底上维持高清晰度；
/// [active] 为 true 时叠加主色微光边框，方便识别选中或展开状态。
class KeenChat3dGlassIcon extends StatelessWidget {
  /// 构造一枚 3D 彩色磨砂玻璃圆角方章图标。
  ///
  /// [asset] 指定功能图标枚举，[size] 为渲染尺寸（默认 30px），
  /// [active] 控制激活态光晕描边，[opacity] 控制整体透明度。
  const KeenChat3dGlassIcon({
    super.key,
    required this.asset,
    this.size = 30,
    this.active = false,
    this.opacity = 1.0,
  });

  final KeenChat3dAsset asset;
  final double size;
  final bool active;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final radius = (size * 0.28).clamp(6.0, 12.0);
    return Opacity(
      opacity: opacity,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              asset.palette.gradientStart,
              asset.palette.gradientEnd,
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: active
                ? Colors.white.withAlpha(235)
                : asset.palette.borderColor.withAlpha(165),
            width: active ? 1.25 : 0.9,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular((radius - 0.5).clamp(5.0, 11.5)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: size * 0.48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withAlpha(96),
                        Colors.white.withAlpha(0),
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: KeenChatVectorIcon(
                  glyph: asset.fallbackGlyph,
                  color: Colors.white,
                  size: (size * 0.56).clamp(11.0, 22.0),
                  strokeWidth: size >= 28 ? 1.9 : 1.7,
                  duotoneOpacity: 0.26,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 高对比度 3D 水晶手机客户端下载圆角方章图标。
///
/// 采用深饱和靛蓝至晴空蓝渐变托盘配合半透明水晶机身与顶部玻璃高光，
/// 在白底与浅紫底上均保持清晰轮廓。
class KeenChat3dMobileDownloadBadge extends StatelessWidget {
  /// 创建一个 3D 水晶手机下载图标，[size] 默认为 22px。
  const KeenChat3dMobileDownloadBadge({
    super.key,
    this.size = 22,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = (size * 0.28).clamp(6.0, 11.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4F46E5), Color(0xFF0EA5E9)],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: const Color(0xFFBAE6FD).withAlpha(180),
          width: 0.9,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: size * 0.46,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(radius),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withAlpha(92),
                    Colors.white.withAlpha(0),
                  ],
                ),
              ),
            ),
          ),
          KeenChatVectorIcon(
            glyph: KeenChatGlyph.mobileApp,
            color: Colors.white,
            size: size * 0.62,
            strokeWidth: 1.9,
            duotoneOpacity: 0.34,
          ),
        ],
      ),
    );
  }
}
