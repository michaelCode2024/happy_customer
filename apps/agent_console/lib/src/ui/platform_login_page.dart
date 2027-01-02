import 'package:flutter/material.dart';

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/login_shell.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/server_hint.dart';

/// 平台运营后台登录页，支持「账号登录 / 申请注册」零闪烁切换、置顶标签输入框与底部居中 Google 快捷登录。
///
/// 认证成功后根路由根据 [PlatformPhase.ready] 进入运营主页；
/// 退出登录后回到锁定态并停留在当前页面，不跳回坐席登录页。
class PlatformLoginPage extends StatefulWidget {
  /// 构造平台运营后台登录页。
  ///
  /// [controller] 管理平台鉴权与错误提示状态，[onAgentLogin] 用于切换回坐席工作台登录。
  const PlatformLoginPage({
    super.key,
    required this.controller,
    required this.onAgentLogin,
  });

  /// 平台运营鉴权控制器。
  final PlatformController controller;

  /// 切换至坐席工作台登录入口的回调。
  final VoidCallback onAgentLogin;

  @override
  State<PlatformLoginPage> createState() => _PlatformLoginPageState();
}

class _PlatformLoginPageState extends State<PlatformLoginPage> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regNameCtrl = TextEditingController();
  final _regPasswordCtrl = TextEditingController();
  final _regNoteCtrl = TextEditingController();

  bool _registerMode = false;
  bool _obscureLogin = true;
  bool _obscureReg = true;
  bool _submitting = false;
  String? _localError;
  String? _successMsg;

  @override
  void initState() {
    super.initState();
    _prefillEmail();
  }

  Future<void> _prefillEmail() async {
    final saved = await widget.controller.rememberedEmail();
    if (mounted &&
        saved != null &&
        saved.isNotEmpty &&
        _emailCtrl.text.isEmpty) {
      _emailCtrl.text = saved;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _regEmailCtrl.dispose();
    _regNameCtrl.dispose();
    _regPasswordCtrl.dispose();
    _regNoteCtrl.dispose();
    super.dispose();
  }

  String _resolvedServer() => initialServerHint(widget.controller.server);

  void _switchMode(bool register) {
    if (_registerMode == register) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _registerMode = register;
      _localError = null;
      _successMsg = null;
      widget.controller.clearError();
    });
  }

  Future<void> _submitLogin() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _localError =
            AppLocale.tr('请输入管理员账号或邮箱及登录密码', 'Enter account and password');
        _successMsg = null;
      });
      return;
    }
    setState(() {
      _submitting = true;
      _localError = null;
      _successMsg = null;
    });
    widget.controller.clearError();
    try {
      await widget.controller.signIn(
        server: _resolvedServer(),
        email: email,
        password: password,
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _submitRegister() async {
    final email = _regEmailCtrl.text.trim();
    final name = _regNameCtrl.text.trim();
    final password = _regPasswordCtrl.text;
    final note = _regNoteCtrl.text.trim();
    if (email.length < 3 || password.length < 8) {
      setState(() {
        _localError = AppLocale.tr(
          '请填写有效账号或邮箱，且密码不少于 8 位',
          'Provide a valid account and an 8+ char password',
        );
        _successMsg = null;
      });
      return;
    }
    setState(() {
      _submitting = true;
      _localError = null;
      _successMsg = null;
    });
    widget.controller.clearError();
    try {
      final msg = await widget.controller.registerApply(
        server: _resolvedServer(),
        email: email,
        displayName: name,
        password: password,
        applyNote: note,
      );
      if (mounted) {
        setState(() {
          _successMsg = msg;
          _regPasswordCtrl.clear();
          _regNoteCtrl.clear();
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _localError = e.message);
    } catch (e) {
      if (mounted) setState(() => _localError = '$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _buildLoginFields(bool busy) {
    const inputTextStyle = TextStyle(
      fontFamily: 'SportsChinese',
      fontSize: 13.5,
      color: Color(0xFF131B2E),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LoginLabeledField(
          label: AppLocale.tr('管理员账号', 'Admin Account'),
          child: TextField(
            controller: _emailCtrl,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            textInputAction: TextInputAction.next,
            style: inputTextStyle,
            decoration: InputDecoration(
              hintText: AppLocale.tr('请输入登录账号或邮箱', 'admin@example.com'),
              prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
            ),
          ),
        ),
        const SizedBox(height: 14),
        LoginLabeledField(
          label: AppLocale.tr('登录密码', 'Password'),
          child: TextField(
            controller: _passwordCtrl,
            enabled: !busy,
            obscureText: _obscureLogin,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitLogin(),
            style: inputTextStyle,
            decoration: InputDecoration(
              hintText: AppLocale.tr('请输入登录密码', 'Enter password'),
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscureLogin = !_obscureLogin),
                icon: Icon(
                  _obscureLogin
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterFields(bool busy) {
    const inputTextStyle = TextStyle(
      fontFamily: 'SportsChinese',
      fontSize: 13.5,
      color: Color(0xFF131B2E),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: LoginLabeledField(
                label: AppLocale.tr('账号或邮箱', 'Account'),
                child: TextField(
                  controller: _regEmailCtrl,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  style: inputTextStyle,
                  decoration: const InputDecoration(
                    hintText: 'admin@domain.com',
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LoginLabeledField(
                label: AppLocale.tr('显示姓名', 'Name'),
                child: TextField(
                  controller: _regNameCtrl,
                  enabled: !busy,
                  style: inputTextStyle,
                  decoration: InputDecoration(
                    hintText: AppLocale.tr('如：运营专员', 'Display name'),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LoginLabeledField(
          label: AppLocale.tr('设置密码', 'Password'),
          child: TextField(
            controller: _regPasswordCtrl,
            enabled: !busy,
            obscureText: _obscureReg,
            style: inputTextStyle,
            decoration: InputDecoration(
              hintText: AppLocale.tr('请设置 8 位以上密码', 'At least 8 characters'),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscureReg = !_obscureReg),
                icon: Icon(
                  _obscureReg
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        LoginLabeledField(
          label: AppLocale.tr('申请说明（选填）', 'Note (Optional)'),
          child: TextField(
            controller: _regNoteCtrl,
            enabled: !busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitRegister(),
            style: inputTextStyle,
            decoration: InputDecoration(
              hintText: AppLocale.tr('简述职责与访问用途', 'Brief reason'),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LoginShell(
      title: AppLocale.tr('欢迎回来', 'Welcome Back'),
      subtitle: AppLocale.tr(
        '请使用管理员账号或授权 Google 账号登录',
        'Sign in with an admin account or authorized Google account',
      ),
      heroKind: LoginHeroKind.platform,
      showGoogleSignInFooter: true,
      onSurfaceSwitch:
          (widget.controller.busy || _submitting) ? null : widget.onAgentLogin,
      supportOrigin: _resolvedServer,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final busy = widget.controller.busy || _submitting;
          final errorText = _localError ?? widget.controller.error;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LoginModeSegmentedBar(
                firstLabel: AppLocale.tr('账号登录', 'Sign In'),
                secondLabel: AppLocale.tr('申请注册', 'Apply'),
                secondSelected: _registerMode,
                busy: busy,
                onSelectSecond: _switchMode,
              ),
              const SizedBox(height: 18),
              if (errorText != null && errorText.isNotEmpty) ...<Widget>[
                ErrorBanner(
                  message: errorText,
                  onDismiss: () {
                    setState(() => _localError = null);
                    widget.controller.clearError();
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (_successMsg != null && _successMsg!.isNotEmpty) ...<Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(
                    _successMsg!,
                    style: const TextStyle(
                      fontFamily: 'SportsChinese',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF047857),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              LoginStableHeightStack(
                showSecond: _registerMode,
                firstChild: _buildLoginFields(busy),
                secondChild: _buildRegisterFields(busy),
              ),
              const SizedBox(height: 18),
              LoginSubmitButton(
                busy: busy,
                label: _registerMode
                    ? AppLocale.tr('提交注册申请', 'Submit Application')
                    : AppLocale.tr('立即登录', 'Sign In'),
                busyLabel: _registerMode
                    ? AppLocale.tr('提交中…', 'Submitting…')
                    : AppLocale.tr('正在验证…', 'Signing in…'),
                onPressed: busy
                    ? null
                    : (_registerMode ? _submitRegister : _submitLogin),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 规范化平台控制台已存储的服务端地址提示。
String platformServerHint(String stored) =>
    stored.isEmpty ? '' : TongYuApi.normalizeServer(stored);
