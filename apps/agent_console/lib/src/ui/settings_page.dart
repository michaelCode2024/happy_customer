import 'dart:async';

import 'package:tongyu_agent_console/src/ui/platform_support.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'pwa_panel.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/message_alert_web.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/app_platform.dart';
import 'package:tongyu_agent_console/src/util/app_update.dart';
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

  int _settingsTab = 0;
  bool _settingPresence = false;
  bool _savingName = false;
  bool _savingPassword = false;
  bool _checkingUpdate = false;
  String _versionLabel = '读取中…';
  String? _nameError;
  String? _passwordError;
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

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
  }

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
    final current = _currentPassword.text;
    final next = _newPassword.text;
    if (current.isEmpty || next.isEmpty) {
      setState(() => _passwordError = '请填写当前密码与新密码');
      return;
    }
    if (next.length < 8) {
      // Matches the server's own floor; failing here saves a round trip.
      setState(() => _passwordError = '新密码至少 8 位');
      return;
    }
    if (next == current) {
      setState(() => _passwordError = '新密码不能与当前密码相同');
      return;
    }
    if (next != _confirmPassword.text) {
      setState(() => _passwordError = '两次输入的新密码不一致');
      return;
    }
    final confirmed = await _confirm(
      title: '修改密码',
      message: '修改后，这个账号在所有设备上的登录都会立即结束，包括当前这台。'
          '你需要用新密码重新登录，接待状态会变为离线。',
      confirmLabel: '确认修改',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _savingPassword = true;
      _passwordError = null;
    });
    try {
      await widget.session.api.changePassword(
        currentPassword: current,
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
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).scaffoldBackgroundColor
          : const Color(0xFFFAF8FF),
      body: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          final session = widget.session;
          final agent = session.agent;
          final sections = <String, Widget>{
            'account': _Section(
              title: '个人资料',
              children: <Widget>[
                _InfoRow(label: '登录用户名', value: agent?.email ?? '—'),
                _InfoRow(label: '企业', value: session.tenant?.name ?? '—'),
                _InfoRow(label: '角色', value: _roleLabel(agent?.role ?? '')),
                Material(
                  color: Colors.transparent,
                  child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('查看企业与连接信息',
                          style: TextStyle(fontSize: 13)),
                      children: [
                        _InfoRow(
                            label: '企业标识', value: session.tenant?.slug ?? '—'),
                        _InfoRow(
                            label: '企业 ID', value: session.tenant?.id ?? '—'),
                        _InfoRow(label: '服务器', value: session.serverHint),
                      ]),
                ),
              ],
            ),
            'presence': _Section(
              title: '我的状态',
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'ONLINE',
                        label: Text('在线'),
                        icon: Icon(Icons.check_circle_outline, size: 16),
                      ),
                      ButtonSegment<String>(
                        value: 'AWAY',
                        label: Text('离开'),
                        icon: Icon(Icons.schedule_outlined, size: 16),
                      ),
                      ButtonSegment<String>(
                        value: 'OFFLINE',
                        label: Text('离线'),
                        icon: Icon(Icons.do_not_disturb_on_outlined, size: 16),
                      ),
                    ],
                    selected: <String>{agent?.presence ?? 'ONLINE'},
                    onSelectionChanged: _settingPresence
                        ? null
                        : (selection) => _setPresence(selection.first),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _presenceHint(session),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            'name': _Section(
              title: '显示名称',
              children: <Widget>[
                TextField(
                  controller: _displayName,
                  enabled: !_savingName,
                  decoration: _field('客户与同事看到的名字'),
                ),
                if (_nameError != null) _ErrorText(_nameError!),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: _savingName ? null : _saveName,
                    child: _savingName
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('保存名称'),
                  ),
                ),
              ],
            ),
            'password': _Section(
              title: '修改密码',
              children: <Widget>[
                const _SecurityNote(
                  icon: Icons.shield_outlined,
                  message: '修改后，这个账号在所有设备上的登录都会立即结束，包括当前这台。'
                      '你需要用新密码重新登录，接待状态会变为离线。',
                ),
                AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _passwordField(
                        controller: _currentPassword,
                        label: '当前密码',
                        obscure: _obscureCurrent,
                        autofillHints: const [AutofillHints.password],
                        onToggle: () =>
                            setState(() => _obscureCurrent = !_obscureCurrent),
                      ),
                      const SizedBox(height: 10),
                      _passwordField(
                        controller: _newPassword,
                        label: '新密码',
                        helperText: '至少 8 位，且不能与当前密码相同',
                        obscure: _obscureNew,
                        autofillHints: const [AutofillHints.newPassword],
                        onToggle: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                      const SizedBox(height: 10),
                      _passwordField(
                        controller: _confirmPassword,
                        label: '确认新密码',
                        obscure: _obscureConfirm,
                        autofillHints: const [AutofillHints.newPassword],
                        action: TextInputAction.done,
                        onSubmitted: (_) {
                          if (!_savingPassword) _savePassword();
                        },
                        onToggle: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                    ],
                  ),
                ),
                if (_passwordError != null) _ErrorText(_passwordError!),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _savingPassword ? null : _savePassword,
                    icon: _savingPassword
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.lock_reset, size: 18),
                    label: Text(_savingPassword ? '正在修改…' : '修改密码并重新登录'),
                  ),
                ),
              ],
            ),
            'inboxes': _Section(
              title: '我的客服入口',
              children: <Widget>[
                if (session.inboxes.isEmpty)
                  Text(
                    '暂无已加入的客服入口',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
                      size: 30,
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
                if (session.agent?.role == 'SUPERVISOR')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '要改「分配后自动接单」：打开「企业管理 → 客服入口」，点对应入口编辑。',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '「分配后自动接单」由企业主管在「企业管理 → 客服入口」中配置。',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            'appearance': _Section(
              title: AppLocale.tr('外观与语言', 'Appearance & Language'),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '当前为浅色模式',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppLocale.tr('界面语言', 'Interface Language'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const LanguageInlineSelector(),
              ],
            ),
            'signout': _Section(
              title: '退出当前设备',
              children: <Widget>[
                const _SecurityNote(
                  icon: Icons.logout,
                  danger: true,
                  message: '退出只结束本机这次登录，其他设备不受影响。'
                      '接待状态会变为离线，未结束的会话仍保留。再次进入需要重新输入密码。',
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError,
                    ),
                    onPressed: _confirmSignOut,
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('退出登录'),
                  ),
                ),
              ],
            ),
            'notifications': messageAlertSettings(
                api: widget.session.api,
                onTestInAppPush: widget.workbench == null
                    ? null
                    : () => widget.workbench!.previewInAppPush()),
            'version': _VersionCard(
              versionLabel: _versionLabel,
              checking: _checkingUpdate,
              showAndroidCheck: runningOnAndroid,
              onCheckUpdate: _checkAndroidUpdate,
              onOpenDownloads: () async {
                if (canOpenWebsite) {
                  openDownloads();
                  return;
                }
                final uri =
                    Uri.parse(widget.session.api.server).resolve('/downloads/');
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
            ),
            'support': _Section(
              title: '帮助与支持',
              children: <Widget>[
                const Text(
                  '账号停用和重置密码，请先联系本企业客服主管。席位、套餐，或主管自己无法处理的问题，联系KeenChat 技术支持。',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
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
                    icon: const Icon(Icons.headset_mic_outlined, size: 18),
                    label: const Text('联系KeenChat 技术支持'),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () async {
                      final origin = resolveSupportOrigin(session.api.server);
                      if (origin.isEmpty) return;
                      final help = Uri.parse(
                          '${origin.replaceAll(RegExp(r'/+$'), '')}/website/help.html');
                      await launchUrl(help,
                          mode: LaunchMode.externalApplication);
                    },
                    child: const Text('查看帮助文档'),
                  ),
                ),
              ],
            ),
          };
          // 合并原 5 项左侧子菜单为 3 个胶囊分组（0=个人资料与安全, 1=外观与通知, 2=帮助与支持）。
          final activeTab = _settingsTab.clamp(0, 2);
          const tabSpecs = [
            (
              label: '个人资料与安全',
              icon: Icons.person_outline_rounded,
              glyph: KeenChatGlyph.profile,
              palette: KeenChatIconPalettes.inbox,
            ),
            (
              label: '外观与通知',
              icon: Icons.tune_rounded,
              glyph: KeenChatGlyph.settings,
              palette: KeenChatIconPalettes.overview,
            ),
            (
              label: '帮助与支持',
              icon: Icons.headset_mic_outlined,
              glyph: KeenChatGlyph.knowledge,
              palette: KeenChatIconPalettes.knowledge,
            ),
          ];
          return LayoutBuilder(builder: (context, c) {
            // 宽屏下「个人资料与安全」采用左 7 右 5 双栏布局，窄屏自动堆叠。
            final twoCol = c.maxWidth >= 900;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 顶部磨砂控制条：展示个人身份、角色标识与退出登录入口。
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(235),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E7FF)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x16635BFF),
                              blurRadius: 24,
                              offset: Offset(0, 8),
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
                                const KeenChatColorBadge(
                                  icon: Icons.settings_outlined,
                                  glyph: KeenChatGlyph.settings,
                                  palette: KeenChatIconPalettes.settings,
                                  size: 40,
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          '个人设置',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEEF2FF),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            _roleLabel(agent?.role ?? ''),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF4F46E5),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${agent?.displayName ?? '未命名'} · ${agent?.email ?? '—'}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            OutlinedButton.icon(
                              onPressed: _confirmSignOut,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFE11D48),
                                backgroundColor: const Color(0xFFFFF1F2),
                                side:
                                    const BorderSide(color: Color(0xFFFECDD3)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                              ),
                              icon: const Icon(Icons.logout_rounded, size: 16),
                              label: const Text('退出登录',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 彩色微立体图标胶囊切换条，与自动回复、知识库及企业管理保持一致。
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F2FF),
                              borderRadius: BorderRadius.circular(16),
                              border:
                                  Border.all(color: const Color(0xFFE5E8FF)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < tabSpecs.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 4),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        setState(() => _settingsTab = i),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: activeTab == i
                                            ? Colors.white
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: activeTab == i
                                            ? const [
                                                BoxShadow(
                                                  color: Color(0x22635BFF),
                                                  blurRadius: 8,
                                                  offset: Offset(0, 2),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          KeenChatColorBadge(
                                            icon: tabSpecs[i].icon,
                                            glyph: tabSpecs[i].glyph,
                                            palette: tabSpecs[i].palette,
                                            size: 22,
                                            radius: 6,
                                            elevated: false,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            tabSpecs[i].label,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: activeTab == i
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                              color: activeTab == i
                                                  ? const Color(0xFF4F46E5)
                                                  : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (activeTab == 0)
                        twoCol
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 7,
                                    child: Column(
                                      children: [
                                        sections['account']!,
                                        const SizedBox(height: 14),
                                        sections['presence']!,
                                        const SizedBox(height: 14),
                                        sections['name']!,
                                        const SizedBox(height: 14),
                                        sections['inboxes']!,
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 20),
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      children: [
                                        sections['password']!,
                                        const SizedBox(height: 14),
                                        sections['signout']!,
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  sections['account']!,
                                  const SizedBox(height: 14),
                                  sections['presence']!,
                                  const SizedBox(height: 14),
                                  sections['name']!,
                                  const SizedBox(height: 14),
                                  sections['inboxes']!,
                                  const SizedBox(height: 14),
                                  sections['password']!,
                                  const SizedBox(height: 14),
                                  sections['signout']!,
                                ],
                              )
                      else if (activeTab == 1)
                        Column(
                          children: [
                            PwaPanel(
                                api: widget.session.api, settingsOnly: true),
                            const SizedBox(height: 14),
                            sections['appearance']!,
                            const SizedBox(height: 14),
                            sections['notifications']!,
                            const SizedBox(height: 14),
                            sections['version']!,
                          ],
                        )
                      else
                        sections['support']!,
                      const SizedBox(height: 18),
                      Text(
                        'KeenChat 工作台 · 协议版本 v1',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          });
        },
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

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final compact = c.maxWidth < 600;
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      if (compact) {
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant.withOpacity(0.8)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                children[i],
              ],
            ],
          ),
        );
      }
      return WorkspaceCard(
        title: title,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              children[i],
            ],
          ],
        ),
      );
    });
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

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.versionLabel,
    required this.checking,
    required this.showAndroidCheck,
    required this.onCheckUpdate,
    required this.onOpenDownloads,
  });

  final String versionLabel;
  final bool checking;
  final bool showAndroidCheck;
  final VoidCallback onCheckUpdate;
  final Future<void> Function() onOpenDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text('应用版本',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '当前版本 $versionLabel',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            showAndroidCheck
                ? '安卓安装包会对照服务器发行清单检查更新；有新版本时在应用内下载，完成后打开系统安装。已下载但未安装时，下次进入会直接提示安装。'
                : '网页有新版本时会提示立即更新。手机和电脑都不能选稍后。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (showAndroidCheck)
                FilledButton.tonalIcon(
                  onPressed: checking ? null : onCheckUpdate,
                  icon: checking
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.system_update_rounded, size: 16),
                  label: Text(checking ? '检查中…' : '检查更新'),
                ),
              OutlinedButton.icon(
                onPressed: () => unawaited(onOpenDownloads()),
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('打开下载页'),
              ),
            ],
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
