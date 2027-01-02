import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/widgets/ks_refresh_icon_button.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 访客预览舞台当前展示的终端形态。
///
/// - [desktopWeb]：带浏览器地址栏与网页背景的桌面端右下角悬浮窗（支持点击浮标收起/展开）；
/// - [mobileH5]：带手机机身外框与移动浏览器地址栏的 H5 全屏聊天页；
/// - [mobileApp]：带手机机身外框与原生 App 顶栏的嵌入式客服页。
enum PreviewDeviceMode { desktopWeb, mobileH5, mobileApp }

/// 预览窗口中需要视觉高亮定位的配置区域，便于管理员修改左侧字段时一眼看到对应位置。
enum PreviewFocusZone {
  none,
  header,
  welcome,
  questions,
  cards,
  quickLinks,
  diversionLinks,
  menuItems,
}

/// 访客预览舞台的外部控制器，用于由左侧规则列表或渠道选择器直接触发模拟测试与终端切换。
class ChannelPreviewController extends ChangeNotifier {
  PreviewDeviceMode? _pendingDeviceMode;
  bool? _pendingOffline;
  String? _pendingMessage;
  bool _pendingReset = false;

  PreviewDeviceMode? takePendingDeviceMode() {
    final v = _pendingDeviceMode;
    _pendingDeviceMode = null;
    return v;
  }

  bool? takePendingOffline() {
    final v = _pendingOffline;
    _pendingOffline = null;
    return v;
  }

  String? takePendingMessage() {
    final v = _pendingMessage;
    _pendingMessage = null;
    return v;
  }

  bool takePendingReset() {
    final v = _pendingReset;
    _pendingReset = false;
    return v;
  }

  /// 切换预览终端形态（桌面浮窗 / 手机 H5 / App 嵌入）。
  void setDeviceMode(PreviewDeviceMode mode) {
    _pendingDeviceMode = mode;
    notifyListeners();
  }

  /// 切换模拟在线/无人在线状态。
  void setOffline(bool offline) {
    _pendingOffline = offline;
    notifyListeners();
  }

  /// 向预览聊天窗发送一条模拟访客消息，按当前草稿配置即时命中回复。
  void sendTestMessage(String text, {bool? forceOffline}) {
    if (forceOffline != null) {
      _pendingOffline = forceOffline;
    }
    _pendingMessage = text;
    notifyListeners();
  }

  /// 清空模拟对话流并重置转人工状态，回到首次打开欢迎态。
  void resetChat() {
    _pendingReset = true;
    notifyListeners();
  }
}

/// 预览聊天流中的单条模拟消息。
class _PreviewMessage {
  const _PreviewMessage({
    required this.visitor,
    required this.text,
    this.sourceTag,
  });

  final bool visitor;
  final String text;
  final String? sourceTag;
}

/// 渠道与自动回复共用的拟真访客聊天窗实时预览舞台。
///
/// 1:1 对照真实访客端组件渲染窗口标题、副标题、欢迎语、猜您想问、欢迎图文卡片、
/// 快捷方式、服务跳转链接、底部自定义菜单与转人工等待横幅，并支持桌面网页浮窗、
/// 手机 H5、App 嵌入三种真实终端形态切换及交互式发消息联调。
class ChannelLivePreviewStage extends StatefulWidget {
  const ChannelLivePreviewStage({
    super.key,
    required this.config,
    required this.inboxName,
    this.titleOverride,
    this.subtitleOverride,
    this.initialMode = PreviewDeviceMode.desktopWeb,
    this.focusZone = PreviewFocusZone.none,
    this.controller,
    this.showScenarioBar = false,
    this.previewHost,
  });

  /// 当前入口的完整草稿配置（与服务端 `inboxes/:id/automation` 结构一致）。
  final Map<String, dynamic> config;

  /// 当前客服入口名称，当未单独配置窗口标题时作为兜底标题。
  final String inboxName;

  /// 正在输入的窗口标题实时值，优先于 `config['channelTitle']`。
  final String? titleOverride;

  /// 正在输入的服务副标题实时值，优先于 `config['channelSubtitle']`。
  final String? subtitleOverride;

  /// 初始终端预览形态。
  final PreviewDeviceMode initialMode;

  /// 当前正在编辑的配置区域，用于在预览窗口中呈现柔和紫靛高亮定位框。
  final PreviewFocusZone focusZone;

  /// 可选外部控制器，支持左侧点击「试一下」或切换渠道时联动预览。
  final ChannelPreviewController? controller;

  /// 是否显示自动回复场景快测条（在线/无人在线切换与一键触发测试）。
  final bool showScenarioBar;

  /// 桌面浏览器或 H5 地址栏展示的站点域名提示。
  final String? previewHost;

  @override
  State<ChannelLivePreviewStage> createState() =>
      _ChannelLivePreviewStageState();
}

