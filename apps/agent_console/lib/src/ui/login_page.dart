import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/login_shell.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/console_surface.dart';
import 'package:tongyu_agent_console/src/util/server_hint.dart';

/// 客服工作台登录。
///
/// 服务器地址收进「高级设置」：Web 同源部署通常已自动带上当前站点，
/// 避免国内用户被技术字段打断；跨机/桌面端仍可展开填写。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.session, this.onPlatformLogin});

  final SessionController session;

  /// 打开运营后台。仅测客服表单时可不传，此时不渲染切换链接。
  final VoidCallback? onPlatformLogin;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _server;
  final _company = TextEditingController();
  final _tenant = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;
  bool _isSignupMode = false;
  late bool _advancedOpen;

  @override
  void initState() {
    super.initState();
    _isSignupMode = isInitialSignupModeRequested();
    final hint = initialServerHint(widget.session.serverHint);
    _server = TextEditingController(text: hint);
    // Web 已能从页面 origin 推断地址时默认收起；桌面端空地址则展开，避免找不到字段。
    _advancedOpen = hint.trim().isEmpty && !kIsWeb;
    // 登录字段默认空白；演示账号/密码不要写进 defaultValue，否则会打进正式包。
    // 需要预填时用编译参数 TONGYU_TENANT / TONGYU_EMAIL / TONGYU_PASSWORD，勿写死源码。
    _tenant.text = const String.fromEnvironment('TONGYU_TENANT');
    _email.text = const String.fromEnvironment('TONGYU_EMAIL');
    _password.text = const String.fromEnvironment('TONGYU_PASSWORD');
  }

  @override
  void dispose() {
    _server.dispose();
    _company.dispose();
    _tenant.dispose();
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.session.busy) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      // 服务器校验失败时展开高级区，否则用户看不到红字。
      if (_server.text.trim().isEmpty && !_advancedOpen) {
        setState(() => _advancedOpen = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _formKey.currentState?.validate();
        });
      }
      return;
    }
    FocusScope.of(context).unfocus();
    if (_isSignupMode) {
      await widget.session.signup(
        server: _server.text,
        companyName: _company.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      return;
    }
    await widget.session.login(
      server: _server.text,
      email: _email.text.trim(),
      password: _password.text,
      tenantSlug: _tenant.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LoginShell(
      icon: Icons.support_agent_rounded,
      title: _isSignupMode
          ? AppLocale.tr('免费开通 7 天体验', 'Start 7-Day Free Trial')
          : AppLocale.tr('登录工作台', 'Sign in to Console'),
      subtitle: _isSignupMode
          ? AppLocale.tr('免绑卡 30 秒建站，立即体验 AI 自动接待与实时聊天。',
              'No card required. Launch live chat & AI reception in 30 seconds.')
          : AppLocale.tr('欢迎回来，登录后继续接待你的客户。',
              'Welcome back. Sign in to assist your customers.'),
      badgeLabel: _isSignupMode
          ? AppLocale.tr('7 天免费体验', '7-Day Free Trial')
          : AppLocale.tr('客服 / 企业账号', 'Workspace Account'),
      onSurfaceSwitch: widget.session.busy ? null : widget.onPlatformLogin,
      supportOrigin: () => _server.text,
      child: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          final busy = widget.session.busy;
          // 手机/PWA 收紧字段间距，避免一屏挤满滚动。
          final gap = MediaQuery.sizeOf(context).width < 560 ? 12.0 : 18.0;
          return Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(4),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F3FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E7FF)),
                  ),
                  child: Row(
                    children: [
                      for (final tab in [
                        (false, AppLocale.tr('登录工作台', 'Sign In')),
                        (true, AppLocale.tr('免费注册体验', 'Free Trial')),
                      ])
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: busy || _isSignupMode == tab.$1
                                ? null
                                : () {
                                    widget.session.clearError();
                                    setState(() => _isSignupMode = tab.$1);
                                  },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _isSignupMode == tab.$1
                                    ? Colors.white
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: _isSignupMode == tab.$1
                                    ? const [
                                        BoxShadow(
                                          color: Color(0x14131B2E),
                                          blurRadius: 8,
                                          offset: Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Text(
                                tab.$2,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _isSignupMode == tab.$1
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _isSignupMode == tab.$1
                                      ? const Color(0xFF635BFF)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                LoginFieldSection(
                  label: _isSignupMode
                      ? AppLocale.tr('免费开通 7 天体验空间', 'Create 7-Day Free Trial')
                      : AppLocale.tr('账号', 'Credentials'),
                  child: Column(
                    children: [
                      if (_isSignupMode)
                        TextFormField(
                          controller: _company,
                          textInputAction: TextInputAction.next,
                          enabled: !busy,
                          decoration: InputDecoration(
                            labelText: AppLocale.tr('企业 / 网站名称', 'Workspace / Site Name'),
                            hintText: AppLocale.tr('例如：我的品牌官网', 'e.g. My Brand Site'),
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            prefixIcon: const Icon(Icons.storefront_outlined),
                          ),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? AppLocale.tr('请填写企业或网站名称', 'Please enter a workspace name')
                              : null,
                        )
                      else
                        TextFormField(
                          controller: _tenant,
                          textInputAction: TextInputAction.next,
                          enabled: !busy,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: AppLocale.tr('企业标识', 'Workspace Slug'),
                            hintText: AppLocale.tr('请输入企业标识', 'e.g. demo'),
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            prefixIcon: const Icon(Icons.business_outlined),
                          ),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? AppLocale.tr('请填写企业标识', 'Please enter workspace slug')
                              : null,
                        ),
                      SizedBox(height: gap),
                      TextFormField(
                        controller: _email,
                        autofillHints: const [AutofillHints.username],
                        enabled: !busy,
                        keyboardType: _isSignupMode ? TextInputType.emailAddress : TextInputType.text,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: _isSignupMode
                              ? AppLocale.tr('工作邮箱', 'Work Email')
                              : AppLocale.tr('用户名', 'Email / Username'),
                          hintText: _isSignupMode
                              ? AppLocale.tr('用于登录与接收通知', 'name@company.com')
                              : AppLocale.tr('请输入用户名', 'Enter your email or username'),
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          prefixIcon: Icon(_isSignupMode ? Icons.email_outlined : Icons.person_outline),
                        ),
                        validator: (value) {
                          final email = (value ?? '').trim();
                          if (email.isEmpty) {
                            return _isSignupMode
                                ? AppLocale.tr('请填写工作邮箱', 'Please enter your email')
                                : AppLocale.tr('请填写用户名', 'Please enter username');
                          }
                          if (_isSignupMode && !email.contains('@')) {
                            return AppLocale.tr('请输入有效的邮箱地址', 'Please enter a valid email');
                          }
                          return null;
                        },
                      ),
                      SizedBox(height: gap),
                      TextFormField(
                        controller: _password,
                        focusNode: _passwordFocus,
                        autocorrect: false,
                        enableSuggestions: false,
                        enabled: !busy,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => busy ? null : _submit(),
                        decoration: InputDecoration(
                          labelText: _isSignupMode
                              ? AppLocale.tr('设置密码（至少 8 位）', 'Password (min 8 chars)')
                              : AppLocale.tr('密码', 'Password'),
                          hintText: AppLocale.tr('请输入密码', 'Enter your password'),
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? AppLocale.tr('显示密码', 'Show password') : AppLocale.tr('隐藏密码', 'Hide password'),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: busy
                                ? null
                                : () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (value) {
                          final pwd = value ?? '';
                          if (pwd.isEmpty) {
                            return AppLocale.tr('请填写密码', 'Please enter password');
                          }
                          if (_isSignupMode && pwd.length < 8) {
                            return AppLocale.tr('密码至少需要 8 位字符', 'Password must be at least 8 characters');
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                LoginAdvancedServerField(
                  controller: _server,
                  enabled: !busy,
                  expanded: _advancedOpen,
                  onExpansionChanged: (open) =>
                      setState(() => _advancedOpen = open),
                ),
                if (widget.session.error != null) ...<Widget>[
                  const SizedBox(height: 12),
                  ErrorBanner(
                    message: widget.session.error!,
                    onDismiss: widget.session.clearError,
                  ),
                ],
                SizedBox(height: gap),
                LoginSubmitButton(
                  label: _isSignupMode
                      ? AppLocale.tr('免费开通并获取嵌入代码', 'Start Free Trial & Get Embed Code')
                      : AppLocale.tr('登录', 'Sign In'),
                  busy: busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          widget.session.clearError();
                          setState(() => _isSignupMode = !_isSignupMode);
                        },
                  child: Text(
                    _isSignupMode
                        ? AppLocale.tr('已有企业账号？返回登录', 'Already have a workspace? Sign in')
                        : AppLocale.tr('还没有账号？免费注册 7 天体验（免绑卡）', 'New here? Start 7-day free trial'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
