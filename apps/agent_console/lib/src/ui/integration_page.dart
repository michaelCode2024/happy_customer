import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/channels_preview_widgets.dart';
import 'package:tongyu_agent_console/src/ui/code_block.dart';
import 'package:tongyu_agent_console/src/ui/console_form_dialog.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/channel_preview_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/channel_preview_web.dart';
import 'package:url_launcher/url_launcher.dart';

/// 统一的「渠道与接入」管理页面，合并原接入管理与渠道管理能力。
///
/// 按业务流分为四个页签：
/// - `0` 多端接入：网站浮窗 / H5 链接 / App WebView 安装代码、窗口标题副标题、接待客服与历史会话；
/// - `1` 窗口装修：快捷方式、欢迎图文卡片、底部自定义菜单，右侧提供实时聊天窗口预览；
/// - `2` Telegram：Telegram 双向客服桥接配置与连通测试；
/// - `3` 开发者：服务端密钥、事件回调、已登录用户身份对接指引与接口文档入口。
class IntegrationPage extends StatefulWidget {
  const IntegrationPage({
    super.key,
    required this.api,
    this.mobile = false,
    this.canIntegrations = true,
    this.canIdentity = false,
    this.canChannels = true,
  });

  final TongYuApi api;

  /// 从手机「更多」进入时，本页同时管理标题栏和四个等宽页签。
  final bool mobile;

  /// 是否具备开放集成能力（Webhook、服务端 API 密钥与 Telegram 桥接）；免费体验版仍开放多端基础挂件代码与预览。
  final bool canIntegrations;

  /// 企业版开放服务端访客身份票据；低套餐仅展示升级指引。
  final bool canIdentity;

  /// 旗舰/企业版开放渠道窗口装修、图文与自定义菜单。
  final bool canChannels;

  @override
  State<IntegrationPage> createState() => _IntegrationPageState();
}

class _IntegrationPageState extends State<IntegrationPage> {
  int _tab = 0;
  int _selectedChannel = 0;
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _inboxes = [];
  List<Map<String, dynamic>> _agents = [];
  List<Map<String, dynamic>> _keys = [];
  List<Map<String, dynamic>> _hooks = [];
  List<String> _events = [];

  String? _selectedInbox;
  Map<String, dynamic>? _snippet;
  String? _snippetError;

  Map<String, dynamic> _channelConfig = {};
  int _channelRevision = 0;
  bool _channelDirty = false;
  bool _channelSaving = false;

  bool _canIntegrations = true;
  bool _canIdentity = false;
  bool _canGroups = false;
  bool _canChannels = true;

  bool _tgEnabled = false;
  bool _tgForumTopics = false;
  bool _tgSaving = false;
  bool _tgTesting = false;
  String _tgMaskedToken = '';
  String _tgWebhookUrl = '';

  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _tgTokenCtrl = TextEditingController();
  final _tgChatIdCtrl = TextEditingController();
  final ChannelPreviewController _previewController =
      ChannelPreviewController();
  PreviewFocusZone _previewFocusZone = PreviewFocusZone.none;

  @override
  void initState() {
    super.initState();
    _canIntegrations = widget.canIntegrations;
    _canIdentity = widget.canIdentity;
    _canChannels = widget.canChannels;
    _load();
  }