class _ChannelLivePreviewStageState extends State<ChannelLivePreviewStage> {
  late PreviewDeviceMode _mode;
  bool _panelExpanded = true;
  bool _simulateOffline = false;
  bool _waitingForAgent = false;
  String? _linkPreviewToast;
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<_PreviewMessage> _messages = [];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    widget.controller?.addListener(_onControllerEvent);
  }

  @override
  void didUpdateWidget(covariant ChannelLivePreviewStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerEvent);
      widget.controller?.addListener(_onControllerEvent);
    }
    if (oldWidget.inboxName != widget.inboxName) {
      _messages.clear();
      _waitingForAgent = false;
      _linkPreviewToast = null;
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerEvent);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onControllerEvent() {
    final ctrl = widget.controller;
    if (ctrl == null || !mounted) return;
    final nextMode = ctrl.takePendingDeviceMode();
    final nextOffline = ctrl.takePendingOffline();
    final nextReset = ctrl.takePendingReset();
    final nextMsg = ctrl.takePendingMessage();
    setState(() {
      if (nextMode != null) {
        _mode = nextMode;
        _panelExpanded = true;
      }
      if (nextOffline != null) {
        _simulateOffline = nextOffline;
      }
      if (nextReset) {
        _messages.clear();
        _waitingForAgent = false;
        _linkPreviewToast = null;
      }
    });
    if (nextMsg != null && nextMsg.trim().isNotEmpty) {
      _simulateVisitorMessage(nextMsg);
    }
  }

  List<Map<String, dynamic>> _listField(String key) =>
      asMapList(widget.config[key]);

  List<String> _stringListField(String key) =>
      ((widget.config[key] as List?) ?? const [])
          .map((e) => '$e'.trim())
          .where((e) => e.isNotEmpty)
          .toList();

  String get _displayTitle {
    final override = widget.titleOverride?.trim() ?? '';
    if (override.isNotEmpty) return override;
    final cfg = asString(widget.config['channelTitle']).trim();
    if (cfg.isNotEmpty) return cfg;
    final inbox = widget.inboxName.trim();
    return inbox.isNotEmpty ? inbox : AppLocale.tr('在线客服', 'Live Support');
  }

  String get _displaySubtitle {
    final override = widget.subtitleOverride?.trim() ?? '';
    if (override.isNotEmpty) return override;
    final cfg = asString(widget.config['channelSubtitle']).trim();
    if (cfg.isNotEmpty) return cfg;
    return AppLocale.tr('通常 1 分钟内回复', 'Typically replies in a minute');
  }

  /// 执行与真实访客端一致的回复匹配顺序并追加至预览对话流。
  void _simulateVisitorMessage(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    final lower = text.toLowerCase();

    String reply;
    String tag;
    var triggerWaiting = false;

    final handoffWords = _stringListField('handoffKeywords')
        .map((e) => e.toLowerCase())
        .toList();
    if (handoffWords.any((k) => lower.contains(k))) {
      final msg = asString(widget.config['handoffMessage']).trim();
      reply = msg.isNotEmpty
          ? msg
          : AppLocale.tr('正在为您转接人工客服，请稍候。', 'Connecting you to an agent.');
      tag = AppLocale.tr('转人工提示', 'Handoff');
      triggerWaiting = true;
    } else if (widget.config['enabled'] == false) {
      reply = AppLocale.tr(
        '当前自动回复已暂停，访客消息将直接进入人工接待队列。',
        'Auto-reply is paused; message goes to agents.',
      );
      tag = AppLocale.tr('自动回复已暂停', 'Paused');
    } else {
      final rules = _listField('keywordRules')
        ..sort((a, b) =>
            ((b['priority'] as num?) ?? 0).compareTo((a['priority'] as num?) ?? 0));
      Map<String, dynamic>? hit;
      for (final r in rules) {
        if (r['enabled'] != true) continue;
        final words = ((r['keywords'] as List?) ?? const []).map((e) => '$e');
        if (words.any((k) {
          final target = k.trim().toLowerCase();
          if (target.isEmpty) return false;
          return r['matchMode'] == 'EXACT'
              ? lower == target
              : lower.contains(target);
        })) {
          hit = r;
          break;
        }
      }
      if (hit != null) {
        reply = asString(hit['reply']).trim();
        final ruleTitle = asString(hit['title']).trim();
        tag = ruleTitle.isNotEmpty
            ? AppLocale.tr('命中规则 · $ruleTitle', 'Matched · $ruleTitle')
            : AppLocale.tr('命中关键词', 'Keyword');
      } else if (_simulateOffline &&
          asString(widget.config['offlineReply']).trim().isNotEmpty) {
        reply = asString(widget.config['offlineReply']).trim();
        tag = AppLocale.tr('无人在线回复', 'Offline Reply');
      } else {
        final received = asString(widget.config['receivedReply']).trim();
        final system = asString(widget.config['systemReply']).trim();
        if (received.isNotEmpty) {
          reply = received;
          tag = AppLocale.tr('收到消息回复', 'Received Reply');
        } else if (system.isNotEmpty) {
          reply = system;
          tag = AppLocale.tr('系统兜底回复', 'Fallback');
        } else {
          reply = AppLocale.tr(
            '未命中关键词，且尚未配置收到消息或兜底回复。',
            'No keyword matched and no fallback configured.',
          );
          tag = AppLocale.tr('未配置兜底', 'No Fallback');
        }
      }
    }

    setState(() {
      _panelExpanded = true;
      _linkPreviewToast = null;
      _messages.add(_PreviewMessage(visitor: true, text: text));
      _messages.add(_PreviewMessage(visitor: false, text: reply, sourceTag: tag));
      if (triggerWaiting) _waitingForAgent = true;
    });
    _scrollToBottom();
  }

  /// 模拟访客点击快捷方式、服务跳转链接、图文卡片或自定义菜单项。
  void _triggerChannelItem(Map<String, dynamic> item) {
    final title = asString(item['title']).trim();
    final action = asString(item['action']).trim();
    final value = asString(item['value']).trim();
    if (action == 'LINK') {
      setState(() {
        _linkPreviewToast = value.isNotEmpty
            ? AppLocale.tr('访客将新窗口打开：$value', 'Opens URL: $value')
            : AppLocale.tr('访客将打开配置的跳转链接', 'Opens configured URL');
      });
      return;
    }
    if (action == 'HANDOFF') {
      final msg = asString(widget.config['handoffMessage']).trim();
      setState(() {
        _linkPreviewToast = null;
        _messages.add(_PreviewMessage(
          visitor: true,
          text: title.isNotEmpty ? title : AppLocale.tr('转人工客服', 'Human Agent'),
        ));
        _messages.add(_PreviewMessage(
          visitor: false,
          text: msg.isNotEmpty
              ? msg
              : AppLocale.tr('正在为您转接人工客服，请稍候。', 'Connecting you to an agent.'),
          sourceTag: AppLocale.tr('转人工动作', 'Handoff'),
        ));
        _waitingForAgent = true;
      });
      _scrollToBottom();
      return;
    }
    setState(() {
      _linkPreviewToast = null;
      _messages.add(_PreviewMessage(
        visitor: true,
        text: title.isNotEmpty ? title : AppLocale.tr('点击服务项', 'Selected item'),
      ));
      _messages.add(_PreviewMessage(
        visitor: false,
        text: value.isNotEmpty
            ? value
            : AppLocale.tr('已触发预设回复内容', 'Preset reply sent'),
        sourceTag: AppLocale.tr('快捷动作回复', 'Item Reply'),
      ));
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasConversation = _messages.isNotEmpty || _waitingForAgent;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E8FF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14635BFF),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部工具栏：标题 + 实时指示 + 终端切换 + 重置。
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    AppLocale.tr('访客真实效果预览', 'Live Visitor Preview'),
                    style: RelayTheme.uiText(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasConversation)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() {
                          _messages.clear();
                          _waitingForAgent = false;
                          _linkPreviewToast = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF4F5FF),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E7FF)),
                          ),
                          child: Text(
                            AppLocale.tr('重置', 'Reset'),
                            style: RelayTheme.uiText(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4FA),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _modePill(
                          label: AppLocale.tr('桌面浮窗', 'Web'),
                          active: _mode == PreviewDeviceMode.desktopWeb,
                          onTap: () => setState(() {
                            _mode = PreviewDeviceMode.desktopWeb;
                            _panelExpanded = true;
                          }),
                        ),
                        _modePill(
                          label: AppLocale.tr('手机 H5', 'H5'),
                          active: _mode == PreviewDeviceMode.mobileH5,
                          onTap: () => setState(() {
                            _mode = PreviewDeviceMode.mobileH5;
                            _panelExpanded = true;
                          }),
                        ),
                        _modePill(
                          label: 'App',
                          active: _mode == PreviewDeviceMode.mobileApp,
                          onTap: () => setState(() {
                            _mode = PreviewDeviceMode.mobileApp;
                            _panelExpanded = true;
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (widget.showScenarioBar) ...[
            const SizedBox(height: 10),
            _buildScenarioBar(),
          ],
          const SizedBox(height: 12),
          // 拟真预览舞台：桌面端渲染真实网页壳 + 右下角浮窗，移动端渲染真机外框。
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            child: _mode == PreviewDeviceMode.desktopWeb
                ? _buildDesktopBrowserStage()
                : _buildMobilePhoneStage(isApp: _mode == PreviewDeviceMode.mobileApp),
          ),
          const SizedBox(height: 10),
          Text(
            AppLocale.tr(
              '提示：左侧输入即刻同步到预览，可直接点击问题、卡片、链接或在输入框发消息测试。',
              'Edits sync live. Click questions, cards, links or type below to test.',
            ),
            textAlign: TextAlign.center,
            style: RelayTheme.uiText(
              fontSize: 11,
              color: const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  /// 自动回复场景快测条：支持切换在线/无人在线状态及一键发送测试句。
  Widget _buildScenarioBar() {
    final enabledKeywords = _listField('keywordRules')
        .where((r) => r['enabled'] == true)
        .map((r) => ((r['keywords'] as List?) ?? const [])
            .map((e) => '$e'.trim())
            .firstWhere((e) => e.isNotEmpty, orElse: () => ''))
        .where((k) => k.isNotEmpty)
        .take(2)
        .toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E8FF)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() => _simulateOffline = !_simulateOffline),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _simulateOffline
                    ? const Color(0xFFFFF7ED)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _simulateOffline
                      ? const Color(0xFFFED7AA)
                      : const Color(0xFFA7F3D0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _simulateOffline
                          ? const Color(0xFFEA580C)
                          : const Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _simulateOffline
                        ? AppLocale.tr('模拟：无人在线', 'Sim: Offline')
                        : AppLocale.tr('模拟：客服在线', 'Sim: Online'),
                    style: RelayTheme.uiText(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _simulateOffline
                          ? const Color(0xFFC2410C)
                          : const Color(0xFF047857),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _quickTestChip(
            label: AppLocale.tr('试发消息', 'Test Msg'),
            onTap: () => _simulateVisitorMessage(
              AppLocale.tr('你好，请问这个怎么使用？', 'Hello, how does this work?'),
            ),
          ),
          _quickTestChip(
            label: AppLocale.tr('试转人工', 'Test Handoff'),
            onTap: () {
              final handoff = _stringListField('handoffKeywords');
              _simulateVisitorMessage(
                handoff.isNotEmpty ? handoff.first : AppLocale.tr('人工', 'agent'),
              );
            },
          ),
          for (final kw in enabledKeywords)
            _quickTestChip(
              label: '测「$kw」',
              onTap: () => _simulateVisitorMessage(kw),
            ),
        ],
      ),
    );
  }

  Widget _quickTestChip({required String label, required VoidCallback onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0xFFD9DDFF)),
        ),
        child: Text(
          label,
          style: RelayTheme.uiText(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF4F46E5),
          ),
        ),
      ),
    );
  }

  /// 桌面端拟真浏览器网页外框 + 右下角可收起/展开的悬浮客服窗。
  Widget _buildDesktopBrowserStage() {
    final host = (widget.previewHost ?? '').trim().isNotEmpty
        ? widget.previewHost!.trim()
        : 'https://your-site.com';
    return Container(
      key: const ValueKey('preview-desktop-web'),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDDE2F4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x121E1B4B),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 拟真浏览器顶栏（窗口控制点 + 地址栏）。
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: const BoxDecoration(
              color: Color(0xFFECEFFA),
              border: Border(bottom: BorderSide(color: Color(0xFFDDE2F4))),
            ),
            child: Row(
              children: [
                _browserDot(const Color(0xFFFF5F56)),
                const SizedBox(width: 5),
                _browserDot(const Color(0xFFFFBD2E)),
                const SizedBox(width: 5),
                _browserDot(const Color(0xFF27C93F)),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFDCE1F2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_outline_rounded,
                            size: 11, color: Color(0xFF10B981)),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RelayTheme.uiText(
                              fontSize: 10.5,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 网页主体背景 + 右下角悬浮聊天窗与悬浮气泡按钮。
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF8F9FE),
                  Color(0xFFF1EEFF),
                  Color(0xFFEDF4FF),
                ],
              ),
            ),
            child: Stack(
              children: [
                // 背后淡化的真实官网结构骨架，衬托右下角浮窗的真实挂靠感。
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBD5E1).withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 56,
                              height: 8,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBD5E1).withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              width: 34,
                              height: 7,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBD5E1).withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 34,
                              height: 7,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBD5E1).withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Container(
                          width: 140,
                          height: 12,
                          decoration: BoxDecoration(
                            color: const Color(0xFFCBD5E1).withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: 200,
                          height: 8,
                          decoration: BoxDecoration(
                            color: const Color(0xFFCBD5E1).withValues(alpha: 0.38),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // 右下角真实悬浮聊天窗与圆形客服浮标。
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (_panelExpanded)
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 344),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border:
                                    Border.all(color: const Color(0xFFE2E7FF)),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x261E1B4B),
                                    blurRadius: 28,
                                    offset: Offset(0, 12),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _buildChatWindowBody(
                                isMobile: false,
                                streamHeight: 332,
                              ),
                            ),
                          ),
                        )
                      else
                        Container(
                          height: 150,
                          alignment: Alignment.bottomRight,
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: const Color(0xFFE2E7FF)),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x161E1B4B),
                                  blurRadius: 12,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Text(
                              AppLocale.tr(
                                '点击右下角客服浮标即可展开咨询窗',
                                'Click launcher button to open chat',
                              ),
                              style: RelayTheme.uiText(
                                fontSize: 11.5,
                                color: const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Tooltip(
                        message: _panelExpanded
                            ? AppLocale.tr('收起浮窗查看气泡样式', 'Minimize widget')
                            : AppLocale.tr('展开客服聊天窗', 'Open widget'),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(
                            () => _panelExpanded = !_panelExpanded,
                          ),
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x44635BFF),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(
                                  _panelExpanded
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.chat_bubble_rounded,
                                  color: Colors.white,
                                  size: _panelExpanded ? 24 : 20,
                                ),
                                if (!_panelExpanded)
                                  Positioned(
                                    right: 8,
                                    top: 8,
                                    child: Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF4ADE80),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.white, width: 1.5),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _browserDot(Color color) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  /// 手机端 H5 / App 拟真全面屏机身外框预览。
  Widget _buildMobilePhoneStage({required bool isApp}) {
    return Container(
      key: ValueKey('preview-mobile-${isApp ? 'app' : 'h5'}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF7F2FA),
            Color(0xFFEBE8FF),
            Color(0xFFE8F1FF),
          ],
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 312),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 机身左侧静音键与音量键。
              Positioned(
                left: -3,
                top: 82,
                child: Container(
                  width: 3,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Color(0xFF3F3F46),
                    borderRadius:
                        BorderRadius.horizontal(left: Radius.circular(2)),
                  ),
                ),
              ),
              Positioned(
                left: -3,
                top: 118,
                child: Container(
                  width: 3,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFF3F3F46),
                    borderRadius:
                        BorderRadius.horizontal(left: Radius.circular(2)),
                  ),
                ),
              ),
              Positioned(
                left: -3,
                top: 168,
                child: Container(
                  width: 3,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFF3F3F46),
                    borderRadius:
                        BorderRadius.horizontal(left: Radius.circular(2)),
                  ),
                ),
              ),
              // 机身右侧电源键。
              Positioned(
                right: -3,
                top: 136,
                child: Container(
                  width: 3,
                  height: 58,
                  decoration: const BoxDecoration(
                    color: Color(0xFF3F3F46),
                    borderRadius:
                        BorderRadius.horizontal(right: Radius.circular(2)),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF18181B),
                  borderRadius: BorderRadius.circular(40),
                  border:
                      Border.all(color: const Color(0xFF3F3F46), width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x2E1E1B4B),
                      blurRadius: 30,
                      offset: Offset(0, 14),
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF9FF),
                    borderRadius: BorderRadius.circular(32),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildChatWindowBody(
                        isMobile: true,
                        isApp: isApp,
                        streamHeight: 330,
                      ),
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.only(bottom: 7, top: 3),
                        alignment: Alignment.center,
                        child: Container(
                          width: 98,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFCBD5E1),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 拟真访客端聊天主体（与 `packages/widget/src/ui.ts` 结构一一对应）。
  Widget _buildChatWindowBody({
    required bool isMobile,
    bool isApp = false,
    required double streamHeight,
  }) {
    final openReply = asString(widget.config['openReply']).trim();
    final guideText = asString(widget.config['guideText']).trim();
    final guideQuestions = _stringListField('guideQuestions').take(12).toList();
    final cards = _listField('cards');
    final quickLinks = _listField('quickLinks');
    final diversionLinks = _listField('diversionLinks');
    final menuItems = _listField('menuItems');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildWidgetHeader(isMobile: isMobile, isApp: isApp),
        // 聊天消息流区域。
        Container(
          color: const Color(0xFFF6F7FB),
          height: streamHeight,
          child: ListView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9ECF5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    AppLocale.tr('今天 09:41', 'Today 09:41'),
                    style: RelayTheme.uiText(
                      fontSize: 10,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ),
              ),
              // 欢迎语气泡（与真实访客端 `.rd-empty` 一致）。
              _focusWrap(
                active: widget.focusZone == PreviewFocusZone.welcome,
                tag: AppLocale.tr('欢迎语', 'Welcome'),
                child: _welcomeBubble(openReply),
              ),
              // 猜您想问（与真实访客端 `.rd-welcome-suggestions` 一致）。
              if (guideQuestions.isNotEmpty || guideText.isNotEmpty) ...[
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.only(left: 31),
                  child: _focusWrap(
                    active: widget.focusZone == PreviewFocusZone.questions,
                    tag: AppLocale.tr('常见问题', 'FAQ'),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0xFFE5E8FF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            guideText.isNotEmpty
                                ? guideText
                                : AppLocale.tr('猜您想问', 'Suggested Questions'),
                            style: RelayTheme.uiText(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF4F46E5),
                            ),
                          ),
                          if (guideQuestions.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final q in guideQuestions)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () => _simulateVisitorMessage(q),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF3F4FF),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                            color: const Color(0xFFD6DAFF)),
                                      ),
                                      child: Text(
                                        q,
                                        style: RelayTheme.uiText(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF4338CA),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              // 欢迎图文卡片（渲染全部卡片，支持真实图片与点击动作）。
              if (cards.isNotEmpty) ...[
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.only(left: 31),
                  child: _focusWrap(
                    active: widget.focusZone == PreviewFocusZone.cards,
                    tag: AppLocale.tr('图文卡片', 'Rich Cards'),
                    child: Column(
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _previewRichCard(cards[i]),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              // 模拟对话流。
              for (final msg in _messages) ...[
                const SizedBox(height: 10),
                _buildMessageRow(msg),
              ],
              // 链接跳转即时提示条。
              if (_linkPreviewToast != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.open_in_new_rounded,
                          size: 13, color: Color(0xFF059669)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _linkPreviewToast!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: RelayTheme.uiText(
                            fontSize: 11,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _linkPreviewToast = null),
                        child: const Icon(Icons.close_rounded,
                            size: 14, color: Color(0xFF059669)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        // 转人工等待横幅（与真实访客端 `.rd-waiting` 一致）。
        if (_waitingForAgent)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFFFFFBEB),
              border: Border(top: BorderSide(color: Color(0xFFFDE68A))),
            ),
            child: Row(
              children: [
                const Icon(Icons.support_agent_rounded,
                    size: 13, color: Color(0xFFD97706)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      '已为您转接人工客服，请稍候…',
                      'Waiting for a human agent to join…',
                    ),
                    style: RelayTheme.uiText(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ),
          ),
        // 输入框上方快捷方式与服务跳转链接条（与真实访客端 `.rd-channel` 一致）。
        if (quickLinks.isNotEmpty || diversionLinks.isNotEmpty)
          _focusWrap(
            active: widget.focusZone == PreviewFocusZone.quickLinks ||
                widget.focusZone == PreviewFocusZone.diversionLinks,
            tag: widget.focusZone == PreviewFocusZone.diversionLinks
                ? AppLocale.tr('服务跳转链接', 'Service Links')
                : AppLocale.tr('快捷方式', 'Quick Links'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFECEEF8))),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in quickLinks) _channelChip(item, isLinkBar: false),
                  for (final item in diversionLinks) _channelChip(item, isLinkBar: true),
                ],
              ),
            ),
          ),
        // 真实可输入测试消息的底部输入栏。
        _composerPreview(),
        // 底部自定义菜单栏。
        if (menuItems.isNotEmpty)
          _focusWrap(
            active: widget.focusZone == PreviewFocusZone.menuItems,
            tag: AppLocale.tr('底部菜单', 'Bottom Menu'),
            child: _menuBarPreview(menuItems),
          ),
      ],
    );
  }

  /// 当前编辑区域的高亮定位外框，帮助管理员一眼看出改动落在哪一块。
  Widget _focusWrap({
    required bool active,
    required String tag,
    required Widget child,
  }) {
    if (!active) return child;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF635BFF), width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22635BFF),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            right: 6,
            top: -8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: const Color(0xFF635BFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                tag,
                style: RelayTheme.uiText(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWidgetHeader({required bool isMobile, required bool isApp}) {
    final header = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF635BFF), Color(0xFF7C3AED), Color(0xFF9333EA)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isMobile) _buildPhoneStatusBar(isApp: isApp),
          Padding(
            padding: EdgeInsets.fromLTRB(
              isMobile ? 10 : 14,
              isMobile ? 4 : 12,
              isMobile ? 10 : 12,
              12,
            ),
            child: Row(
              children: [
                if (isMobile) ...[
                  const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 14,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 6),
                ],
                const KeenChatColorBadge(
                  icon: Icons.support_agent_rounded,
                  glyph: KeenChatGlyph.messages,
                  palette: KeenChatIconPalettes.ai,
                  size: 32,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RelayTheme.uiText(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: _simulateOffline
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFF4ADE80),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _simulateOffline
                                  ? AppLocale.tr('当前无人在线 · 留言模式', 'Offline')
                                  : _displaySubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RelayTheme.uiText(
                                fontSize: 10.5,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    AppLocale.tr('中文', 'EN'),
                    style: RelayTheme.uiText(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (!isMobile) ...[
                  const SizedBox(width: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _panelExpanded = false),
                    child: const Padding(
                      padding: EdgeInsets.all(3),
                      child: Icon(Icons.remove_rounded,
                          size: 16, color: Colors.white70),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return _focusWrap(
      active: widget.focusZone == PreviewFocusZone.header,
      tag: AppLocale.tr('窗口顶栏', 'Header'),
      child: header,
    );
  }

  Widget _buildPhoneStatusBar({required bool isApp}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 14, 4),
      child: Row(
        children: [
          const SizedBox(
            width: 40,
            child: Text(
              '09:41',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                width: 76,
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF09090B),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Flexible(
            fit: FlexFit.loose,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isApp)
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'APP',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  const Icon(Icons.signal_cellular_alt_rounded,
                      size: 11.5, color: Colors.white),
                  const SizedBox(width: 2),
                  const Icon(Icons.wifi_rounded, size: 11.5, color: Colors.white),
                  const SizedBox(width: 2),
                  const Icon(Icons.battery_full_rounded,
                      size: 13, color: Colors.white),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _welcomeBubble(String openReply) {
    final hasCustom = openReply.isNotEmpty;
    final bodyText = hasCustom
        ? openReply
        : AppLocale.tr(
            '您好！欢迎咨询，请问有什么可以帮您？',
            'Hi there! How can we help you today?',
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const KeenChatColorBadge(
          icon: Icons.smart_toy_outlined,
          glyph: KeenChatGlyph.automation,
          palette: KeenChatIconPalettes.ai,
          size: 25,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
              border: Border.all(color: const Color(0xFFE5E8FF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppLocale.tr('欢迎来到 $_displayTitle',
                            'Welcome to $_displayTitle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RelayTheme.uiText(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    if (!hasCustom)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          AppLocale.tr('默认', 'Default'),
                          style: RelayTheme.uiText(
                            fontSize: 9.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  bodyText,
                  style: RelayTheme.uiText(
                    fontSize: 11.5,
                    height: 1.48,
                    color: hasCustom
                        ? const Color(0xFF334155)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewRichCard(Map<String, dynamic> card) {
    final title = asString(card['title']).trim();
    final desc = asString(card['description']).trim();
    final imageUrl = asString(card['imageUrl']).trim();
    final action = asString(card['action']).trim();
    final hasImage = imageUrl.startsWith('http://') ||
        imageUrl.startsWith('https://');
    final actionText = action == 'LINK'
        ? AppLocale.tr('打开链接', 'Open Link')
        : action == 'HANDOFF'
            ? AppLocale.tr('联系人工客服', 'Human Agent')
            : AppLocale.tr('查看详情', 'View Details');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7F5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: hasImage
                ? Image.network(
                    imageUrl,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _cardPlaceholderIcon(),
                  )
                : _cardPlaceholderIcon(),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? AppLocale.tr('服务卡片', 'Service Card') : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RelayTheme.uiText(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RelayTheme.uiText(
                      fontSize: 10.5,
                      height: 1.38,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _triggerChannelItem(card),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4FF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFD6DAFF)),
                    ),
                    child: Text(
                      actionText,
                      style: RelayTheme.uiText(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF4F46E5),
                      ),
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

  Widget _cardPlaceholderIcon() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: const Color(0xFFF1EFFF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(
        Icons.article_outlined,
        size: 20,
        color: Color(0xFF635BFF),
      ),
    );
  }

  Widget _channelChip(Map<String, dynamic> item, {required bool isLinkBar}) {
    final title = asString(item['title']).trim();
    final label = title.isEmpty ? AppLocale.tr('服务入口', 'Item') : title;

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => _triggerChannelItem(item),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
        decoration: BoxDecoration(
          color: isLinkBar ? const Color(0xFFF0FDFA) : const Color(0xFFF4F5FF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isLinkBar
                ? const Color(0xFF99F6E4)
                : const Color(0xFFD6DAFF),
          ),
        ),
        child: Text(
          label,
          style: RelayTheme.uiText(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: isLinkBar
                ? const Color(0xFF0F766E)
                : const Color(0xFF4338CA),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageRow(_PreviewMessage msg) {
    if (msg.visitor) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 215),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(14),
              topRight: Radius.circular(4),
              bottomLeft: Radius.circular(14),
              bottomRight: Radius.circular(14),
            ),
          ),
          child: Text(
            msg.text,
            style: RelayTheme.uiText(
              fontSize: 11.5,
              height: 1.4,
              color: Colors.white,
            ),
          ),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const KeenChatColorBadge(
          icon: Icons.smart_toy_outlined,
          glyph: KeenChatGlyph.automation,
          palette: KeenChatIconPalettes.ai,
          size: 25,
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8.5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(14),
                    bottomLeft: Radius.circular(14),
                    bottomRight: Radius.circular(14),
                  ),
                  border: Border.all(color: const Color(0xFFE5E8FF)),
                ),
                child: Text(
                  msg.text,
                  style: RelayTheme.uiText(
                    fontSize: 11.5,
                    height: 1.45,
                    color: const Color(0xFF334155),
                  ),
                ),
              ),
              if (msg.sourceTag != null && msg.sourceTag!.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  msg.sourceTag!,
                  style: RelayTheme.uiText(
                    fontSize: 9.5,
                    color: const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _composerPreview() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFECEEFF))),
      ),
      child: Row(
        children: [
          const Icon(Icons.add_circle_outline_rounded,
              size: 17, color: Color(0xFF94A3B8)),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _inputCtrl,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF1E293B)),
              decoration: InputDecoration(
                hintText: AppLocale.tr('输入消息试试效果…', 'Type to test reply…'),
                hintStyle: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF94A3B8),
                ),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF5F6FA),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFFE5E8FF)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFF635BFF)),
                ),
              ),
              onSubmitted: (v) {
                _inputCtrl.clear();
                _simulateVisitorMessage(v);
              },
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.sentiment_satisfied_outlined,
              size: 17, color: Color(0xFF94A3B8)),
          const SizedBox(width: 6),
          Tooltip(
            message: AppLocale.tr('发送测试消息', 'Send test message'),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                final v = _inputCtrl.text;
                _inputCtrl.clear();
                _simulateVisitorMessage(v);
              },
              child: Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                  ),
                ),
                child: const Icon(
                  Icons.arrow_upward_rounded,
                  size: 15,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuBarPreview(List<Map<String, dynamic>> menuItems) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FD),
        border: Border(top: BorderSide(color: Color(0xFFECEEF8))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < menuItems.take(3).length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: const Color(0xFFE2E7FF),
              ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _triggerChannelItem(menuItems[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    asString(menuItems[i]['title']).trim().isEmpty
                        ? AppLocale.tr('菜单', 'Menu')
                        : asString(menuItems[i]['title']).trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: RelayTheme.uiText(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF334155),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _modePill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: active ? Colors.white : const Color(0x00FFFFFF),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: active
                  ? const Color(0x0F000000)
                  : const Color(0x00000000),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          label,
          style: RelayTheme.uiText(
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? const Color(0xFF1E293B) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}

/// 入口历史会话弹窗，用于查看指定客服入口最近 100 条会话及单条会话完整消息。
class ChannelHistoryDialog extends StatefulWidget {
  const ChannelHistoryDialog({
    super.key,
    required this.api,
    required this.inboxId,
    required this.inboxName,
  });

  final TongYuApi api;
  final String inboxId;
  final String inboxName;

  @override
  State<ChannelHistoryDialog> createState() => _ChannelHistoryDialogState();
}

class _ChannelHistoryDialogState extends State<ChannelHistoryDialog> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result =
          await widget.api.adminGet('inboxes/${widget.inboxId}/conversations');
      if (mounted) {
        setState(() {
          _items = asMapList(result['items']);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              AppLocale.tr(
                '${widget.inboxName} · 历史会话',
                '${widget.inboxName} · Conversations',
              ),
            ),
          ),
          KsRefreshIconButton(
            tooltip: AppLocale.tr('刷新', 'Refresh'),
            loading: _loading,
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        height: 460,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Text(_error!, style: TextStyle(color: scheme.error)))
                : _items.isEmpty
                    ? Center(
                        child: Text(
                          AppLocale.tr('此渠道还没有访客会话', 'No conversations yet'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final m = _items[index];
                          final name = asString(m['visitorName']);
                          final preview = asString(m['lastMessagePreview']);
                          final assignee = asString(m['assigneeName']);
                          final statusText = m['status'] == 'RESOLVED'
                              ? AppLocale.tr('已结束', 'Resolved')
                              : AppLocale.tr('进行中', 'Active');
                          return Material(
                            color: scheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: scheme.outlineVariant),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (_) => _ConversationTranscriptDialog(
                                  api: widget.api,
                                  inboxId: widget.inboxId,
                                  conversationId: asString(m['id']),
                                  visitorName: name,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Icon(Icons.person_outline_rounded,
                                        size: 18,
                                        color: scheme.onSurfaceVariant),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name.isEmpty
                                                ? AppLocale.tr('访客', 'Visitor')
                                                : name,
                                            style: RelayTheme.uiText(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (preview.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              preview,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: RelayTheme.uiText(
                                                fontSize: 12,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                          Text(
                                            '${m['source']} · ${assignee.isEmpty ? AppLocale.tr('待分配', 'Unassigned') : assignee} · $statusText',
                                            style: RelayTheme.uiText(
                                              fontSize: 11,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded,
                                        size: 18,
                                        color: scheme.onSurfaceVariant),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocale.tr('关闭', 'Close')),
        ),
      ],
    );
  }
}

/// 单条会话的历史消息详情弹窗，支持按游标分页加载。
class _ConversationTranscriptDialog extends StatefulWidget {
  const _ConversationTranscriptDialog({
    required this.api,
    required this.inboxId,
    required this.conversationId,
    required this.visitorName,
  });

  final TongYuApi api;
  final String inboxId;
  final String conversationId;
  final String visitorName;

  @override
  State<_ConversationTranscriptDialog> createState() =>
      _ConversationTranscriptDialogState();
}

class _ConversationTranscriptDialogState
    extends State<_ConversationTranscriptDialog> {
  final List<ChatMessage> _messages = [];
  bool _loading = false;
  bool _hasMore = true;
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
        widget.inboxId,
        widget.conversationId,
        after: _cursor,
      );
      if (!mounted) return;
      setState(() {
        final ids = _messages.map((m) => m.id).toSet();
        _messages.addAll(page.items.where((m) => !ids.contains(m.id)));
        _cursor = page.lastSequence;
        _hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleName = widget.visitorName.trim().isEmpty
        ? AppLocale.tr('访客', 'Visitor')
        : widget.visitorName.trim();
    return AlertDialog(
      title: Text(AppLocale.tr('$titleName 的消息', '$titleName Messages')),
      content: SizedBox(
        width: 620,
        height: 460,
        child: Column(
          children: [
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Expanded(
              child: ListView(
                children: [
                  for (final m in _messages)
                    ListTile(
                      dense: true,
                      title: Text(
                        m.deletedAt != null
                            ? AppLocale.tr('消息已撤回', 'Message recalled')
                            : m.content.isNotEmpty
                                ? m.content
                                : '[${m.messageType}]',
                      ),
                      subtitle: Text(
                        '${m.senderType == 'VISITOR' ? AppLocale.tr('访客', 'Visitor') : m.senderName.isEmpty ? AppLocale.tr('客服助手', 'Assistant') : m.senderName}${m.isPrivate ? AppLocale.tr(' · 内部备注', ' · Internal Note') : ''} · ${m.createdAt}',
                      ),
                    ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (!_loading && _messages.isEmpty && _error == null)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(AppLocale.tr('还没有消息', 'No messages yet')),
                      ),
                    ),
                ],
              ),
            ),
            if (!_loading && (_hasMore || _error != null))
              TextButton(
                onPressed: _load,
                child: Text(
                  _error == null
                      ? AppLocale.tr('加载更多消息', 'Load More')
                      : AppLocale.tr('重试', 'Retry'),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocale.tr('关闭', 'Close')),
        ),
      ],
    );
  }
}
