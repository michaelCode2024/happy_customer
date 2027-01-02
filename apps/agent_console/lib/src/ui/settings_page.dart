import 'dart:async';

import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/ui/platform_support.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'pwa_panel.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/message_alert_web.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/app_platform.dart';
import 'package:tongyu_agent_console/src/util/app_update.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/util/website.dart';
import 'package:url_launcher/url_launcher.dart';

/// Account and connection settings.
///
/// The ordering follows what an agent actually does here: check who they are
/// signed in as, switch their own presence, occasionally change a password, and
/// only then look at connection details. The server address is shown but not
/// editable — changing it is a sign-out, and the login screen is where that
/// belongs.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.session,
    this.workbench,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  final SessionController session;

  /// 可选：用于「测试弹窗提醒」。测试环境不传时该按钮不显示。
  final WorkbenchController? workbench;

  /// The app-wide brightness choice. Owned by the root widget, not by this
  /// screen, because the setting has to survive a sign-out: the login form is
  /// the first thing a dark-mode agent sees.
  final ThemeMode themeMode;

  /// Null when the host does not offer a choice (tests, embedded builds); the
  /// appearance section then renders read-only text instead of a selector.
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _displayName = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  bool _settingPresence = false;
  bool _savingName = false;
  bool _savingPassword = false;
  bool _checkingUpdate = false;
  bool _passwordExpanded = false;
  String _versionLabel = '读取中…';
  String? _nameError;
  String? _passwordError;
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  List<Map<String, dynamic>> _myLogs = const [];
  bool _loadingMyLogs = true;

  InputDecoration _field(
    String label, {
    Widget? suffixIcon,
    String? helperText,
    IconData? prefixIcon,
  }) =>
      InputDecoration(
        labelText: label,
        helperText: helperText,
        helperMaxLines: 2,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor:
            Theme.of(context).colorScheme.surfaceContainerHighest.withAlpha(45),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 18),
        suffixIcon: suffixIcon,
      );

  @override
  void initState() {
    super.initState();
    _displayName.text = widget.session.agent?.displayName ?? '';
    unawaited(_loadVersionLabel());
    unawaited(widget.session.refreshProfile());
    unawaited(_loadMyLogs());
  }

  /// 加载当前坐席本人最近 10 条中文操作日志。
  Future<void> _loadMyLogs() async {
    if (!mounted) return;
    setState(() => _loadingMyLogs = true);
    try {
      final rows = await widget.session.api.myAuditLogs();
      if (mounted) {
        setState(() => _myLogs = rows);
      }
    } catch (_) {
      // 接口暂不可用时静默展示空态，不阻断设置页主流程
    } finally {
      if (mounted) setState(() => _loadingMyLogs = false);
    }
  }

  Future<void> _copyTenantSlug(String slug) async {
    if (slug.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: slug));
    if (mounted) {
      _toast(AppLocale.tr('已复制企业标识：$slug', 'Copied workspace slug: $slug'));
    }
  }

  String _formatShortDate(DateTime? dt) {
    if (dt == null) return '—';
    final local = dt.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }

  String _planDisplayName(String plan) => switch (plan.toUpperCase()) {
        'TRIAL' => AppLocale.tr('免费体验版 (7天)', 'Free Trial (7 Days)'),
        'STARTER' => AppLocale.tr('专业月付版', 'Pro Monthly'),
        'GROWTH' => AppLocale.tr('云托管年付版', 'Managed Cloud'),
        'ENTERPRISE' => AppLocale.tr('私有化部署版', 'Private VPS'),
        _ => plan.isEmpty ? '—' : plan,
      };

  Future<void> _loadVersionLabel() async {
    final label = await localAppVersionLabel();
    if (mounted) setState(() => _versionLabel = label);
  }

  Future<void> _checkAndroidUpdate() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      await promptAndroidAppUpdateIfNeeded(
        context,
        serverBase: widget.session.api.server,
        manual: true,
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  void dispose() {
    _displayName.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final name = _displayName.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = '显示名称不能为空');
      return;
    }
    setState(() {
      _savingName = true;
      _nameError = null;
    });
    try {
      await widget.session.api.updateProfile(name);
      await widget.session.refreshProfile();
      if (!mounted) {
        return;
      }
      _toast('显示名称已更新');
    } on ApiException catch (failure) {
      if (mounted) {
        setState(() => _nameError = failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _savingName = false);
      }
    }
  }

  Future<void> _savePassword() async {
    final hasCustomPassword = widget.session.agent?.hasCustomPassword ?? true;
    final current = _currentPassword.text;
    final next = _newPassword.text;
    if ((hasCustomPassword && current.isEmpty) || next.isEmpty) {
      setState(() => _passwordError = hasCustomPassword
          ? AppLocale.tr('请填写当前密码与新密码', 'Please enter current and new password')
          : AppLocale.tr('请填写新密码', 'Please enter new password'));
      return;
    }
    if (next.length < 8) {
      // Matches the server's own floor; failing here saves a round trip.
      setState(() => _passwordError =
          AppLocale.tr('新密码至少 8 位', 'Password must be at least 8 characters'));
      return;
    }
    if (hasCustomPassword && next == current) {
      setState(() => _passwordError = AppLocale.tr(
          '新密码不能与当前密码相同', 'New password cannot match current password'));
      return;
    }
    if (next != _confirmPassword.text) {
      setState(() => _passwordError =
          AppLocale.tr('两次输入的新密码不一致', 'Passwords do not match'));
      return;
    }
    final confirmed = await _confirm(
      title: hasCustomPassword
          ? AppLocale.tr('修改密码', 'Change Password')
          : AppLocale.tr('设置初始密码', 'Set Initial Password'),
      message: AppLocale.tr(
        '保存后，这个账号在所有设备上的登录都会立即结束，包括当前这台。你需要用企业标识、邮箱和新密码重新登录，接待状态会变为离线。',
        'After saving, all active sessions on every device will be signed out. Sign in again using your Workspace Slug, email, and new password.',
      ),
      confirmLabel: AppLocale.tr('确认保存', 'Confirm'),
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _savingPassword = true;
      _passwordError = null;
    });
    try {
      await widget.session.api.changePassword(
        currentPassword: hasCustomPassword ? current : '',
        newPassword: next,
      );
      if (!mounted) {
        return;
      }
      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();
      // 服务端已作废全部会话。这里再清本机登录，避免停在一张已失效的页面上。
      await widget.session.logout();
    } on ApiException catch (failure) {
      if (mounted) {
        setState(() => _passwordError = failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _savingPassword = false);
      }
    }
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
    String? helperText,
    List<String>? autofillHints,
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      enabled: !_savingPassword,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: autofillHints,
      textInputAction: action,
      keyboardType: TextInputType.visiblePassword,
      onSubmitted: onSubmitted,
      decoration: _field(
        label,
        helperText: helperText,
        prefixIcon: Icons.lock_outline,
        suffixIcon: IconButton(
          tooltip: obscure ? '显示此密码' : '隐藏此密码',
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: _savingPassword ? null : onToggle,
        ),
      ),
    );
  }

  void _toast(String message) {
    showDeskNotice(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    return Scaffold(
      backgroundColor:
          dark ? theme.scaffoldBackgroundColor : const Color(0xFFF6F6FF),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.session, AppLocale.current]),
        builder: (context, _) {
          final session = widget.session;
          final agent = session.agent;
          final presence = agent?.presence ?? 'ONLINE';

          final subscription = session.subscription;
          final slug = session.tenant?.slug ?? '';
          final hasCustomPassword = agent?.hasCustomPassword ?? true;
          final authLabel = (agent?.authMethod.toUpperCase() == 'GOOGLE')
              ? 'Google'
              : AppLocale.tr('账号密码', 'Password');
          final planCode = asNullableString(subscription?['plan']) ?? 'TRIAL';
          final expiryDate = asDate(subscription?['serviceEndsAt']) ??
              asDate(subscription?['trialEndsAt']);

          final profileAndSecurityCard = WorkspaceCard(
            title: AppLocale.tr('我的账户与安全', 'My Account & Security'),
            icon: Icons.person_outline_rounded,
            glyph: KeenChatGlyph.profile,
            palette: KeenChatIconPalettes.inbox,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppLocale.tr('显示名称', 'Display Name'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _displayName,
                        enabled: !_savingName,
                        decoration: _field('客户与同事看到的名字'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: LuminousGradientButton(
                        label: _savingName ? '保存中…' : '保存名称',
                        icon: Icons.check_rounded,
                        loading: _savingName,
                        compact: true,
                        onPressed: _savingName ? null : _saveName,
                      ),
                    ),
                  ],
                ),
                if (_nameError != null) _ErrorText(_nameError!),
                const SizedBox(height: 14),
                Divider(height: 1, color: scheme.outlineVariant.withAlpha(140)),
                const SizedBox(height: 10),
                _InfoRow(
                    label: AppLocale.tr('绑定邮箱', 'Bound Email'),
                    value: agent?.email ?? '—'),
                _InfoRow(
                    label: AppLocale.tr('登录方式', 'Auth Method'),
                    value: authLabel),
                _InfoRow(
                    label: AppLocale.tr('注册时间', 'Created At'),
                    value: _formatShortDate(
                        agent?.createdAt ?? session.tenant?.createdAt)),
                _InfoRow(
                    label: AppLocale.tr('所属企业', 'Workspace'),
                    value: session.tenant?.name ?? '—'),
                _InfoRow(
                    label: AppLocale.tr('当前角色', 'Role'),
                    value: _roleLabel(agent?.role ?? '')),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  decoration: BoxDecoration(
                    color: dark
                        ? scheme.surfaceContainerHighest.withAlpha(70)
                        : const Color(0xFFF2F3FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: const Color(0xFF701CEB).withAlpha(60)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppLocale.tr(
                                      '企业标识（Workspace Slug）', 'Workspace Slug'),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF641BCF),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                SelectableText(
                                  slug.isEmpty ? '—' : slug,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: slug.isEmpty
                                ? null
                                : () => _copyTenantSlug(slug),
                            icon: const Icon(Icons.copy_rounded, size: 15),
                            label: Text(AppLocale.tr('一键复制', 'Copy')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppLocale.tr(
                          '使用账号密码登录时，需在登录页填写此「企业标识」+ 绑定邮箱 + 密码。',
                          'When signing in with password, enter this Workspace Slug + bound email + password.',
                        ),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                if (subscription != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: dark
                          ? scheme.surfaceContainerHighest.withAlpha(55)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: scheme.outlineVariant.withAlpha(120)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _planDisplayName(planCode),
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${AppLocale.tr('到期', 'Expires')}: ${_formatShortDate(expiryDate)}',
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _QuotaProgressRow(
                          label: AppLocale.tr('坐席数量', 'Seats'),
                          used: asInt(subscription['usedSeats']),
                          limit: asInt(subscription['seatLimit']),
                        ),
                        _QuotaProgressRow(
                          label: AppLocale.tr('本月消息额度', 'Monthly Messages'),
                          used: asInt(subscription['usedMessages']),
                          limit: asInt(subscription['monthlyMessageLimit']),
                        ),
                        _QuotaProgressRow(
                          label: AppLocale.tr('本月 AI 回复', 'Monthly AI Replies'),
                          used: asInt(subscription['usedAi']),
                          limit: asInt(subscription['monthlyAiLimit']),
                        ),
                        _QuotaProgressRow(
                          label: AppLocale.tr('客服入口数', 'Inboxes'),
                          used: asInt(subscription['usedInboxes']),
                          limit: asInt(subscription['inboxLimit']),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: Container(
                    decoration: BoxDecoration(
                      color: dark
                          ? scheme.surfaceContainerHighest.withAlpha(55)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: scheme.outlineVariant.withAlpha(120),
                      ),
                    ),
                    child: Material(
                        type: MaterialType.transparency,
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 2),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          title: Text(
                            '查看已分配客服入口与连接参数（${session.inboxes.length}）',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          children: [
                            if (session.inboxes.isEmpty)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '暂无已加入的客服入口',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            for (final inbox in session.inboxes)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: KeenChatColorBadge(
                                  icon: inbox.aiEnabled
                                      ? Icons.smart_toy_outlined
                                      : Icons.inbox_outlined,
                                  glyph: inbox.aiEnabled
                                      ? KeenChatGlyph.automation
                                      : KeenChatGlyph.channels,
                                  palette: inbox.aiEnabled
                                      ? KeenChatIconPalettes.ai
                                      : KeenChatIconPalettes.channels,
                                  size: 28,
                                  radius: 8,
                                  elevated: false,
                                ),
                                title: Text(inbox.name),
                                subtitle: Text(
                                  '标识 ${inbox.publicKey}'
                                  '${inbox.autoAssign ? (inbox.autoAccept ? ' · 自动分配并接单' : ' · 自动分配（仍需点接单）') : ' · 人工领取'}'
                                  '${inbox.aiEnabled ? ' · AI 已开启' : ''}',
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 8),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  session.agent?.role == 'SUPERVISOR'
                                      ? '要改「分配后自动接单」：打开「企业管理 → 客服入口」，点对应入口编辑。'
                                      : '「分配后自动接单」由企业主管在「企业管理 → 客服入口」中配置。',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            Divider(
                              height: 1,
                              color: scheme.outlineVariant.withAlpha(120),
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                                label: '企业标识',
                                value: session.tenant?.slug ?? '—'),
                            _InfoRow(
                                label: '企业 ID',
                                value: session.tenant?.id ?? '—'),
                            _InfoRow(label: '服务器', value: session.serverHint),
                          ],
                        )),
                  ),
                ),
                const SizedBox(height: 10),
                Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: Container(
                    decoration: BoxDecoration(
                      color: dark
                          ? scheme.surfaceContainerHighest.withAlpha(55)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: scheme.outlineVariant.withAlpha(120),
                      ),
                    ),
                    child: Material(
                        type: MaterialType.transparency,
                        child: ExpansionTile(
                          initiallyExpanded: _passwordExpanded ||
                              _passwordError != null ||
                              _savingPassword,
                          onExpansionChanged: (v) =>
                              setState(() => _passwordExpanded = v),
                          tilePadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 2),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(12, 4, 12, 14),
                          leading: const KeenChatColorBadge(
                            icon: Icons.lock_outline,
                            palette: KeenChatIconPalettes.enterprise,
                            size: 28,
                            iconSize: 15,
                            radius: 8,
                            elevated: false,
                          ),
                          title: Text(
                            hasCustomPassword
                                ? AppLocale.tr('修改登录密码', 'Change Password')
                                : AppLocale.tr(
                                    '设置初始登录密码', 'Set Initial Password'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            hasCustomPassword
                                ? AppLocale.tr('修改后需在当前设备及所有已登录设备重新登录',
                                    'All devices will require re-login after change')
                                : AppLocale.tr('Google 快捷注册账号可直接设置初始密码，无需旧密码',
                                    'Google-registered account: set password without an old password'),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          children: [
                            _SecurityNote(
                              icon: Icons.shield_outlined,
                              message: hasCustomPassword
                                  ? AppLocale.tr(
                                      '修改后，这个账号在所有设备上的登录都会立即结束，包括当前这台。你需要用新密码重新登录，接待状态会变为离线。',
                                      'After changing, all sessions will be signed out and you must sign in again.',
                                    )
                                  : AppLocale.tr(
                                      '设置初始密码后，您既可继续使用 Google 一键登录，也可在登录页填写企业标识、邮箱与新密码登录。保存后需重新登录。',
                                      'Once set, you can sign in with Workspace Slug + email + password or continue with Google.',
                                    ),
                            ),
                            const SizedBox(height: 10),
                            AutofillGroup(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (hasCustomPassword) ...[
                                    _passwordField(
                                      controller: _currentPassword,
                                      label: AppLocale.tr(
                                          '当前密码', 'Current Password'),
                                      obscure: _obscureCurrent,
                                      autofillHints: const [
                                        AutofillHints.password
                                      ],
                                      onToggle: () => setState(() =>
                                          _obscureCurrent = !_obscureCurrent),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  _passwordField(
                                    controller: _newPassword,
                                    label: AppLocale.tr('新密码', 'New Password'),
                                    helperText: AppLocale.tr(
                                        '至少 8 位', 'At least 8 characters'),
                                    obscure: _obscureNew,
                                    autofillHints: const [
                                      AutofillHints.newPassword
                                    ],
                                    onToggle: () => setState(
                                        () => _obscureNew = !_obscureNew),
                                  ),
                                  const SizedBox(height: 10),
                                  _passwordField(
                                    controller: _confirmPassword,
                                    label: AppLocale.tr(
                                        '确认新密码', 'Confirm New Password'),
                                    obscure: _obscureConfirm,
                                    autofillHints: const [
                                      AutofillHints.newPassword
                                    ],
                                    action: TextInputAction.done,
                                    onSubmitted: (_) {
                                      if (!_savingPassword) _savePassword();
                                    },
                                    onToggle: () => setState(() =>
                                        _obscureConfirm = !_obscureConfirm),
                                  ),
                                ],
                              ),
                            ),
                            if (_passwordError != null)
                              _ErrorText(_passwordError!),
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: LuminousGradientButton(
                                label: _savingPassword
                                    ? AppLocale.tr('正在保存…', 'Saving…')
                                    : (hasCustomPassword
                                        ? AppLocale.tr(
                                            '修改密码并重新登录', 'Update Password')
                                        : AppLocale.tr(
                                            '设置初始密码并重新登录', 'Set Password')),
                                icon: Icons.lock_reset,
                                loading: _savingPassword,
                                compact: true,
                                onPressed:
                                    _savingPassword ? null : _savePassword,
                              ),
                            ),
                          ],
                        )),
                  ),
                ),
              ],
            ),
          );

          final languageAndAlertCard = WorkspaceCard(
            title: AppLocale.tr('消息提醒与通知', 'Notifications & Alerts'),
            icon: Icons.notifications_active_outlined,
            glyph: KeenChatGlyph.bellInbox,
            palette: KeenChatIconPalettes.overview,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(AppLocale.tr('界面语言', 'Language')),
                        const LanguageSwitchButton(),
                      ]),
                  const Divider(height: 24),
                  messageAlertSettings(
                    api: widget.session.api,
                    onTestInAppPush: widget.workbench == null
                        ? null
                        : () => widget.workbench!.previewInAppPush(),
                    frameless: true,
                  )
                ]),
          );

          final versionAndSupportCard = WorkspaceCard(
            title: AppLocale.tr('版本更新与帮助支持', 'Updates & Support'),
            icon: Icons.headset_mic_outlined,
            glyph: KeenChatGlyph.knowledge,
            palette: KeenChatIconPalettes.knowledge,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '当前版本 $_versionLabel',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (runningOnAndroid || runningOnDesktopClient)
                      FilledButton.tonalIcon(
                        onPressed: _checkingUpdate ? null : _checkAndroidUpdate,
                        icon: _checkingUpdate
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.system_update_rounded, size: 16),
                        label: Text(_checkingUpdate ? '检查中…' : '检查更新'),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  runningOnAndroid
                      ? '安卓安装包会对照服务器发行清单检查更新；有新版本时在应用内下载安装。'
                      : (runningOnDesktopClient
                          ? '桌面客户端启动后自动对照服务器发行清单检测新版本，也可随时手动检查更新。'
                          : '网页有新版本时会提示立即更新，无需重新添加桌面图标。'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (kIsWeb) ...[
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: dark
                          ? scheme.surfaceContainerHighest.withAlpha(55)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: scheme.outlineVariant.withAlpha(120),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: PwaPanel(
                      api: widget.session.api,
                      settingsOnly: true,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Divider(height: 1, color: scheme.outlineVariant.withAlpha(140)),
                const SizedBox(height: 12),
                Text(
                  '账号停用和重置密码，请先联系本企业客服主管；席位、套餐或技术支持请联系 KeenChat。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    LuminousActionPill(
                      label: '联系技术支持',
                      icon: Icons.headset_mic_outlined,
                      compact: true,
                      onPressed: () => openPlatformSupport(
                        context,
                        origin: session.api.server,
                        displayName: supportVisitorLabel(
                          tenantName: session.tenant?.name ?? '',
                          role: agent?.role ?? '',
                          displayName: agent?.displayName ?? '',
                        ),
                        subject: '工作台帮助',
                      ),
                    ),
                    LuminousActionPill(
                      label: '帮助文档',
                      icon: Icons.menu_book_outlined,
                      trailingBadge:
                          const LuminousArrowBadge.external(size: 18),
                      compact: true,
                      onPressed: () async {
                        final origin = resolveSupportOrigin(session.api.server);
                        if (origin.isEmpty) return;
                        final help = Uri.parse(
                            '${origin.replaceAll(RegExp(r'/+$'), '')}/website/help.html');
                        await launchUrl(help,
                            mode: LaunchMode.externalApplication);
                      },
                    ),
                    LuminousActionPill(
                      label: '下载客户端',
                      icon: Icons.download_outlined,
                      leadingWidget:
                          const KeenChat3dMobileDownloadBadge(size: 18),
                      trailingBadge:
                          const LuminousArrowBadge.download(size: 18),
                      compact: true,
                      onPressed: () async {
                        if (canOpenWebsite) {
                          openDownloads();
                          return;
                        }
                        final uri = Uri.parse(widget.session.api.server)
                            .resolve('/downloads/');
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      },
                    ),
                  ],
                ),
              ],
            ),
          );

          return LayoutBuilder(builder: (context, c) {
            final twoCol = c.maxWidth >= 920;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                16 + (canPop ? MediaQuery.paddingOf(context).top : 0),
                20,
                28,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 顶部个人身份、接待状态与唯一退出登录控制条。
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color:
                          dark ? scheme.surface : Colors.white.withAlpha(240),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: dark
                            ? scheme.outlineVariant
                            : const Color(0xFFE6E4F6),
                      ),
                      boxShadow: dark
                          ? null
                          : const [
                              BoxShadow(
                                color: Color(0x14635BFF),
                                blurRadius: 20,
                                offset: Offset(0, 6),
                              ),
                            ],
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 14,
                      runSpacing: 12,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canPop) ...[
                              IconButton(
                                tooltip: AppLocale.tr('返回', 'Back'),
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                                icon: const Icon(Icons.arrow_back_rounded,
                                    size: 20),
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (agent?.avatarUrl.isNotEmpty == true)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: Image.network(
                                  agent!.avatarUrl,
                                  width: 42,
                                  height: 42,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, __, ___) =>
                                      const KeenChatColorBadge(
                                    icon: Icons.person_outline_rounded,
                                    glyph: KeenChatGlyph.profile,
                                    palette: KeenChatIconPalettes.settings,
                                    size: 42,
                                  ),
                                ),
                              )
                            else
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF701CEB),
                                      Color(0xFF7928CA),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(13),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x0B635BFF),
                                      blurRadius: 12,
                                      offset: Offset(0, 4),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  (agent?.displayName.isNotEmpty == true)
                                      ? agent!.displayName.characters.first
                                          .toUpperCase()
                                      : 'A',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 12),
                            Flexible(
                                child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      agent?.displayName.isNotEmpty == true
                                          ? agent!.displayName
                                          : '个人设置',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? const Color(0xFF283148)
                                            : const Color(0xFFEEF2FF),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        _roleLabel(agent?.role ?? ''),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: dark
                                              ? const Color(0xFFA5B4FC)
                                              : const Color(0xFF641BCF),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    PlanTierRankBadge(
                                      plan: planCode,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${agent?.email ?? '—'} · ${session.tenant?.name ?? '—'}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            )),
                          ],
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            _PresenceSegmentedControl(
                              value: presence,
                              busy: _settingPresence,
                              onChanged: _setPresence,
                            ),
                            LuminousActionPill(
                              label: AppLocale.tr('退出登录', 'Sign Out'),
                              icon: Icons.logout_rounded,
                              danger: true,
                              onPressed: _confirmSignOut,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      _presenceHint(session),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (twoCol)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            children: [
                              profileAndSecurityCard,
                              const SizedBox(height: 16),
                              _buildMyLogsCard(context, dark, scheme),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 6,
                          child: Column(
                            children: [
                              languageAndAlertCard,
                              const SizedBox(height: 16),
                              versionAndSupportCard,
                            ],
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        profileAndSecurityCard,
                        const SizedBox(height: 14),
                        _buildMyLogsCard(context, dark, scheme),
                        const SizedBox(height: 14),
                        languageAndAlertCard,
                        const SizedBox(height: 14),
                        versionAndSupportCard,
                      ],
                    ),
                ],
              ),
            );
          });
        },
      ),
    );
  }

  /// 构建本人近期操作日志卡片（展示最近 10 条中文操作记录）。
  Widget _buildMyLogsCard(
    BuildContext context,
    bool dark,
    ColorScheme scheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? scheme.surface : Colors.white.withAlpha(245),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark ? scheme.outlineVariant : const Color(0xFFE6E4F6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                AppLocale.tr('本人近期操作日志（近 10 条）', 'My Recent Activity'),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              TextButton.icon(
                onPressed: _loadingMyLogs ? null : _loadMyLogs,
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: Text(AppLocale.tr('刷新', 'Refresh')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loadingMyLogs && _myLogs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_myLogs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  AppLocale.tr('暂无近期操作记录', 'No recent activity'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < _myLogs.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: scheme.outlineVariant.withAlpha(110),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF283148)
                                : const Color(0xFFF2F3FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${_myLogs[i]['actionLabel'] ?? '工作台操作'}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: dark
                                  ? const Color(0xFFA5B4FC)
                                  : const Color(0xFF641BCF),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_myLogs[i]['summary'] ?? '-'}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                () {
                                  final raw = _myLogs[i]['createdAt'];
                                  final dt = raw == null
                                      ? null
                                      : DateTime.tryParse('$raw');
                                  final t = dt == null ? '-' : beijingTime(dt);
                                  final ip = '${_myLogs[i]['ip'] ?? ''}'.trim();
                                  return ip.isEmpty ? t : '$t · $ip';
                                }(),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _setPresence(String value) async {
    setState(() => _settingPresence = true);
    try {
      await widget.session.setPresence(value);
    } catch (e) {
      if (mounted) _toast('更新状态失败：$e');
    } finally {
      if (mounted) setState(() => _settingPresence = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    )
                  : null,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await _confirm(
      title: '退出登录',
      message: '只结束本机这次登录，其他设备保持登录。'
          '你的接待状态会变为离线，未结束的会话仍保留在服务端。',
      confirmLabel: '退出登录',
      destructive: true,
    );
    if (confirmed) {
      await widget.session.logout();
    }
  }

  /// 按已加入入口的 autoAccept 说明当前是否还要点「开始接待」。
  String _presenceHint(SessionController session) {
    final inboxes = session.inboxes;
    if (inboxes.isEmpty) {
      return '在线时可被分配新会话。离开或离线后不再自动分配，已接待的会话保留。';
    }
    final allAutoAccept =
        inboxes.every((inbox) => inbox.autoAssign && inbox.autoAccept);
    if (allAutoAccept) {
      return '在线时系统会自动分单；打开待接待会话也会自动接入，可直接回复。离开或离线后不再自动分配，已接待的会话保留。';
    }
    return '在线时可收到新会话分配；若入口未开「分配后自动接单」，打开会话后仍需点一次接单。离开或离线后不再自动分配，已接待的会话保留。';
  }

  static String _roleLabel(String role) => switch (role) {
        'SUPERVISOR' => '客服主管',
        'AGENT' => '客服坐席',
        _ => role.isEmpty ? '—' : role,
      };
}

/// 无黑闪接待状态胶囊分段切换器（在线 / 离开 / 离线）。
class _PresenceSegmentedControl extends StatelessWidget {
  /// 创建一个接待状态胶囊切换器。
  const _PresenceSegmentedControl({
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  final String value;
  final bool busy;
  final ValueChanged<String> onChanged;

  static const _items = [
    (code: 'ONLINE', label: '在线', dot: Color(0xFF10B981)),
    (code: 'AWAY', label: '离开', dot: Color(0xFFF59E0B)),
    (code: 'OFFLINE', label: '离线', dot: Color(0xFF68758C)),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Opacity(
      opacity: busy ? 0.6 : 1.0,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1A2236) : const Color(0xFFF1F2FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: dark
                ? scheme.outlineVariant.withAlpha(120)
                : const Color(0xFFE5E8FF),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _items.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              MouseRegion(
                cursor:
                    busy ? SystemMouseCursors.basic : SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: busy || value == _items[i].code
                      ? null
                      : () => onChanged(_items[i].code),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: value == _items[i].code
                          ? (dark ? const Color(0xFF283148) : Colors.white)
                          : (dark
                              ? const Color(0x00283148)
                              : const Color(0x00FFFFFF)),
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: dark
                          ? null
                          : [
                              BoxShadow(
                                color: value == _items[i].code
                                    ? const Color(0x1E635BFF)
                                    : const Color(0x00635BFF),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _items[i].dot,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _items[i].label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: value == _items[i].code
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: value == _items[i].code
                                ? (dark
                                    ? Colors.white
                                    : const Color(0xFF641BCF))
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value.isEmpty ? '—' : value,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecurityNote extends StatelessWidget {
  const _SecurityNote({
    required this.icon,
    required this.message,
    this.danger = false,
  });

  final IconData icon;
  final String message;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = danger ? scheme.error : scheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: tone.withOpacity(.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tone.withOpacity(.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: tone),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    height: 1.45,
                    color: scheme.onSurface,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 单项配额进度条组件，展示已用数量、总上限与彩色进度条。
class _QuotaProgressRow extends StatelessWidget {
  const _QuotaProgressRow({
    required this.label,
    required this.used,
    required this.limit,
  });

  final String label;
  final int used;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio = limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0;
    final tone =
        ratio >= 0.9 ? theme.colorScheme.error : const Color(0xFF701CEB);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: theme.textTheme.labelSmall),
              Text(
                '$used / ${limit >= 9999 ? '∞' : limit}',
                style: theme.textTheme.labelSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: theme.colorScheme.outlineVariant.withAlpha(70),
              valueColor: AlwaysStoppedAnimation<Color>(tone),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
    );
  }
}
