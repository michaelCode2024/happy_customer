import 'package:flutter/material.dart';

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/login_shell.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/server_hint.dart';

/// 平台运营后台登录页，支持「账号登录 / 申请注册」切换、账密输入框置顶与底部居中 Google 快捷登录。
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

  final PlatformController controller;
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
    if (mounted && saved != null && saved.isNotEmpty && _emailCtrl.text.isEmpty) {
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

  Future<void> _submitLogin() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _localError = AppLocale.tr('请输入账号或邮箱及登录密码', 'Enter account and password');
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
          '请填写有效账号/邮箱，且密码不少于 8 位',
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

  @override
  Widget build(BuildContext context) {
    return LoginShell(
      icon: Icons.admin_panel_settings_outlined,
      title: AppLocale.tr('平台控制台', 'Platform Console'),
      subtitle: AppLocale.tr(
        '使用已授权账号登录，或提交管理访问申请。',
        'Sign in with an authorized account or apply for access.',
      ),
      badgeLabel: AppLocale.tr('管理验证', 'Console'),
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
              // 账号登录 / 申请注册紧凑切换条
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4FC),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFE2E7FF)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeSegmentButton(
                        label: AppLocale.tr('账号登录', 'Sign In'),
                        active: !_registerMode,
                        onTap: busy
                            ? null
                            : () => setState(() {
                                  _registerMode = false;
                                  _localError = null;
                                  _successMsg = null;
                                  widget.controller.clearError();
                                }),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _ModeSegmentButton(
                        label: AppLocale.tr('申请注册', 'Apply'),
                        active: _registerMode,
                        onTap: busy
                            ? null
                            : () => setState(() {
                                  _registerMode = true;
                                  _localError = null;
                                  _successMsg = null;
                                  widget.controller.clearError();
                                }),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(
                    _successMsg!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF047857),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!_registerMode) ...[
                TextField(
                  controller: _emailCtrl,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: AppLocale.tr('账号或邮箱', 'Account or Email'),
                    hintText: AppLocale.tr('请输入管理员账号或邮箱', 'admin@example.com'),
                    prefixIcon: const Icon(Icons.person_outline_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passwordCtrl,
                  enabled: !busy,
                  obscureText: _obscureLogin,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submitLogin(),
                  decoration: InputDecoration(
                    labelText: AppLocale.tr('登录密码', 'Password'),
                    hintText: AppLocale.tr('请输入登录密码', 'Enter password'),
                    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureLogin = !_obscureLogin),
                      icon: Icon(
                        _obscureLogin
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _PlatformGradientSubmitButton(
                  busy: busy,
                  label: AppLocale.tr('登录控制台', 'Sign In'),
                  busyLabel: AppLocale.tr('正在验证…', 'Signing in…'),
                  onPressed: busy ? null : _submitLogin,
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _regEmailCtrl,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: AppLocale.tr('账号 / 邮箱', 'Account'),
                          hintText: 'admin@domain.com',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _regNameCtrl,
                        enabled: !busy,
                        decoration: InputDecoration(
                          labelText: AppLocale.tr('显示姓名', 'Name'),
                          hintText: AppLocale.tr('如：运营专员', 'Display name'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _regPasswordCtrl,
                  enabled: !busy,
                  obscureText: _obscureReg,
                  decoration: InputDecoration(
                    labelText: AppLocale.tr('设置密码（至少 8 位）', 'Password (8+ chars)'),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureReg = !_obscureReg),
                      icon: Icon(
                        _obscureReg
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _regNoteCtrl,
                  enabled: !busy,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submitRegister(),
                  decoration: InputDecoration(
                    labelText: AppLocale.tr('申请说明（选填）', 'Note (Optional)'),
                    hintText: AppLocale.tr('简述职责与用途', 'Brief reason'),
                  ),
                ),
                const SizedBox(height: 14),
                _PlatformGradientSubmitButton(
                  busy: busy,
                  label: AppLocale.tr('提交注册申请', 'Submit Application'),
                  busyLabel: AppLocale.tr('提交中…', 'Submitting…'),
                  onPressed: busy ? null : _submitRegister,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ModeSegmentButton extends StatelessWidget {
  const _ModeSegmentButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      elevation: active ? 1 : 0,
      shadowColor: const Color(0x14131B2E),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 32,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: active
                  ? const Color(0xFF5347EE)
                  : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlatformGradientSubmitButton extends StatelessWidget {
  const _PlatformGradientSubmitButton({
    required this.busy,
    required this.label,
    required this.busyLabel,
    required this.onPressed,
  });

  final bool busy;
  final String label;
  final String busyLabel;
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
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: disabled ? null : onPressed,
          child: SizedBox(
            height: 44,
            child: Center(
              child: busy
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          busyLabel,
                          style: const TextStyle(
                            fontFamily: 'SportsChinese',
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        fontFamily: 'SportsChinese',
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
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
