import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_table_pagination.dart';
import 'package:tongyu_agent_console/src/util/format.dart';

/// 平台超级管理员「账号与审批」专页。
///
/// 支持查看全量管理员账号、按状态筛选、10 条分页、审批新注册申请（通过/驳回）、
/// 直接新建管理员账号、启停账号以及重置密码。
class PlatformAdminsPage extends StatefulWidget {
  /// 构造平台账号与审批管理页面。
  const PlatformAdminsPage({super.key, required this.controller});

  final PlatformController controller;

  @override
  State<PlatformAdminsPage> createState() => _PlatformAdminsPageState();
}

class _PlatformAdminsPageState extends State<PlatformAdminsPage> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String? _notice;
  String _statusFilter = 'ALL';
  int _page = 1;
  int _pageSize = 10;
  int _lastTick = -1;

  @override
  void initState() {
    super.initState();
    _lastTick = widget.controller.refreshTick;
    widget.controller.addListener(_onControllerTick);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerTick);
    super.dispose();
  }

  void _onControllerTick() {
    if (widget.controller.refreshTick != _lastTick) {
      _lastTick = widget.controller.refreshTick;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.controller.api.listPlatformAdmins();
      final raw = res['items'];
      final list = raw is List
          ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _items = list;
          _page = KsTablePagination.clampPage(_page, _filtered.length, _pageSize);
        });
      }
      unawaited(widget.controller.refreshProfile());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '加载管理员列表失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_statusFilter == 'ALL') return _items;
    return _items
        .where((e) => (e['status'] ?? '').toString().toUpperCase() == _statusFilter)
        .toList();
  }

  int _countStatus(String status) => _items
      .where((e) => (e['status'] ?? '').toString().toUpperCase() == status)
      .length;

  String _statusLabel(String s) => switch (s.toUpperCase()) {
        'PENDING' => '待审批',
        'ACTIVE' => '正常启用',
        _ => '已停用',
      };

  String _sourceLabel(String s) => switch (s) {
        'sso_whitelist' => 'Google 白名单',
        'admin_created' => '管理员新建',
        'register' => '注册申请',
        _ => '系统初始化',
      };

  String _fmtIso(dynamic raw) {
    if (raw == null) return '-';
    final parsed = DateTime.tryParse('$raw');
    if (parsed == null) return '-';
    return beijingTime(parsed);
  }

  Future<void> _review(Map<String, dynamic> row, String decision) async {
    setState(() {
      _submitting = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.controller.api.reviewPlatformAdmin(
        id: '${row['id']}',
        decision: decision,
      );
      if (mounted) {
        setState(() => _notice = decision == 'approve'
            ? '已审批通过 ${row['email']}'
            : '已驳回 ${row['email']} 的申请');
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _toggleStatus(Map<String, dynamic> row, String nextStatus) async {
    setState(() {
      _submitting = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.controller.api.updatePlatformAdminStatus(
        id: '${row['id']}',
        status: nextStatus,
      );
      if (mounted) {
        setState(() => _notice = nextStatus == 'ACTIVE'
            ? '已启用账号 ${row['email']}'
            : '已停用账号 ${row['email']}');
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openCreateDialog() async {
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final pwdCtrl = TextEditingController();
    String role = 'ADMIN';
    String? dialogErr;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => LuminousDialog(
          title: '新建平台管理员账号',
          subtitle: '直接创建已激活账号，可使用账密登录平台控制台',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dialogErr != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    dialogErr!,
                    style: const TextStyle(color: Color(0xFFBE123C), fontSize: 12.5),
                  ),
                ),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(labelText: '账号 / 邮箱'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '显示姓名'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: '初始密码（至少 8 位）'),
              ),
              const SizedBox(height: 12),
              LuminousCompactDropdown<String>(
                value: role,
                tooltip: '选择角色',
                options: const [
                  LuminousDropdownOption(value: 'ADMIN', label: '普通管理员'),
                  LuminousDropdownOption(value: 'SUPER_ADMIN', label: '超级管理员'),
                ],
                onChanged: (v) => setDialogState(() => role = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                if (emailCtrl.text.trim().length < 3 || pwdCtrl.text.length < 8) {
                  setDialogState(() => dialogErr = '请输入有效账号及至少 8 位密码');
                  return;
                }
                try {
                  await widget.controller.api.createPlatformAdmin(
                    email: emailCtrl.text.trim(),
                    displayName: nameCtrl.text.trim(),
                    password: pwdCtrl.text,
                    role: role,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } on ApiException catch (e) {
                  setDialogState(() => dialogErr = e.message);
                } catch (e) {
                  setDialogState(() => dialogErr = '$e');
                }
              },
              child: const Text('确认创建'),
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
    nameCtrl.dispose();
    pwdCtrl.dispose();
    if (created == true) {
      setState(() => _notice = '已新建管理员账号');
      await _load();
    }
  }

  Future<void> _openResetPwdDialog(Map<String, dynamic> row) async {
    final pwdCtrl = TextEditingController();
    String? dialogErr;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => LuminousDialog(
          title: '重置登录密码',
          subtitle: '目标账号：${row['email']}',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dialogErr != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    dialogErr!,
                    style: const TextStyle(color: Color(0xFFBE123C), fontSize: 12.5),
                  ),
                ),
              TextField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: '新密码（至少 8 位）'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                if (pwdCtrl.text.length < 8) {
                  setDialogState(() => dialogErr = '新密码不能少于 8 位');
                  return;
                }
                try {
                  await widget.controller.api.resetPlatformAdminPassword(
                    id: '${row['id']}',
                    newPassword: pwdCtrl.text,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } on ApiException catch (e) {
                  setDialogState(() => dialogErr = e.message);
                }
              },
              child: const Text('确认重置'),
            ),
          ],
        ),
      ),
    );
    pwdCtrl.dispose();
    if (ok == true) {
      setState(() => _notice = '已重置 ${row['email']} 的登录密码');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final pageRows = KsTablePagination.slice(filtered, _page, _pageSize);
    final pendingCnt = _countStatus('PENDING');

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
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE6E4F6)),
            ),
            child: KsTableLoadingOverlay(
              loading: _loading,
              label: '正在加载管理员账号…',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final entry in [
                              ('ALL', '全部 (${_items.length})'),
                              ('PENDING', '待审批 ($pendingCnt)'),
                              ('ACTIVE', '已启用 (${_countStatus('ACTIVE')})'),
                              ('DISABLED', '已停用 (${_countStatus('DISABLED')})'),
                            ])
                              ChoiceChip(
                                label: Text(entry.$2),
                                selected: _statusFilter == entry.$1,
                                onSelected: (_) => setState(() {
                                  _statusFilter = entry.$1;
                                  _page = 1;
                                }),
                              ),
                          ],
                        ),
                        if (widget.controller.isSuperAdmin)
                          LuminousGradientButton(
                            label: '新建管理员账号',
                            icon: Icons.person_add_alt_1_rounded,
                            compact: true,
                            onPressed: _submitting ? null : _openCreateDialog,
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE6E4F6)),
                  if (pageRows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 42),
                      child: Center(
                        child: Text(
                          '当前筛选条件下暂无管理员账号',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: constraints.maxWidth),
                          child: DataTable(
                        headingRowHeight: 42,
                        dataRowMinHeight: 50,
                        dataRowMaxHeight: 62,
                        columns: const [
                          DataColumn(label: Text('账号 / 邮箱')),
                          DataColumn(label: Text('显示姓名')),
                          DataColumn(label: Text('角色 · 平台全局')),
                          DataColumn(label: Text('状态')),
                          DataColumn(label: Text('来源与申请说明')),
                          DataColumn(label: Text('申请 / 审批时间')),
                          DataColumn(label: Text('最近登录')),
                          DataColumn(label: Text('操作')),
                        ],
                        rows: [
                          for (final row in pageRows)
                            DataRow(
                              cells: [
                                DataCell(Text('${row['email'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w700))),
                                DataCell(Text('${row['displayName'] ?? '-'}')),
                                DataCell(Text(
                                  '${row['role']}' == 'SUPER_ADMIN'
                                      ? '超级管理员'
                                      : '管理员',
                                )),
                                DataCell(_StatusPill(
                                  status: '${row['status'] ?? ''}',
                                  label: _statusLabel('${row['status'] ?? ''}'),
                                )),
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 220),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(_sourceLabel('${row['source'] ?? ''}'),
                                            style: const TextStyle(fontSize: 12.5)),
                                        if ('${row['applyNote'] ?? ''}'.isNotEmpty)
                                          Text(
                                            '${row['applyNote']}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 11, color: Color(0xFF64748B)),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '申请：${_fmtIso(row['createdAt'])}',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      Text(
                                        '审批：${row['approvedAt'] != null && '${row['approvedAt']}'.isNotEmpty ? _fmtIso(row['approvedAt']) : ('${row['status']}' == 'PENDING' ? '待审批' : '-')}',
                                        style: const TextStyle(
                                            fontSize: 11, color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(Text(_fmtIso(row['lastLoginAt']),
                                    style: const TextStyle(fontSize: 12))),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if ('${row['status']}' == 'PENDING') ...[
                                        FilledButton.tonal(
                                          onPressed: _submitting
                                              ? null
                                              : () => _review(row, 'approve'),
                                          child: const Text('通过'),
                                        ),
                                        const SizedBox(width: 6),
                                        OutlinedButton(
                                          onPressed: _submitting
                                              ? null
                                              : () => _review(row, 'reject'),
                                          child: const Text('驳回'),
                                        ),
                                      ] else ...[
                                        OutlinedButton(
                                          onPressed: _submitting
                                              ? null
                                              : () => _toggleStatus(
                                                    row,
                                                    '${row['status']}' == 'ACTIVE'
                                                        ? 'DISABLED'
                                                        : 'ACTIVE',
                                                  ),
                                          child: Text(
                                            '${row['status']}' == 'ACTIVE' ? '停用' : '启用',
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        TextButton(
                                          onPressed: _submitting
                                              ? null
                                              : () => _openResetPwdDialog(row),
                                          child: const Text('重置密码'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                        ),
                      ),
                    ),
                  KsTablePagination(
                    total: filtered.length,
                    page: _page,
                    pageSize: _pageSize,
                    loading: _loading,
                    onPageChanged: (p) => setState(() => _page = p),
                    onPageSizeChanged: (s) => setState(() {
                      _pageSize = s;
                      _page = 1;
                    }),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.label});

  final String status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status.toUpperCase()) {
      'ACTIVE' => (const Color(0xFFECFDF5), const Color(0xFF059669)),
      'PENDING' => (const Color(0xFFFFFBEB), const Color(0xFFD97706)),
      _ => (const Color(0xFFFFF1F2), const Color(0xFFE11D48)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
