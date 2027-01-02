import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/login_shell.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/console_surface.dart';
import 'package:tongyu_agent_console/src/util/server_hint.dart';

/// 企业与客服坐席工作台登录及 7 天免费体验开通页面。
///
/// 采用全自营统一左右分栏浅色磨砂登录骨架：
/// 1. 顶部欢迎标题与副标题固定高度，确保分段切换条位置恒定；
/// 2. 登录态与注册态均采用三行等高置顶标签输入框与 [LoginStableHeightStack] 锁定槽位高度，
///    消除切换标签时的灰影闪烁及手机端卡片高度跳动；
/// 3. Web 同源已推断出当前云端域名时自动收起服务器连接项，独立桌面与移动端保留可展开连接配置。
class LoginPage extends StatefulWidget {
  /// 构建坐席工作台登录页。
  ///
  /// [session] 驱动登录、注册与会话状态；[onPlatformLogin] 可选提供跳转平台超管登录回调。
  const LoginPage({super.key, required this.session, this.onPlatformLogin});

  /// 工作台会话状态控制器。
  final SessionController session;

  /// 切换至平台超管后台登录的回调。
  final VoidCallback? onPlatformLogin;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _serverFormKey = GlobalKey<FormState>();
  final _loginFormKey = GlobalKey<FormState>();
  final _signupFormKey = GlobalKey<FormState>();
  late final TextEditingController _server;
  final _company = TextEditingController();
  final _tenant = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _signupEmail = TextEditingController();
  final _signupPassword = TextEditingController();
  bool _obscureLogin = true;
  bool _obscureSignup = true;
  bool _isSignupMode = false;
  late bool _advancedOpen;
  late final bool _showServerConfigToggle;

  @override
  void initState() {
    super.initState();
    _isSignupMode = isInitialSignupModeRequested();
    final hint = initialServerHint(widget.session.serverHint);
    _server = TextEditingController(text: hint);
    // Web 同源已具备有效 origin 时无需向坐席暴露服务器地址框；独立客户端或空地址时保留配置入口。
    _showServerConfigToggle = !kIsWeb || hint.trim().isEmpty;
    _advancedOpen = hint.trim().isEmpty && !kIsWeb;

    final invite = Uri.base.queryParameters['tenantSlug'] ??
        Uri.base.queryParameters['tenant'] ??
        '';
    _tenant.text = RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(invite)
        ? invite
        : const String.fromEnvironment('TONGYU_TENANT');
    if (_tenant.text.isEmpty) {
      _restoreTenant(hint);
    }
    _email.text = const String.fromEnvironment('TONGYU_EMAIL');
    _password.text = const String.fromEnvironment('TONGYU_PASSWORD');
  }

