import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/channels_preview_widgets.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/api/models.dart';

/// 自动回复与渠道配置页面。
///
/// 每个客服入口拥有独立配置，切换前校验未保存状态，避免覆盖错误入口。
class AutomationPage extends StatefulWidget {
  const AutomationPage({super.key, required this.api, this.channels = false});
  final TongYuApi api;
  final bool channels;
  @override
  State<AutomationPage> createState() => _AutomationPageState();
}

class _AutomationPageState extends State<AutomationPage> {
  List<Map<String, dynamic>> _inboxes = [], _agents = [], _messages = [];
  Map<String, dynamic> _config = {}, _snippet = {};
  String? _inbox, _error;
  int _revision = 0, _tab = 0;
  bool _loading = true, _saving = false, _dirty = false;
  bool _mobilePreview = false;
  final Set<int> _expandedScenes = {0};
  final Map<String, TextEditingController> _fields = {};
  final ChannelPreviewController _previewController =
      ChannelPreviewController();
  PreviewFocusZone _previewFocusZone = PreviewFocusZone.none;
  static const _automationTabs = [
    '话术与防打扰',
    '营业时间与值班',
    '关键词与转人工',
    '常见问题与引流',
  ];
  static const _channelTabs = [
    'H5 / App 渠道设置',
    '渠道客服',
    '快捷方式',
    '图文模板',
    '自定义菜单',
    '用户消息列表'
  ];
  List<String> get _tabs => widget.channels ? _channelTabs : _automationTabs;
  @override
  void initState() {
    super.initState();
    _loadInboxes();
  }

