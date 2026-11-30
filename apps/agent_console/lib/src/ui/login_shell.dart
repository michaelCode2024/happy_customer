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
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final String? badgeLabel;
  final LoginHeroKind heroKind;
  final VoidCallback? onSurfaceSwitch;
  final String Function()? supportOrigin;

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
            Column(
              children: [
                _KitSpryTopHeader(platform: platform),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 960;
                      return SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? 40 : 18,
                          vertical: wide ? 40 : 22,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: wide ? 1040 : 440,
                              minHeight: (constraints.maxHeight - (wide ? 80 : 44))
                                  .clamp(0.0, double.infinity),
                            ),
                            child: wide
                                ? Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        flex: 11,
                                        child: Padding(
                                          padding: const EdgeInsets.only(right: 48),
                                          child: _KitSpryHeroShowcase(platform: platform),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 10,
                                        child: _KitSpryLoginCard(
                                          theme: theme,
                                          platform: platform,
                                          title: widget.title,
                                          subtitle: widget.subtitle,
                                          onSurfaceSwitch: widget.onSurfaceSwitch,
                                          supportOrigin: widget.supportOrigin,
                                          child: widget.child,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      _KitSpryLoginCard(
                                        theme: theme,
                                        platform: platform,
                                        title: widget.title,
                                        subtitle: widget.subtitle,
                                        onSurfaceSwitch: widget.onSurfaceSwitch,
                                        supportOrigin: widget.supportOrigin,
                                        child: widget.child,
                                      ),
                                      const SizedBox(height: 20),
                                      Text(
                                        '© 2026 KitSpry Cloud · KeenChat AI 客服',
                                        style: TextStyle(
                                          fontFamily: 'SportsChinese',
                                          fontSize: 12,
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
          ],
        ),
      ),
    );
  }
}

class _KitSpryTopHeader extends StatelessWidget {
  const _KitSpryTopHeader({required this.platform});

