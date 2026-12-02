import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 全局中英双语控制器（`zh` = 简体中文，`en` = English）。
///
/// 通过轻量级 [ValueNotifier] 广播语言变化，供工作台、手机端与设置页实时响应。
class AppLocale {
  AppLocale._();

  static const String _prefKey = 'tongyu.ui_lang';
  static final ValueNotifier<String> current = ValueNotifier<String>('zh');

  /// 当前界面是否为英文模式。
  static bool get isEn => current.value == 'en';

  /// 返回当前语言对应的 Flutter [Locale]。
  static Locale get flutterLocale =>
      isEn ? const Locale('en', 'US') : const Locale('zh', 'CN');

  /// 按当前界面语言返回对应文本。
  static String tr(String zh, String en) => isEn ? en : zh;

  /// 从 URL 参数或本地存储恢复上次选择的界面语言。
  static Future<void> restore() async {
    if (kIsWeb) {
      final q = Uri.base.queryParameters['lang']?.trim().toLowerCase();
      if (q == 'en' || q == 'zh') {
        current.value = q!;
        return;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'en' || saved == 'zh') {
        current.value = saved!;
      }
    } catch (_) {
      // 无 SharedPreferences 模拟环境的无头测试保持默认语言。
    }
  }

  /// 切换并持久化当前界面语言（`zh` 或 `en`）。
  static Future<void> setLang(String lang) async {
    final normalized = lang == 'en' ? 'en' : 'zh';
    if (current.value == normalized) return;
    current.value = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  /// 在中英文之间快速切换。
  static Future<void> toggle() => setLang(isEn ? 'zh' : 'en');
}

/// 彩色圆形国旗/国徽矢量徽章组件。
///
/// 基于 [CustomPaint] 纯矢量绘制高饱和度五星红旗与美国星条旗圆章，
/// 不依赖系统 Emoji 字体，在 Windows、Web CanvasKit、iOS 与 Android 均能清晰呈现彩色旗帜。
class LanguageFlagBadge extends StatelessWidget {
  /// 创建一个彩色国旗圆章。
  ///
  /// [code] 支持 `'zh'`（中国五星红旗）与 `'en'`（美国星条旗），[size] 默认 20px。
  const LanguageFlagBadge({
    super.key,
    required this.code,
    this.size = 20,
  });

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withAlpha(24), width: 0.7),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18131B2E),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        size: Size.square(size),
        painter: _LanguageFlagPainter(code == 'en' ? 'en' : 'zh'),
      ),
    );
  }
}

class _LanguageFlagPainter extends CustomPainter {
  const _LanguageFlagPainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.scale(size.width / 24.0, size.height / 24.0);

    if (code == 'zh') {
      // 中国五星红旗：正红底色 + 金黄大星与环拱四小星。
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 24, 24),
        Paint()..color = const Color(0xFFDE2910),
      );
      final gold = Paint()..color = const Color(0xFFFFDE00);
      _drawStar(canvas, const Offset(7.2, 8.2), 3.4, gold, rotation: -math.pi / 2);
      _drawStar(canvas, const Offset(12.8, 4.6), 1.15, gold, rotation: -0.35);
      _drawStar(canvas, const Offset(14.8, 7.2), 1.15, gold, rotation: 0.15);
      _drawStar(canvas, const Offset(14.4, 10.6), 1.15, gold, rotation: 0.55);
      _drawStar(canvas, const Offset(12.2, 12.8), 1.15, gold, rotation: -0.15);
    } else {
      // 英语区星条旗：红白七条纹 + 左上深蓝星区 + 白星点阵。
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 24, 24),
        Paint()..color = Colors.white,
      );
      final red = Paint()..color = const Color(0xFFB22234);
      const stripeH = 24.0 / 7.0;
      for (var i = 0; i < 7; i += 2) {
        canvas.drawRect(
          Rect.fromLTWH(0, i * stripeH, 24, stripeH),
          red,
        );
      }
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 12.6, stripeH * 4),
        Paint()..color = const Color(0xFF3C3B6E),
      );
      final white = Paint()..color = Colors.white;
      for (final row in [2.6, 5.8, 9.0]) {
        for (final col in [2.8, 6.3, 9.8]) {
          canvas.drawCircle(Offset(col, row), 0.78, white);
        }
      }
      for (final row in [4.2, 7.4]) {
        for (final col in [4.5, 8.0]) {
          canvas.drawCircle(Offset(col, row), 0.78, white);
        }
      }
    }

    canvas.restore();
  }

  void _drawStar(
    Canvas canvas,
    Offset center,
    double outerR,
    Paint paint, {
    double rotation = -math.pi / 2,
  }) {
    final innerR = outerR * 0.4;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = rotation + i * (math.pi / 5);
      final pt = Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LanguageFlagPainter oldDelegate) =>
      oldDelegate.code != code;
}

/// 统一彩色国旗语言切换弹出按钮，用于登录顶栏、桌面侧栏、手机端顶栏与导航页。
class LanguageSwitchButton extends StatelessWidget {
  /// 创建一个语言切换按钮。
  ///
  /// [lightOnDark] 为 true 时适配深色背景，[compact] 为 true 时使用紧凑宽度以适配侧栏与手机顶栏，
  /// [flat] 为 true 时移除独立胶囊描边与投影，用于桌面端顶栏工具区以减轻视觉堆叠感。
  const LanguageSwitchButton({
    super.key,
    this.lightOnDark = false,
    this.compact = false,
    this.flat = false,
  });