  @override
  void didUpdateWidget(covariant AutomationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channels != widget.channels) {
      // 模块有不同的子菜单，不能复用上一个模块的选中索引。
      _tab = 0;
    }
  }

  @override
  void dispose() {
    _previewController.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInboxes() async {
    try {
      final items = await widget.api.integrationInboxes();
      if (!mounted) return;
      _inboxes = items;
      if (items.isEmpty) {
        setState(() {
          _loading = false;
          _error = '请先在「企业管理 → 客服入口」创建入口';
        });
        return;
      }
      await _load(asString(items.first['id']));
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    return await showLuminousConfirmDialog(
          context: context,
          title: '有尚未保存的修改',
          message: '切换入口后会放弃这些修改，建议先保存当前配置。',
          confirmLabel: '放弃并切换',
          cancelLabel: '继续编辑',
          icon: Icons.warning_amber_rounded,
        ) ??
        false;
  }

  Future<void> _load(String id) async {
    if (_saving || !await _confirmDiscard()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.adminGet('inboxes/$id/automation');
      final snippet = await widget.api.inboxSnippet(id);
      final agents = asMapList((await widget.api.adminGet('agents'))['items']);
      if (!mounted) return;
      for (final c in _fields.values) {
        c.dispose();
      }
      _fields.clear();
      setState(() {
        _inbox = id;
        _config = Map.of(asMap(result['config']));
        _revision = (result['revision'] as num?)?.toInt() ?? 0;
        _snippet = snippet;
        _agents = agents;
        _dirty = false;
        _loading = false;
      });
      _previewController.resetChat();
      if (widget.channels && _tab == 5) await _loadMessages();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving || _inbox == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.api.adminWrite(
          'PUT',
          'inboxes/$_inbox/automation',
          {'config': _config, 'revision': _revision});
      if (!mounted) return;
      setState(() {
        _revision = (result['revision'] as num).toInt();
        _dirty = false;
      });
      showDeskNotice(context, '已保存，新的访客会话立即使用此配置',
          icon: Icons.check_rounded);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _loadMessages() async {
    try {
      final result = await widget.api.adminGet('inboxes/$_inbox/conversations');
      if (mounted) setState(() => _messages = asMapList(result['items']));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _change(String key, dynamic value) {
    final zone = switch (key) {
      'openReply' => PreviewFocusZone.welcome,
      'guideText' || 'guideQuestions' => PreviewFocusZone.questions,
      'diversionLinks' => PreviewFocusZone.diversionLinks,
      'quickLinks' => PreviewFocusZone.quickLinks,
      'cards' => PreviewFocusZone.cards,
      'menuItems' => PreviewFocusZone.menuItems,
      _ => _previewFocusZone,
    };
    setState(() {
      _config[key] = value;
      _dirty = true;
      _previewFocusZone = zone;
    });
  }

  /// 一键在右侧预览窗口中演示指定场景的话术效果。
  void _testSceneInPreview(String fieldKey) {
    if (fieldKey == 'openReply') {
      setState(() => _previewFocusZone = PreviewFocusZone.welcome);
      _previewController.resetChat();
      return;
    }
    if (fieldKey == 'offlineReply') {
      _previewController.sendTestMessage('你好，现在有客服在吗？', forceOffline: true);
      return;
    }
    if (fieldKey == 'receivedReply') {
      _previewController.sendTestMessage('你好，我想咨询一下产品', forceOffline: false);
      return;
    }
    _previewController.sendTestMessage('请问有其他帮助吗？', forceOffline: false);
  }

  String? get _previewHost {
    final uri = Uri.tryParse(widget.api.server);
    if (uri == null || uri.host.isEmpty) return null;
    return '${uri.scheme}://${uri.host}';
  }

  Widget _field(String key, String label,
      {String? hint, int lines = 3, bool list = false}) {
    final controller = _fields.putIfAbsent(
        key,
        () => TextEditingController(
            text: list
                ? ((_config[key] as List?) ?? []).join('\n')
                : asString(_config[key])));
    return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: TextField(
            controller: controller,
            minLines: lines,
            maxLines: lines + 2,
            decoration: InputDecoration(
                labelText: label,
                helperText: hint,
                alignLabelWithHint: true,
                border: const OutlineInputBorder()),
            onChanged: (s) => _change(
                key,
                list
                    ? s
                        .split('\n')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty)
                        .toList()
                    : s)));
  }

  Widget _description(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: Colors.blueGrey)));
  List<Map<String, dynamic>> _items(String key) => asMapList(_config[key])
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
  Widget _editor() {
    if (widget.channels) {
      switch (_tab) {
        case 0:
          return _channelSettings();
        case 1:
          return _channelAgents();
        case 2:
          return _itemList('quickLinks', '快捷方式',
              help: '显示在输入框上方，可发送预设问题、打开页面或联系人工。');
        case 3:
          return _itemList('cards', '图文模板',
              cards: true, help: '在新会话展示带图片和说明的服务卡片，支持回复、跳转和转人工。');
        case 4:
          return _itemList('menuItems', '自定义菜单',
              help: '所有菜单由服务端校验动作，共用于网页、H5 和 App。');
        default:
          return _messageList();
      }
    }
    switch (_tab) {
      case 0:
        return _buildSpeechAndAntiDisturbTab();
      case 1:
        return _buildBusinessHoursAndDutyTab();
      case 2:
        return _buildKeywordsAndHandoffTab();
      default:
        return _buildGuideAndDiversionTab();
    }
  }

  /// 获取或创建指定配置字段的输入控制器，保持文本与草稿状态同步。
  TextEditingController _controllerFor(String key, {bool list = false}) {
    return _fields.putIfAbsent(
      key,
      () => TextEditingController(
        text: list
            ? ((_config[key] as List?) ?? []).join('\n')
            : asString(_config[key]),
      ),
    );
  }

  /// 构造统一风格的浅紫柔底圆角输入框。
  Widget _softField(
    String key, {
    String? label,
    String? hint,
    String? helper,
    int minLines = 3,
    int maxLines = 5,
    bool list = false,
  }) {
    final controller = _controllerFor(key, list: list);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: controller,
          minLines: minLines,
          maxLines: maxLines,
          style: const TextStyle(fontSize: 13, color: Color(0xFF1E293B)),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            filled: true,
            fillColor: const Color(0xFFF8F9FF),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE5E8FF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: Color(0xFF635BFF), width: 1.4),
            ),
          ),
          onChanged: (s) => _change(
            key,
            list
                ? s
                    .split('\n')
                    .map((line) => line.trim())
                    .where((line) => line.isNotEmpty)
                    .toList()
                : s,
          ),
        ),
        if (helper != null) ...[
          const SizedBox(height: 6),
          Text(
            helper,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
          ),
        ],
      ],
    );
  }

  /// 构造统一风格的 Luminous 纯白圆角悬浮卡片容器。
  Widget _luminousCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E8FF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14635BFF),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  /// Tab 1：团队营业时间、离线工单与未回复 Telegram 延时提醒。
  Widget _buildBusinessHoursAndDutyTab() {
    final opMap = Map<String, dynamic>.from(asMap(_config['operatingHours']));
    final opEnabled = opMap['enabled'] == true;
    final opTimezone = asString(opMap['timezone']).isNotEmpty
        ? asString(opMap['timezone'])
        : 'Asia/Shanghai';
    final rawSchedule = Map<String, dynamic>.from(asMap(opMap['schedule']));

    void updateOperatingHours(Map<String, dynamic> next) {
      _change('operatingHours', next);
    }

    final remMap =
        Map<String, dynamic>.from(asMap(_config['unansweredReminder']));
    final remEnabled = remMap['enabled'] == true;
    final remDelay = (remMap['delayMinutes'] as num?)?.toInt() ?? 5;

    final offlineTicketEnabled = _config['offlineTicketForm'] != false;

    const weekdays = <(String, String)>[
      ('mon', '周一'),
      ('tue', '周二'),
      ('wed', '周三'),
      ('thu', '周四'),
      ('fri', '周五'),
      ('sat', '周六'),
      ('sun', '周日'),
    ];
    const clockOptions = <String>[
      '00:00',
      '06:00',
      '08:00',
      '09:00',
      '09:30',
      '10:00',
      '12:00',
      '14:00',
      '17:00',
      '18:00',
      '18:30',
      '19:00',
      '20:00',
      '21:00',
      '22:00',
      '23:00',
      '24:00',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _luminousCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.schedule_rounded,
                    palette: KeenChatIconPalettes.overview,
                    size: 32,
                    iconSize: 16,
                    radius: 9,
                    elevated: false,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '团队营业时间',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '非营业时间自动切换为离线提示或引导访客提交离线工单',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  LuminousLoadingSwitch(
                    value: opEnabled,
                    onChanged: (v) {
                      final schedule = Map<String, dynamic>.from(rawSchedule);
                      if (schedule.isEmpty) {
                        for (final wd in weekdays) {
                          schedule[wd.$1] = {
                            'enabled': wd.$1 != 'sat' && wd.$1 != 'sun',
                            'start': '09:00',
                            'end': '18:00',
                          };
                        }
                      }
                      updateOperatingHours({
                        'enabled': v,
                        'timezone': opTimezone,
                        'schedule': schedule,
                      });
                    },
                  ),
                ],
              ),
              if (opEnabled) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: 260,
                  child: LuminousDropdownField<String>(
                    label: '服务时区',
                    value: opTimezone,
                    options: const [
                      LuminousDropdownOption(
                          value: 'Asia/Shanghai', label: '北京时间 (Asia/Shanghai)'),
                      LuminousDropdownOption(
                          value: 'Asia/Singapore', label: '新加坡 (Asia/Singapore)'),
                      LuminousDropdownOption(
                          value: 'Asia/Tokyo', label: '东京 (Asia/Tokyo)'),
                      LuminousDropdownOption(value: 'UTC', label: '协调世界时 (UTC)'),
                      LuminousDropdownOption(
                          value: 'America/New_York',
                          label: '美东 (America/New_York)'),
                      LuminousDropdownOption(
                          value: 'Europe/London', label: '伦敦 (Europe/London)'),
                    ],
                    onChanged: (tz) => updateOperatingHours({
                      'enabled': true,
                      'timezone': tz,
                      'schedule': rawSchedule,
                    }),
                  ),
                ),
                const SizedBox(height: 12),
                for (final wd in weekdays)
                  Builder(builder: (_) {
                    final day = Map<String, dynamic>.from(
                      asMap(rawSchedule[wd.$1]),
                    );
                    final dayOn = day.containsKey('enabled')
                        ? day['enabled'] == true
                        : (wd.$1 != 'sat' && wd.$1 != 'sun');
                    final start = asString(day['start']).isNotEmpty
                        ? asString(day['start'])
                        : '09:00';
                    final end = asString(day['end']).isNotEmpty
                        ? asString(day['end'])
                        : '18:00';
                    void setDay({bool? enabled, String? s, String? e}) {
                      final nextSchedule =
                          Map<String, dynamic>.from(rawSchedule);
                      nextSchedule[wd.$1] = {
                        'enabled': enabled ?? dayOn,
                        'start': s ?? start,
                        'end': e ?? end,
                      };
                      updateOperatingHours({
                        'enabled': true,
                        'timezone': opTimezone,
                        'schedule': nextSchedule,
                      });
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 48,
                            child: Text(
                              wd.$2,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          LuminousLoadingSwitch(
                            value: dayOn,
                            onChanged: (v) => setDay(enabled: v),
                          ),
                          const SizedBox(width: 12),
                          if (dayOn) ...[
                            LuminousCompactDropdown<String>(
                              value: clockOptions.contains(start)
                                  ? start
                                  : '09:00',
                              tooltip: '开始时间',
                              options: [
                                for (final t in clockOptions)
                                  LuminousDropdownOption(value: t, label: t),
                              ],
                              onChanged: (v) => setDay(s: v),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Text('至',
                                  style: TextStyle(color: Color(0xFF64748B))),
                            ),
                            LuminousCompactDropdown<String>(
                              value:
                                  clockOptions.contains(end) ? end : '18:00',
                              tooltip: '结束时间',
                              options: [
                                for (final t in clockOptions)
                                  LuminousDropdownOption(value: t, label: t),
                              ],
                              onChanged: (v) => setDay(e: v),
                            ),
                          ] else
                            const Text(
                              '休息日（展示离线提示与工单表单）',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _luminousCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.confirmation_number_outlined,
                    palette: KeenChatIconPalettes.groups,
                    size: 32,
                    iconSize: 16,
                    radius: 9,
                    elevated: false,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '非营业时间自动展示离线工单表单',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '开启后，无人工值班时访客可直接提交工单并自动沉淀到「工单中心」',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  LuminousLoadingSwitch(
                    value: offlineTicketEnabled,
                    onChanged: (v) => _change('offlineTicketForm', v),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFEEF1FF)),
              const SizedBox(height: 16),
              Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.send_rounded,
                    palette: KeenChatIconPalettes.channels,
                    size: 32,
                    iconSize: 16,
                    radius: 9,
                    elevated: false,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '访客未回复 Telegram 延时提醒',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '访客发消息超过指定分钟数仍无人工回复时，自动推送 Telegram 告警提醒团队',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  LuminousLoadingSwitch(
                    value: remEnabled,
                    onChanged: (v) => _change('unansweredReminder', {
                      'enabled': v,
                      'delayMinutes': remDelay > 0 ? remDelay : 5,
                    }),
                  ),
                ],
              ),
              if (remEnabled) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text(
                      '超过未回复时长：',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(width: 8),
                    LuminousCompactDropdown<int>(
                      value: const [3, 5, 10, 15, 30].contains(remDelay)
                          ? remDelay
                          : 5,
                      tooltip: '未回复等待分钟数',
                      options: const [
                        LuminousDropdownOption(value: 3, label: '3 分钟'),
                        LuminousDropdownOption(value: 5, label: '5 分钟'),
                        LuminousDropdownOption(value: 10, label: '10 分钟'),
                        LuminousDropdownOption(value: 15, label: '15 分钟'),
                        LuminousDropdownOption(value: 30, label: '30 分钟'),
                      ],
                      onChanged: (mins) => _change('unansweredReminder', {
                        'enabled': true,
                        'delayMinutes': mins,
                      }),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Tab 0：话术与防打扰（防打扰控制条 + 4 个可折叠场景行）。
  Widget _buildSpeechAndAntiDisturbTab() {
    final respectAgent = _config['respectAgent'] != false;
    final cooldown = '${_config['cooldownSeconds'] ?? 10}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _luminousCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KeenChatColorBadge(
                    icon: Icons.timer_outlined,
                    palette: KeenChatIconPalettes.analytics,
                    size: 36,
                  ),
                  SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '人工接管后自动暂停',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '避免客服与机器人同时回复访客',
                        style:
                            TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE5E8FF)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '回复间隔',
                          style:
                              TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 48,
                          child: TextFormField(
                            key: ValueKey('cooldown-$_inbox'),
                            initialValue: cooldown,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4F46E5),
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(vertical: 2),
                            ),
                            onChanged: (v) => _change(
                              'cooldownSeconds',
                              int.tryParse(v) ?? -1,
                            ),
                          ),
                        ),
                        const Text(
                          '秒',
                          style:
                              TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  LuminousLoadingSwitch(
                    value: respectAgent,
                    onChanged: (v) => _change('respectAgent', v),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '场景话术（点哪条改哪条）',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
              Text(
                '留空表示不启用对应场景',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildSceneRow(
          index: 0,
          fieldKey: 'openReply',
          title: '打开客服欢迎语',
          helper: '访客打开聊天窗口、尚未发消息时展示，实时同步至右侧预览',
          placeholder: '您好！欢迎来到在线客服，请问有什么可以帮您？',
          icon: Icons.sentiment_satisfied_alt_outlined,
          glyph: KeenChatGlyph.emoji,
          palette: KeenChatIconPalettes.inbox,
        ),
        const SizedBox(height: 10),
        _buildSceneRow(
          index: 1,
          fieldKey: 'receivedReply',
          title: '收到消息自动回复',
          helper: '未匹配关键词时自动回复，受上方回复间隔限制',
          placeholder: '已收到您的消息，我们正在为您安排专属客服，请稍候。',
          icon: Icons.mark_chat_unread_outlined,
          glyph: KeenChatGlyph.messages,
          palette: KeenChatIconPalettes.overview,
        ),
        const SizedBox(height: 10),
        _buildSceneRow(
          index: 2,
          fieldKey: 'offlineReply',
          title: '无人在线回复',
          helper: '所有客服离线或非工作时间优先发送此回复',
          placeholder: '当前暂无客服在线，您可直接留言，我们上线后第一时间回复。',
          icon: Icons.nights_stay_outlined,
          palette: KeenChatIconPalettes.knowledge,
        ),
        const SizedBox(height: 10),
        _buildSceneRow(
          index: 3,
          fieldKey: 'systemReply',
          title: '系统兜底回复',
          helper: '优先顺序：转人工 → 关键词 → 无人在线 → 收到消息 → 系统兜底',
          placeholder: '当前由智能助手接待，如需人工服务请直接回复「人工」。',
          icon: Icons.verified_user_outlined,
          glyph: KeenChatGlyph.enterprise,
          palette: KeenChatIconPalettes.integration,
        ),
      ],
    );
  }

  /// 构造可折叠的单个自动回复场景行卡片。
  Widget _buildSceneRow({
    required int index,
    required String fieldKey,
    required String title,
    required String helper,
    required String placeholder,
    required IconData icon,
    required KeenChatIconPalette palette,
    KeenChatGlyph? glyph,
  }) {
    final value = asString(_config[fieldKey]).trim();
    final configured = value.isNotEmpty;
    final expanded = _expandedScenes.contains(index);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: expanded ? const Color(0xFFC7D2FE) : const Color(0xFFE5E8FF),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10635BFF),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() {
              if (expanded) {
                _expandedScenes.remove(index);
              } else {
                _expandedScenes.add(index);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  KeenChatColorBadge(
                    icon: icon,
                    glyph: glyph,
                    palette: palette,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: configured
                                    ? const Color(0xFFECFDF5)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                configured ? '已配置' : '未启用',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: configured
                                      ? const Color(0xFF047857)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          configured ? value : '点击展开配置该场景话术',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: const Color(0xFF94A3B8),
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFF1F2FF))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _softField(
                    fieldKey,
                    hint: placeholder,
                    helper: helper,
                    minLines: 3,
                    maxLines: 5,
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _testSceneInPreview(fieldKey),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF4F46E5),
                        backgroundColor: const Color(0xFFEEF2FF),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text(
                        '在右侧预览试效果',
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Tab 1：关键词与转人工。
  Widget _buildKeywordsAndHandoffTab() {
    final rules = _items('keywordRules');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _luminousCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.bolt_rounded,
                    glyph: KeenChatGlyph.canned,
                    palette: KeenChatIconPalettes.groups,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '关键词回复规则',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '访客消息包含任一关键词时精准回复，优先级高者优先命中',
                          style: TextStyle(
                              fontSize: 11.5, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _editRule(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF4F46E5),
                      backgroundColor: const Color(0xFFEEF2FF),
                      side: const BorderSide(color: Color(0xFFC7D2FE)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('添加规则', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (rules.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E8FF)),
                  ),
                  child: const Text(
                    '还没有关键词规则，点击右上角「添加规则」开始配置',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                  ),
                ),
              for (final rule in rules)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E8FF)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LuminousLoadingSwitch(
                        value: rule['enabled'] == true,
                        onChanged: (v) {
                          rule['enabled'] = v;
                          _change('keywordRules', rules);
                        },
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => _editRule(rule),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      asString(rule['title']),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${rule['matchMode'] == 'EXACT' ? '完全匹配' : '包含匹配'} · 优先级 ${rule['priority']}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final kw
                                      in (rule['keywords'] as List? ?? []))
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFECFDF5),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: const Color(0xFFA7F3D0)),
                                      ),
                                      child: Text(
                                        '$kw',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFF047857),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                asString(rule['reply']),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '在右侧预览试一下',
                        icon: const Icon(Icons.play_circle_outline_rounded,
                            size: 19, color: Color(0xFF4F46E5)),
                        onPressed: () {
                          final words = ((rule['keywords'] as List?) ?? [])
                              .map((e) => '$e'.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                          if (words.isNotEmpty) {
                            _previewController.sendTestMessage(words.first);
                          }
                        },
                      ),
                      IconButton(
                        tooltip: '删除规则',
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: Color(0xFF94A3B8)),
                        onPressed: () {
                          rules.removeWhere((r) => r['id'] == rule['id']);
                          _change('keywordRules', rules);
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _luminousCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.support_agent_rounded,
                    glyph: KeenChatGlyph.profile,
                    palette: KeenChatIconPalettes.enterprise,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '转人工客服',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '命中后立即停止机器人回复并进入客服待接队列',
                          style: TextStyle(
                              fontSize: 11.5, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: const Text(
                      '始终生效',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFE11D48),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, c) {
                  final stack = c.maxWidth < 480;
                  final kwField = _softField(
                    'handoffKeywords',
                    label: '触发词（每行一个，包含匹配）',
                    hint: '人工\n转人工\n客服',
                    minLines: 3,
                    maxLines: 4,
                    list: true,
                  );
                  final msgField = _softField(
                    'handoffMessage',
                    label: '转接提示语',
                    hint: '正在为您转接人工客服，请稍候片刻。',
                    minLines: 3,
                    maxLines: 4,
                  );
                  if (stack) {
                    return Column(children: [
                      kwField,
                      const SizedBox(height: 12),
                      msgField,
                    ]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: kwField),
                      const SizedBox(width: 12),
                      Expanded(child: msgField),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Tab 2：常见问题与服务跳转引流。
  Widget _buildGuideAndDiversionTab() {
    final links = _items('diversionLinks');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _luminousCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  KeenChatColorBadge(
                    icon: Icons.auto_awesome_rounded,
                    glyph: KeenChatGlyph.aiSparkle,
                    palette: KeenChatIconPalettes.knowledge,
                    size: 36,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '欢迎页常见问题',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '访客点一下直接发问，并自动联动关键词规则',
                          style: TextStyle(
                              fontSize: 11.5, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _softField(
                'guideText',
                label: '引导标题',
                hint: '猜您想问',
                minLines: 1,
                maxLines: 1,
              ),
              const SizedBox(height: 12),
              _softField(
                'guideQuestions',
                label: '快捷问题（每行一个，最多 12 个）',
                hint: '套餐价格怎么算？\n如何接入网站？',
                minLines: 4,
                maxLines: 6,
                list: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _luminousCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.send_rounded,
                    glyph: KeenChatGlyph.channels,
                    palette: KeenChatIconPalettes.channels,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '服务跳转链接',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '引导访客直达定价页、文档中心或活动页（仅支持 http/https）',
                          style: TextStyle(
                              fontSize: 11.5, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _editItem('diversionLinks'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0D9488),
                      backgroundColor: const Color(0xFFF0FDFA),
                      side: const BorderSide(color: Color(0xFF99F6E4)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('添加链接', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (links.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E8FF)),
                  ),
                  child: const Text(
                    '暂无服务跳转入口',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                  ),
                ),
              for (final item in links)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E8FF)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () =>
                              _editItem('diversionLinks', existing: item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                asString(item['title']),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item['action'] == 'HANDOFF' ? '转人工' : item['action'] == 'LINK' ? '跳转链接' : '自动回复'} · ${asString(item['value'])}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '删除',
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: Color(0xFF94A3B8)),
                        onPressed: () {
                          links.removeWhere((r) => r['id'] == item['id']);
                          _change('diversionLinks', links);
                        },
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFF1F2FF)),
              const SizedBox(height: 10),
              const Text(
                '提示：原「智能菜单」已统一收口至左侧「渠道与接入 → 自定义菜单」，两处不再重复配置。',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 右侧拟真访客聊天窗实时预览，与「渠道与接入」共用同一套真实访客端渲染舞台。
  Widget _buildVisitorPreview() {
    final inboxName = _inboxes
        .where((i) => asString(i['id']) == _inbox)
        .map((i) => asString(i['name']))
        .firstWhere((n) => n.isNotEmpty, orElse: () => '在线客服');

    return ChannelLivePreviewStage(
      config: _config,
      inboxName: inboxName,
      initialMode: PreviewDeviceMode.desktopWeb,
      focusZone: _previewFocusZone,
      controller: _previewController,
      showScenarioBar: true,
      previewHost: _previewHost,
    );
  }

  Future<void> _editRule([Map<String, dynamic>? existing]) async {
    final title = TextEditingController(text: asString(existing?['title']));
    final words = TextEditingController(
        text: ((existing?['keywords'] as List?) ?? []).join('\n'));
    final reply = TextEditingController(text: asString(existing?['reply']));
    final priority =
        TextEditingController(text: '${existing?['priority'] ?? 0}');
    var mode = asString(existing?['matchMode']);
    if (mode.isEmpty) mode = 'CONTAINS';
    String? error;
    final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => LuminousDialog(
                  title: existing == null ? '新增关键词规则' : '编辑关键词规则',
                  subtitle: '访客消息命中关键词时自动触发回复',
                  asset3d: KeenChat3dAsset.aiSparkle,
                  width: 520,
                  error: error,
                  content: _DialogFields([
                    LuminousFormField(
                      label: '规则名称',
                      required: true,
                      child: TextField(
                        controller: title,
                        decoration: const InputDecoration(
                          hintText: '例如：链上付款与自动续费咨询',
                        ),
                      ),
                    ),
                    LuminousFormField(
                      label: '关键词，每行一个',
                      required: true,
                      child: TextField(
                        controller: words,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: '输入关键词，每行一条',
                        ),
                      ),
                    ),
                    LuminousDropdownField<String>(
                      label: '匹配方式',
                      value: mode,
                      options: const [
                        LuminousDropdownOption(
                          value: 'CONTAINS',
                          label: '包含匹配',
                          subtitle: '访客句子包含任意关键词即触发',
                          icon: Icons.short_text_rounded,
                          palette: KeenChatIconPalettes.inbox,
                        ),
                        LuminousDropdownOption(
                          value: 'EXACT',
                          label: '完全匹配',
                          subtitle: '访客整句完全一致才触发',
                          icon: Icons.check_circle_outline_rounded,
                          palette: KeenChatIconPalettes.groups,
                        ),
                      ],
                      onChanged: (v) => set(() => mode = v),
                    ),
                    LuminousFormField(
                      label: '回复内容',
                      required: true,
                      child: TextField(
                        controller: reply,
                        minLines: 3,
                        maxLines: 6,
                        decoration: const InputDecoration(
                          hintText: '输入自动发送给访客的回复内容',
                        ),
                      ),
                    ),
                    LuminousFormField(
                      label: '优先级，越大越优先',
                      child: TextField(
                        controller: priority,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(hintText: '0'),
                      ),
                    ),
                  ]),
                  actions: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消'),
                    ),
                    LuminousPrimaryButton(
                      label: '保存规则',
                      onPressed: () {
                        if (title.text.trim().isEmpty ||
                            words.text.trim().isEmpty ||
                            reply.text.trim().isEmpty ||
                            int.tryParse(priority.text) == null) {
                          set(() => error = '请填写名称、关键词、回复和整数优先级');
                          return;
                        }
                        Navigator.pop(ctx, <String, dynamic>{
                          'id': existing?['id'] ??
                              'rule-${DateTime.now().microsecondsSinceEpoch}',
                          'title': title.text.trim(),
                          'keywords': words.text
                              .split('\n')
                              .map((s) => s.trim())
                              .where((s) => s.isNotEmpty)
                              .toList(),
                          'matchMode': mode,
                          'reply': reply.text.trim(),
                          'priority': int.parse(priority.text),
                          'enabled': existing?['enabled'] ?? true
                        });
                      },
                    ),
                  ],
                )));
    if (result != null && mounted) {
      final rules = _items('keywordRules');
      final i = rules.indexWhere((r) => r['id'] == result['id']);
      if (i < 0) {
        rules.add(result);
      } else {
        rules[i] = result;
      }
      _change('keywordRules', rules);
    }
    // Dialog 路由退出动画仍可能访问控制器，在下一帧之后再释放。
    await Future<void>.delayed(const Duration(milliseconds: 300));
    title.dispose();
    words.dispose();
    reply.dispose();
    priority.dispose();
  }

  Widget _itemList(String key, String label,
      {bool cards = false, String help = ''}) {
    final items = _items(key);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _description(help),
      FilledButton.icon(
          onPressed: () => _editItem(key, cards: cards),
          icon: const Icon(Icons.add),
          label: Text('新增$label')),
      const SizedBox(height: 20),
      if (items.isEmpty)
        const Padding(padding: EdgeInsets.all(32), child: Text('还没有配置内容')),
      for (final item in items)
        Card(
            // 卡片主题的 margin 是 0，列表卡片必须自己留间距。
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
                leading: Icon(item['action'] == 'HANDOFF'
                    ? Icons.support_agent
                    : item['action'] == 'LINK'
                        ? Icons.open_in_new
                        : Icons.chat_bubble_outline),
                title: Text(asString(item['title'])),
                subtitle: Text(
                    '${item['action'] == 'HANDOFF' ? '转人工' : item['action'] == 'LINK' ? '跳转链接' : '自动回复'} · ${item['value'] ?? ''}${cards ? '\n${item['description'] ?? ''}' : ''}'),
                isThreeLine: cards,
                onTap: () => _editItem(key, cards: cards, existing: item),
                trailing: IconButton(
                    tooltip: '删除',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      items.removeWhere((r) => r['id'] == item['id']);
                      _change(key, items);
                    })))
    ]);
  }

  Future<void> _editItem(String key,
      {bool cards = false, Map<String, dynamic>? existing}) async {
    final title = TextEditingController(text: asString(existing?['title'])),
        value = TextEditingController(text: asString(existing?['value'])),
        description =
            TextEditingController(text: asString(existing?['description'])),
        image = TextEditingController(text: asString(existing?['imageUrl']));
    var action = asString(existing?['action']);
    if (action.isEmpty) action = 'REPLY';
    String? error;
    final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => LuminousDialog(
                  title: existing == null ? '新增服务入口' : '编辑服务入口',
                  subtitle: '配置访客端快捷入口或自助卡片的响应动作',
                  icon: Icons.bolt_rounded,
                  palette: KeenChatIconPalettes.knowledge,
                  width: 520,
                  error: error,
                  content: _DialogFields([
                    LuminousFormField(
                      label: '标题',
                      required: true,
                      child: TextField(
                        controller: title,
                        decoration: const InputDecoration(hintText: '输入入口标题'),
                      ),
                    ),
                    if (cards) ...[
                      LuminousFormField(
                        label: '卡片说明',
                        child: TextField(
                          controller: description,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(hintText: '简短介绍卡片用途'),
                        ),
                      ),
                      LuminousFormField(
                        label: '图片地址（http/https，可选）',
                        child: TextField(
                          controller: image,
                          decoration: const InputDecoration(hintText: 'https://...'),
                        ),
                      ),
                    ],
                    LuminousDropdownField<String>(
                      label: '点击动作',
                      value: action,
                      options: const [
                        LuminousDropdownOption(
                          value: 'REPLY',
                          label: '回复内容',
                          subtitle: '自动发送预设文字回复',
                          icon: Icons.chat_bubble_outline_rounded,
                          palette: KeenChatIconPalettes.inbox,
                        ),
                        LuminousDropdownOption(
                          value: 'LINK',
                          label: '打开链接',
                          subtitle: '跳转到指定网页地址',
                          icon: Icons.open_in_new_rounded,
                          palette: KeenChatIconPalettes.overview,
                        ),
                        LuminousDropdownOption(
                          value: 'HANDOFF',
                          label: '转人工客服',
                          subtitle: '直接分配在线人工坐席接待',
                          icon: Icons.support_agent_rounded,
                          palette: KeenChatIconPalettes.groups,
                        ),
                      ],
                      onChanged: (v) => set(() => action = v),
                    ),
                    if (action != 'HANDOFF')
                      LuminousFormField(
                        label: action == 'LINK' ? '链接地址' : '回复内容',
                        required: true,
                        child: TextField(
                          controller: value,
                          minLines: 2,
                          maxLines: 4,
                          decoration: InputDecoration(
                            hintText: action == 'LINK'
                                ? 'https://...'
                                : '输入回复内容',
                          ),
                        ),
                      ),
                  ]),
                  actions: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消'),
                    ),
                    LuminousPrimaryButton(
                      label: '保存',
                      onPressed: () {
                        final uri = Uri.tryParse(value.text.trim());
                        final img = Uri.tryParse(image.text.trim());
                        if (title.text.trim().isEmpty ||
                            (action != 'HANDOFF' && value.text.trim().isEmpty) ||
                            (action == 'LINK' &&
                                (uri == null ||
                                    !['http', 'https'].contains(uri.scheme) ||
                                    uri.host.isEmpty)) ||
                            (image.text.isNotEmpty &&
                                (img == null ||
                                    !['http', 'https'].contains(img.scheme) ||
                                    img.host.isEmpty))) {
                          set(() =>
                              error = '请填写标题和内容，链接与图片必须使用 http/https 地址');
                          return;
                        }
                        Navigator.pop(ctx, <String, dynamic>{
                          'id': existing?['id'] ??
                              '$key-${DateTime.now().microsecondsSinceEpoch}',
                          'title': title.text.trim(),
                          'description': description.text.trim(),
                          'imageUrl': image.text.trim(),
                          'action': action,
                          'value': value.text.trim()
                        });
                      },
                    ),
                  ],
                )));
    if (result != null && mounted) {
      final items = _items(key);
      final i = items.indexWhere((r) => r['id'] == result['id']);
      if (i < 0) {
        items.add(result);
      } else {
        items[i] = result;
      }
      _change(key, items);
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    title.dispose();
    value.dispose();
    description.dispose();
    image.dispose();
  }

  Widget _channelSettings() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _description('网页嵌入、H5 链接和 App WebView 共用一个客服入口，配置和历史消息保持一致。'),
        _field('channelTitle', '聊天窗口名称', lines: 1),
        _field('channelSubtitle', '服务说明', lines: 1),
        for (final pair in [
          ('H5 访问地址', 'iframe'),
          ('App WebView 地址', 'appUrl'),
          ('网页嵌入代码', 'script')
        ])
          Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                  child: Text(pair.$1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall)),
                              IconButton(
                                  tooltip: '复制',
                                  icon: const Icon(Icons.copy),
                                  onPressed: () async {
                                    await Clipboard.setData(ClipboardData(
                                        text: asString(_snippet[pair.$2])));
                                    if (mounted) {
                                      showDeskNotice(context, '已复制',
                                          icon: Icons.check_rounded);
                                    }
                                  })
                            ]),
                            SelectableText(asString(_snippet[pair.$2]))
                          ])))),
        _description(
            'App 使用上述 H5 地址加载 WebView。登录用户身份由业务后端签发短期身份凭证；企业 API 密钥仅放在服务器端，详细对接说明在「应用接入」。')
      ]);
  Widget _channelAgents() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _description('选择可以接待此渠道的客服，立即保存成员关联；机器人转人工时沿用该入口的分配规则。'),
        for (final agent in _agents)
          CheckboxListTile(
              value: ((agent['inboxIds'] as List?) ?? []).contains(_inbox),
              title: Text(asString(agent['displayName'])),
              subtitle: Text(
                  '${agent['email']} · ${agent['presence'] == 'ONLINE' ? '在线' : '离线'}'),
              onChanged: _saving
                  ? null
                  : (v) async {
                      final ids =
                          List<String>.from((agent['inboxIds'] as List?) ?? []);
                      if (v == true) {
                        ids.add(_inbox!);
                      } else {
                        ids.remove(_inbox);
                      }
                      setState(() => _saving = true);
                      try {
                        await widget.api.adminWrite('PUT',
                            'agents/${agent['id']}/inboxes', {'inboxIds': ids});
                        if (mounted) setState(() => agent['inboxIds'] = ids);
                      } catch (e) {
                        if (mounted) setState(() => _error = '$e');
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    })
      ]);
  Future<void> _viewMessages(Map<String, dynamic> conversation) async {
    await showDialog<void>(
        context: context,
        builder: (ctx) => _ChannelMessagesDialog(
            api: widget.api,
            inboxId: _inbox!,
            conversationId: asString(conversation['id']),
            visitorName: asString(conversation['visitorName'])));
  }

  Widget _messageList() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: _description(
                  '当前入口最近的 100 个会话，包括已结束会话。点击会话查看历史，接待与回复请进入消息工作台。')),
          KsRefreshIconButton(
              tooltip: '刷新会话',
              onPressed: _loadMessages)
        ]),
        if (_messages.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Text('此渠道还没有访客会话')),
        for (final m in _messages) _messageCard(m)
      ]);

  /// 会话行：访客、摘要、来源分三层，卡片之间留出间距。
  ///
  /// 原来用 isThreeLine 的 ListTile，行高由主题的 dense/compact 定死，
  /// 三行字挤在一个窄条里；这里改成自己排版，间距可控也不会溢出。
  Widget _messageCard(Map<String, dynamic> m) {
    final theme = Theme.of(context);
    final name = asString(m['visitorName']);
    final preview = asString(m['lastMessagePreview']);
    final meta =
        '${m['source']} · ${asString(m['assigneeName']).isEmpty ? '待分配' : asString(m['assigneeName'])} · ${m['status'] == 'RESOLVED' ? '已结束' : '进行中'}';
    return Card(
        // 卡片主题的 margin 是 0，列表里必须自己留间距，否则卡片会连成一整块。
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: () => _viewMessages(m),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.person_outline,
                          size: 18, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(name.isEmpty ? '访客' : name,
                                style: theme.textTheme.titleSmall),
                            if (preview.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(preview,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall)),
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(meta,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme
                                            .colorScheme.onSurfaceVariant)))
                          ])),
                      const SizedBox(width: 8),
                      Icon(Icons.chevron_right,
                          size: 18, color: theme.colorScheme.onSurfaceVariant)
                    ]))));
  }

  /// 构造自动回复页的磨砂顶栏控制条（入口选择 + 运行状态 + 总开关 + 保存按钮）。
  Widget _buildAutomationHeader() {
    final enabled = _config['enabled'] == true;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
        spacing: 16,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const KeenChatColorBadge(
                icon: Icons.smart_toy_outlined,
                glyph: KeenChatGlyph.automation,
                palette: KeenChatIconPalettes.ai,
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
                        '自动回复',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: enabled
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: enabled
                                ? const Color(0xFFA7F3D0)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 3.5,
                              backgroundColor: enabled
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              enabled ? '运行中' : '已暂停',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: enabled
                                    ? const Color(0xFF047857)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '当前入口',
                        style:
                            TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                      ),
                      const SizedBox(width: 8),
                      LuminousCompactDropdown<String>(
                        value: _inbox ?? '',
                        tooltip: '切换当前客服入口',
                        options: [
                          for (final i in _inboxes)
                            LuminousDropdownOption(
                              value: asString(i['id']),
                              label: asString(i['name']),
                              icon: Icons.inbox_rounded,
                              palette: KeenChatIconPalettes.inbox,
                            ),
                        ],
                        onChanged: (v) {
                          if (!_saving && v.isNotEmpty) _load(v);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '启用自动回复',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(width: 6),
              LuminousLoadingSwitch(
                value: enabled,
                onChanged: (v) => _change('enabled', v),
              ),
              const SizedBox(width: 8),
              KsRefreshIconButton(
                tooltip: '刷新配置',
                loading: _loading,
                onPressed: _loading || _saving || _inbox == null
                    ? null
                    : () => _load(_inbox!),
              ),
              const SizedBox(width: 8),
              LuminousGradientButton(
                label: _saving
                    ? '保存中…'
                    : _dirty
                        ? '保存修改'
                        : '已同步',
                icon: _dirty ? Icons.save_outlined : Icons.check_rounded,
                loading: _saving,
                onPressed: _loading || _saving ? null : _save,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 构造带 KeenChat 彩色微立体小图标的 4 项胶囊分段切换器。
  Widget _buildAutomationSegmentedTabs() {
    const specs = [
      (
        label: '话术与防打扰',
        icon: Icons.chat_bubble_outline_rounded,
        glyph: KeenChatGlyph.messages,
        palette: KeenChatIconPalettes.inbox,
      ),
      (
        label: '营业时间与值班',
        icon: Icons.schedule_rounded,
        glyph: KeenChatGlyph.overview,
        palette: KeenChatIconPalettes.overview,
      ),
      (
        label: '关键词与转人工',
        icon: Icons.bolt_rounded,
        glyph: KeenChatGlyph.canned,
        palette: KeenChatIconPalettes.groups,
      ),
      (
        label: '常见问题与引流',
        icon: Icons.auto_awesome_rounded,
        glyph: KeenChatGlyph.aiSparkle,
        palette: KeenChatIconPalettes.knowledge,
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F2FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E8FF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < specs.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                splashFactory: NoSplash.splashFactory,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                onTap: () => setState(() => _tab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: _tab == i ? Colors.white : const Color(0x00FFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: _tab == i
                            ? const Color(0x22635BFF)
                            : const Color(0x00635BFF),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KeenChatColorBadge(
                        icon: specs[i].icon,
                        glyph: specs[i].glyph,
                        palette: specs[i].palette,
                        size: 22,
                        radius: 6,
                        elevated: false,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        specs[i].label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              _tab == i ? FontWeight.w600 : FontWeight.w500,
                          color: _tab == i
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
    );
  }

  /// 构造重构后的自动回复主页面（Luminous 浅色紫靛双栏 + 右侧拟真手机端预览）。
  Widget _buildAutomationRedesign(BuildContext context, double maxWidth) {
    final twoCol = maxWidth >= 960;
    return Scaffold(
      backgroundColor: const Color(0xFFFAF8FF),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                      _buildAutomationHeader(),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1F2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFECDD3)),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      if (!twoCol) ...[
                        Row(
                          children: [
                            ChoiceChip(
                              label: const Text('规则配置'),
                              selected: !_mobilePreview,
                              onSelected: (_) =>
                                  setState(() => _mobilePreview = false),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('访客预览'),
                              selected: _mobilePreview,
                              onSelected: (_) =>
                                  setState(() => _mobilePreview = true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_mobilePreview)
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 400),
                              child: _buildVisitorPreview(),
                            ),
                          )
                        else ...[
                          _buildAutomationSegmentedTabs(),
                          const SizedBox(height: 16),
                          _editor(),
                        ],
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildAutomationSegmentedTabs(),
                                  const SizedBox(height: 16),
                                  _editor(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 24),
                            SizedBox(
                              width: 396,
                              child: _buildVisitorPreview(),
                            ),
                          ],
                        ),
                    ],
                  ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        if (!widget.channels) {
          return _buildAutomationRedesign(context, constraints.maxWidth);
        }
        final wide = constraints.maxWidth >= 780;
        return Scaffold(
            appBar: WorkspaceAppBar(
                title: '渠道管理',
                description: '按客服入口配置 H5 / App 渠道、图文与底部菜单',
                icon: Icons.devices_outlined,
                actions: [
                  TextButton.icon(
                      onPressed: _loading || _saving ? null : _save,
                      icon: Icon(_dirty ? Icons.save_outlined : Icons.check),
                      label: Text(_saving
                          ? '保存中…'
                          : _dirty
                              ? '保存修改'
                              : '已保存')),
                  KsRefreshIconButton(
                      tooltip: '刷新配置',
                      loading: _loading,
                      onPressed: _loading || _saving || _inbox == null
                          ? null
                          : () => _load(_inbox!))
                ]),
            body: _loading
                ? const Center(child: CircularProgressIndicator())
                : Column(children: [
                    Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                        child: LuminousDropdownField<String>(
                            label: '客服入口',
                            value: _inbox ?? '',
                            enabled: !_saving,
                            options: [
                              for (final i in _inboxes)
                                LuminousDropdownOption(
                                  value: asString(i['id']),
                                  label: asString(i['name']),
                                  icon: Icons.inbox_rounded,
                                  palette: KeenChatIconPalettes.inbox,
                                ),
                            ],
                            onChanged: (v) {
                              if (v.isNotEmpty) _load(v);
                            })),
                    if (_error != null)
                      Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 8),
                          child: Text(_error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    const SizedBox(height: 12),
                    Expanded(
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          if (wide)
                            SizedBox(
                                width: 184,
                                child: ListView(children: [
                                  for (var i = 0; i < _tabs.length; i++)
                                    ListTile(
                                        selected: _tab == i,
                                        selectedTileColor: Theme.of(context)
                                            .colorScheme
                                            .primaryContainer,
                                        title: Text(_tabs[i]),
                                        onTap: () {
                                          setState(() => _tab = i);
                                          if (widget.channels && i == 5) {
                                            _loadMessages();
                                          }
                                        })
                                ])),
                          Expanded(
                              child: Column(children: [
                            if (!wide)
                              SizedBox(
                                  height: 48,
                                  child: ListView(
                                      scrollDirection: Axis.horizontal,
                                      children: [
                                        for (var i = 0; i < _tabs.length; i++)
                                          Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 4),
                                              child: ChoiceChip(
                                                  label: Text(_tabs[i]),
                                                  selected: _tab == i,
                                                  onSelected: (_) {
                                                    setState(() => _tab = i);
                                                    if (widget.channels &&
                                                        i == 5) _loadMessages();
                                                  }))
                                      ])),
                            Expanded(
                                child: SingleChildScrollView(
                                    padding: const EdgeInsets.all(24),
                                    child: Align(
                                        alignment: Alignment.topLeft,
                                        child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                                maxWidth: 1080),
                                            child: Container(
                                                width: double.infinity,
                                                padding:
                                                    const EdgeInsets.all(24),
                                                decoration: BoxDecoration(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .surface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    border: Border.all(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .outlineVariant)),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(_tabs[_tab],
                                                          style:
                                                              Theme.of(context)
                                                                  .textTheme
                                                                  .titleLarge),
                                                      const SizedBox(
                                                          height: 24),
                                                      _editor()
                                                    ]))))))
                          ]))
                        ]))
                  ]));
      });
}