  final bool platform;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          color: const Color(0xFF0F172A),
          padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 28, vertical: 7),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Color(0x6610B981), blurRadius: 6, spreadRadius: 2),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocale.tr('集群在线 · KeenChat 云端节点就绪', 'Cluster Online · KeenChat Ready'),
                    style: const TextStyle(
                      fontFamily: 'SportsChinese',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                  const Spacer(),
                  if (!narrow)
                    const Text(
                      'KitSpry Unified SSO',
                      style: TextStyle(
                        fontFamily: 'SportsChinese',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.84),
            border: const Border(
              bottom: BorderSide(color: Color(0xFFE2E7FF), width: 1),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06131B2E),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 16 : 28,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33635BFF),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.forum_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'KitSpry',
                        style: TextStyle(
                          fontFamily: 'SportsChinese',
                          fontSize: narrow ? 16 : 17.5,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF131B2E),
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF635BFF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          platform ? 'KeenChat Admin' : 'KeenChat',
                          style: const TextStyle(
                            fontFamily: 'SportsChinese',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (!narrow) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2F3FF),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFE2E7FF)),
                          ),
                          child: const Text(
                            'SUITE',
                            style: TextStyle(
                              fontFamily: 'SportsChinese',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF5347EE),
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (canReturnToWebsite && !narrow) ...[
                        TextButton.icon(
                          onPressed: openWebsite,
                          icon: const Icon(Icons.open_in_new_rounded, size: 15),
                          label: Text(
                            AppLocale.tr('返回官网 kitspry.com', 'kitspry.com'),
                            style: const TextStyle(
                              fontFamily: 'SportsChinese',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      const LanguageSwitchButton(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _KitSpryHeroShowcase extends StatelessWidget {
  const _KitSpryHeroShowcase({required this.platform});

  final bool platform;

  @override
  Widget build(BuildContext context) {
    final cards = platform
        ? [
            (
              Icons.domain_verification_rounded,
              AppLocale.tr('多租户治理', 'Multi-Tenant'),
              AppLocale.tr('统一管理租户工作区与权限边界。', 'Manage tenant workspaces & policies.'),
            ),
            (
              Icons.shield_outlined,
              AppLocale.tr('Google 统一登录', 'Google SSO'),
              AppLocale.tr('由 auth.kitspry.com 中心校验管理员白名单。', 'Central admin allowlist via auth.kitspry.com.'),
            ),
            (
              Icons.auto_graph_rounded,
              AppLocale.tr('配额与运行监控', 'Quota & Health'),
              AppLocale.tr('实时查看坐席在线状态与 AI 调用统计。', 'Track live seats & AI usage telemetry.'),
            ),
          ]
        : [
            (
              Icons.forum_rounded,
              AppLocale.tr('多端会话协同', 'Omnichannel'),
              AppLocale.tr('网页浮件、H5 与 Telegram 双向实时接管。', 'Web, H5 & Telegram 2-way live sync.'),
            ),
            (
              Icons.shield_outlined,
              AppLocale.tr('Google 统一登录', 'Google SSO'),
              AppLocale.tr('一键接入 KitSpry 单点认证，跨站无缝切换。', 'One-click KitSpry unified Google SSO.'),
            ),
            (
              Icons.auto_awesome_rounded,
              AppLocale.tr('AI 知识库拟稿', 'AI Knowledge'),
              AppLocale.tr('自动检索企业知识库，辅助坐席秒级回复。', 'Instant RAG drafts from your knowledge base.'),
            ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.88),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFE2E7FF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                platform
                    ? AppLocale.tr('KeenChat 平台超管中心 · 生产节点可用', 'KeenChat Platform Admin · Live')
                    : AppLocale.tr('AI 客服工作台 · 生产节点可用', 'AI Support Workspace · Live'),
                style: const TextStyle(
                  fontFamily: 'SportsChinese',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF131B2E),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text(
          AppLocale.tr('一个账号，畅连全套', 'One account for your'),
          style: const TextStyle(
            fontFamily: 'SportsChinese',
            fontSize: 38,
            fontWeight: FontWeight.w800,
            color: Color(0xFF131B2E),
            height: 1.2,
            letterSpacing: -0.8,
          ),
        ),
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xFF635BFF), Color(0xFF7928CA), Color(0xFF0284C7)],
          ).createShader(bounds),
          child: Text(
            platform
                ? AppLocale.tr('平台运营与多租户后台', 'Platform & Tenant Ops')
                : AppLocale.tr('AI 客服与坐席工作台', 'AI Support & Console'),
            style: const TextStyle(
              fontFamily: 'SportsChinese',
              fontSize: 38,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.22,
              letterSpacing: -0.8,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          platform
              ? AppLocale.tr(
                  '统一管理多租户实例、企业授权配额与 AI 调用统计，与 KitSpry 全站单点登录无缝互通。',
                  'Manage multi-tenant workspaces, enterprise quotas, and AI usage with unified KitSpry SSO.',
                )
              : AppLocale.tr(
                  '面向全球团队的现代客服中枢。打通网页浮件、H5 与 Telegram 双向消息流，结合 AI 知识库实现秒级响应。',
                  'Modern support hub connecting web widgets, H5, and 2-way Telegram threads with AI knowledge drafts.',
                ),
          style: const TextStyle(
            fontFamily: 'SportsChinese',
            fontSize: 15,
            height: 1.68,
            color: Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.8),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E7FF)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A131B2E),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F3FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(cards[i].$1, size: 17, color: const Color(0xFF5347EE)),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        cards[i].$2,
                        style: const TextStyle(
                          fontFamily: 'SportsChinese',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF131B2E),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        cards[i].$3,
                        style: const TextStyle(
                          fontFamily: 'SportsChinese',
                          fontSize: 12,
                          height: 1.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 32),
        Text(
          AppLocale.tr(
            '由 auth.kitspry.com 提供统一安全认证 · © 2026 KitSpry Cloud',
            'Secured by auth.kitspry.com · © 2026 KitSpry Cloud',
          ),
          style: const TextStyle(
            fontFamily: 'SportsChinese',
            fontSize: 12,
            color: Color(0xFF8492A6),
          ),
        ),
      ],
    );
  }
}

class _KitSpryLoginCard extends StatelessWidget {
  const _KitSpryLoginCard({
    required this.theme,
    required this.platform,
    required this.title,
    required this.subtitle,
    required this.onSurfaceSwitch,
    required this.child,
    this.supportOrigin,
  });

  final ThemeData theme;
  final bool platform;
  final String title;
  final String subtitle;
  final VoidCallback? onSurfaceSwitch;
  final Widget child;
  final String Function()? supportOrigin;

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
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F3FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  platform
                      ? AppLocale.tr('平台超管门禁', 'Platform Admin')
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
              if (onSurfaceSwitch != null)
                TextButton(
                  onPressed: onSurfaceSwitch,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF55607A),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    platform
                        ? AppLocale.tr('切换坐席登录 →', 'Agent Sign In →')
                        : AppLocale.tr('平台超管 →', 'Admin →'),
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
          if (canOpenWebsite) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF635BFF), Color(0xFF5347EE), Color(0xFF7928CA)],
                ),
                borderRadius: BorderRadius.circular(13),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x40635BFF),
                    blurRadius: 20,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: FilledButton(
                onPressed: () => openGoogleSso(platform ? 'platform' : 'agent'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const GoogleLogoMark(size: 16),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      AppLocale.tr('使用 Google 账号一键登录', 'Continue with Google'),
                      style: const TextStyle(
                        fontFamily: 'SportsChinese',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(child: Divider(color: Color(0xFFE2E7FF), height: 1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    AppLocale.tr('或使用企业账号登录', 'OR WORKSPACE CREDENTIALS'),
                    style: const TextStyle(
                      fontFamily: 'SportsChinese',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF8492A6),
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: Color(0xFFE2E7FF), height: 1)),
              ],
            ),
            const SizedBox(height: 18),
          ],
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
                '已授权管理员可直接点击上方 Google 按钮免密进入；也可使用平台超管账号与密码登录。',
                'Authorized administrators can sign in directly with Google above, or enter operator credentials.',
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

/// 账号密码次级提交按钮：采用深靛石板色 (#131B2E)，与顶部紫蓝渐变 Google 主按钮拉开清晰层级。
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
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF131B2E),
        disabledBackgroundColor: const Color(0xFF94A3B8),
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: Size.fromHeight(narrow ? 47 : 45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        textStyle: _loginButtonText(narrow),
      ),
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
    );
  }
}
