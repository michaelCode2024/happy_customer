import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide bilingual controller (`zh` = 通语中文, `en` = KeenChat English).
/// Kept lightweight with a ValueNotifier so any page or widget can listen or
/// call `tr('中文', 'English')` without breaking existing widget tests.
class AppLocale {
  AppLocale._();

  static const String _prefKey = 'tongyu.ui_lang';
  static final ValueNotifier<String> current = ValueNotifier<String>('zh');

  static bool get isEn => current.value == 'en';

  static Locale get flutterLocale =>
      isEn ? const Locale('en', 'US') : const Locale('zh', 'CN');

  static String tr(String zh, String en) => isEn ? en : zh;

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
      // Ignore in headless widget tests without SharedPreferences mock.
    }
  }

  static Future<void> setLang(String lang) async {
    final normalized = lang == 'en' ? 'en' : 'zh';
    if (current.value == normalized) return;
    current.value = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  static Future<void> toggle() => setLang(isEn ? 'zh' : 'en');
}

/// 统一地球浮层语言切换组件（Globe Popover Menu），用于登录顶栏、工作台与设置页。
class LanguageSwitchButton extends StatelessWidget {
  const LanguageSwitchButton({super.key, this.lightOnDark = false, this.compact = false});

  final bool lightOnDark;
  final bool compact;

  static const _items = <({String code, String label, String tag})>[
    (code: 'zh', label: '简体中文', tag: 'ZH'),
    (code: 'en', label: 'English', tag: 'EN'),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, lang, _) {
        final isEn = lang == 'en';
        final fg = lightOnDark ? Colors.white : const Color(0xFF131B2E);
        final globeColor = lightOnDark ? Colors.white : const Color(0xFF2563EB);
        final chevColor = lightOnDark
            ? Colors.white.withOpacity(0.85)
            : const Color(0xFF64748B);
        final border = lightOnDark
            ? Colors.white.withOpacity(0.30)
            : const Color(0xFFE2E7FF);
        final bg = lightOnDark
            ? Colors.white.withOpacity(0.16)
            : Colors.white;
        final labelText = compact
            ? (isEn ? 'EN' : '中文')
            : (isEn ? 'English' : '中文 (简体)');

        return PopupMenuButton<String>(
          tooltip: isEn ? 'Switch language' : '切换界面语言',
          initialValue: isEn ? 'en' : 'zh',
          offset: const Offset(0, 40),
          elevation: 10,
          shadowColor: const Color(0x26131B2E),
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFE2E7FF)),
          ),
          padding: const EdgeInsets.all(6),
          onSelected: AppLocale.setLang,
          itemBuilder: (context) => _items.map((item) {
            final selected = item.code == (isEn ? 'en' : 'zh');
            return PopupMenuItem<String>(
              value: item.code,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFFEEF2FF) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? const Color(0xFF1D4ED8)
                                : const Color(0xFF131B2E),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          item.tag,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                            color: selected
                                ? const Color(0xFF3B82F6)
                                : const Color(0xFF94A3B8),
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
            );
          }).toList(growable: false),
          child: Container(
            height: compact ? 30 : 34,
            padding: EdgeInsets.only(
              left: compact ? 9 : 10,
              right: compact ? 8 : 10,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: border),
              boxShadow: lightOnDark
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
                Icon(
                  Icons.language_rounded,
                  size: compact ? 14 : 16,
                  color: globeColor,
                ),
                SizedBox(width: compact ? 5 : 6),
                Text(
                  labelText,
                  style: TextStyle(
                    fontSize: compact ? 12 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: compact ? 15 : 16,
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