  Future<void> _restoreTenant(String server) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && _tenant.text.isEmpty && _server.text == server) {
        _tenant.text = prefs.getString('lastTenant.${server.trim()}') ?? '';
      }
    } catch (_) {
      // 隐私无痕模式下本地存储不可用时静默忽略。
    }
  }

  @override
  void dispose() {
    _server.dispose();
    _company.dispose();
    _tenant.dispose();
    _email.dispose();
    _password.dispose();
    _signupEmail.dispose();
    _signupPassword.dispose();
    super.dispose();
  }

  void _switchMode(bool signup) {
    if (_isSignupMode == signup) return;
    FocusScope.of(context).unfocus();
    widget.session.clearError();
    setState(() => _isSignupMode = signup);
  }

  Future<void> _submit() async {
    if (widget.session.busy) return;
    final activeKey = _isSignupMode ? _signupFormKey : _loginFormKey;
    final fieldsValid = activeKey.currentState?.validate() ?? false;
    final serverEmpty = _server.text.trim().isEmpty;
    if (serverEmpty && !_advancedOpen) {
      setState(() => _advancedOpen = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _serverFormKey.currentState?.validate();
      });
      return;
    }
    final serverValid = _serverFormKey.currentState?.validate() ?? !serverEmpty;
    if (!fieldsValid || !serverValid || serverEmpty) return;

    FocusScope.of(context).unfocus();
    if (_isSignupMode) {
      await widget.session.signup(
        server: _server.text,
        companyName: _company.text.trim(),
        email: _signupEmail.text.trim(),
        password: _signupPassword.text,
      );
      return;
    }

    final server = _server.text.trim();
    final tenant = _tenant.text.trim();
    final signedIn = await widget.session.login(
      server: _server.text,
      email: _email.text.trim(),
      password: _password.text,
      tenantSlug: tenant,
    );
    if (signedIn) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastTenant.$server', tenant);
      } catch (_) {
        // 本地偏好写入失败不影响正常会话进入。
      }
    }
  }

  Widget _buildLoginFields(bool busy, double gap) {
    const inputTextStyle = TextStyle(
      fontFamily: 'SportsChinese',
      fontSize: 13.5,
      color: Color(0xFF131B2E),
    );
    return Form(
      key: _loginFormKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoginLabeledField(
            label: AppLocale.tr('企业标识', 'Workspace Slug'),
            child: TextFormField(
              controller: _tenant,
              textInputAction: TextInputAction.next,
              enabled: !busy,
              autocorrect: false,
              style: inputTextStyle,
              decoration: InputDecoration(
                hintText: AppLocale.tr(
                  '请输入管理员分配的企业标识',
                  'Enter your workspace slug',
                ),
                prefixIcon: const Icon(Icons.business_outlined, size: 18),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? AppLocale.tr('请填写企业标识', 'Please enter workspace slug')
                  : null,
            ),
          ),
          SizedBox(height: gap),
          LoginLabeledField(
            label: AppLocale.tr('账号或邮箱', 'Account or Email'),
            child: TextFormField(
              controller: _email,
              autofillHints: const [AutofillHints.username],
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              style: inputTextStyle,
              decoration: InputDecoration(
                hintText: AppLocale.tr(
                  '请输入坐席账号或工作邮箱',
                  'Enter username or work email',
                ),
                prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? AppLocale.tr('请填写账号或邮箱', 'Please enter account or email')
                  : null,
            ),
          ),
          SizedBox(height: gap),
          LoginLabeledField(
            label: AppLocale.tr('登录密码', 'Password'),
            child: TextFormField(
              controller: _password,
              autocorrect: false,
              enableSuggestions: false,
              enabled: !busy,
              obscureText: _obscureLogin,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => busy ? null : _submit(),
              style: inputTextStyle,
              decoration: InputDecoration(
                hintText: AppLocale.tr('请输入登录密码', 'Enter your password'),
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                suffixIcon: IconButton(
                  tooltip: _obscureLogin
                      ? AppLocale.tr('显示密码', 'Show password')
                      : AppLocale.tr('隐藏密码', 'Hide password'),
                  icon: Icon(
                    _obscureLogin
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  onPressed: busy
                      ? null
                      : () => setState(() => _obscureLogin = !_obscureLogin),
                ),
              ),
              validator: (value) => (value ?? '').isEmpty
                  ? AppLocale.tr('请填写登录密码', 'Please enter password')
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignupFields(bool busy, double gap) {
    const inputTextStyle = TextStyle(
      fontFamily: 'SportsChinese',
      fontSize: 13.5,
      color: Color(0xFF131B2E),
    );
    return Form(
      key: _signupFormKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoginLabeledField(
            label: AppLocale.tr('企业或网站名称', 'Workspace / Site Name'),
            child: TextFormField(
              controller: _company,
              textInputAction: TextInputAction.next,
              enabled: !busy,
              style: inputTextStyle,
              decoration: InputDecoration(
                hintText: AppLocale.tr('例如：我的品牌官网', 'e.g. My Brand Site'),
                prefixIcon: const Icon(Icons.storefront_outlined, size: 18),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? AppLocale.tr('请填写企业或网站名称', 'Please enter a workspace name')
                  : null,
            ),
          ),
          SizedBox(height: gap),
          LoginLabeledField(
            label: AppLocale.tr('工作邮箱', 'Work Email'),
            child: TextFormField(
              controller: _signupEmail,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              style: inputTextStyle,
              decoration: InputDecoration(
                hintText: AppLocale.tr(
                  'name@company.com（用于登录与接收通知）',
                  'name@company.com',
                ),
                prefixIcon: const Icon(Icons.mail_outline_rounded, size: 18),
              ),
              validator: (value) {
                final email = (value ?? '').trim();
                if (email.isEmpty) {
                  return AppLocale.tr('请填写工作邮箱', 'Please enter your email');
                }
                if (!email.contains('@')) {
                  return AppLocale.tr('请输入有效的邮箱格式', 'Please enter a valid email');
                }
                return null;
              },
            ),
          ),
          SizedBox(height: gap),
          LoginLabeledField(
            label: AppLocale.tr('登录密码', 'Password'),
            child: TextFormField(
              controller: _signupPassword,
              autocorrect: false,
              enableSuggestions: false,
              enabled: !busy,
              obscureText: _obscureSignup,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => busy ? null : _submit(),
              style: inputTextStyle,
              decoration: InputDecoration(
                hintText: AppLocale.tr(
                  '请设置 8 位以上登录密码',
                  'At least 8 characters',
                ),
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                suffixIcon: IconButton(
                  tooltip: _obscureSignup
                      ? AppLocale.tr('显示密码', 'Show password')
                      : AppLocale.tr('隐藏密码', 'Hide password'),
                  icon: Icon(
                    _obscureSignup
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  onPressed: busy
                      ? null
                      : () => setState(() => _obscureSignup = !_obscureSignup),
                ),
              ),
              validator: (value) {
                final pwd = value ?? '';
                if (pwd.isEmpty) {
                  return AppLocale.tr('请设置登录密码', 'Please enter password');
                }
                if (pwd.length < 8) {
                  return AppLocale.tr(
                    '密码至少需要 8 位字符',
                    'Password must be at least 8 characters',
                  );
                }
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 顶部主副标题在登录/注册双态下保持恒定单行文案，避免切换瞬间标题折行引起卡片跳高。
    return LoginShell(
      title: AppLocale.tr('欢迎回来', 'Welcome Back'),
      subtitle: AppLocale.tr(
        '请使用企业坐席账号、免费体验空间或授权 Google 账号继续',
        'Sign in with your workspace account, free trial, or Google SSO',
      ),
      onSurfaceSwitch: widget.session.busy ? null : widget.onPlatformLogin,
      supportOrigin: () => _server.text,
      child: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          final busy = widget.session.busy;
          final gap = MediaQuery.sizeOf(context).width < 560 ? 12.0 : 14.0;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LoginModeSegmentedBar(
                firstLabel: AppLocale.tr('账号登录', 'Sign In'),
                secondLabel: AppLocale.tr('免费注册体验', '7-Day Free Trial'),
                secondSelected: _isSignupMode,
                busy: busy,
                onSelectSecond: _switchMode,
              ),
              const SizedBox(height: 18),
              LoginStableHeightStack(
                showSecond: _isSignupMode,
                firstChild: _buildLoginFields(busy, gap),
                secondChild: _buildSignupFields(busy, gap),
              ),
              if (_showServerConfigToggle || _advancedOpen) ...[
                const SizedBox(height: 8),
                Form(
                  key: _serverFormKey,
                  child: LoginAdvancedServerField(
                    controller: _server,
                    enabled: !busy,
                    expanded: _advancedOpen,
                    onExpansionChanged: (open) =>
                        setState(() => _advancedOpen = open),
                  ),
                ),
              ],
              if (widget.session.error != null) ...<Widget>[
                const SizedBox(height: 12),
                ErrorBanner(
                  message: widget.session.error!,
                  onDismiss: widget.session.clearError,
                ),
              ],
              const SizedBox(height: 18),
              LoginSubmitButton(
                label: _isSignupMode
                    ? AppLocale.tr('免费开通 7 天体验', 'Start 7-Day Free Trial')
                    : AppLocale.tr('立即登录', 'Sign In'),
                busyLabel: _isSignupMode
                    ? AppLocale.tr('正在创建体验空间…', 'Creating workspace…')
                    : AppLocale.tr('正在验证…', 'Signing in…'),
                busy: busy,
                onPressed: _submit,
              ),
            ],
          );
        },
      ),
    );
  }
}
