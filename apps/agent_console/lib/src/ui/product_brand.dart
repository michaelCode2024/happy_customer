import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 产品对外品牌（支持中文「通语」与英文「KeenChat」动态切换，保留原有常量以兼容全部单测）。
class ProductBrand {
  const ProductBrand._();

  static const String nameZh = '通语';
  static const String nameEn = 'KeenChat';
  static const String tagline = '让每一次客户咨询，都有回应。';
  static const String consoleTitle = '通语工作台';
  static const String platformTitle = '通语运营后台';
  static const String subtitle = '在线客服 · 团队协作 · 业务接入';
  static const String platformSubtitle = '平台运营与企业管理';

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
