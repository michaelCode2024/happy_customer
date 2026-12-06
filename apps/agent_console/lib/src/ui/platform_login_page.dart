import 'package:flutter/material.dart';

import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/login_shell.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/server_hint.dart';
import 'package:tongyu_agent_console/src/util/website.dart';

/// 平台运营后台登录页，采用极简居中 Luminous 卡片并仅提供 Google SSO 白名单登录入口。
///
/// 认证成功后根路由根据 [PlatformPhase.ready] 进入运营主页；
/// 退出登录后回到锁定态并停留在当前页面，不跳回坐席登录页。
class PlatformLoginPage extends StatelessWidget {
  /// 构造平台运营后台 Google SSO 登录页。
  ///
  /// [controller] 管理平台鉴权与错误提示状态，[onAgentLogin] 用于切换回坐席工作台登录。
  const PlatformLoginPage({
    super.key,
    required this.controller,
    required this.onAgentLogin,
  });

  final PlatformController controller;
  final VoidCallback onAgentLogin;

  @override
  Widget build(BuildContext context) {
    return LoginShell(
      icon: Icons.admin_panel_settings_outlined,
      title: AppLocale.tr('登录控制台', 'Console · Sign In'),
      subtitle: AppLocale.tr(
        '请使用已授权账号登录控制台。',
        'Sign in with an authorized account.',
      ),
      badgeLabel: AppLocale.tr('管理验证', 'Console'),
      heroKind: LoginHeroKind.platform,
      showGoogleSignInFooter: false,
      onSurfaceSwitch: controller.busy ? null : onAgentLogin,
      supportOrigin: () => initialServerHint(controller.server),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final busy = controller.busy;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (controller.error != null) ...<Widget>[
                ErrorBanner(
                  message: controller.error!,
                  onDismiss: controller.clearError,
                ),
                const SizedBox(height: 16),
              ],
              _PlatformGoogleSsoButton(
                busy: busy,
                label: AppLocale.tr('使用 Google 账号登录', 'Continue with Google'),
                onPressed: busy ? null : () => openGoogleSso('platform'),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 平台超管登录主按钮，采用 Luminous 紫靛渐变容器与白色圆章 Google 标识。
class _PlatformGoogleSsoButton extends StatelessWidget {
  const _PlatformGoogleSsoButton({
    required this.busy,
    required this.label,
    required this.onPressed,
  });

  final bool busy;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final disabled = busy || onPressed == null;
    const radius = 12.0;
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
            height: 46,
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
                          style: const TextStyle(
                            fontFamily: 'SportsChinese',
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(child: GoogleLogoMark(size: 15)),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          label,
                          style: const TextStyle(
                            fontFamily: 'SportsChinese',
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 规范化平台控制台已存储的服务端地址提示。
String platformServerHint(String stored) =>
    stored.isEmpty ? '' : TongYuApi.normalizeServer(stored);