/// 弹窗表单的字段列：字段之间统一留 16 的间距。
///
/// 输入框自带白底填充和描边，直接挨着排会连成一片，浮动标签还会压到上一个框上；
/// 弹窗里的字段一律走这个列，不要手写没有间距的 Column。
class _DialogFields extends StatelessWidget {
  const _DialogFields(this.children);
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 16),
              children[i]
            ]
          ]);
}

class _ChannelMessagesDialog extends StatefulWidget {
  const _ChannelMessagesDialog(
      {required this.api,
      required this.inboxId,
      required this.conversationId,
      required this.visitorName});
  final TongYuApi api;
  final String inboxId, conversationId, visitorName;
  @override
  State<_ChannelMessagesDialog> createState() => _ChannelMessagesDialogState();
}

class _ChannelMessagesDialogState extends State<_ChannelMessagesDialog> {
  final List<ChatMessage> _messages = [];
  bool _loading = false, _more = true;
  int _cursor = 0;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.channelMessages(
          widget.inboxId, widget.conversationId,
          after: _cursor);
      if (!mounted) return;
      setState(() {
        final ids = _messages.map((m) => m.id).toSet();
        _messages.addAll(page.items.where((m) => !ids.contains(m.id)));
        _cursor = page.lastSequence;
        _more = page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => LuminousDialog(
          title:
              '${widget.visitorName.trim().isEmpty ? '访客' : widget.visitorName}的消息',
          subtitle: '最近会话记录回溯',
          asset3d: KeenChat3dAsset.visitorProfile,
          width: 640,
          scrollable: false,
          content: SizedBox(
              height: 460,
              child: Column(children: [
                if (_error != null)
                  Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                Expanded(
                    child: ListView(children: [
                  for (final m in _messages)
                    ListTile(
                        title: Text(m.deletedAt != null
                            ? '消息已撤回'
                            : m.content.isNotEmpty
                                ? m.content
                                : '[${m.messageType}]'),
                        subtitle: Text(
                            '${m.senderType == 'VISITOR' ? '访客' : m.senderName.isEmpty ? '客服助手' : m.senderName}${m.isPrivate ? ' · 内部备注' : ''} · ${m.createdAt}')),
                  if (_loading)
                    const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator())),
                  if (!_loading && _messages.isEmpty && _error == null)
                    const Text('还没有消息')
                ])),
                if (!_loading && (_more || _error != null))
                  TextButton(
                      onPressed: _load,
                      child: Text(_error == null ? '加载更多消息' : '重试'))
              ])),
          actions: [
            OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'))
          ]);
}
