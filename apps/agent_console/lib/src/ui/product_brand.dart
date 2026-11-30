import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 产品对外品牌：统一为 KitSpry 旗下「KeenChat AI 客服 / KeenChat」。
class ProductBrand {
  const ProductBrand._();

  static const String nameZh = 'KeenChat AI 客服';
  static const String nameEn = 'KeenChat';
  static const String tagline = '智能在线接待 · Telegram 双向联动 · 团队实时协作';
  static const String consoleTitle = 'KeenChat 客服工作台';
  static const String platformTitle = 'KeenChat 平台超管台';
  static const String subtitle = 'AI 智能接待 · 团队协作 · 全渠道接入';
  static const String platformSubtitle = '多租户治理与算力配额管理';

  static String get displayName => AppLocale.tr(nameZh, nameEn);
  static String get displayConsoleTitle =>
      AppLocale.tr(consoleTitle, 'KeenChat Console');
  static String get displayPlatformTitle =>
      AppLocale.tr(platformTitle, 'KeenChat Admin');
  static String get displaySubtitle =>
      AppLocale.tr(subtitle, 'Live Chat · AI Reception · Telegram');
  static String get displayPlatformSubtitle =>
      AppLocale.tr(platformSubtitle, 'Platform Operations & Quotas');
}
