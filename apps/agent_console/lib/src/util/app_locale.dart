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

/// Compact pill button for toggling `中文 / EN` on login headers, sidebars, and settings.
class LanguageSwitchButton extends StatelessWidget {
  const LanguageSwitchButton({super.key, this.lightOnDark = false, this.compact = false});

  final bool lightOnDark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, lang, _) {
        final isEn = lang == 'en';
        final fg = lightOnDark
            ? Colors.white
            : Theme.of(context).colorScheme.onSurfaceVariant;
        final border = lightOnDark
            ? Colors.white.withOpacity(0.32)
            : Theme.of(context).colorScheme.outlineVariant;
        final bg = lightOnDark
            ? Colors.white.withOpacity(0.14)
            : Theme.of(context).colorScheme.surface;
        return Material(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: AppLocale.toggle,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 11,
                vertical: compact ? 4 : 5,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.language_rounded, size: compact ? 13 : 14, color: fg),
                  const SizedBox(width: 4),
                  Text(
                    isEn ? '中文' : 'EN',
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w700,
                      color: fg,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
