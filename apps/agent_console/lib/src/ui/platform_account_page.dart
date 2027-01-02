import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/console_form_dialog.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/format.dart';

/// 平台运营后台独立双栏「个人中心」正式视图。
///
/// 左侧展示管理员个人档案、角色/来源标签与安全退出按钮；
/// 右侧提供独立登录密码设置/修改表单及本人最近 10 条操作审计日志。
class PlatformAccountPage extends StatefulWidget {
  /// 构造平台个人中心页面。
  const PlatformAccountPage({
    super.key,
    required this.controller,
    this.onSignOut,
  });

  final PlatformController controller;
  final VoidCallback? onSignOut;

  @override
  State<PlatformAccountPage> createState() => _PlatformAccountPageState();
}

class _PlatformAccountPageState extends State<PlatformAccountPage> {
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _logs = const [];
  int _logsPage = 1;
  int _logsPageSize = 10;
  bool _loading = true;
  bool _savingPwd = false;
  String? _error;
  String? _notice;

  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        widget.controller.api.accountProfile(),
        widget.controller.api.accountMyLogs(),
      ]);
      if (mounted) {
        setState(() {
          _profile = Map<String, dynamic>.from(results[0] as Map);
          _logs = List<Map<String, dynamic>>.from(results[1] as List);
          _logsPage = KsTablePagination.clampPage(_logsPage, _logs.length, _logsPageSize);
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '读取个人档案失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _hasCustomPassword => _profile?['hasCustomPassword'] != false;

  String _fmtIso(dynamic raw) {
    if (raw == null) return '当前会话';
    final dt = DateTime.tryParse('$raw');
    if (dt == null) return '-';
    return beijingTime(dt);
  }

  String _sourceLabel(String src) => switch (src) {
        'sso_whitelist' => 'Google 白名单主号',
        'admin_created' => '超级管理员创建',
        'register' => '自主注册审批',
        _ => '系统内置账号',
      };

  Future<void> _savePassword() async {
    setState(() {
      _error = null;
      _notice = null;
    });
    if (_hasCustomPassword && _current.text.isEmpty) {
      setState(() => _error = '请输入当前原密码');
      return;
    }
    if (_next.text.length < 8) {
      setState(() => _error = '新密码长度不能少于 8 位');
      return;
    }
    if (_next.text != _confirm.text) {
      setState(() => _error = '两次输入的新密码不一致');
      return;
    }
    setState(() => _savingPwd = true);
    try {
      await widget.controller.api.changePassword(_current.text, _next.text);
      _current.clear();
      _next.clear();
      _confirm.clear();
      if (mounted) {
        setState(() => _notice = '独立登录密码已更新，现可使用账号密码或 Google 登录');
      }
      await _loadAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '更新密码失败：$e');
    } finally {
      if (mounted) setState(() => _savingPwd = false);
    }
  }

  /// 弹窗二次确认并退出当前平台管理员登录态。
  Future<void> _confirmSignOut() async {
    if (widget.onSignOut != null) {
      widget.onSignOut!();
      return;
    }
    final confirmed = await showLuminousConfirmDialog(
      context: context,
      title: '退出平台控制台',
      message: '退出后将清除当前会话并返回登录页，可随时使用账号密码或 Google 重新登录。',
      confirmLabel: '确认退出',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (confirmed == true) {
      await widget.controller.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (_profile?['displayName'] ?? widget.controller.operatorName).toString();
    final email = (_profile?['email'] ?? widget.controller.operatorEmail).toString();
    final avatar = (_profile?['avatarUrl'] ?? widget.controller.operatorAvatarUrl).toString();
    final role = (_profile?['role'] ?? (widget.controller.isSuperAdmin ? 'SUPER_ADMIN' : 'ADMIN')).toString();
    final source = (_profile?['source'] ?? 'sso_whitelist').toString();

    final leftCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E4F6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (avatar.isNotEmpty)
                ClipOval(
                  child: Image.network(
                    avatar,
                    width: 54,
                    height: 54,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _AvatarFallback(name: name),
                  ),
                )
              else
                _AvatarFallback(name: name),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF131B2E),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      email.isEmpty ? '正在加载…' : email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _MiniTag(
                          label: role == 'SUPER_ADMIN' ? '超级管理员' : '管理员',
                          bg: const Color(0xFFF2EFFF),
                          fg: const Color(0xFF641BCF),
                        ),
                        _MiniTag(
                          label: _sourceLabel(source),
                          bg: const Color(0xFFF1F5F9),
                          fg: const Color(0xFF475569),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFEEF1FA)),
          const SizedBox(height: 14),
          const _MetaRow(label: '所属范围', value: 'KeenChat 平台全局（不隶属单一企业）'),
          const SizedBox(height: 10),
          _MetaRow(label: '登录账号', value: email.isEmpty ? '-' : email),
          const SizedBox(height: 10),
          _MetaRow(
            label: '独立密码',
            value: _hasCustomPassword ? '已设置' : '尚未设置（可右侧补设）',
          ),
          const SizedBox(height: 10),
          _MetaRow(label: '最近登录', value: _fmtIso(_profile?['lastLoginAt'])),
          const SizedBox(height: 10),
          _MetaRow(label: '建档时间', value: _fmtIso(_profile?['createdAt'])),
          const SizedBox(height: 18),
          LuminousActionPill(
            label: '退出当前登录',
            icon: Icons.logout_rounded,
            danger: true,
            onPressed: _confirmSignOut,
          ),
        ],
      ),
    );

    final rightCol = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE6E4F6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _hasCustomPassword ? '修改登录密码' : '设置独立登录密码',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF131B2E),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '设置独立密码后，可通过账号或邮箱加密码直接登录，亦可继续使用 Google 快捷登录。',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              if (_hasCustomPassword) ...[
                TextField(
                  controller: _current,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '当前原密码'),
                ),
                const SizedBox(height: 12),
              ],
              ConsoleFormGrid(
                children: [
                  TextField(
                    controller: _next,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: '新密码（至少 8 位）'),
                  ),
                  TextField(
                    controller: _confirm,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: '确认新密码'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _savingPwd ? null : _savePassword,
                child: Text(_savingPwd
                    ? '保存中…'
                    : (_hasCustomPassword ? '更新登录密码' : '保存独立密码')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE6E4F6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  const Text(
                    '本人近期操作日志（近 10 条）',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF131B2E),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _loading ? null : _loadAll,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('刷新'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loading && _logs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (_logs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      '暂无近期操作记录',
                      style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                    ),
                  ),
                )
              else ...[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final currentPage = KsTablePagination.clampPage(
                        _logsPage, _logs.length, _logsPageSize);
                    final pagedLogs = KsTablePagination.slice(
                        _logs, currentPage, _logsPageSize);
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(minWidth: constraints.maxWidth),
                        child: DataTable(
                          headingRowHeight: 38,
                          dataRowMinHeight: 42,
                          dataRowMaxHeight: 52,
                          columns: const [
                            DataColumn(label: Text('操作时间')),
                            DataColumn(label: Text('操作类型')),
                            DataColumn(label: Text('详情说明')),
                            DataColumn(label: Text('来源 IP')),
                          ],
                          rows: [
                            for (final log in pagedLogs)
                              DataRow(
                                cells: [
                                  DataCell(Text(_fmtIso(log['createdAt']),
                                      style: const TextStyle(fontSize: 12))),
                                  DataCell(_MiniTag(
                                    label: '${log['actionLabel'] ?? '系统操作'}',
                                    bg: const Color(0xFFF2F3FF),
                                    fg: const Color(0xFF641BCF),
                                  )),
                                  DataCell(Text('${log['summary'] ?? '-'}',
                                      style: const TextStyle(fontSize: 12.5))),
                                  DataCell(Text('${log['ip'] ?? '-'}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B)))),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (_logs.length > 10)
                  KsTablePagination(
                    total: _logs.length,
                    page: KsTablePagination.clampPage(
                        _logsPage, _logs.length, _logsPageSize),
                    pageSize: _logsPageSize,
                    pageSizeOptions: const [10, 20, 50, 100],
                    loading: _loading,
                    onPageChanged: (p) => setState(() => _logsPage = p),
                    onPageSizeChanged: (s) => setState(() {
                      _logsPageSize = s;
                      _logsPage = 1;
                    }),
                  ),
              ],
            ],
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= 900;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECDD3)),
                  ),
                  child: Text(_error!,
                      style: const TextStyle(color: Color(0xFFBE123C), fontSize: 13)),
                ),
              if (_notice != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(_notice!,
                      style: const TextStyle(
                          color: Color(0xFF047857),
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
              if (twoCol)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 340, child: leftCard),
                    const SizedBox(width: 16),
                    Expanded(child: rightCol),
                  ],
                )
              else ...[
                leftCard,
                const SizedBox(height: 14),
                rightCol,
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'A';
    return Container(
      width: 54,
      height: 54,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFF701CEB), Color(0xFF7928CA)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF131B2E),
            ),
          ),
        ),
      ],
    );
  }
}
