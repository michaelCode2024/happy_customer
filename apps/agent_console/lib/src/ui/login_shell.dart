import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'package:tongyu_agent_console/src/ui/platform_support.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/website.dart';

enum LoginHeroKind { agent, platform }

/// KitSpry (https://kitspry.com/) Luminous Light 统一登录门面：
/// 清透淡紫白画布 (#FAF8FF) + 极光柔和径向光晕 + 磨砂玻璃顶栏 + 20px 纯白弥散阴影卡片。
///
/// [showGoogleSignInFooter] 控制是否在卡片底部追加「其他登录方式」与 Google 快捷图标；
/// 平台运营台已收口为纯 Google 登录时可传 false，避免与主按钮重复展示。
class LoginShell extends StatefulWidget {
  const LoginShell({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.badgeLabel,
    this.heroKind = LoginHeroKind.agent,
    this.onSurfaceSwitch,
    this.supportOrigin,
    this.showGoogleSignInFooter = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final String? badgeLabel;
  final LoginHeroKind heroKind;
  final VoidCallback? onSurfaceSwitch;
  final String Function()? supportOrigin;

  /// 是否在卡片底部展示第三方登录入口区块。
  final bool showGoogleSignInFooter;

  @override
  State<LoginShell> createState() => _LoginShellState();
}

class _LoginShellState extends State<LoginShell> {
  static const Color _canvasBg = Color(0xFFFAF8FF);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      BrowserChrome.setTop(_canvasBg);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (BrowserChrome.top.value == _canvasBg) {
        BrowserChrome.setTop(null);
      }
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final platform = widget.heroKind == LoginHeroKind.platform;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: BrowserChrome.overlayFor(_canvasBg),
      child: Scaffold(
        backgroundColor: _canvasBg,
        body: Stack(
          children: [
            // KitSpry Luminous Mesh Background Glows
            Positioned(
              top: -120,
              left: -80,
              child: IgnorePointer(
                child: Container(
                  width: 480,
                  height: 480,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0x28635BFF), Color(0x00635BFF)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: -100,
              right: -90,
              child: IgnorePointer(
                child: Container(
                  width: 440,
                  height: 440,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0x2600D4FF), Color(0x0000D4FF)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -140,
              right: 80,
              child: IgnorePointer(
                child: Container(
                  width: 460,
                  height: 460,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0x1E7928CA), Color(0x007928CA)],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: const [LanguageSwitchButton()],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 640;
                        return SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 24 : 16,
                            vertical: wide ? 12 : 10,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: 432,
                                minHeight: (constraints.maxHeight - (wide ? 24 : 20))
                                    .clamp(0.0, double.infinity),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _KitSpryLoginCard(
                                    theme: theme,
                                    platform: platform,
                                    title: widget.title,
                                    subtitle: widget.subtitle,
                                    onSurfaceSwitch: widget.onSurfaceSwitch,
                                    supportOrigin: widget.supportOrigin,
                                    showGoogleSignInFooter:
                                        widget.showGoogleSignInFooter,
                                    child: widget.child,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '© 2026 KitSpry Cloud · KeenChat AI 客服',
                                    style: TextStyle(
                                      fontFamily: 'SportsChinese',
                                      fontSize: 11.5,
                                      color: const Color(0xFF64748B).withOpacity(0.85),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 居中极简 Luminous 登录卡片，顶部展示 3D 磨砂品牌标识与角色标签。

class _KitSpryLoginCard extends StatelessWidget {
  const _KitSpryLoginCard({
    required this.theme,
    required this.platform,
    required this.title,
    required this.subtitle,
    required this.onSurfaceSwitch,
    required this.child,
    this.supportOrigin,
    this.showGoogleSignInFooter = true,
  });

  final ThemeData theme;
  final bool platform;
  final String title;
  final String subtitle;
  final VoidCallback? onSurfaceSwitch;
  final Widget child;
  final String Function()? supportOrigin;
  final bool showGoogleSignInFooter;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.95),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E7FF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14131B2E),
            blurRadius: 48,
            offset: Offset(0, 20),
          ),
          BoxShadow(
            color: Color(0x0D635BFF),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const TongYuLogoMark(size: 36),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F3FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  platform
                      ? AppLocale.tr('管理验证', 'Console')
                      : AppLocale.tr('坐席工作台', 'Agent Workspace'),
                  style: const TextStyle(
                    fontFamily: 'SportsChinese',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF5347EE),
                  ),
                ),
              ),
              const Spacer(),
              if (platform && onSurfaceSwitch != null)
                TextButton(
                  onPressed: onSurfaceSwitch,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF55607A),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    AppLocale.tr('切换坐席登录', 'Agent Sign In'),
                    style: const TextStyle(
                      fontFamily: 'SportsChinese',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'SportsChinese',
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: Color(0xFF131B2E),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              fontFamily: 'SportsChinese',
              fontSize: 13,
              height: 1.5,
              color: Color(0xFF55607A),
            ),
          ),
          const SizedBox(height: 22),
          Theme(
            data: theme.copyWith(
              inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                filled: true,
                fillColor: const Color(0xFFFAF8FF),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E7FF)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E7FF)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: Color(0xFF635BFF), width: 1.6),
                ),
              ),
            ),
            child: AutofillGroup(child: child),
          ),
          if (canOpenWebsite && showGoogleSignInFooter) ...[
            if (!platform) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                      child: Divider(color: Color(0xFFE2E7FF), height: 1)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      AppLocale.tr('其他登录方式', 'Other sign-in methods'),
                      style: const TextStyle(
                        fontFamily: 'SportsChinese',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF8492A6),
                      ),
                    ),
                  ),
                  const Expanded(
                      child: Divider(color: Color(0xFFE2E7FF), height: 1)),
                ],
              ),
              const SizedBox(height: 14),
            ] else
              const SizedBox(height: 20),
            Center(
              child: Tooltip(
                message: 'Google',
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(
                    side: BorderSide(color: Color(0xFFE2E7FF)),
                  ),
                  elevation: 2,
                  shadowColor: const Color(0x1F131B2E),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => openGoogleSso(platform ? 'platform' : 'agent'),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(child: GoogleLogoMark(size: 20)),
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () => _showLoginHelp(
                  context,
                  platform,
                  supportOrigin?.call(),
                ),
                icon: const Icon(Icons.help_outline_rounded, size: 15),
                label: Text(
                  AppLocale.tr('登录遇到问题？', 'Need help?'),
                  style: const TextStyle(
                    fontFamily: 'SportsChinese',
                    fontSize: 12,
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF64748B),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              if (canOpenWebsite && canReturnToWebsite)
                TextButton.icon(
                  onPressed: openDownloads,
                  icon: const Icon(Icons.install_mobile_rounded, size: 15),
                  label: Text(
                    AppLocale.tr('客户端 / PWA', 'Apps / PWA'),
                    style: const TextStyle(
                      fontFamily: 'SportsChinese',
                      fontSize: 12,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF64748B),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

void _showLoginHelp(BuildContext context, bool platform, String? origin) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(AppLocale.tr('登录说明', 'Sign-In Help')),
      content: Text(
        platform
            ? AppLocale.tr(
                '请使用已授权账号登录控制台。',
                'Sign in with an authorized account.',
              )
            : AppLocale.tr(
                '支持使用已绑定的 Google 账号一键登录，或输入企业管理员分配的企业标识、账号与密码登录。',
                'Sign in with your linked Google account in one click, or enter your workspace slug, username, and password.',
              ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(dialogContext);
            openPlatformSupport(
              context,
              origin: origin,
              subject: 'KeenChat 登录咨询',
            );
          },
          child: Text(AppLocale.tr('联系在线支持', 'Contact Support')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(AppLocale.tr('知道了', 'Got it')),
        ),
      ],
    ),
  );
}

/// 服务器地址收进可折叠区，主表单只保留业务账号字段。
class LoginAdvancedServerField extends StatelessWidget {
  const LoginAdvancedServerField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.expanded,
    required this.onExpansionChanged,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool expanded;
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          key: ValueKey<bool>(expanded),
          initiallyExpanded: expanded,
          maintainState: true,
          enabled: enabled,
          onExpansionChanged: onExpansionChanged,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 4, top: 4),
          title: Text(
            AppLocale.tr('高级连接设置', 'Server Connection'),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
          subtitle: Text(
            AppLocale.tr('默认自动连接当前云端实例', 'Uses current cloud origin by default'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.outline,
                ),
          ),
          children: [
            TextFormField(
              controller: controller,
              enabled: enabled,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: AppLocale.tr('服务器地址', 'Server URL'),
                hintText: 'https://chat.kitspry.com',
                prefixIcon: const Icon(Icons.dns_outlined),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? AppLocale.tr('请填写服务器地址', 'Please enter server URL')
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class LoginFieldSection extends StatelessWidget {
  const LoginFieldSection({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return child;
  }
}

TextStyle _loginButtonText(bool narrow) => TextStyle(
      fontFamily: 'SportsChinese',
      fontFamilyFallback: const <String>['ChatEmoji'],
      color: Colors.white,
      fontSize: narrow ? 15 : 14.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
    );

/// 账号密码主提交按钮：采用 KitSpry Luminous 紫靛渐变 (`#635BFF` -> `#7928CA`)。
class LoginSubmitButton extends StatelessWidget {
  const LoginSubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 560;
    const radius = 12.0;
    final disabled = busy || onPressed == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: disabled
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
              ),
        color: disabled ? const Color(0xFF94A3B8) : null,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: disabled
            ? null
            : const [
                BoxShadow(
                  color: Color(0x3D635BFF),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: disabled ? null : onPressed,
          child: SizedBox(
            height: narrow ? 47 : 45,
            child: Center(
              child: busy
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.1,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          AppLocale.tr('正在验证…', 'Signing in…'),
                          style: _loginButtonText(narrow),
                        ),
                      ],
                    )
                  : Text(label, style: _loginButtonText(narrow)),
            ),
          ),
        ),
      ),
    );
  }
}