  final bool lightOnDark;
  final bool compact;
  final bool flat;

  static const _items = <({String code, String label, String tag})>[
    (code: 'zh', label: '简体中文', tag: 'CN'),
    (code: 'en', label: 'English', tag: 'US'),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, lang, _) {
        final isEn = lang == 'en';
        final currentCode = isEn ? 'en' : 'zh';
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        final fg = lightOnDark
            ? Colors.white
            : (dark
                ? theme.colorScheme.onSurface
                : const Color(0xFF334155));
        final chevColor = lightOnDark
            ? Colors.white.withOpacity(0.85)
            : const Color(0xFF64748B);
        final border = lightOnDark
            ? Colors.white.withOpacity(0.30)
            : (dark
                ? theme.colorScheme.outlineVariant
                : const Color(0xFFE2E7FF));
        final bg = flat
            ? Colors.transparent
            : (lightOnDark
                ? Colors.white.withOpacity(0.16)
                : (dark ? theme.colorScheme.surfaceContainerHigh : Colors.white));
        final labelText = compact
            ? (isEn ? 'EN' : '中文')
            : (isEn ? 'English' : '简体中文');

        return PopupMenuButton<String>(
          tooltip: isEn ? 'Switch language' : '切换界面语言',
          offset: const Offset(0, 40),
          elevation: 10,
          shadowColor: const Color(0x26131B2E),
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFE2E7FF)),
          ),
          menuPadding: const EdgeInsets.symmetric(vertical: 4),
          onSelected: AppLocale.setLang,
          itemBuilder: (context) => _items
              .map(
                (item) => _LanguageMenuEntry(
                  code: item.code,
                  label: item.label,
                  tag: item.tag,
                  selected: item.code == currentCode,
                ),
              )
              .toList(growable: false),
          child: Container(
            height: compact ? 30 : 34,
            padding: EdgeInsets.only(
              left: flat ? 6 : (compact ? 7 : 8),
              right: flat ? 4 : (compact ? 7 : 9),
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(flat ? 8 : 999),
              border: flat ? null : Border.all(color: border),
              boxShadow: (lightOnDark || flat)
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x0D131B2E),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LanguageFlagBadge(
                  code: currentCode,
                  size: flat ? 16 : (compact ? 17 : 19),
                ),
                SizedBox(width: compact ? 5 : 6),
                Text(
                  labelText,
                  style: TextStyle(
                    fontSize: flat ? 12 : (compact ? 11.5 : 12.5),
                    fontWeight: FontWeight.w600,
                    color: fg,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: compact ? 14 : 16,
                  color: chevColor,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 自定义圆角语言菜单项，替代原生 `PopupMenuItem` 以消除整行直角灰底高亮。
class _LanguageMenuEntry extends PopupMenuEntry<String> {
  /// 创建一条带国旗徽章、地区标签与圆角悬停态的语言选项。
  ///
  /// [code] 为语言代码（`zh` / `en`），[selected] 为 true 时展示浅蓝圆角选中态与右侧对勾。
  const _LanguageMenuEntry({
    required this.code,
    required this.label,
    required this.tag,
    required this.selected,
  });

  final String code;
  final String label;
  final String tag;
  final bool selected;

  @override
  double get height => 44;

  @override
  bool represents(String? value) => value == code;

  @override
  State<_LanguageMenuEntry> createState() => _LanguageMenuEntryState();
}

class _LanguageMenuEntryState extends State<_LanguageMenuEntry> {
  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Material(
        color: selected ? const Color(0xFFEEF2FF) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: selected ? Colors.transparent : const Color(0xFFF5F7FF),
          focusColor: const Color(0xFFF5F7FF),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () => Navigator.pop<String>(context, widget.code),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LanguageFlagBadge(code: widget.code, size: 20),
                    const SizedBox(width: 9),
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? const Color(0xFF1D4ED8)
                            : const Color(0xFF131B2E),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFDBEAFE)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        widget.tag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: selected
                              ? const Color(0xFF1D4ED8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                if (selected)
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Color(0xFF2563EB),
                  )
                else
                  const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 内嵌式分段语言选择器，带彩色国旗圆章，用于设置页与手机「更多」页直接切换。
class LanguageInlineSelector extends StatelessWidget {
  /// 创建一个带彩色国旗徽章的语言分段选择器。
  const LanguageInlineSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, lang, _) {
        final currentCode = lang == 'en' ? 'en' : 'zh';
        Widget chip(String code, String label) {
          final selected = currentCode == code;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              focusColor: Colors.transparent,
              hoverColor: Colors.transparent,
              onTap: () => AppLocale.setLang(code),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? (dark ? const Color(0xFF283148) : Colors.white)
                      : (dark
                          ? const Color(0x00283148)
                          : const Color(0x00FFFFFF)),
                  borderRadius: BorderRadius.circular(10),
                  border: selected
                      ? Border.all(color: scheme.primary.withAlpha(90))
                      : null,
                  boxShadow: selected && !dark
                      ? const [
                          BoxShadow(
                            color: Color(0x12131B2E),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    LanguageFlagBadge(code: code, size: 19),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: dark
                ? scheme.surfaceContainerHighest
                : const Color(0xFFF2F3FF),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: scheme.outlineVariant.withAlpha(120)),
          ),
          child: Row(
            children: [
              chip('zh', '简体中文'),
              const SizedBox(width: 4),
              chip('en', 'English'),
            ],
          ),
        );
      },
    );
  }
}