  @override
  void didUpdateWidget(covariant IntegrationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.canIntegrations != widget.canIntegrations) {
      _canIntegrations = widget.canIntegrations;
    }
    if (oldWidget.canIdentity != widget.canIdentity) {
      _canIdentity = widget.canIdentity;
    }
    if (oldWidget.canChannels != widget.canChannels) {
      _canChannels = widget.canChannels;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _tgTokenCtrl.dispose();
    _tgChatIdCtrl.dispose();
    _previewController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entitlements = await widget.api.entitlements();
      final features = Map<String, dynamic>.from(
        entitlements['features'] as Map? ?? const {},
      );
      final canIntegrations =
          features['integrations'] == true && widget.canIntegrations;
      final inboxes = await widget.api.integrationInboxes();
      List<Map<String, dynamic>> keys = const [];
      Map<String, dynamic> hooks = const {};
      if (canIntegrations) {
        try {
          keys = await widget.api.integrationKeys();
        } catch (_) {}
        try {
          hooks = await widget.api.integrationWebhooks();
        } catch (_) {}
      }

      Map<String, dynamic> tg = const {};
      try {
        tg = await widget.api.adminGet('telegram');
      } catch (_) {}

      List<Map<String, dynamic>> agents = const [];
      try {
        agents = asMapList((await widget.api.adminGet('agents'))['items']);
      } catch (_) {}

      if (!mounted) return;
      _canIntegrations = canIntegrations;
      _canIdentity = features['identity'] == true || widget.canIdentity;
      _canGroups = features['groups'] == true;
      _canChannels = features['channels'] == true || widget.canChannels;

      final selected = inboxes.any((e) => asString(e['id']) == _selectedInbox)
          ? _selectedInbox
          : (inboxes.isEmpty ? null : asString(inboxes.first['id']));

      Map<String, dynamic>? snippet;
      Map<String, dynamic> config = {};
      var revision = 0;

      if (selected != null) {
        snippet = await widget.api.inboxSnippet(selected);
        if (_canChannels) {
          try {
            final autoRes =
                await widget.api.adminGet('inboxes/$selected/automation');
            config = Map<String, dynamic>.from(asMap(autoRes['config']));
            revision = (autoRes['revision'] as num?)?.toInt() ?? 0;
          } catch (_) {}
        }
      }

      if (!mounted) return;
      _titleCtrl.text = asString(config['channelTitle']);
      _subtitleCtrl.text = asString(config['channelSubtitle']);

      setState(() {
        _inboxes = inboxes;
        _agents = agents;
        _keys = keys;
        _hooks = asMapList(hooks['items']);
        _events = (hooks['availableEvents'] as List<dynamic>? ?? [])
            .whereType<String>()
            .toList();
        _selectedInbox = selected;
        _snippet = snippet;
        _snippetError = null;
        _channelConfig = config;
        _channelRevision = revision;
        _channelDirty = false;
        if (tg.isNotEmpty) {
          _tgEnabled = tg['enabled'] == true;
          _tgForumTopics = tg['forumTopics'] == true;
          _tgMaskedToken = asString(tg['maskedToken']);
          _tgWebhookUrl = asString(tg['webhookUrl']);
          _tgChatIdCtrl.text = asString(tg['chatId']);
          _tgTokenCtrl.clear();
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_channelDirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(AppLocale.tr('有尚未保存的修改', 'Unsaved Changes')),
            content: Text(
              AppLocale.tr(
                '切换客服入口后会放弃当前窗口配置修改。',
                'Switching inbox will discard unsaved window changes.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(AppLocale.tr('继续编辑', 'Keep Editing')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(AppLocale.tr('放弃并切换', 'Discard & Switch')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _selectInbox(String id) async {
    if (id == _selectedInbox || !await _confirmDiscard()) return;
    setState(() {
      _selectedInbox = id;
      _snippet = null;
      _snippetError = null;
      _channelDirty = false;
    });
    try {
      final snippet = await widget.api.inboxSnippet(id);
      Map<String, dynamic> config = {};
      var revision = 0;
      if (_canChannels) {
        try {
          final autoRes = await widget.api.adminGet('inboxes/$id/automation');
          config = Map<String, dynamic>.from(asMap(autoRes['config']));
          revision = (autoRes['revision'] as num?)?.toInt() ?? 0;
        } catch (_) {}
      }
      if (!mounted || _selectedInbox != id) return;
      _titleCtrl.text = asString(config['channelTitle']);
      _subtitleCtrl.text = asString(config['channelSubtitle']);
      setState(() {
        _snippet = snippet;
        _channelConfig = config;
        _channelRevision = revision;
        _channelDirty = false;
      });
    } on ApiException catch (e) {
      if (mounted && _selectedInbox == id) {
        setState(() => _snippetError = e.message);
      }
    }
  }

  Future<void> _saveChannelConfig() async {
    if (_channelSaving || _selectedInbox == null) return;
    setState(() => _channelSaving = true);
    try {
      final result = await widget.api.adminWrite(
        'PUT',
        'inboxes/$_selectedInbox/automation',
        {'config': _channelConfig, 'revision': _channelRevision},
      );
      if (!mounted) return;
      setState(() {
        _channelRevision = (result['revision'] as num?)?.toInt() ?? _channelRevision;
        _channelDirty = false;
      });
      _notice(AppLocale.tr('已保存，新的访客会话立即生效', 'Saved and live for new visitors'));
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } finally {
      if (mounted) setState(() => _channelSaving = false);
    }
  }

  void _updateChannelField(String key, dynamic value) {
    final zone = switch (key) {
      'channelTitle' || 'channelSubtitle' => PreviewFocusZone.header,
      'quickLinks' => PreviewFocusZone.quickLinks,
      'cards' => PreviewFocusZone.cards,
      'menuItems' => PreviewFocusZone.menuItems,
      _ => _previewFocusZone,
    };
    setState(() {
      _channelConfig[key] = value;
      _channelDirty = true;
      _previewFocusZone = zone;
    });
  }

  /// 根据选中的接入渠道索引映射对应的预览终端形态。
  PreviewDeviceMode _deviceModeForChannel(int index) {
    return switch (index) {
      1 => PreviewDeviceMode.mobileH5,
      2 => PreviewDeviceMode.mobileApp,
      _ => PreviewDeviceMode.desktopWeb,
    };
  }

  String? get _previewHost {
    final uri = Uri.tryParse(widget.api.server);
    if (uri == null || uri.host.isEmpty) return null;
    return '${uri.scheme}://${uri.host}';
  }

  List<Map<String, dynamic>> _configItems(String key) =>
      asMapList(_channelConfig[key])
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

  String get _currentInboxName {
    final found = _inboxes.where((e) => asString(e['id']) == _selectedInbox);
    return found.isEmpty ? '' : asString(found.first['name']);
  }

  List<Map<String, dynamic>> get _assignedAgents {
    if (_selectedInbox == null) return const [];
    return _agents
        .where((a) => ((a['inboxIds'] as List?) ?? []).contains(_selectedInbox))
        .toList();
  }

  void _notice(String text) => showDeskNotice(context, text);

  /// 打开同源接口文档；受保护实例先换取短期放行凭证再跳转新窗口。
  Future<void> _openDocs([String path = '/docs']) async {
    try {
      final access = await widget.api.docsAccess();
      final docs = Uri.parse(widget.api.server)
          .resolve(asString(access['url'] ?? '/docs'));
      final target = path == '/docs' ? docs : docs.resolve(path);
      final opened =
          await launchUrl(target, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _notice('浏览器拦截了新窗口，请允许弹出窗口后重试');
      }
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } catch (_) {
      if (mounted) {
        _notice('当前环境无法打开浏览器，请手动访问 ${widget.api.server}/docs');
      }
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) _notice(AppLocale.tr('已复制', 'Copied'));
  }

  /// 弹窗管理当前入口允许接待的坐席成员，勾选后立即写入服务端。
  Future<void> _openAgentsDialog() async {
    if (_selectedInbox == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          var busy = false;
          return AlertDialog(
            title: Text(AppLocale.tr('管理接待客服', 'Assign Support Agents')),
            content: SizedBox(
              width: 460,
              height: 360,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocale.tr(
                      '勾选可接待当前入口的客服成员，修改立即生效。',
                      'Select agents authorized to handle conversations for this inbox.',
                    ),
                    style: RelayTheme.uiText(
                      fontSize: 12,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _agents.isEmpty
                        ? Center(
                            child: Text(AppLocale.tr('暂无团队成员', 'No agents yet')),
                          )
                        : ListView(
                            children: [
                              for (final agent in _agents)
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: ((agent['inboxIds'] as List?) ?? [])
                                      .contains(_selectedInbox),
                                  title: Text(asString(agent['displayName'])),
                                  subtitle: Text(
                                    '${agent['email']} · ${agent['presence'] == 'ONLINE' ? AppLocale.tr('在线', 'Online') : AppLocale.tr('离线', 'Offline')}',
                                  ),
                                  onChanged: busy
                                      ? null
                                      : (checked) async {
                                          final ids = List<String>.from(
                                            (agent['inboxIds'] as List?) ?? [],
                                          );
                                          if (checked == true) {
                                            if (!ids.contains(_selectedInbox)) {
                                              ids.add(_selectedInbox!);
                                            }
                                          } else {
                                            ids.remove(_selectedInbox);
                                          }
                                          setDialog(() => busy = true);
                                          try {
                                            await widget.api.adminWrite(
                                              'PUT',
                                              'agents/${agent['id']}/inboxes',
                                              {'inboxIds': ids},
                                            );
                                            if (mounted) {
                                              setState(
                                                () => agent['inboxIds'] = ids,
                                              );
                                            }
                                            setDialog(() {});
                                          } on ApiException catch (e) {
                                            if (mounted) _notice(e.message);
                                          } finally {
                                            setDialog(() => busy = false);
                                          }
                                        },
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppLocale.tr('完成', 'Done')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openHistoryDialog() async {
    if (_selectedInbox == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ChannelHistoryDialog(
        api: widget.api,
        inboxId: _selectedInbox!,
        inboxName: _currentInboxName,
      ),
    );
  }

  /// 新增或编辑快捷方式、欢迎图文卡片、底部自定义菜单项。
  Future<void> _editDecorationItem(
    String key, {
    bool isCard = false,
    Map<String, dynamic>? existing,
  }) async {
    final title = TextEditingController(text: asString(existing?['title']));
    final desc =
        TextEditingController(text: asString(existing?['description']));
    final image = TextEditingController(text: asString(existing?['imageUrl']));
    final value = TextEditingController(text: asString(existing?['value']));
    var action = asString(existing?['action']);
    if (action.isEmpty) action = 'REPLY';
    String? error;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => LuminousDialog(
          title: existing == null
              ? AppLocale.tr('新增服务项', 'Add Item')
              : AppLocale.tr('编辑服务项', 'Edit Item'),
          subtitle: AppLocale.tr(
              '配置访客端自助卡片或快捷入口行为', 'Configure widget quick action'),
          icon: Icons.bolt_rounded,
          palette: KeenChatIconPalettes.knowledge,
          width: 500,
          error: error,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LuminousFormField(
                label: AppLocale.tr('标题', 'Title'),
                required: true,
                child: TextField(
                  controller: title,
                  decoration: InputDecoration(
                    hintText: AppLocale.tr('输入标题', 'Enter title'),
                  ),
                ),
              ),
              if (isCard) ...[
                const SizedBox(height: 14),
                LuminousFormField(
                  label: AppLocale.tr('卡片说明', 'Description'),
                  child: TextField(
                    controller: desc,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: AppLocale.tr('简短说明', 'Short description'),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                LuminousFormField(
                  label: AppLocale.tr(
                    '图片地址（http/https，可选）',
                    'Image URL (optional)',
                  ),
                  child: TextField(
                    controller: image,
                    decoration: const InputDecoration(hintText: 'https://...'),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              LuminousDropdownField<String>(
                label: AppLocale.tr('点击动作', 'Action'),
                value: action,
                options: [
                  LuminousDropdownOption(
                    value: 'REPLY',
                    label: AppLocale.tr('回复内容', 'Send Reply'),
                    icon: Icons.chat_bubble_outline_rounded,
                    palette: KeenChatIconPalettes.inbox,
                  ),
                  LuminousDropdownOption(
                    value: 'LINK',
                    label: AppLocale.tr('打开链接', 'Open Link'),
                    icon: Icons.open_in_new_rounded,
                    palette: KeenChatIconPalettes.overview,
                  ),
                  LuminousDropdownOption(
                    value: 'HANDOFF',
                    label: AppLocale.tr('转人工客服', 'Human Handoff'),
                    icon: Icons.support_agent_rounded,
                    palette: KeenChatIconPalettes.groups,
                  ),
                ],
                onChanged: (v) => update(() => action = v),
              ),
              if (action != 'HANDOFF') ...[
                const SizedBox(height: 14),
                LuminousFormField(
                  label: action == 'LINK'
                      ? AppLocale.tr('链接地址', 'Target URL')
                      : AppLocale.tr('回复内容', 'Reply Content'),
                  required: true,
                  child: TextField(
                    controller: value,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: action == 'LINK' ? 'https://...' : '',
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppLocale.tr('取消', 'Cancel')),
            ),
            LuminousPrimaryButton(
              label: AppLocale.tr('确定', 'Confirm'),
              onPressed: () {
                final uri = Uri.tryParse(value.text.trim());
                final img = Uri.tryParse(image.text.trim());
                if (title.text.trim().isEmpty ||
                    (action != 'HANDOFF' && value.text.trim().isEmpty) ||
                    (action == 'LINK' &&
                        (uri == null ||
                            !['http', 'https'].contains(uri.scheme) ||
                            uri.host.isEmpty)) ||
                    (image.text.trim().isNotEmpty &&
                        (img == null ||
                            !['http', 'https'].contains(img.scheme) ||
                            img.host.isEmpty))) {
                  update(
                    () => error = AppLocale.tr(
                      '请填写标题和有效内容，链接与图片须为 http/https 地址',
                      'Please enter valid title and http/https URLs',
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx, <String, dynamic>{
                  'id': existing?['id'] ??
                      '$key-${DateTime.now().microsecondsSinceEpoch}',
                  'title': title.text.trim(),
                  'description': desc.text.trim(),
                  'imageUrl': image.text.trim(),
                  'action': action,
                  'value': value.text.trim(),
                });
              },
            ),
          ],
        ),
      ),
    );

    if (result != null && mounted) {
      final list = _configItems(key);
      final idx = list.indexWhere((e) => e['id'] == result['id']);
      if (idx < 0) {
        list.add(result);
      } else {
        list[idx] = result;
      }
      _updateChannelField(key, list);
    }

    await Future<void>.delayed(const Duration(milliseconds: 250));
    title.dispose();
    desc.dispose();
    image.dispose();
    value.dispose();
  }

  Future<void> _createKey() async {
    var name = '';
    var write = false;
    final selection = await showDialog<(String, bool)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('创建服务端密钥'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (value) => update(() => name = value.trim()),
                  decoration: const InputDecoration(labelText: '密钥名称'),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: write,
                  onChanged: (value) => update(() => write = value ?? false),
                  title: const Text('允许写入'),
                  subtitle: const Text('创建会话、发送消息及更新会话'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: name.isEmpty
                  ? null
                  : () => Navigator.pop(context, (name, write)),
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
    if (selection == null || !mounted) return;
    try {
      final result = await widget.api.createIntegrationKey(
        selection.$1,
        ['read', if (selection.$2) 'write'],
      );
      if (!mounted) return;
      await _showSecret('服务端密钥', asString(result['key']));
      await _load();
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    }
  }

  Future<void> _showSecret(String title, String secret) => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('仅此一次显示，请保存在服务端。关闭后无法再次查看。'),
                const SizedBox(height: 16),
                SelectableText(secret, style: RelayTheme.codeText()),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () => _copy(secret),
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('复制'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('完成'),
            ),
          ],
        ),
      );

  Future<void> _createHook([Map<String, dynamic>? hook]) async {
    var url = asString(hook?['url']);
    final selected = <String>{
      ...((hook?['events'] as List<dynamic>?) ?? []).map((e) => '$e'),
    };
    var busy = false;
    String? error;
    String? secret;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => ConsoleFormDialog(
          title: hook == null ? '新增事件回调' : '编辑事件回调',
          description: '实时同步消息、已读与送达。正式接入推荐使用 HTTPS。',
          busy: busy,
          error: error,
          submitLabel: hook == null ? '创建' : '保存',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: url,
                onChanged: (value) => url = value.trim(),
                decoration: const InputDecoration(
                  labelText: '回调地址',
                  hintText: 'https://example.com/webhook',
                ),
              ),
              const SizedBox(height: 12),
              for (final event in _events)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(event),
                  value: selected.contains(event),
                  onChanged: (value) => update(() {
                    if (value == true) {
                      selected.add(event);
                    } else {
                      selected.remove(event);
                    }
                  }),
                ),
            ],
          ),
          onSubmit: () async {
            final parsed = Uri.tryParse(url);
            if (parsed == null ||
                !['http', 'https'].contains(parsed.scheme) ||
                parsed.host.isEmpty ||
                selected.isEmpty) {
              update(() => error = '请填写有效的 HTTP/HTTPS 地址并选择至少一个事件');
              return;
            }
            update(() {
              busy = true;
              error = null;
            });
            try {
              if (hook == null) {
                final created = await widget.api
                    .createIntegrationWebhook(url, selected.toList());
                secret = asString(created['secret']);
              } else {
                await widget.api.adminWrite(
                  'PATCH',
                  'webhooks/${asString(hook['id'])}',
                  {'url': url, 'events': selected.toList()},
                );
              }
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            } on ApiException catch (e) {
              if (dialogContext.mounted) {
                update(() {
                  busy = false;
                  error = e.message;
                });
              }
            } catch (_) {
              if (dialogContext.mounted) {
                update(() {
                  busy = false;
                  error = '暂时无法保存，请稍后重试';
                });
              }
            }
          },
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (secret != null) {
      await _showSecret('回调签名密钥', secret!);
    } else {
      _notice('回调配置已保存');
    }
    await _load();
  }

  Future<void> _confirmDelete(
    String title,
    Future<void> Function() action,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: const Text('此操作会立即生效，确认继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await action();
      await _load();
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    }
  }

  Future<void> _deliveries(String id) async {
    try {
      final items = await widget.api.webhookDeliveries(id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('投递记录'),
          content: SizedBox(
            width: 520,
            height: 360,
            child: items.isEmpty
                ? const Center(child: Text('暂无投递记录'))
                : ListView(
                    children: [
                      for (final item in items)
                        ListTile(
                          title: Text(asString(item['eventType'])),
                          subtitle: Text(
                            '${switch (asString(item['status'])) {
                              'SUCCEEDED' => '投递成功',
                              'FAILED' => '投递失败',
                              'PENDING' => '等待投递',
                              'PROCESSING' => '正在投递',
                              _ => asString(item['status'])
                            }} · 已投递 ${asInt(item['attempts'])} 次',
                          ),
                          trailing: Text(
                            item['responseStatus'] == null
                                ? '—'
                                : '${item['responseStatus']}',
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    }
  }

  Future<void> _saveTelegram({required bool registerWebhook}) async {
    setState(() => _tgSaving = true);
    try {
      final res = await widget.api.adminWrite('PUT', 'telegram', {
        'enabled': _tgEnabled,
        'botToken': _tgTokenCtrl.text.trim(),
        'chatId': _tgChatIdCtrl.text.trim(),
        'forumTopics': _tgForumTopics,
        'registerWebhook': registerWebhook,
      });
      final whOk = res['webhookRegistered'] == true;
      await _load();
      if (!mounted) return;
      _notice(
        whOk
            ? AppLocale.tr(
                '已保存并成功注册 Telegram 双向 Webhook！',
                'Saved & registered Telegram 2-way Webhook!',
              )
            : AppLocale.tr('Telegram 配置已保存', 'Telegram configuration saved'),
      );
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } finally {
      if (mounted) setState(() => _tgSaving = false);
    }
  }

  Future<void> _testTelegram() async {
    setState(() => _tgTesting = true);
    try {
      await widget.api.adminWrite('POST', 'telegram/test', {
        'botToken': _tgTokenCtrl.text.trim(),
        'chatId': _tgChatIdCtrl.text.trim(),
      });
      if (mounted) {
        _notice(
          AppLocale.tr(
            '测试消息已发往你的 Telegram，请查收！',
            'Test message sent to your Telegram!',
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } finally {
      if (mounted) setState(() => _tgTesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mobile = widget.mobile;
    return Scaffold(
      appBar: mobile ? _mobileAppBar() : null,
      backgroundColor: const Color(0xFFF6F6FF),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mobile) _mobileTabs() else _heroHeader(theme),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _error!,
                              style: TextStyle(color: scheme.error),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _load,
                              child: Text(AppLocale.tr('重试', 'Retry')),
                            ),
                          ],
                        ),
                      )
                    : Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          key: PageStorageKey<String>(mobile
                              ? 'integration_scroll_$_tab'
                              : 'integration_scroll'),
                          padding: mobile
                              ? const EdgeInsets.fromLTRB(14, 14, 14, 28)
                              : const EdgeInsets.fromLTRB(24, 18, 24, 40),
                          child: _tabBody(theme),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _tabBody(ThemeData theme) {
    final content = switch (_tab) {
      0 => _embedAndPreviewTab(theme),
      1 => _appearanceTab(theme),
      2 => _telegramTab(theme),
      _ => _developerTab(theme),
    };
    if (!widget.mobile || _inboxes.isEmpty) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _inboxSelectorPill(theme),
        const SizedBox(height: 12),
        content,
      ],
    );
  }

  PreferredSizeWidget _mobileAppBar() {
    final showSave =
        _tab < 2 && _canChannels && (_channelDirty || _channelSaving);
    final docs = AppLocale.tr('接口文档', 'API Docs');
    return AppBar(
      toolbarHeight: WbTokens.mobileHeaderHeight,
      titleSpacing: 0,
      flexibleSpace: const WorkspaceHeaderBackground(child: SizedBox.expand()),
      title: Text(
        AppLocale.tr('网站接入与装修', 'Channels & Integrations'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      actions: [
        if (showSave) ...[
          IconButton(
            tooltip: docs,
            icon: const Icon(Icons.menu_book_rounded, size: 21),
            onPressed: () => _openDocs(),
          ),
          TextButton(
            onPressed: _channelSaving ? null : _saveChannelConfig,
            child: Text(_channelSaving
                ? AppLocale.tr('保存中…', 'Saving…')
                : AppLocale.tr('保存', 'Save')),
          ),
        ] else
          TextButton.icon(
            onPressed: () => _openDocs(),
            icon: const Icon(Icons.menu_book_rounded, size: 18),
            label: Text(docs),
          ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _mobileTabs() => MobileWorkspaceTabs(
        specs: _tabSpecs(),
        selectedIndex: _tab,
        onSelected: (index) => setState(() => _tab = index),
      );

  /// 顶部浅紫虹彩概览头：固定单行与稳定右侧槽位，避免切换页签时保存按钮显隐导致整排控件和页面高度跳动。
  Widget _heroHeader(ThemeData theme) {
    final scheme = theme.colorScheme;
    final showSave = (_tab == 0 || _tab == 1) && _canChannels;
    return Container(
      constraints: const BoxConstraints(minHeight: 70),
      padding: const EdgeInsets.fromLTRB(24, 13, 24, 13),
      decoration: BoxDecoration(
        image:const DecorationImage(image:AssetImage('assets/icons/kc-wave.webp'),fit:BoxFit.cover,opacity:.6),
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
        ),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                AppLocale.tr('网站接入与装修', 'Channels & Integrations'),
                style: RelayTheme.uiText(
                  fontSize: MediaQuery.sizeOf(context).width < 650 ? 19 : 26,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              if (_inboxes.isNotEmpty) _inboxSelectorPill(theme),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _segmentedTabs(),
              LuminousActionPill(
                label: AppLocale.tr('接口文档', 'API Docs'),
                icon: Icons.menu_book_outlined,
                glyph: KeenChatGlyph.knowledge,
                palette: KeenChatIconPalettes.knowledge,
                trailingIcon: Icons.open_in_new_rounded,
                onPressed: () => _openDocs(),
              ),
              if (_canChannels)
                SizedBox(
                  width: 108,
                  child: Visibility(
                    visible: showSave,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: LuminousGradientButton(
                      label: _channelSaving
                          ? AppLocale.tr('保存中…', 'Saving...')
                          : _channelDirty
                              ? AppLocale.tr('保存修改', 'Save')
                              : AppLocale.tr('已保存', 'Saved'),
                      icon: _channelDirty
                          ? Icons.save_outlined
                          : Icons.check_rounded,
                      loading: _channelSaving,
                      onPressed: !showSave || _channelSaving || !_channelDirty
                          ? null
                          : _saveChannelConfig,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 弹窗新建或编辑客服入口（名称、自动分配、自动接单与 AI 自动接待开关）。
  Future<void> _showInboxFormDialog({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: isEdit ? asString(existing['name']) : '',
    );
    bool autoAssign = isEdit ? existing['autoAssign'] != false : true;
    bool autoAccept = isEdit ? existing['autoAccept'] == true : false;
    bool aiEnabled = isEdit ? existing['aiEnabled'] != false : true;
    bool submitting = false;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => LuminousDialog(
          title: isEdit ? '编辑客服入口' : '新建客服入口',
          subtitle: isEdit
              ? '更新当前入口的名称与接待分配策略'
              : '为新网站、产品线或应用创建独立客服接待入口',
          icon: Icons.inbox_rounded,
          palette: KeenChatIconPalettes.inbox,
          width: 460,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LuminousFormField(
                label: '入口名称',
                required: true,
                child: TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    hintText: '例如：主站官网客服 / 商城售后入口',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('自动分配在线坐席', style: TextStyle(fontSize: 13)),
                subtitle: const Text('新进线会话按负载均衡自动派单',
                    style: TextStyle(fontSize: 11.5)),
                value: autoAssign,
                onChanged: (v) => setDlgState(() => autoAssign = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('分配后自动接单', style: TextStyle(fontSize: 13)),
                subtitle: const Text('坐席打开会话时无需再次手动点击领取',
                    style: TextStyle(fontSize: 11.5)),
                value: autoAccept,
                onChanged: (v) => setDlgState(() => autoAccept = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('开启 AI 智能接待', style: TextStyle(fontSize: 13)),
                subtitle: const Text('结合企业知识库自动回答常见问题',
                    style: TextStyle(fontSize: 11.5)),
                value: aiEnabled,
                onChanged: (v) => setDlgState(() => aiEnabled = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            LuminousPrimaryButton(
              label: isEdit ? '保存修改' : '创建入口',
              busy: submitting,
              busyLabel: '保存中…',
              onPressed: submitting
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) {
                        showDeskNotice(ctx, '请填写入口名称');
                        return;
                      }
                      setDlgState(() => submitting = true);
                      try {
                        if (isEdit) {
                          final id = asString(existing['id']);
                          await widget.api.adminWrite(
                            'PATCH',
                            'inboxes/$id',
                            {
                              'name': name,
                              'autoAssign': autoAssign,
                              'autoAccept': autoAccept,
                              'aiEnabled': aiEnabled,
                            },
                          );
                        } else {
                          await widget.api.adminWrite('POST', 'inboxes', {
                            'name': name,
                            'autoAssign': autoAssign,
                            'autoAccept': autoAccept,
                            'aiEnabled': aiEnabled,
                          });
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (error) {
                        setDlgState(() => submitting = false);
                        if (ctx.mounted) {
                          showDeskNotice(ctx, '保存失败：$error',
                              icon: Icons.error_outline,
                              accent: const Color(0xFFE11D48));
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    if (saved == true && mounted) {
      showDeskNotice(
        context,
        isEdit ? '客服入口已更新' : '新客服入口已创建',
        icon: Icons.check_rounded,
      );
      await _load();
    }
  }

  Widget _inboxSelectorPill(ThemeData theme) {
    final currentInbox = _inboxes.cast<Map<String, dynamic>?>().firstWhere(
          (e) => e != null && asString(e['id']) == _selectedInbox,
          orElse: () => null,
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        LuminousCompactDropdown<String>(
          value: _selectedInbox ?? '',
          tooltip: AppLocale.tr('切换当前客服入口', 'Switch inbox'),
          options: [
            for (final item in _inboxes)
              LuminousDropdownOption(
                value: asString(item['id']),
                label:
                    '${AppLocale.tr('当前入口：', 'Inbox: ')}${asString(item['name'])}',
                icon: Icons.inbox_rounded,
                palette: KeenChatIconPalettes.inbox,
              ),
          ],
          onChanged: (id) {
            if (id.isNotEmpty) _selectInbox(id);
          },
        ),
        OutlinedButton.icon(
          onPressed: () => _showInboxFormDialog(),
          icon: const Icon(Icons.add_rounded, size: 15),
          label: const Text('新建入口', style: TextStyle(fontSize: 12.5)),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
        if (currentInbox != null)
          OutlinedButton.icon(
            onPressed: () => _showInboxFormDialog(existing: currentInbox),
            icon: const Icon(Icons.edit_outlined, size: 14),
            label: const Text('编辑入口', style: TextStyle(fontSize: 12.5)),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
      ],
    );
  }

  Widget _segmentedTabs() => LuminousSegmentedTabs(
        selectedIndex: _tab,
        onSelected: (i) => setState(() => _tab = i),
        specs: _tabSpecs(),
      );

  List<LuminousSegmentedTabSpec> _tabSpecs() => [
        LuminousSegmentedTabSpec(
          label: AppLocale.tr('多端接入', 'Embed'),
          icon: Icons.code_rounded,
          glyph: KeenChatGlyph.integrations,
          palette: KeenChatIconPalettes.integration,
        ),
        LuminousSegmentedTabSpec(
          label: AppLocale.tr('窗口装修', 'Appearance'),
          icon: Icons.palette_outlined,
          glyph: KeenChatGlyph.aiSparkle,
          palette: KeenChatIconPalettes.ai,
        ),
        const LuminousSegmentedTabSpec(
          label: 'Telegram',
          icon: Icons.send_rounded,
          glyph: KeenChatGlyph.channels,
          palette: KeenChatIconPalettes.overview,
        ),
        LuminousSegmentedTabSpec(
          label: AppLocale.tr('开发者', 'Developers'),
          icon: Icons.vpn_key_outlined,
          glyph: KeenChatGlyph.menuTune,
          palette: KeenChatIconPalettes.analytics,
        ),
      ];

  /// 页签 0：多端接入（左配置卡 + 右实时效果预览）。
  Widget _embedAndPreviewTab(ThemeData theme) {
    if (_inboxes.isEmpty) {
      return _emptyHint(
        AppLocale.tr('暂无客服入口，请先到「企业管理 → 客服入口」创建。', 'No inbox yet.'),
      );
    }

    final leftCard = _studioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_snippetError != null)
            Text(
              _snippetError!,
              style: TextStyle(color: theme.colorScheme.error),
            )
          else if (_snippet == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: LinearProgressIndicator(),
            )
          else ...[
            _blockTitle(AppLocale.tr('接入渠道', 'Channels')),
            const SizedBox(height: 12),
            _channelSelectorRow(theme),
            const SizedBox(height: 22),
            _codeInstallBlock(theme),
            const SizedBox(height: 22),
            const Divider(height: 1, color: Color(0xFFF0F1F8)),
            const SizedBox(height: 20),
            _windowIdentityBlock(theme),
          ],
        ],
      ),
    );

    final rightPreview = ChannelLivePreviewStage(
      config: _channelConfig,
      inboxName: _currentInboxName,
      titleOverride: _titleCtrl.text,
      subtitleOverride: _subtitleCtrl.text,
      initialMode: _deviceModeForChannel(_selectedChannel),
      focusZone: _previewFocusZone,
      controller: _previewController,
      previewHost: _previewHost,
    );

    return _twoColumnLayout(left: leftCard, right: rightPreview, leftFlex: 60);
  }

  /// 页签 1：窗口装修（快捷方式 / 欢迎图文卡片 / 底部自定义菜单 + 右侧实时预览）。
  Widget _appearanceTab(ThemeData theme) {
    if (_inboxes.isEmpty) {
      return _emptyHint(
        AppLocale.tr('暂无客服入口，请先到「企业管理 → 客服入口」创建。', 'No inbox yet.'),
      );
    }
    if (!_canChannels) {
      return _studioCard(
        child: WorkspaceEmptyState(
          icon: Icons.palette_outlined,
          title: AppLocale.tr('当前套餐暂未开放窗口装修', 'Appearance Requires Upgrade'),
          description: AppLocale.tr(
            '升级至旗舰版或企业版即可自定义快捷方式、欢迎图文卡片与底部菜单。',
            'Upgrade to Flagship or Enterprise to customize quick links, rich cards and menus.',
          ),
        ),
      );
    }

    final leftCard = _studioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _decorationSection(
            title: AppLocale.tr('快捷方式', 'Quick Links'),
            subtitle: AppLocale.tr(
              '展示在访客输入框上方，支持预设问题、跳转链接或一键转人工。',
              'Shown above the visitor composer for quick replies or handoff.',
            ),
            addLabel: AppLocale.tr('添加快捷入口', 'Add Quick Link'),
            items: _configItems('quickLinks'),
            onAdd: () => _editDecorationItem('quickLinks'),
            onEdit: (item) =>
                _editDecorationItem('quickLinks', existing: item),
            onDelete: (id) {
              final next =
                  _configItems('quickLinks')..removeWhere((e) => e['id'] == id);
              _updateChannelField('quickLinks', next);
            },
          ),
          const SizedBox(height: 22),
          const Divider(height: 1, color: Color(0xFFF0F1F8)),
          const SizedBox(height: 20),
          _decorationSection(
            title: AppLocale.tr('欢迎图文卡片', 'Welcome Rich Cards'),
            subtitle: AppLocale.tr(
              '在新会话欢迎区展示带说明和行动按钮的服务卡片。',
              'Displayed in new conversations with title, description and action.',
            ),
            addLabel: AppLocale.tr('添加卡片', 'Add Card'),
            items: _configItems('cards'),
            isCard: true,
            onAdd: () => _editDecorationItem('cards', isCard: true),
            onEdit: (item) =>
                _editDecorationItem('cards', isCard: true, existing: item),
            onDelete: (id) {
              final next =
                  _configItems('cards')..removeWhere((e) => e['id'] == id);
              _updateChannelField('cards', next);
            },
          ),
          const SizedBox(height: 22),
          const Divider(height: 1, color: Color(0xFFF0F1F8)),
          const SizedBox(height: 20),
          _decorationSection(
            title: AppLocale.tr('底部自定义菜单', 'Bottom Custom Menu'),
            subtitle: AppLocale.tr(
              '共用于网页、H5 与 App，并与「自动回复 → 智能菜单」保持同步。',
              'Shared across Web, H5 and App, synced with Automation Smart Menu.',
            ),
            addLabel: AppLocale.tr('添加菜单', 'Add Menu'),
            items: _configItems('menuItems'),
            onAdd: () => _editDecorationItem('menuItems'),
            onEdit: (item) =>
                _editDecorationItem('menuItems', existing: item),
            onDelete: (id) {
              final next =
                  _configItems('menuItems')..removeWhere((e) => e['id'] == id);
              _updateChannelField('menuItems', next);
            },
          ),
        ],
      ),
    );

    final rightPreview = ChannelLivePreviewStage(
      config: _channelConfig,
      inboxName: _currentInboxName,
      titleOverride: _titleCtrl.text,
      subtitleOverride: _subtitleCtrl.text,
      initialMode: _deviceModeForChannel(_selectedChannel),
      focusZone: _previewFocusZone,
      controller: _previewController,
      previewHost: _previewHost,
    );

    return _twoColumnLayout(left: leftCard, right: rightPreview, leftFlex: 60);
  }

  /// 页签 2：Telegram 双向客服桥接（左配置 + 右连接状态与配置步骤）。
  Widget _telegramTab(ThemeData theme) {
    if (!_canIntegrations) {
      return _studioCard(
        child: WorkspaceEmptyState(
          icon: Icons.send_outlined,
          title: AppLocale.tr(
            'Telegram 双向客服桥接需升级专业版及以上',
            'Telegram 2-Way Bridge Requires Pro Plan',
          ),
          description: AppLocale.tr(
            '升级至专业月付版或云托管年付版后，可将访客消息实时推送至 Telegram 话题并在群内直接回复。',
            'Upgrade to Pro or Managed Cloud to sync visitor chats with Telegram topics in real time.',
          ),
        ),
      );
    }
    final scheme = theme.colorScheme;
    final leftCard = _studioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F3FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.send_rounded,
                  color: Color(0xFF0088CC),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Telegram 双向客服桥接',
                        '2-Way Telegram Support Bridge',
                      ),
                      style: RelayTheme.uiText(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        '访客消息实时推送至 Telegram，群内直接回复即可同步给访客（支持 /resolve 结单与 /note 备注）。',
                        'Push visitor messages to Telegram and reply directly back in real time.',
                      ),
                      style: RelayTheme.uiText(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              LuminousLoadingSwitch(
                value: _tgEnabled,
                onChanged: (v) => setState(() => _tgEnabled = v),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _softInput(
            label: 'Telegram Bot Token (@BotFather)',
            controller: _tgTokenCtrl,
            obscureText: true,
            hint: _tgMaskedToken.isNotEmpty
                ? AppLocale.tr(
                    '已保存 ($_tgMaskedToken)，留空保持不变',
                    'Saved ($_tgMaskedToken) — leave blank to keep',
                  )
                : '123456789:AAH...',
          ),
          const SizedBox(height: 14),
          _softInput(
            label: AppLocale.tr('接待群组或个人 Chat ID', 'Target Chat / Group ID'),
            controller: _tgChatIdCtrl,
            hint: '-1001234567890',
          ),
          const SizedBox(height: 14),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _tgForumTopics,
              onChanged: (v) => setState(() => _tgForumTopics = v),
              title: Text(
                AppLocale.tr('启用话题分组模式（一客一话题）', 'Enable Forum Topics'),
                style: RelayTheme.uiText(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                AppLocale.tr(
                  '在开启话题功能的超级群中，为每位访客自动创建独立线程，消息不串台。',
                  'Create an isolated topic thread per visitor in Telegram supergroups.',
                ),
                style: RelayTheme.uiText(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (_tgWebhookUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            _valueCard(
              AppLocale.tr('回调接收地址 (Webhook URL)', 'Webhook URL'),
              _tgWebhookUrl,
            ),
          ],
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LuminousGradientButton(
                label: AppLocale.tr('保存并激活双向 Webhook', 'Save & Connect Webhook'),
                icon: Icons.check_circle_outline,
                loading: _tgSaving,
                onPressed: _tgSaving
                    ? null
                    : () => _saveTelegram(registerWebhook: true),
              ),
              LuminousActionPill(
                label: AppLocale.tr('发送测试消息', 'Send Test Message'),
                icon: Icons.send_outlined,
                glyph: KeenChatGlyph.channels,
                palette: KeenChatIconPalettes.overview,
                onPressed: _tgTesting ? null : _testTelegram,
              ),
            ],
          ),
        ],
      ),
    );

    final rightGuide = _studioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _blockTitle(AppLocale.tr('连接状态与配置步骤', 'Status & Setup Guide')),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _tgEnabled
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _tgEnabled
                    ? const Color(0xFFA7F3D0)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _tgEnabled
                      ? Icons.check_circle_rounded
                      : Icons.pause_circle_outline_rounded,
                  size: 17,
                  color: _tgEnabled
                      ? const Color(0xFF059669)
                      : const Color(0xFF64748B),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tgEnabled
                        ? AppLocale.tr('双向桥接已启用', 'Telegram Bridge Active')
                        : AppLocale.tr('尚未启用双向桥接', 'Telegram Bridge Paused'),
                    style: RelayTheme.uiText(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _tgEnabled
                          ? const Color(0xFF065F46)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _numberedStep(
            1,
            AppLocale.tr('创建机器人', 'Create Bot'),
            AppLocale.tr(
              '在 Telegram 中联系 @BotFather 新建机器人并复制 Bot Token。',
              'Create a bot via @BotFather and copy the Bot Token.',
            ),
          ),
          const SizedBox(height: 14),
          _numberedStep(
            2,
            AppLocale.tr('拉入接待群组', 'Add to Support Group'),
            AppLocale.tr(
              '将机器人拉入客服群组并设为管理员；如需一客一话题，先在群设置中开启话题功能。',
              'Add the bot as admin to your support group; enable Topics if needed.',
            ),
          ),
          const SizedBox(height: 14),
          _numberedStep(
            3,
            AppLocale.tr('保存并验证连通', 'Save & Verify'),
            AppLocale.tr(
              '填写群组 Chat ID 后点击「保存并激活」，再点「发送测试消息」确认收到通知。',
              'Enter the Chat ID, click Save & Connect, then send a test message.',
            ),
          ),
        ],
      ),
    );

    return _twoColumnLayout(left: leftCard, right: rightGuide, leftFlex: 62);
  }

  /// 页签 3：开发者对接（左服务端密钥与事件回调 + 右身份对接指引与接口文档）。
  Widget _developerTab(ThemeData theme) {
    if (!_canIntegrations) {
      return _studioCard(
        child: WorkspaceEmptyState(
          icon: Icons.vpn_key_outlined,
          title: AppLocale.tr(
            '服务端密钥与 Webhook 回调需升级专业版及以上',
            'API Keys & Webhooks Require Pro Plan',
          ),
          description: AppLocale.tr(
            '当前体验版已完整开放「多端接入」中的网站挂件代码、H5 链接与实时预览；升级套餐后即可解锁服务端密钥与事件回调。',
            'Your trial already includes web widget embed code, H5 links and live preview in the Embed tab. Upgrade to unlock API keys and webhooks.',
          ),
        ),
      );
    }
    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _studioCard(child: _keySection(theme)),
        const SizedBox(height: 18),
        _studioCard(child: _hookSection(theme)),
      ],
    );

    final rightColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _studioCard(child: _identityGuideSection(theme)),
      ],
    );

    return _twoColumnLayout(left: leftColumn, right: rightColumn, leftFlex: 58);
  }

  Widget _twoColumnLayout({
    required Widget left,
    required Widget right,
    int leftFlex = 60,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 960) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: 18),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: leftFlex, child: left),
            const SizedBox(width: 20),
            Expanded(flex: 100 - leftFlex, child: right),
          ],
        );
      },
    );
  }

  Widget _studioCard({required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF701CEB).withValues(alpha: 0.045),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  List<_Channel> _channels() {
    final script = asString(_snippet!['script']);
    final h5 = asString(_snippet!['iframe']);
    final h5Uri = Uri.tryParse(h5);
    final app = asString(_snippet!['appUrl']).isNotEmpty
        ? asString(_snippet!['appUrl'])
        : h5.isEmpty || h5Uri == null
            ? ''
            : h5Uri.replace(queryParameters: {
                ...h5Uri.queryParameters,
                'source': 'APP',
              }).toString();
    final activity = (_snippet!['channelActivity'] as Map?) ?? const {};
    bool live(String source) => asString(activity[source]).isNotEmpty;
    return [
      _Channel(
        AppLocale.tr('网站浮窗', 'Web Widget'),
        AppLocale.tr('嵌入网站右下角浮窗', 'Floating widget on site'),
        Icons.language_rounded,
        const Color(0xFF701CEB),
        script,
        h5,
        active: live('WEB'),
      ),
      _Channel(
        AppLocale.tr('H5 链接', 'H5 Link'),
        AppLocale.tr('直接发送链接发起咨询', 'Direct mobile web link'),
        Icons.link_rounded,
        const Color(0xFFEA580C),
        h5,
        h5,
        active: live('H5'),
      ),
      _Channel(
        AppLocale.tr('App 内嵌', 'App WebView'),
        AppLocale.tr('在移动端 App 内嵌打开', 'Embed inside native App'),
        Icons.phone_android_rounded,
        const Color(0xFF059669),
        app,
        app,
        active: live('APP'),
      ),
    ];
  }

  Widget _channelSelectorRow(ThemeData theme) {
    final channels = _channels();
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 520 ? 3 : 1;
        final width = (box.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 0; i < channels.length; i++)
              SizedBox(
                width: width,
                child: _channelTile(theme, channels[i], i),
              ),
          ],
        );
      },
    );
  }

  Widget _channelTile(ThemeData theme, _Channel channel, int index) {
    final selected = index == _selectedChannel;
    return Material(
      color: selected ? const Color(0xFFF6F4FF) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? const Color(0xFF701CEB) : const Color(0xFFE5E7F3),
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          setState(() => _selectedChannel = index);
          _previewController.setDeviceMode(_deviceModeForChannel(index));
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              KeenChatColorBadge(
                icon: channel.icon,
                glyph: index == 0
                    ? KeenChatGlyph.integrations
                    : index == 1
                        ? KeenChatGlyph.channels
                        : KeenChatGlyph.mobileApp,
                palette: index == 0
                    ? KeenChatIconPalettes.integration
                    : index == 1
                        ? KeenChatIconPalettes.groups
                        : KeenChatIconPalettes.ai,
                size: 34,
                iconSize: 17,
                radius: 10,
                elevated: selected,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RelayTheme.uiText(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? const Color(0xFF312E81)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: channel.active
                                ? RelayTheme.success
                                : const Color(0xFF68758C),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          channel.active
                              ? AppLocale.tr('已接入', 'Live')
                              : AppLocale.tr('可用', 'Ready'),
                          style: RelayTheme.uiText(
                            fontSize: 11,
                            color: channel.active
                                ? RelayTheme.success
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _codeInstallBlock(ThemeData theme) {
    final current = _channels()[_selectedChannel];
    final isScript = _selectedChannel == 0;
    final inboxKey = asString(_snippet?['inboxKey']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _blockTitle(
                isScript
                    ? AppLocale.tr('安装代码', 'Install Code')
                    : '${current.title} · ${AppLocale.tr('访问链接', 'Access URL')}',
              ),
            ),
            LuminousActionPill(
              label: AppLocale.tr('测试打开', 'Preview'),
              icon: Icons.open_in_new_rounded,
              glyph: KeenChatGlyph.channels,
              palette: KeenChatIconPalettes.overview,
              compact: true,
              onPressed: current.preview.isEmpty
                  ? null
                  : () {
                      if (!openChannelPreview(current.preview)) {
                        _notice('请在网页版打开渠道预览');
                      }
                    },
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (isScript)
          ConsoleCodeBlock(
            variants: _scriptVariants(),
            emphasis: inboxKey.isEmpty ? const [] : [inboxKey],
            copyLabel: '安装代码',
          )
        else
          ConsoleCodeBlock(
            code: current.content,
            language: CodeLanguage.plain,
            copyLabel: '链接',
            showLineNumbers: false,
          ),
        const SizedBox(height: 10),
        _accessStatus(theme),
        ..._otherWays(),
      ],
    );
  }

  Widget _windowIdentityBlock(ThemeData theme) {
    final scheme = theme.colorScheme;
    final assigned = _assignedAgents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle(AppLocale.tr('窗口外观与接待', 'Window Identity & Team')),
        const SizedBox(height: 12),
        if (_canChannels) ...[
          LayoutBuilder(
            builder: (context, box) {
              final twoCols = box.maxWidth >= 480;
              final titleInput = _softInput(
                label: AppLocale.tr('窗口标题', 'Window Title'),
                controller: _titleCtrl,
                hint: _currentInboxName,
                onChanged: (v) => _updateChannelField('channelTitle', v),
              );
              final subInput = _softInput(
                label: AppLocale.tr('服务副标题', 'Service Subtitle'),
                controller: _subtitleCtrl,
                hint: AppLocale.tr('通常 1 分钟内回复', 'Typically replies in 1 min'),
                onChanged: (v) => _updateChannelField('channelSubtitle', v),
              );
              if (!twoCols) {
                return Column(
                  children: [
                    titleInput,
                    const SizedBox(height: 12),
                    subInput,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: titleInput),
                  const SizedBox(width: 14),
                  Expanded(child: subInput),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: _openAgentsDialog,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _avatarStack(assigned),
                    const SizedBox(width: 8),
                    Text(
                      AppLocale.tr(
                        '${assigned.length} 位接待客服',
                        '${assigned.length} assigned agents',
                      ),
                      style: RelayTheme.uiText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppLocale.tr('· 管理', '· Manage'),
                      style: RelayTheme.uiText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF701CEB),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _openHistoryDialog,
              icon: const Icon(Icons.history_rounded, size: 16),
              label: Text(AppLocale.tr('查看历史会话', 'View History')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _avatarStack(List<Map<String, dynamic>> agents) {
    const palette = [
      Color(0xFF701CEB),
      Color(0xFFEC4899),
      Color(0xFF0EA5E9),
      Color(0xFF10B981),
    ];
    final shown = agents.take(3).toList();
    if (shown.isEmpty) {
      return const CircleAvatar(
        radius: 13,
        backgroundColor: Color(0xFFEEF2FF),
        child: Icon(
          Icons.person_add_alt_1_rounded,
          size: 14,
          color: Color(0xFF701CEB),
        ),
      );
    }
    return SizedBox(
      width: 26 + (shown.length - 1) * 16,
      height: 26,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * 16,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: palette[i % palette.length],
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  asString(shown[i]['displayName']).isEmpty
                      ? '?'
                      : asString(shown[i]['displayName']).characters.first,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _decorationSection({
    required String title,
    required String subtitle,
    required String addLabel,
    required List<Map<String, dynamic>> items,
    required VoidCallback onAdd,
    required void Function(Map<String, dynamic>) onEdit,
    required void Function(String id) onDelete,
    bool isCard = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _blockTitle(title),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: RelayTheme.uiText(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(addLabel),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FD),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFECEEF8)),
            ),
            child: Text(
              AppLocale.tr('暂未配置，点击右上角即可添加。', 'No items configured yet.'),
              style: RelayTheme.uiText(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else
          Column(
            children: [
              for (final item in items)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE8EAF6)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1EFFF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isCard
                              ? Icons.view_agenda_outlined
                              : Icons.bolt_rounded,
                          size: 16,
                          color: const Color(0xFF701CEB),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              asString(item['title']),
                              style: RelayTheme.uiText(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (asString(item['description']).isNotEmpty)
                              Text(
                                asString(item['description']),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: RelayTheme.uiText(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE6E4F6)),
                        ),
                        child: Text(
                          switch (asString(item['action'])) {
                            'LINK' => AppLocale.tr('打开链接', 'Link'),
                            'HANDOFF' => AppLocale.tr('转人工', 'Handoff'),
                            _ => AppLocale.tr('回复内容', 'Reply'),
                          },
                          style: RelayTheme.uiText(
                            fontSize: 11,
                            color: const Color(0xFF641BCF),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: AppLocale.tr('编辑', 'Edit'),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        onPressed: () => onEdit(item),
                      ),
                      IconButton(
                        tooltip: AppLocale.tr('删除', 'Delete'),
                        icon: const Icon(Icons.delete_outline, size: 16),
                        onPressed: () => onDelete(asString(item['id'])),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _keySection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _blockTitle(
                AppLocale.tr('服务端密钥', 'API Keys'),
                icon: Icons.vpn_key_outlined,
                glyph: KeenChatGlyph.menuTune,
                palette: KeenChatIconPalettes.integration,
              ),
            ),
            LuminousGradientButton(
              label: AppLocale.tr('创建密钥', 'Create Key'),
              icon: Icons.add_rounded,
              compact: true,
              onPressed: _createKey,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_keys.isEmpty)
          Text(
            AppLocale.tr('暂无服务端密钥', 'No API keys yet'),
            style: RelayTheme.uiText(
              fontSize: 12.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          _listCard([
            for (final key in _keys)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                title: Text(
                  asString(key['name']),
                  style: RelayTheme.uiText(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${asString(key['keyPrefix'])} · ${asString(key['status']) == 'ACTIVE' ? '使用中' : '已撤销'} · ${(key['scopes'] as List<dynamic>? ?? []).map((scope) => scope == 'read' ? '读取' : scope == 'write' ? '写入' : '管理').join('、')} · ${asInt(key['requestCount'])} 次调用',
                  style: RelayTheme.codeText(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: asString(key['status']) == 'ACTIVE'
                    ? IconButton(
                        tooltip: '撤销密钥',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => _confirmDelete(
                          '撤销密钥',
                          () => widget.api
                              .revokeIntegrationKey(asString(key['id'])),
                        ),
                      )
                    : null,
              ),
          ]),
      ],
    );
  }

  Widget _hookSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _blockTitle(
                AppLocale.tr('事件回调 (Webhook)', 'Webhooks'),
                icon: Icons.webhook_rounded,
                glyph: KeenChatGlyph.channels,
                palette: KeenChatIconPalettes.analytics,
              ),
            ),
            LuminousActionPill(
              label: AppLocale.tr('新增回调', 'Add Webhook'),
              icon: Icons.add_rounded,
              palette: KeenChatIconPalettes.analytics,
              compact: true,
              onPressed: _createHook,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_hooks.isEmpty)
          Text(
            AppLocale.tr(
              '配置事件回调后，新消息、已读与送达状态将实时推送到你的业务服务器。',
              'Receive real-time message and delivery events on your server.',
            ),
            style: RelayTheme.uiText(
              fontSize: 12.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          _listCard([
            for (final hook in _hooks)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                isThreeLine: true,
                title: Text(
                  asString(hook['url']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RelayTheme.codeText(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                subtitle: Text(
                  '${asString(hook['status']) == 'ACTIVE' ? '运行中' : '已停用'} · ${(hook['events'] as List<dynamic>? ?? []).join('、')}\n失败 ${asInt(hook['failedDeliveries'])} 次',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RelayTheme.uiText(
                    fontSize: 11.5,
                    height: 1.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: '回调操作',
                  icon: const Icon(Icons.more_horiz, size: 18),
                  onSelected: (action) async {
                    final id = asString(hook['id']);
                    if (action == 'edit') {
                      await _createHook(hook);
                    } else if (action == 'toggle') {
                      try {
                        await widget.api.adminWrite('PATCH', 'webhooks/$id', {
                          'status': asString(hook['status']) == 'ACTIVE'
                              ? 'DISABLED'
                              : 'ACTIVE',
                        });
                        if (mounted) await _load();
                      } on ApiException catch (e) {
                        if (mounted) _notice(e.message);
                      }
                    } else if (action == 'history') {
                      await _deliveries(id);
                    } else if (action == 'delete') {
                      await _confirmDelete(
                        '删除回调',
                        () => widget.api.deleteIntegrationWebhook(id),
                      );
                    } else {
                      try {
                        await widget.api.testIntegrationWebhook(id);
                        if (mounted) _notice('测试事件已入队');
                      } on ApiException catch (e) {
                        if (mounted) _notice(e.message);
                      }
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('编辑回调')),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(
                        asString(hook['status']) == 'ACTIVE' ? '停用回调' : '启用回调',
                      ),
                    ),
                    const PopupMenuItem(value: 'test', child: Text('发送测试事件')),
                    const PopupMenuItem(
                      value: 'history',
                      child: Text('查看投递记录'),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('删除回调')),
                  ],
                ),
              ),
          ]),
      ],
    );
  }

  Widget _identityGuideSection(ThemeData theme) {
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _blockTitle(
                AppLocale.tr('已登录用户身份对接', 'Authenticated Visitor Identity'),
                icon: Icons.verified_user_outlined,
                glyph: KeenChatGlyph.enterprise,
                palette: KeenChatIconPalettes.groups,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: _canIdentity
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _canIdentity
                    ? AppLocale.tr('企业版已开放', 'Enterprise Active')
                    : AppLocale.tr('企业版专属', 'Enterprise Only'),
                style: RelayTheme.uiText(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _canIdentity
                      ? const Color(0xFF059669)
                      : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _canIdentity
              ? AppLocale.tr(
                  '由业务后端使用服务端密钥签发短期访客身份凭证，客户打开聊天窗口即可自动识别账号与历史会话。',
                  'Issue short-lived visitor identity tickets from your backend to bind logged-in users.',
                )
              : AppLocale.tr(
                  '匿名访客直接粘贴「多端接入」代码即可使用；如需自动识别业务系统已登录用户，可联系平台升级至企业版。',
                  'Anonymous chat works out of the box. Upgrade to Enterprise for signed user identity.',
                ),
          style: RelayTheme.uiText(
            fontSize: 12,
            height: 1.65,
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (_canIdentity) ...[
          const SizedBox(height: 14),
          const ConsoleCodeBlock(
            code:
                'POST /api/v1/integrations/visitor-identity\nAuthorization: Bearer <API_KEY>\n{"inboxKey":"<INBOX_KEY>","externalUserId":"user_1001","name":"客户昵称"}',
            language: CodeLanguage.plain,
            copyLabel: '示例',
          ),
        ],
        if (_canGroups) ...[
          const SizedBox(height: 12),
          Text(
            AppLocale.tr(
              '群聊接入：业务后端通过 member-token 签发短期入群凭证，工作台通过同源 tongyu-group-auth 消息交接登录。',
              'Group chat: issue a short-lived member-token on your server. The workspace uses a same-origin tongyu-group-auth message to sign in.',
            ),
            style: RelayTheme.uiText(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  List<CodeVariant> _scriptVariants() {
    final snippet = _snippet ?? const <String, dynamic>{};
    final script = asString(snippet['script']);
    final scriptUrl = asString(snippet['scriptUrl']);
    final inboxKey = asString(snippet['inboxKey']);
    final endpoint = scriptUrl.endsWith('/widget.js')
        ? scriptUrl.substring(0, scriptUrl.length - '/widget.js'.length)
        : widget.api.server;
    return [
      CodeVariant(
        label: 'HTML',
        code: script.isEmpty
            ? ''
            : '<!-- KeenChat AI 客服：粘到 </body> 之前 -->\n$script',
        language: CodeLanguage.html,
      ),
      CodeVariant(
        label: 'JavaScript',
        code: '''// widget.js 已加载时，用挂载 API 控制出现时机
window.TongYu.mount({
  endpoint: '$endpoint',
  inboxKey: '$inboxKey'
});''',
        language: CodeLanguage.javascript,
      ),
      CodeVariant(
        label: 'React',
        code: '''// 在 useEffect 里注入脚本，卸载时清理
useEffect(() => {
  const script = document.createElement('script');
  script.src = '$scriptUrl';
  script.defer = true;
  script.dataset.endpoint = '$endpoint';
  script.dataset.inboxKey = '$inboxKey';
  document.body.appendChild(script);
  return () => script.remove();
}, []);''',
        language: CodeLanguage.javascript,
      ),
    ];
  }

  Widget _accessStatus(ThemeData theme) {
    final scheme = theme.colorScheme;
    final at = DateTime.tryParse(asString(_snippet?['lastVisitorAt']))?.toLocal();
    final live = at != null;
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: live ? RelayTheme.success : scheme.outline,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            live ? '${_ago(at)}有访客通过此入口接入' : '尚未检测到接入，装好后点右侧检测确认',
            style: RelayTheme.uiText(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        TextButton(
          onPressed: _loading ? null : _load,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 26),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            live ? '重新检测' : '检测接入',
            style: RelayTheme.uiText(fontSize: 11.5),
          ),
        ),
      ],
    );
  }

  static String _ago(DateTime at) {
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    return '${diff.inDays} 天前';
  }

  List<Widget> _otherWays() {
    final inboxKey = asString(_snippet?['inboxKey']);
    final iframeHtml = asString(_snippet?['iframeHtml']);
    final openApi = asString(_snippet?['openApiBase']);
    final showIframe = _selectedChannel == 0 && iframeHtml.isNotEmpty;
    final children = <Widget>[
      if (inboxKey.isNotEmpty) _valueCard('入口公钥 (inboxKey)', inboxKey),
      if (showIframe)
        ConsoleCodeBlock(
          code: iframeHtml,
          language: CodeLanguage.html,
          copyLabel: 'iframe 片段',
        ),
      if (openApi.isNotEmpty) ...[
        const SizedBox(height: 8),
        ConsoleCodeBlock(
          code: openApi,
          language: CodeLanguage.plain,
          showLineNumbers: false,
          copyLabel: 'API 根路径',
        ),
      ],
    ];
    if (children.isEmpty) return const [];
    final summary = [
      if (inboxKey.isNotEmpty) '入口公钥',
      if (showIframe) 'iframe 内嵌',
      if (openApi.isNotEmpty) '开放 API',
    ].join(' · ');
    return [
      const SizedBox(height: 12),
      _Collapsible(title: '高级接入信息', summary: summary, children: children),
    ];
  }

  Widget _softInput({
    required String label,
    required TextEditingController controller,
    String? hint,
    bool obscureText = false,
    ValueChanged<String>? onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: RelayTheme.uiText(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscureText,
          onChanged: onChanged,
          style: RelayTheme.uiText(fontSize: 13, color: scheme.onSurface),
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: const Color(0xFFF6F7FB),
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7F3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7F3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:
                  const BorderSide(color: Color(0xFF701CEB), width: 1.4),
            ),
          ),
        ),
      ],
    );
  }

  Widget _numberedStep(int index, String title, String desc) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xFFEEEBFF),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$index',
            style: RelayTheme.uiText(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF701CEB),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: RelayTheme.uiText(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                desc,
                style: RelayTheme.uiText(
                  fontSize: 12,
                  height: 1.55,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 构造卡片内小节标题，可选配 24px KeenChat 彩色微立体小徽章。
  Widget _blockTitle(
    String text, {
    IconData? icon,
    KeenChatGlyph? glyph,
    KeenChatIconPalette? palette,
  }) {
    final titleWidget = Text(
      text,
      style: RelayTheme.uiText(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF1E1B4B),
      ),
    );
    if (icon == null) return titleWidget;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeenChatColorBadge(
          icon: icon,
          glyph: glyph,
          palette: palette ?? KeenChatIconPalettes.integration,
          size: 24,
          iconSize: 13,
          radius: 7,
          elevated: false,
        ),
        const SizedBox(width: 8),
        Flexible(child: titleWidget),
      ],
    );
  }

  Widget _valueCard(String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7F3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: RelayTheme.uiText(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _copy(value),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 26),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.copy_rounded, size: 13),
                label: Text('复制', style: RelayTheme.uiText(fontSize: 11.5)),
              ),
            ],
          ),
          SelectableText(
            value,
            style: RelayTheme.codeText(
              fontSize: 12,
              height: 1.5,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _listCard(List<Widget> rows) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFAFBFD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.55),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _emptyHint(String text) => _studioCard(
        child: WorkspaceEmptyState(
          compact: true,
          icon: Icons.inbox_outlined,
          title: text,
          description: '完成前置配置后，相关接入项会自动展示在这里。',
        ),
      );
}

/// 单个接入渠道卡片的展示数据结构。
class _Channel {
  const _Channel(
    this.title,
    this.description,
    this.icon,
    this.accent,
    this.content,
    this.preview, {
    this.active = false,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color accent;
  final String content;
  final String preview;

  /// 该渠道是否已产生真实访客会话。
  final bool active;
}

/// 高级接入信息折叠容器。
class _Collapsible extends StatefulWidget {
  const _Collapsible({
    required this.title,
    required this.summary,
    required this.children,
  });

  final String title;
  final String summary;
  final List<Widget> children;

  @override
  State<_Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<_Collapsible> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: const Color(0xFFF8F9FD),
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: const BorderSide(color: Color(0xFFE5E7F3)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: Row(
                children: [
                  Text(
                    widget.title,
                    style: RelayTheme.uiText(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (!_open)
                    Text(
                      widget.summary,
                      style: RelayTheme.uiText(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...[
          const SizedBox(height: 10),
          ...widget.children,
        ],
      ],
    );
  }
}
