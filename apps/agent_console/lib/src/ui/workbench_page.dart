import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tongyu_agent_console/src/ui/alert_enable_banner.dart';
import 'package:tongyu_agent_console/src/ui/pwa_panel.dart';
import 'package:tongyu_agent_console/src/util/host_session.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) '../util/message_alert_web.dart';
import 'package:tongyu_agent_console/src/util/group_window_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/group_window_web.dart';
import 'package:tongyu_agent_console/src/ui/groups_page.dart';
import 'package:tongyu_agent_console/src/ui/notification_center.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/notice_hub.dart';
import 'package:tongyu_agent_console/src/util/notice.dart';
import 'package:tongyu_agent_console/src/util/push_bridge_stub.dart'
    if (dart.library.html) '../util/push_bridge_web.dart';
import 'package:tongyu_agent_console/src/util/website.dart';
import 'package:tongyu_agent_console/src/util/app_platform.dart';
import 'package:tongyu_agent_console/src/util/app_update.dart';
import 'dart:async';
import 'package:tongyu_agent_console/src/ui/overview_page.dart';
import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/theme.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/realtime/console_socket.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/ui/browser_back_page_route.dart';
import 'package:tongyu_agent_console/src/ui/chat_panel.dart';
import 'package:tongyu_agent_console/src/ui/conversation_list.dart';
import 'package:tongyu_agent_console/src/ui/mobile_conversation_view.dart';
import 'package:flutter/foundation.dart';
import 'package:tongyu_agent_console/src/ui/mobile_workbench_nav.dart';
import 'package:tongyu_agent_console/src/ui/reception_guidance.dart';
import 'package:tongyu_agent_console/src/ui/automation_page.dart';
import 'package:tongyu_agent_console/src/ui/integration_page.dart';
import 'package:tongyu_agent_console/src/ui/knowledge_page.dart';
import 'package:tongyu_agent_console/src/ui/settings_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_support.dart';
import 'package:tongyu_agent_console/src/ui/tenant_admin_page.dart';
import 'package:tongyu_agent_console/src/ui/stats_page.dart';
import 'package:tongyu_agent_console/src/ui/tickets_page.dart';
import 'package:tongyu_agent_console/src/ui/visitors_crm_page.dart';
import 'package:tongyu_agent_console/src/ui/visitor_sidebar.dart';
import 'package:tongyu_agent_console/src/ui/conversation_context_panel.dart';
import 'package:tongyu_agent_console/src/util/attachment_picker.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/web_emoji_font.dart';
import 'package:tongyu_agent_console/src/util/browser_history.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/voice_player.dart';

/// The console's top-level sections.
enum WorkbenchSection {
  overview,
  conversations,
  tickets,
  visitors,
  groups,
  stats,
  knowledge,
  integrations,

  /// 关键词 / 欢迎语 / 营业时间与值班；需套餐 automation + 主管。
  automation,

  /// H5/App 渠道与图文菜单；需套餐 channels + 主管。
  channels,
  enterprise,
  settings,

  /// 手机底栏「更多」枢纽页；宽屏侧栏不展示此项。
  more,
}

// 安卓无底栏的二级页只延伸背景到手势区，防止滚动内容被系统横条盖住。
Widget _mobilePageEdge(BuildContext context, Widget page) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(top: false, left: false, right: false, child: page),
    );
  }
  if (!BrowserChrome.fixedNavigationBar ||
      MediaQuery.viewInsetsOf(context).bottom > 0) {
    return page;
  }
  return DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment(0, .985),
        colors: [Colors.white, Color(0x00FFFFFF)],
      ),
    ),
    child: page,
  );
}

/// The signed-in shell: a rail of sections, the conversation queue, the open
/// thread and the customer record.
///
/// The layout is driven by width rather than by platform, because the same build
/// runs in a browser, on a desktop and on a phone. Three panes need genuine room
/// (a queue, a thread and a profile side by side), so the customer record only
/// sits inline on a wide window and becomes a pushed page below that; on a phone
/// even the queue and the thread take turns. Everything stays reachable at every
/// size, which is the property that matters — an agent on a phone during a
/// commute must not lose access to the customer's history.
class WorkbenchPage extends StatefulWidget {
  const WorkbenchPage({
    super.key,
    required this.session,
    this.noticeHub,
    this.picker,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  final SessionController session;

  /// 和应用壳共用的右下角通知。测试不传时，这一页自己建一个。
  final NoticeHubController? noticeHub;

  /// Injectable so widget tests can drive the composer without a platform
  /// channel; production passes null and gets the real image picker.
  final AttachmentPicker? picker;

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<WorkbenchPage> createState() => _WorkbenchPageState();
}

class _WorkbenchPageState extends State<WorkbenchPage> {
  late final WorkbenchController _workbench;
  late final AttachmentPicker _picker;

  /// 登录后直接进客户消息，避免首页绕一圈才开始干活。
  WorkbenchSection _section = WorkbenchSection.conversations;

  /// 桌面端左侧分组侧栏折叠状态；宽屏默认展开 216px，可手动收起为 68px 图标轨。
  bool _sidebarCollapsed = false;
  int _enterpriseTab = 0;
  int _createMemberRequest = 0;

  void _openEnterprise([int tab = 0, bool create = false]) {
    setState(() {
      _section = WorkbenchSection.enterprise;
      _enterpriseTab = tab;
      _createMemberRequest = create ? _createMemberRequest + 1 : 0;
    });
  }

  String get _tenantLabel {
    final tenant = widget.session.tenant;
    final parts = [tenant?.name, tenant?.slug]
        .whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty);
    return parts.isEmpty ? AppLocale.tr('企业信息暂不可用', 'Workspace unavailable') : parts.join(' · ');
  }

  /// 手机「更多」点进的二级页路由；与 section 切换分开，避免外层返回条 + 路由 pop 叠两次动画。
  BrowserBackPageRoute<void>? _moreChildRoute;

  /// 「更多」二级页与边缘手势 / 系统返回共用：按钮 pop 与 popstate 都只退一层，不直跳首页。
  final _moreBrowserHistory = BrowserHistoryGate();
  StreamSubscription<void>? _moreBrowserBack;

  /// True while the customer record is open as a pushed page on a narrow window.
  bool _profileOpen = false;
  final _assistDraft = ValueNotifier<AssistResult?>(null);
  final _contextPanelTab = ValueNotifier<int>(0);
  Timer? _planRefresh;
  StreamSubscription<String>? _notificationNavigation;
  Map<String, dynamic> _features = {};
  String _currentPlan = '';
  bool _loadingPlan = false;
  Future<void> _refreshPlan() async {
    if (_loadingPlan) return;
    _loadingPlan = true;
    try {
      final result = await widget.session.api.entitlements();
      if (mounted) {
        setState(() {
          _features = Map<String, dynamic>.from(result['features'] as Map);
          _currentPlan = (result['plan'] ?? '').toString().toUpperCase();
        });
      }
    } catch (_) {
      // The API rechecks the plan on every protected operation.
    } finally {
      _loadingPlan = false;
    }
  }

  bool _hasSection(WorkbenchSection section) =>
      _sections(widget.session.agent).any((s) => s.section == section);

  bool _has(String feature) => _features[feature] == true;

  Set<String> _autoAcceptInboxIdsOf(SessionController session) => {
        for (final inbox in session.inboxes)
          if (inbox.autoAccept) inbox.id,
      };

  @override
  void initState() {
    super.initState();
    initializeMessageAlerts();
    // 边缘滑动 / 浏览器后退：只卸当前「更多」二级页，与顶栏返回同一条 Navigator 栈。
    _moreBrowserBack = _moreBrowserHistory.listen(_onMoreBrowserBack);
    _notificationNavigation = notificationConversationEvents().listen((id) {
      if (mounted && RegExp(r'^(?:ticket:)?[0-9a-fA-F-]{36}$').hasMatch(id)) {
        _openNotificationConversation(id);
      }
    });
    _workbench = WorkbenchController(
      api: widget.session.api,
      selfId: widget.session.agent?.id ?? '',
      seesTeam: widget.session.agent?.role == 'SUPERVISOR',
      autoAcceptInboxIds: _autoAcceptInboxIdsOf(widget.session),
      noticeHub: widget.noticeHub,
    );
    widget.noticeHub?.onOpen = _openNotificationConversation;
    _workbench.setInboxNames(widget.session.inboxes);
    _picker = widget.picker ?? ImageAttachmentPicker();
    unawaited(_refreshPlan());
    _planRefresh =
        Timer.periodic(const Duration(seconds: 5), (_) => _refreshPlan());
    _workbench.onGroupUpdated = checkIncomingCall;
    _workbench.connectRealtime();
    unawaited(_openInitialConversation());
    unawaited(_workbench.loadReferenceData());
    unawaited(_loadMenuConfig());
    // 安卓安装包：版本检查 + 本机轮询提醒/角标（非云推送；杀进程不管）。
    // iOS 只用 PWA 通道，不走这里。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(promptAndroidAppUpdateIfNeeded(
        context,
        serverBase: widget.session.api.server,
      ));
      if (runningOnAndroid) {
        unawaited(pushNeedsEnable(widget.session.api));
      }
      if (widget.session.newlyProvisioned) {
        widget.session.consumeNewlyProvisioned();
        unawaited(_showOnboardingEmbedDialog());
      }
      // 登录后延迟 1.5 秒在后台按需拉取 Web 彩色表情字体，避免阻塞登录与工作台首屏渲染。
      if (kIsWeb) {
        Timer(const Duration(milliseconds: 1500), () {
          if (mounted) {
            unawaited(ensureWebEmojiFont());
          }
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant WorkbenchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 入口「自动接单」可能在企业管理页改过，每次重建都同步到工作台。
    _workbench.setAutoAcceptInboxIds(_autoAcceptInboxIdsOf(widget.session));
    _workbench.setInboxNames(widget.session.inboxes);
  }

  Future<void> _openInitialConversation() async {
    await _workbench.refreshConversations();
    final initialTicket = Uri.base.queryParameters['ticket']?.trim() ?? '';
    if (mounted &&
        RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(initialTicket) &&
        _hasSection(WorkbenchSection.tickets)) {
      _openNotificationTicket(initialTicket);
      return;
    }
    final id = hostConversationId ?? await initialNotificationConversation();
    if (mounted && id != null) _openNotificationConversation(id);
  }

  /// 打开当前空间首个客服入口的真实独立访客聊天页，便于新用户无需修改网站即可立即模拟访客试聊。
  Future<void> _launchVisitorSandbox() async {
    final inboxes = widget.session.inboxes;
    if (inboxes.isEmpty) {
      if (mounted) {
        showDeskNotice(context, AppLocale.tr('请先在「企业管理」中创建客服入口', 'Please create an inbox first'));
      }
      return;
    }
    final endpoint = widget.session.api.server.replaceAll(RegExp(r'/+$'), '');
    final inboxKey = Uri.encodeComponent(inboxes.first.publicKey);
    final testUrl = Uri.parse(
      '$endpoint/h5/$inboxKey?source=WEB&displayName=${Uri.encodeQueryComponent(AppLocale.tr('体验访客', 'Demo Visitor'))}',
    );
    final opened = await launchUrl(testUrl, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      await Clipboard.setData(ClipboardData(text: testUrl.toString()));
      if (!mounted) return;
      showDeskNotice(
        context,
        AppLocale.tr('浏览器拦截了弹窗，已复制访客体验链接，请在新标签页粘贴打开',
            'Popup blocked. Demo visitor link copied to clipboard.'),
      );
    }
  }

  /// 为首次自助开通免费体验空间的新企业展示 Luminous 30 秒快速体验与嵌入指引弹窗。
  Future<void> _showOnboardingEmbedDialog() async {
    if (!mounted) return;
    final inboxes = widget.session.inboxes;
    final firstInbox = inboxes.isNotEmpty ? inboxes.first : null;
    final endpoint = widget.session.api.server.replaceAll(RegExp(r'/+$'), '');
    final inboxKey = firstInbox?.publicKey ?? '';
    final snippet = inboxKey.isNotEmpty
        ? '<script>window.TongYuSettings={endpoint:"$endpoint",inboxKey:"$inboxKey"};</script>\n'
            '<script src="$endpoint/widget.js" async></script>'
        : '<script src="$endpoint/widget.js" async></script>';
    await showDialog<void>(
      context: context,
      builder: (ctx) => LuminousDialog(
        title: AppLocale.tr('免费体验空间已开通', '7-Day Free Trial Ready'),
        subtitle: AppLocale.tr(
          '已自动预置常见 AI 知识库与快捷话术，无需改网站即可先点下方按钮体验真实对话',
          'Starter AI knowledge & canned replies are ready. Test live chat immediately or copy your snippet.',
        ),
        icon: Icons.rocket_launch_rounded,
        palette: KeenChatIconPalettes.inbox,
        width: 540,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocale.tr(
                '将下方两行代码粘贴到网站 </body> 标签前，或直接点击「立即模拟访客试聊」在当前页面实时体验访客进线与 AI 回复：',
                'Paste the snippet before </body> on your site, or click "Test Visitor Chat" to experience live chat and AI replies immediately:',
              ),
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF475569),
                  ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE6E4F6)),
              ),
              child: SelectableText(
                snippet,
                style: RelayTheme.codeText(
                  fontSize: 12,
                  color: const Color(0xFF131B2E),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() => _section = WorkbenchSection.integrations);
            },
            child: Text(AppLocale.tr('前往渠道与接入', 'Open Integrations')),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: snippet));
              if (!mounted || !ctx.mounted) return;
              showDeskNotice(
                context,
                AppLocale.tr('嵌入代码已复制，粘贴到网页即可体验', 'Embed snippet copied to clipboard'),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 15),
            label: Text(AppLocale.tr('复制挂件代码', 'Copy Code')),
          ),
          LuminousPrimaryButton(
            label: AppLocale.tr('立即模拟访客试聊', 'Test Visitor Chat'),
            onPressed: () {
              Navigator.of(ctx).pop();
              unawaited(_launchVisitorSandbox());
            },
          ),
        ],
      ),
    );
  }

  /// 响应通知中心、右下角浮层或系统推送点击：带 `ticket:` 前缀时跳转工单中心并展开详情抽屉，其余打开对应客户会话。
  void _openNotificationConversation(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.startsWith('ticket:')) {
      _openNotificationTicket(trimmed.substring(7));
      return;
    }
    setState(() => _section = WorkbenchSection.conversations);
    unawaited(_workbench.select(trimmed));
  }

  /// 切换至「工单中心」分区并打开指定工单的详情抽屉。
  void _openNotificationTicket(String ticketId) {
    final trimmed = ticketId.trim();
    if (trimmed.isEmpty) return;
    _workbench.requestOpenTicket(trimmed);
    setState(() => _section = WorkbenchSection.tickets);
  }

  /// 「查看待接待」的统一入口：切到客户会话页、窄屏让出列表位，并给一次即时反馈。
  /// 队列内容常和「全部」一模一样，只换 tab 高亮的话，点下去像什么都没发生。
  void _openReceptionQueue({double? width}) {
    final waiting = _workbench.receptionWaiting;
    setState(() => _section = WorkbenchSection.conversations);
    final effectiveWidth = width ?? MediaQuery.sizeOf(context).width;
    if (effectiveWidth < 980) _workbench.clearSelection();
    unawaited(_workbench.showReceptionQueue());
    showDeskNotice(
      context,
      waiting > 0 ? '已切到待接待队列 · $waiting 位客户在等待' : '待接待队列已清空',
    );
  }

  final Set<String> noticedCalls = {};
  bool incomingDialog = false;
  Future<void> checkIncomingCall(String id) async {
    if (!_has('groups') || incomingDialog || groupCallPanelIsOpen || !mounted) {
      return;
    }
    try {
      final response =
          await widget.session.api.groupRequest('GET', '/$id/calls');
      if (groupCallPanelIsOpen || !mounted) return;
      final calls = (response['items'] as List).cast<Map<String, dynamic>>();
      for (final call in calls) {
        if (call['state'] != 'RINGING' ||
            call['recipientKind'] != 'agent' ||
            call['recipientId'] != widget.session.agent?.id ||
            noticedCalls.contains(call['id'])) {
          continue;
        }
        noticedCalls.add(call['id'] as String);
        incomingDialog = true;
        if (!mounted) return;
        await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('语音来电'),
                    content: Text('${call['callerName']} 邀请你进行语音通话'),
                    actions: [
                      TextButton(
                          onPressed: () async {
                            try {
                              await widget.session.api.groupRequest(
                                  'POST', '/$id/calls/${call['id']}',
                                  body: {'action': 'decline'});
                              if (ctx.mounted) Navigator.pop(ctx);
                            } catch (e) {
                              if (mounted) {
                                showDeskNotice(context, e.toString());
                              }
                            }
                          },
                          child: const Text('拒接')),
                      FilledButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _openGroupCall(id);
                          },
                          child: const Text('打开通话'))
                    ]));
        incomingDialog = false;
        return;
      }
      final conference =
          await widget.session.api.groupRequest('GET', '/$id/rooms');
      if (!mounted || groupCallPanelIsOpen) return;
      final room = conference['room'] as Map<String, dynamic>?;
      if (room != null && noticedCalls.add('room-${room['id']}')) {
        showDeskNotice(
          context,
          room['mediaKind'] == 'VIDEO' ? '群视频通话已发起' : '群语音通话已发起',
          kind: NoticeKind.card,
          icon: Icons.call_rounded,
          actionLabel: '打开通话',
          onAction: () => _openGroupCall(id),
        );
      }
    } catch (_) {
      incomingDialog = false;
    }
  }

  void _openGroupCall(String id) {
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Dialog(
            insetPadding: const EdgeInsets.all(12),
            child: SizedBox(
                width: 900,
                height: 720,
                child: Column(children: [
                  Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: Row(children: [
                        const Expanded(
                            child: Text('群聊与音视频通话',
                                style: TextStyle(fontWeight: FontWeight.w600))),
                        IconButton(
                            tooltip: '关闭通话面板',
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close))
                      ])),
                  Expanded(
                      child: groupCallPanel(id, widget.session.api.token,
                          widget.session.agent!.id))
                ]))));
  }

  @override
  void dispose() {
    _notificationNavigation?.cancel();
    _moreBrowserBack?.cancel();
    _moreBrowserHistory.drain();
    _planRefresh?.cancel();
    _assistDraft.dispose();
    _contextPanelTab.dispose();
    widget.noticeHub?.onOpen = null;
    _workbench.dispose();
    // The player is a process-wide singleton, so it is released rather than
    // disposed: signing out and back in must not hand the new session a dead
    // audio backend.
    unawaited(VoicePlayer.instance.release());
    super.dispose();
  }

  bool _onMoreBrowserBack() {
    if (!mounted) return false;
    final route = _moreChildRoute;
    if (route != null && route.isCurrent) {
      // 边缘手势已播过系统返回动画，这里瞬时收层；顶栏按钮仍走带动画的 pop。
      // 禁止 removeRoute（Web 上会跳过收尾并留下点不中的层）。
      route.popFromBrowser();
      return true;
    }
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.maybePop();
      return true;
    }
    return false;
  }

  Map<String, String> _customMenuLabels = {};
  Map<String, bool> _customMenuEnabled = {};
  Map<String, String> _customMenuRoles = {};

  Future<void> _loadMenuConfig() async {
    final slug = widget.session.tenant?.slug ?? 'default';
    final prefs = await SharedPreferences.getInstance();
    final labelsStr = prefs.getString('tongyu.menu_labels_$slug');
    final enabledStr = prefs.getString('tongyu.menu_enabled_$slug');
    final rolesStr = prefs.getString('tongyu.menu_roles_$slug');
    if (labelsStr != null) {
      try {
        final decoded = jsonDecode(labelsStr) as Map<String, dynamic>;
        _customMenuLabels = decoded.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {}
    }
    if (enabledStr != null) {
      try {
        final decoded = jsonDecode(enabledStr) as Map<String, dynamic>;
        _customMenuEnabled = decoded.map((k, v) => MapEntry(k, v == true));
      } catch (_) {}
    }
    if (rolesStr != null) {
      try {
        final decoded = jsonDecode(rolesStr) as Map<String, dynamic>;
        _customMenuRoles = decoded.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _saveMenuConfig() async {
    final slug = widget.session.tenant?.slug ?? 'default';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'tongyu.menu_labels_$slug', jsonEncode(_customMenuLabels));
    await prefs.setString(
        'tongyu.menu_enabled_$slug', jsonEncode(_customMenuEnabled));
    await prefs.setString(
        'tongyu.menu_roles_$slug', jsonEncode(_customMenuRoles));
  }

  void _showMenuConfigDialog() {
    final agent = widget.session.agent;
    final baseSpecs = _rawSections(agent, ignoreRoleFilter: true);
    final tempLabels = Map<String, String>.from(_customMenuLabels);
    final tempEnabled = Map<String, bool>.from(_customMenuEnabled);
    final tempRoles = Map<String, String>.from(_customMenuRoles);

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final scheme = Theme.of(ctx).colorScheme;
          return LuminousDialog(
            title: '自定义左侧导航与权限控制',
            subtitle: '配置各菜单项的展示名称、启用状态及访问权限',
            icon: Icons.tune_rounded,
            palette: KeenChatIconPalettes.settings,
            width: 560,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final spec in baseSpecs)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(spec.icon,
                            size: 18, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            initialValue: tempLabels[spec.id] ?? spec.label,
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                            ),
                            style: const TextStyle(fontSize: 12.5),
                            onChanged: (val) {
                              tempLabels[spec.id] = val.trim();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 权限选择下拉框：全员 / 仅主管
                        Expanded(
                          flex: 2,
                          child: LuminousCompactDropdown<String>(
                            value: tempRoles[spec.id] ?? (spec.role ?? 'ALL'),
                            tooltip: '访问权限控制',
                            options: const [
                              LuminousDropdownOption(
                                value: 'ALL',
                                label: '全员可见',
                                icon: Icons.groups_outlined,
                                palette: KeenChatIconPalettes.groups,
                              ),
                              LuminousDropdownOption(
                                value: 'SUPERVISOR',
                                label: '仅主管',
                                icon: Icons.admin_panel_settings_outlined,
                                palette: KeenChatIconPalettes.enterprise,
                              ),
                            ],
                            onChanged: (v) {
                              setDlgState(() {
                                tempRoles[spec.id] = v;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Checkbox(
                          value: tempEnabled[spec.id] ?? true,
                          onChanged: (v) {
                            setDlgState(() {
                              tempEnabled[spec.id] = v ?? true;
                            });
                          },
                        ),
                        const Text('启用', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
            actions: [
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _customMenuLabels.clear();
                    _customMenuEnabled.clear();
                    _customMenuRoles.clear();
                  });
                  _saveMenuConfig();
                  Navigator.of(ctx).pop();
                },
                child: const Text('恢复默认'),
              ),
              LuminousPrimaryButton(
                label: '保存配置',
                onPressed: () {
                  setState(() {
                    _customMenuLabels = tempLabels;
                    _customMenuEnabled = tempEnabled;
                    _customMenuRoles = tempRoles;
                  });
                  _saveMenuConfig();
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  List<_SectionSpec> _rawSections(AgentProfile? agent,
      {bool ignoreRoleFilter = false}) {
    final canReport = agent?.canViewReports ?? false;
    final admin = agent?.role == 'SUPERVISOR';
    final dailyGroup = AppLocale.tr('日常接待', 'Support');
    final aiGroup = AppLocale.tr('AI 与话术', 'AI & Scripts');
    final manageGroup = AppLocale.tr('接入与管理', 'Setup & Admin');
    return <_SectionSpec>[
      _SectionSpec(
        id: 'messages',
        section: WorkbenchSection.conversations,
        label: AppLocale.tr('客户会话', 'Conversations'),
        group: dailyGroup,
        icon: Icons.forum_outlined,
        selectedIcon: Icons.forum,
      ),
      _SectionSpec(
        id: 'tickets',
        section: WorkbenchSection.tickets,
        label: AppLocale.tr('工单中心', 'Tickets'),
        group: dailyGroup,
        icon: Icons.confirmation_number_outlined,
        selectedIcon: Icons.confirmation_number_rounded,
      ),
      _SectionSpec(
        id: 'visitors',
        section: WorkbenchSection.visitors,
        label: AppLocale.tr('客户与群聊', 'Customers & Groups'),
        group: dailyGroup,
        icon: Icons.groups_outlined,
        selectedIcon: Icons.groups_rounded,
      ),
      _SectionSpec(
        id: 'knowledge',
        section: WorkbenchSection.knowledge,
        label: AppLocale.tr('知识库与话术', 'Knowledge & Scripts'),
        group: aiGroup,
        icon: Icons.menu_book_outlined,
        selectedIcon: Icons.menu_book_rounded,
      ),
      if (admin || ignoreRoleFilter)
        _SectionSpec(
          id: 'automation',
          section: WorkbenchSection.automation,
          label: AppLocale.tr('自动回复与值班', 'Automation & Hours'),
          group: aiGroup,
          icon: Icons.smart_toy_outlined,
          selectedIcon: Icons.smart_toy_rounded,
          role: 'SUPERVISOR',
          feature: 'automation',
        ),
      if (admin || ignoreRoleFilter)
        _SectionSpec(
          id: 'integrations',
          section: WorkbenchSection.integrations,
          label: AppLocale.tr('网站接入与装修', 'Widget & Setup'),
          group: manageGroup,
          icon: Icons.send_outlined,
          selectedIcon: Icons.send_rounded,
          role: 'SUPERVISOR',
          feature: 'channels',
        ),
      if (canReport || ignoreRoleFilter)
        _SectionSpec(
          id: 'stats',
          section: WorkbenchSection.stats,
          label: AppLocale.tr('数据概览', 'Analytics'),
          group: manageGroup,
          icon: Icons.insights_outlined,
          selectedIcon: Icons.insights_rounded,
          role: 'SUPERVISOR',
        ),
      if (admin || ignoreRoleFilter)
        _SectionSpec(
          id: 'enterprise',
          section: WorkbenchSection.enterprise,
          label: AppLocale.tr('团队与套餐', 'Team & Billing'),
          group: manageGroup,
          icon: Icons.domain_outlined,
          selectedIcon: Icons.domain_rounded,
          role: 'SUPERVISOR',
        ),
    ];
  }

  /// 菜单按「接待 → 开通 → 账号」分组，并支持管理员自定义配置（名称、启用状态与角色权限过滤）。
  List<_SectionSpec> _sections(AgentProfile? agent) {
    final raw = _rawSections(agent);
    final isSupervisor = agent?.role == 'SUPERVISOR';
    return raw.where((s) => _customMenuEnabled[s.id] ?? true).where((s) {
      // 权限控制：如果管理员配置了特定角色，优先以配置为准；否则按默认角色限制
      final requiredRole = _customMenuRoles[s.id] ?? (s.role ?? 'ALL');
      if (requiredRole == 'SUPERVISOR' && !isSupervisor) {
        return false;
      }
      return true;
    }).map((s) {
      final customLabel = _customMenuLabels[s.id];
      return (customLabel != null && customLabel.isNotEmpty)
          ? s.copyWith(label: customLabel)
          : s;
    }).toList();
  }

  /// 手机底栏只留 3～4 个主入口，其余进「更多」页，避免十几个 Tab 挤成一团。
  List<_SectionSpec> _phoneDestinations(List<_SectionSpec> sections) {
    final primary = <WorkbenchSection>[
      WorkbenchSection.conversations,
      if (sections.any((s) => s.section == WorkbenchSection.tickets))
        WorkbenchSection.tickets,
      if (sections.any((s) => s.section == WorkbenchSection.knowledge))
        WorkbenchSection.knowledge,
    ];
    return [
      for (final section in primary)
        sections.firstWhere((s) => s.section == section),
    ];
  }

  /// 不在底栏主入口里的功能，归入「更多」页。
  List<_SectionSpec> _moreExtras(List<_SectionSpec> sections) => sections
      .where((s) =>
          s.section != WorkbenchSection.conversations &&
          s.section != WorkbenchSection.tickets &&
          s.section != WorkbenchSection.knowledge)
      .toList();

  /// 关掉「更多」压着的二级页（切底栏或再次进枢纽前先卸掉）。
  void _popMoreChildIfAny() {
    final route = _moreChildRoute;
    if (route == null) return;
    if (route.isCurrent) {
      // 与手势/顶栏同一条 pop 收尾，顺带 sync History；禁止 removeRoute。
      route.navigator?.maybePop();
    } else {
      _moreChildRoute = null;
    }
  }

  /// 手机从「更多」进二级：只 push 一层，系统/页头/边缘手势返回都只退这一层。
  void _openMoreChild(WorkbenchSection section) {
    if (section == WorkbenchSection.more) return;
    // 已有二级时先卸完再开，避免旧页 whenComplete 的 History sync 误伤新页。
    if (_moreChildRoute != null) {
      _popMoreChildIfAny();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openMoreChild(section);
      });
      return;
    }
    final page = _moreChildPage(section);
    final route = BrowserBackPageRoute<void>(
      settings: RouteSettings(name: '/more/${section.name}'),
      builder: (context) => _mobilePageEdge(context, page),
    );
    _moreChildRoute = route;
    // 压一条 History，边缘滑动才进 Flutter 栈，而不是浏览器直接退到站外首页。
    _moreBrowserHistory.push('more/${section.name}');
    Navigator.of(context).push(route).whenComplete(() {
      if (_moreChildRoute == route) _moreChildRoute = null;
      _moreBrowserHistory.syncAfterLocalPop();
    });
  }

  PreferredSizeWidget _mobileChildBar(String title) => AppBar(
        toolbarHeight: WbTokens.mobileHeaderHeight,
        titleSpacing: 0,
        title: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        flexibleSpace: const WorkspaceHeaderBackground(child: SizedBox.expand()),
      );

  /// 二级页本体；自带 AppBar 的直接推，没有的包一层带返回的壳。
  Widget _moreChildPage(WorkbenchSection section) {
    switch (section) {
      case WorkbenchSection.tickets:
        return Scaffold(
          appBar: AppBar(title: const Text('工单中心')),
          body: TicketsPage(
            session: widget.session,
            workbench: _workbench,
            onOpenConversation: (id) {
              Navigator.of(context).pop();
              _openNotificationConversation(id);
            },
          ),
        );
      case WorkbenchSection.visitors:
        return Scaffold(
          body: VisitorsCrmPage(
            session: widget.session,
            workbench: _workbench,
            showGroups: _has('groups'),
            onOpenConversation: (id) {
              Navigator.of(context).pop();
              _openNotificationConversation(id);
            },
          ),
        );
      case WorkbenchSection.groups:
        return Scaffold(
          appBar: AppBar(title: const Text('群聊')),
          body: GroupsPage(session: widget.session),
        );
      case WorkbenchSection.stats:
        return StatsPage(session: widget.session, workbench: _workbench);
      case WorkbenchSection.settings:
        return BrowserBarChrome.top(
          color: RelayTheme.canvasLight,
          child: SettingsPage(
            session: widget.session,
            workbench: _workbench,
            themeMode: widget.themeMode,
            onThemeModeChanged: widget.onThemeModeChanged,
          ),
        );
      case WorkbenchSection.integrations:
      case WorkbenchSection.channels:
        return IntegrationPage(
          mobile: true,
          api: widget.session.api,
          canIntegrations: _has('integrations'),
          canIdentity: _has('identity'),
          canChannels: _has('channels'),
        );
      case WorkbenchSection.automation:
        return Scaffold(
          appBar: _mobileChildBar(AppLocale.tr('自动回复', 'Automation')),
          body: !_has('automation')
              ? _ProFeatureGate(
                  title: AppLocale.tr('智能自动回复（PRO）', 'Automated Replies (PRO)'),
                  description: AppLocale.tr(
                    '关键词自动回复、无人在线兜底与自定义菜单为 PRO 套餐专属能力，升级后即可启用。',
                    'Keyword auto-replies, offline fallback, and custom menus require a PRO plan.',
                  ),
                  onUpgrade: () {
                    Navigator.of(context).pop();
                    _openEnterprise();
                  },
                )
              : AutomationPage(api: widget.session.api),
        );
      case WorkbenchSection.enterprise:
        return TenantAdminPage(
          tenantLabel: _tenantLabel,
          api: widget.session.api,
          tenantSlug: widget.session.tenant?.slug ?? '',
          supportVisitorName: supportVisitorLabel(
            tenantName: widget.session.tenant?.name ?? '',
            role: widget.session.agent?.role ?? '',
            displayName: widget.session.agent?.displayName ?? '',
          ),
          onMemberSaved: () async {
            await widget.session.refreshProfile();
            await _workbench.loadAgents();
          },
        );
      case WorkbenchSection.overview:
      case WorkbenchSection.conversations:
      case WorkbenchSection.knowledge:
      case WorkbenchSection.more:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.session,
        _workbench,
        AppLocale.current,
      ]),
      builder: (context, _) {
        _workbench.readingThread = _section == WorkbenchSection.conversations;
        final agent = widget.session.agent;
        final sections = _sections(agent);
        // A role change (or a stale stored session) can make the current section
        // illegal; falling back keeps the shell consistent with the rail.
        // 个人设置和更多由账户菜单和移动底栏进入，不在可配置的业务菜单内。
        if (_section != WorkbenchSection.more &&
            _section != WorkbenchSection.settings &&
            !sections.any((spec) => spec.section == _section)) {
          _section = WorkbenchSection.conversations;
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final useRail = width >= 900;
            final effectiveCollapsed = _sidebarCollapsed || width < 960;
            final sidebarWidth = effectiveCollapsed
                ? RelayTheme.agentRailWidth
                : RelayTheme.agentSidebarWidth;
            // 传递实际剩余宽度，避免展开侧栏后仍按整屏宽度强行显示客户资料。
            final content = ReceptionGuidance(
              workbench: _workbench,
              onShowQueue: () => _openReceptionQueue(width: width),
              onOpen: (conversation) {
                setState(() => _section = WorkbenchSection.conversations);
                _workbench.dismissReceptionNotice();
                unawaited(_workbench.select(conversation.id));
              },
              // 接待区按当前侧栏实际宽度铺满剩余空间。
              child: _bodyFor(useRail ? width - sidebarWidth : width, desktop: useRail),
            );
            final body = Column(children: [
              // 打开通知只留顶栏这一条，进工作台不再另弹居中卡片。
              if (!isHostedConsole)
                AlertEnableBanner(api: widget.session.api),
              if (!isHostedConsole)
                PwaPanel(
                    api: widget.session.api,
                    hideUpdateBanner: false,
                    autoPrompt: false,
                    onReconnect: () async {
                      await _workbench.refreshConversations();
                      await _workbench.reloadSelected();
                    }),
              Expanded(child: content),
            ]);
            if (!useRail) {
              // 彩站宿主已有消息页和底部导航；打开会话时让出空间显示消息历史。
              final hostedThread = isHostedConsole &&
                  _section == WorkbenchSection.conversations &&
                  _workbench.selectedId != null;
              final phone = _phoneDestinations(sections);
              final phoneIndex =
                  phone.indexWhere((spec) => spec.section == _section);
              final hasKnowledge =
                  sections.any((s) => s.section == WorkbenchSection.knowledge);
              // 主入口以外（含「更多」枢纽本身）都高亮最后一项。
              final onMoreTab =
                  phoneIndex < 0 || _section == WorkbenchSection.more;
              final moreTabIndex = phone.length;

              return Scaffold(
                // 窄屏使用原生风格移动应用栏
                appBar:
                    hostedThread || _section != WorkbenchSection.conversations
                        ? null
                        : _compactAppBar(agent),
                body: _withPushOverlay(body),
                bottomNavigationBar: hostedThread
                    ? null
                    : MobileBottomNavBar(
                        currentIndex: onMoreTab ? moreTabIndex : phoneIndex,
                        unreadCount: _workbench.unread,
                        showKnowledge: hasKnowledge,
                        showTickets: phone.any((s)=>s.section==WorkbenchSection.tickets),
                        onTap: (index) {
                          // 先卸掉「更多」二级路由，避免底栏切换后还压着旧页。
                          _popMoreChildIfAny();
                          if (index < phone.length) {
                            setState(() => _section = phone[index].section);
                          } else {
                            setState(() => _section = WorkbenchSection.more);
                          }
                        },
                      ),
              );
            }
            // 只展开已经通过权限和菜单配置过滤的入口，移动端继续共用原有入口。
            final rail = <({WorkspaceNavItem item, bool selected, VoidCallback open})>[];
            for (final spec in sections) {
              if (spec.section == WorkbenchSection.enterprise) {
                void addTab(int tab, String id, String label, IconData icon, {bool create = false}) {
                  rail.add((
                    item: WorkspaceNavItem(label, icon, id: id, group: spec.label),
                    selected: !create && _section == spec.section && _enterpriseTab == tab,
                    open: () => _openEnterprise(tab, create),
                  ));
                }
                addTab(1, 'createMember', AppLocale.tr('新建客服账号', 'New agent'), Icons.person_add_alt_1_rounded, create: true);
                addTab(1, 'groups', AppLocale.tr('团队成员', 'Team'), Icons.groups_rounded);
                addTab(2, 'channels', AppLocale.tr('客服入口', 'Inboxes'), Icons.inbox_rounded);
                addTab(0, 'plans', AppLocale.tr('套餐与续费', 'Billing'), Icons.workspace_premium_rounded);
                addTab(3, 'history', AppLocale.tr('操作记录', 'Audit log'), Icons.history_rounded);
              } else {
                final selected = _section == spec.section;
                rail.add((
                  item: WorkspaceNavItem(
                    spec.label,
                    selected ? spec.selectedIcon : spec.icon,
                    id: spec.id,
                    group: spec.group,
                    count: switch (spec.section) {
                      WorkbenchSection.conversations => _workbench.unread,
                      WorkbenchSection.tickets => _workbench.openTicketCount,
                      _ => 0,
                    },
                  ),
                  selected: selected,
                  open: () => setState(() => _section = spec.section),
                ));
              }
            }
            final selectedIndex = rail.indexWhere((entry) => entry.selected);
            final currentLabel = selectedIndex < 0
                ? AppLocale.tr('个人中心', 'Personal Center')
                : rail[selectedIndex].item.label;
            return Scaffold(
              body: _withPushOverlay(Row(children: [
                ConsoleIconRail(
                  selectedIndex: selectedIndex,
                  collapsed: effectiveCollapsed,
                  onToggleCollapse: width >= 960
                      ? () => setState(() => _sidebarCollapsed = !_sidebarCollapsed)
                      : null,
                  onSelected: (index) => rail[index].open(),
                  items: [for (final entry in rail) entry.item],
                ),
                Expanded(
                    child: Column(children: [
                  Container(
                      height: 64,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          border: Border(
                              bottom: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant))),
                      child: Row(children: [
                        Expanded(
                          child: Tooltip(
                            message: _tenantLabel,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(currentLabel, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                                        color: Theme.of(context).colorScheme.primary)),
                                Text('${AppLocale.tr("所属企业", "Workspace")} · $_tenantLabel',
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                              ],
                            ),
                          ),
                        ),
                        // 顶栏右侧统一收口：在线状态切换胶囊 → 连接点 → 语种 → 通知中心 → 桌面/声音提醒中心 → 账户芯片。
                        _PresenceSwitcherPill(workbench: _workbench),
                        const SizedBox(width: 6),
                        _ConnectionBadge(workbench: _workbench),
                        const SizedBox(width: 6),
                        const LanguageSwitchButton(compact: true),
                        const SizedBox(width: 6),
                        NotificationCenter(
                          api: widget.session.api,
                          listenable: _workbench,
                          revisionGetter: () => _workbench.ticketRevision,
                          onTicket: _openNotificationTicket,
                          onConversation: _openNotificationConversation,
                        ),
                        const SizedBox(width: 6),
                        _DesktopAlertPopoverButton(
                          api: widget.session.api,
                          onTestInAppPush: _workbench.previewInAppPush,
                        ),
                        Container(
                          width: 1,
                          height: 16,
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                          color: Theme.of(context)
                              .colorScheme
                              .outlineVariant
                              .withAlpha(180),
                        ),
                        _AgentAccountMenu(
                          agent: agent,
                          plan: _currentPlan,
                          showName: width >= 1120,
                          tenantLabel: _tenantLabel,
                          onOpenEnterprise: _openEnterprise,
                          onOpenSettings: () => setState(
                            () => _section = WorkbenchSection.settings,
                          ),
                          onConfigureMenu: agent?.role == 'SUPERVISOR'
                              ? _showMenuConfigDialog
                              : null,
                          onOpenDownloads: canOpenWebsite ? openDownloads : null,
                          onSignOut: _confirmSignOut,
                        ),
                      ])),
                  Expanded(child: body),
                ])),
              ])),
            );
          },
        );
      },
    );
  }

  /// 应用壳已经挂了右下角通知。测试页没有外壳时，仍在这一页自己浮一层。
  Widget _withPushOverlay(Widget child) {
    if (widget.noticeHub != null) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned.fill(
          child: NoticeHub(
            controller: _workbench.noticeHub,
            onOpen: (targetId) {
              if (!mounted || targetId.isEmpty) return;
              _openNotificationConversation(targetId);
            },
          ),
        ),
      ],
    );
  }

  Widget _bodyFor(double width, {required bool desktop}) {
    switch (_section) {
      case WorkbenchSection.more:
        final extras = _moreExtras(_sections(widget.session.agent));
        return MobileMoreHubPage(
          onOpenSettings: () => _openMoreChild(WorkbenchSection.settings),
          agentName: widget.session.agent?.displayName,
          tenantName: widget.session.tenant?.name,
          onSignOut: _confirmSignOut,
          // 网页版把「系统更新」放在更多页顶，避免埋进设置 → 外观与通知才找得到。
          header: kIsWeb
              ? PwaPanel(
                  api: widget.session.api,
                  settingsOnly: true,
                  onReconnect: () async {
                    await _workbench.refreshConversations();
                    await _workbench.reloadSelected();
                  },
                )
              : null,
          entries: [
            for (final spec in extras)
              MobileMoreEntry(
                label: spec.label,
                group: spec.group,
                icon: spec.icon,
                onTap: () => _openMoreChild(spec.section),
              ),
          ],
        );
      case WorkbenchSection.tickets:
        return TicketsPage(
          session: widget.session,
          workbench: _workbench,
          onOpenConversation: _openNotificationConversation,
        );
      case WorkbenchSection.visitors:
        return VisitorsCrmPage(
          session: widget.session,
          workbench: _workbench,
          showGroups: _has('groups'),
          onOpenConversation: _openNotificationConversation,
        );
      case WorkbenchSection.groups:
        // 和客户消息一样铺满剩余宽度，不再套一层圆角留白。
        return GroupsPage(session: widget.session);
      case WorkbenchSection.overview:
        final admin = widget.session.agent?.role == 'SUPERVISOR';
        return OverviewPage(
          workbench: _workbench,
          name: widget.session.agent?.displayName ?? '',
          isAdmin: admin,
          onInbox: () =>
              setState(() => _section = WorkbenchSection.conversations),
          onKnowledge: () =>
              setState(() => _section = WorkbenchSection.knowledge),
          onIntegrations: admin
              ? () => setState(() => _section = WorkbenchSection.integrations)
              : null,
          onEnterprise: admin
              ? () => _openEnterprise()
              : null,
        );
      case WorkbenchSection.stats:
        return StatsPage(session: widget.session, workbench: _workbench);
      case WorkbenchSection.knowledge:
        return KnowledgePage(
            session: widget.session, workbench: _workbench, canAI: _has('ai'));
      case WorkbenchSection.settings:
        return SettingsPage(
          session: widget.session,
          workbench: _workbench,
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        );
      case WorkbenchSection.integrations:
      case WorkbenchSection.channels:
        return IntegrationPage(
          api: widget.session.api,
          canIntegrations: _has('integrations'),
          canIdentity: _has('identity'),
          canChannels: _has('channels'),
        );
      case WorkbenchSection.automation:
        if (!_has('automation')) {
          return _ProFeatureGate(
            title: AppLocale.tr('智能自动回复（PRO）', 'Automated Replies (PRO)'),
            description: AppLocale.tr(
              '关键词自动回复、无人在线兜底与自定义菜单为 PRO 套餐专属能力，升级后即可启用。',
              'Keyword auto-replies, offline fallback, and custom menus require a PRO plan.',
            ),
            onUpgrade: () => _openEnterprise(),
          );
        }
        return AutomationPage(api: widget.session.api);
      case WorkbenchSection.enterprise:
        return TenantAdminPage(
            tenantLabel: _tenantLabel,
            initialTab: _enterpriseTab,
            onTabChanged: desktop ? _openEnterprise : null,
            createMemberRequest: _createMemberRequest,
            api: widget.session.api,
            tenantSlug: widget.session.tenant?.slug ?? '',
            supportVisitorName: supportVisitorLabel(
              tenantName: widget.session.tenant?.name ?? '',
              role: widget.session.agent?.role ?? '',
              displayName: widget.session.agent?.displayName ?? '',
            ),
            onMemberSaved: () async {
              await widget.session.refreshProfile();
              await _workbench.loadAgents();
            });
      case WorkbenchSection.conversations:
        return _conversations(width);
    }
  }

  Widget _conversations(double width) {
    // 窄屏采用专为触控与单手操作优化的 MobileConversationListView
    final isMobile = width < 760;
    final list = isMobile
        ? MobileConversationListView(
            workbench: _workbench,
            session: widget.session,
            onOpenKnowledge: _hasSection(WorkbenchSection.knowledge)
                ? () => setState(() => _section = WorkbenchSection.knowledge)
                : null,
          )
        : ConversationListPanel(
            workbench: _workbench,
            session: widget.session,
            onOpenKnowledge: _hasSection(WorkbenchSection.knowledge)
                ? () => setState(() => _section = WorkbenchSection.knowledge)
                : null,
          );
    // Three panes need genuine room. Below this the customer record is pushed on
    // top of the thread instead of shrinking it into uselessness.
    final inlineProfile = width >= 1040 && !_profileOpen;
    final sideBySide = width >= 760;

    if (!sideBySide) {
      // Phone: the queue and the thread take turns, which is what the back
      // affordance in the thread's own app bar is for.
      return MobileConversationFlow(
        workbench: _workbench,
        list: list,
        picker: _picker,
        session: widget.session,
      );
    }

    void toggleProfile({int? tab}) {
      if (tab != null) {
        _contextPanelTab.value = tab;
      }
      if (width >= 1120) {
        // 宽屏模式：如果已经处于同一标签则折叠；若已折叠或切换标签则展开
        setState(() {
          if (_profileOpen) {
            _profileOpen = false;
          } else if (tab != null && _contextPanelTab.value != tab) {
            _contextPanelTab.value = tab;
          } else {
            _profileOpen = true;
          }
        });
      } else {
        setState(() => _profileOpen = true);
      }
    }

    void openAiAssist() {
      _contextPanelTab.value = 1;
      if (width >= 1120) {
        // 确保右侧栏展开（inlineProfile 为 true 时表示自然展示）
        if (_profileOpen) {
          setState(() => _profileOpen = false);
        }
      } else {
        setState(() => _profileOpen = true);
      }
    }

    final isAdmin = widget.session.agent?.role == 'SUPERVISOR';
    final chat = ChatPanel(
      workbench: _workbench,
      picker: _picker,
      assistDraft: _assistDraft,
      showInlineAssist: false,
      showOnboardingGuide:
          _workbench.conversations.isEmpty && widget.session.inboxes.isNotEmpty,
      onSimulateVisitor: widget.session.inboxes.isNotEmpty
          ? () => unawaited(_launchVisitorSandbox())
          : null,
      onOpenIntegrations: isAdmin
          ? () => setState(() => _section = WorkbenchSection.integrations)
          : null,
      onOpenKnowledge: _hasSection(WorkbenchSection.knowledge)
          ? () => setState(() => _section = WorkbenchSection.knowledge)
          : null,
      onOpenProfile: () => toggleProfile(tab: 0),
      onOpenAiAssist: openAiAssist,
    );

    // 方案 B Apple Bento 悬浮白卡三栏：#FAF8FF 画布 + 16px 圆角白卡 + 1px #E2E7FF 描边。
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cardBorder = dark
        ? Theme.of(context).colorScheme.outlineVariant
        : const Color(0xFFE6E4F6);
    Widget bentoCard(Widget child) => Container(
          decoration: BoxDecoration(
            color: dark ? Theme.of(context).colorScheme.surface : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cardBorder),
            boxShadow: dark
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x0A131B2E),
                      blurRadius: 14,
                      offset: Offset(0, 4),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        );

    return Container(
      color: dark ? Theme.of(context).scaffoldBackgroundColor : RelayTheme.pageBg,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: width >= 1200 ? 286 : 266,
            child: bentoCard(list),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: bentoCard(
              _ProfileScope(
                open: width < 1120 && _profileOpen,
                onClose: () => setState(() => _profileOpen = false),
                workbench: _workbench,
                activeTabNotifier: _contextPanelTab,
                onAdopt: (text) {
                  _assistDraft.value = null;
                  _assistDraft.value = text;
                },
                child: chat,
              ),
            ),
          ),
          if (inlineProfile) ...<Widget>[
            const SizedBox(width: 12),
            SizedBox(
              width: width >= 1200 ? 332 : 312,
              child: bentoCard(
                ConversationContextPanel(
                  workbench: _workbench,
                  initialTab: 0,
                  activeTabNotifier: _contextPanelTab,
                  onAdopt: (text) {
                    _assistDraft.value = null;
                    _assistDraft.value = text;
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  PreferredSizeWidget _compactAppBar(AgentProfile? agent) {
    if (_section == WorkbenchSection.conversations) {
      return MobileTopAppBar(
        session: widget.session,
        workbench: _workbench,
        title: '客户会话',
        onNotificationConversation: _openNotificationConversation,
        onShowQueue: _openReceptionQueue,
        onTapAvatar: () => _openMoreChild(WorkbenchSection.settings),
      );
    }
    return AppBar(title: Text(_sectionTitle(_section)));
  }

  static String _sectionTitle(WorkbenchSection section) => switch (section) {
        WorkbenchSection.tickets => '工单中心',
        WorkbenchSection.visitors => '客户与群聊',
        WorkbenchSection.groups => '群聊',
        WorkbenchSection.overview => '数据概览',
        WorkbenchSection.conversations => '客户会话',
        WorkbenchSection.stats => '数据概览',
        WorkbenchSection.knowledge => '知识库与话术',
        WorkbenchSection.integrations => '网站接入与装修',
        WorkbenchSection.automation => '自动回复与值班',
        WorkbenchSection.channels => '网站接入与装修',
        WorkbenchSection.settings => '个人中心',
        WorkbenchSection.enterprise => '团队与套餐',
        WorkbenchSection.more => '更多',
      };

  /// 弹出退出登录确认对话框并在确认后结束当前设备会话。
  Future<void> _confirmSignOut() async {
    final confirmed = await showLuminousConfirmDialog(
      context: context,
      title: AppLocale.tr('退出登录', 'Sign Out'),
      message: '只结束本机这次登录，其他设备保持登录。你的接待状态会变为离线，未结束的会话仍保留在服务端。',
      confirmLabel: AppLocale.tr('退出登录', 'Sign Out'),
      cancelLabel: AppLocale.tr('取消', 'Cancel'),
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (confirmed == true) {
      await widget.session.logout();
    }
  }
}

class _SectionSpec {
  const _SectionSpec({
    required this.id,
    required this.section,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.group = '',
    this.role,
    this.feature,
    this.enabled = true,
  });

  final String id;
  final WorkbenchSection section;
  final String label;
  final String group;
  final IconData icon;
  final IconData selectedIcon;
  final String? role;
  final String? feature;
  final bool enabled;

  _SectionSpec copyWith({
    String? label,
    bool? enabled,
  }) {
    return _SectionSpec(
      id: id,
      section: section,
      label: label ?? this.label,
      group: group,
      icon: icon,
      selectedIcon: selectedIcon,
      role: role,
      feature: feature,
      enabled: enabled ?? this.enabled,
    );
  }
}

/// The avatar and tenant name at the top of the rail.
class _RailLeading extends StatelessWidget {
  const _RailLeading({required this.agent, required this.extended});

  final AgentProfile? agent;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = agent?.displayName ?? '';
    final avatar = CircleAvatar(
      radius: 18,
      backgroundColor: theme.colorScheme.primaryContainer,
      child: Text(
        name.isEmpty ? '?' : String.fromCharCode(name.runes.first),
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
    if (!extended) {
      return Tooltip(message: name.isEmpty ? '未登录' : name, child: avatar);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          avatar,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  name.isEmpty ? '未登录' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
                if (agent != null)
                  Text(
                    _roleLabel(agent!.role),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _roleLabel(String role) => switch (role) {
        'SUPERVISOR' => '客服主管',
        'AGENT' => '客服坐席',
        _ => role,
      };
}

/// 桌面端顶栏右侧账户下拉菜单。
///
/// 触发区展示头像、昵称与有颜色的套餐等级勋章；展开后收敛商业套餐管理、
/// 个人账户设置、侧栏菜单配置、手机客户端下载与退出登录入口。
class _AgentAccountMenu extends StatelessWidget {
  const _AgentAccountMenu({
    required this.agent,
    required this.plan,
    required this.showName,
    required this.tenantLabel,
    required this.onOpenEnterprise,
    required this.onOpenSettings,
    required this.onSignOut,
    this.onConfigureMenu,
    this.onOpenDownloads,
  });

  final AgentProfile? agent;
  final String plan;
  final bool showName;
  final String tenantLabel;
  final VoidCallback onOpenEnterprise;
  final VoidCallback onOpenSettings;
  final VoidCallback onSignOut;
  final VoidCallback? onConfigureMenu;
  final VoidCallback? onOpenDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final showPlan = plan.isNotEmpty && agent?.role == 'SUPERVISOR';
    final normalized = plan.toUpperCase();
    final isTrial = normalized == 'TRIAL' || normalized.isEmpty;

    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, _, __) {
        final planLabel = switch (normalized) {
          'ENTERPRISE' => AppLocale.tr('私有化部署版', 'Private VPS'),
          'GROWTH' => AppLocale.tr('云托管年付版', 'Managed Cloud'),
          'STARTER' => AppLocale.tr('专业月付版', 'Pro Monthly'),
          _ => AppLocale.tr('免费体验版 · 升级', 'Free Trial · Upgrade'),
        };

        return PopupMenuButton<String>(
          tooltip: AppLocale.tr('账户与套餐管理', 'Account & plan'),
          offset: const Offset(0, 40),
          elevation: 10,
          shadowColor: const Color(0x26131B2E),
          color: dark ? theme.colorScheme.surfaceContainerHigh : Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: dark
                  ? theme.colorScheme.outlineVariant
                  : const Color(0xFFE6E4F6),
            ),
          ),
          menuPadding: const EdgeInsets.all(6),
          onSelected: (value) {
            switch (value) {
              case 'enterprise':
                onOpenEnterprise();
              case 'settings':
                onOpenSettings();
              case 'menu':
                onConfigureMenu?.call();
              case 'downloads':
                onOpenDownloads?.call();
              case 'signout':
                onSignOut();
            }
          },
          itemBuilder: (context) => <PopupMenuEntry<String>>[
            PopupMenuItem<String>(
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${agent?.displayName ?? ""} · ${supportRoleLabel(agent?.role ?? "")}',
                      style: theme.textTheme.titleSmall),
                  Text('${AppLocale.tr("所属企业", "Workspace")} · $tenantLabel',
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const PopupMenuDivider(),
            if (showPlan)
              PopupMenuItem<String>(
                value: 'enterprise',
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isTrial
                        ? (dark
                            ? const Color(0xFF3A2410)
                            : const Color(0xFFFFF7ED))
                        : (dark
                            ? const Color(0xFF232046)
                            : const Color(0xFFF5F4FF)),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    children: [
                      PlanTierRankBadge(plan: normalized, compact: true),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          planLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppLocale.tr('管理', 'Manage'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isTrial
                                  ? const Color(0xFFC2410C)
                                  : (dark
                                      ? const Color(0xFFA5B4FC)
                                      : const Color(0xFF701CEB)),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: isTrial
                                ? const Color(0xFFC2410C)
                                : (dark
                                    ? const Color(0xFFA5B4FC)
                                    : const Color(0xFF701CEB)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            PopupMenuItem<String>(
              value: 'settings',
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.person_outline_rounded,
                    glyph: KeenChatGlyph.profile,
                    palette: KeenChatIconPalettes.settings,
                    size: 20,
                    iconSize: 11,
                    radius: 6,
                    elevated: false,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocale.tr('我的账户与提醒', 'My Account & Alerts'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            if (onConfigureMenu != null)
              PopupMenuItem<String>(
                value: 'menu',
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    const KeenChatColorBadge(
                      icon: Icons.tune_rounded,
                      glyph: KeenChatGlyph.menuTune,
                      palette: KeenChatIconPalettes.overview,
                      size: 20,
                      iconSize: 11,
                      radius: 6,
                      elevated: false,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppLocale.tr('配置侧栏菜单', 'Configure Menu'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            if (onOpenDownloads != null)
              PopupMenuItem<String>(
                value: 'downloads',
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    const KeenChat3dMobileDownloadBadge(size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppLocale.tr('下载客户端', 'Mobile Apps'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const LuminousArrowBadge.download(size: 18),
                  ],
                ),
              ),
            const PopupMenuDivider(height: 9),
            PopupMenuItem<String>(
              value: 'signout',
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.logout_rounded,
                    size: 16,
                    color: dark
                        ? const Color(0xFFFDA4AF)
                        : const Color(0xFFE11D48),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocale.tr('退出登录', 'Sign Out'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: dark
                          ? const Color(0xFFFDA4AF)
                          : const Color(0xFFE11D48),
                    ),
                  ),
                ],
              ),
            ),
          ],
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: dark
                  ? theme.colorScheme.surfaceContainerHigh
                  : const Color(0xFFF8F9FF),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: dark
                    ? theme.colorScheme.outlineVariant
                    : const Color(0xFFE6E4F6),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (agent?.avatarUrl.isNotEmpty == true)
                  ClipOval(
                    child: Image.network(
                      agent!.avatarUrl,
                      width: 22,
                      height: 22,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => _RailLeading(
                        agent: agent,
                        extended: false,
                      ),
                    ),
                  )
                else
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: RelayTheme.indigo,
                    child: Text(
                      (agent?.displayName.isNotEmpty == true)
                          ? agent!.displayName.characters.first
                          : 'A',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (showName && (agent?.displayName.isNotEmpty == true)) ...[
                  const SizedBox(width: 7),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width >= 1280 ? 176 : 132),
                    child: Text(
                      agent!.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
                if (plan.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  PlanTierRankBadge(plan: normalized, compact: true),
                ],
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 顶栏实时通道状态极简指示器。
///
/// 已连接态仅展示一枚柔绿圆点以保持顶栏克制（悬停查看详情）；
/// 连接中或离线态自动展开为浅底提示胶囊，确保网络异常一目了然。
class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge({required this.workbench});

  final WorkbenchController workbench;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: workbench,
      builder: (context, _) {
        final state = workbench.socketState;
        final isConnected = state == SocketState.open;
        final (label, dotColor, bgColor, textColor) = switch (state) {
          SocketState.open => (
              AppLocale.tr('已连接', 'Live'),
              const Color(0xFF10B981),
              Colors.transparent,
              theme.colorScheme.onSurfaceVariant,
            ),
          SocketState.connecting => (
              AppLocale.tr('连接中', 'Syncing'),
              const Color(0xFFF59E0B),
              dark ? const Color(0xFF3A280E) : const Color(0xFFFFFBEB),
              dark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
            ),
          SocketState.closed => (
              AppLocale.tr('离线', 'Offline'),
              theme.colorScheme.error,
              dark ? const Color(0xFF3B121D) : const Color(0xFFFFF1F2),
              dark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C),
            ),
        };
        return Tooltip(
          message: isConnected
              ? AppLocale.tr(
                  '实时通道已连接，新消息会立即出现',
                  'Realtime connected, new messages arrive instantly',
                )
              : AppLocale.tr(
                  '实时通道未连接，正在自动重试；期间仍可手动刷新',
                  'Realtime disconnected, retrying automatically',
                ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 26,
            padding: EdgeInsets.symmetric(horizontal: isConnected ? 7 : 8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isConnected) ...[
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                      height: 1.1,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// On a phone, shows the queue until a conversation is opened, then the thread.
class MobileConversationFlow extends StatefulWidget {
  const MobileConversationFlow(
      {super.key, required this.workbench,
      required this.list,
      required this.picker,
      required this.session});
  final WorkbenchController workbench;
  final Widget list;
  final AttachmentPicker picker;
  final SessionController session;
  @override
  State<MobileConversationFlow> createState() => MobileConversationFlowState();
}

class MobileConversationFlowState extends State<MobileConversationFlow> {
  bool _scheduled = false;
  BrowserBackPageRoute<void>? _threadRoute;
  BrowserBackPageRoute<void>? _profileRoute;
  final _browserHistory = BrowserHistoryGate();
  StreamSubscription<void>? _browserBack;

  @override
  void initState() {
    super.initState();
    widget.workbench.addListener(_selectionChanged);
    // iPhone 主屏幕 PWA 边缘滑动走 popstate；与左上角返回共用同一条 Navigator 栈。
    _browserBack = _browserHistory.listen(_onBrowserBack);
    _selectionChanged();
  }

  @override
  void dispose() {
    widget.workbench.removeListener(_selectionChanged);
    final route = _threadRoute;
    _threadRoute = null;
    // 切底栏卸会话时先吐干净 History，避免留下幽灵条目，下次边缘滑动直接退出到首页。
    _browserHistory.drain();
    _browserBack?.cancel();
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // dispose 阶段用 pop 收尾；仍在栈上才卸，避免对已 pop 路由二次操作。
        if (route.isActive) route.navigator?.maybePop();
      });
    }
    super.dispose();
  }

  bool _onBrowserBack() {
    if (!mounted) return false;
    // 边缘手势已播过系统返回动画，这里瞬时收层；页内按钮返回仍走带动画的 pop。
    final profile = _profileRoute;
    if (profile != null && profile.isCurrent) {
      profile.popFromBrowser();
      return true;
    }
    final route = _threadRoute;
    if (route != null && route.isCurrent) {
      route.popFromBrowser();
      return true;
    }
    // 其它子层（弹窗等）：只退当前 Navigator 顶层。
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.maybePop();
      return true;
    }
    return false;
  }

  void _selectionChanged() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      if (widget.workbench.selectedId == null) {
        if (_threadRoute?.isCurrent == true) Navigator.of(context).pop();
        return;
      }
      if (_threadRoute != null) return;
      final conversationId = widget.workbench.selectedId!;
      final route = BrowserBackPageRoute<void>(
          settings: RouteSettings(name: '/conversation/$conversationId'),
          builder: (routeContext) => Scaffold(
                backgroundColor: Theme.of(routeContext).colorScheme.surface,
                body: ChatPanel(
                  workbench: widget.workbench,
                  picker: widget.picker,
                  showInlineAssist: false,
                  onBack: () => Navigator.of(routeContext).maybePop(),
                  onOpenProfile: () {
                    // 客户资料也压一层历史，边缘滑动先关资料再回列表。
                    _browserHistory.push('profile/$conversationId');
                    final profileRoute = BrowserBackPageRoute<void>(
                      settings: RouteSettings(
                          name: '/conversation/$conversationId/profile'),
                      builder: (context) => _mobilePageEdge(
                        context,
                        Scaffold(
                          appBar: AppBar(
                            backgroundColor: BrowserChrome.fixedStatusBar
                                ? RelayTheme.canvasLight
                                : null,
                            title: const Text('客户资料'),
                          ),
                          body: VisitorSidebar(
                            workbench: widget.workbench,
                            showHeader: false,
                          ),
                        ),
                      ),
                    );
                    _profileRoute = profileRoute;
                    Navigator.of(routeContext)
                        .push(profileRoute)
                        .whenComplete(() {
                      if (_profileRoute == profileRoute) _profileRoute = null;
                      _browserHistory.syncAfterLocalPop();
                    });
                  },
                ),
              ));
      _threadRoute = route;
      // 真正的导航路由 + History，系统返回 / 边缘滑动 / 页面返回行为一致。
      _browserHistory.push('conversation/$conversationId');
      Navigator.of(context).push(route);
      route.completed.whenComplete(() {
        _threadRoute = null;
        _browserHistory.syncAfterLocalPop();
        if (mounted) widget.workbench.clearSelection();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.brightness == Brightness.dark
          ? scheme.surface
          : const Color(0xFFF4F7FF),
      child: widget.list,
    );
  }
}

/// Wraps the thread so the customer record can slide in over it on a medium
/// window without a route transition: the queue stays visible, which is the
/// whole point of the third pane on a laptop.
class _ProfileScope extends StatelessWidget {
  const _ProfileScope({
    required this.open,
    required this.onClose,
    required this.workbench,
    required this.child,
    this.activeTabNotifier,
    this.onAdopt,
  });

  final bool open;
  final VoidCallback onClose;
  final WorkbenchController workbench;
  final Widget child;
  final ValueNotifier<int>? activeTabNotifier;
  final ValueChanged<AssistResult>? onAdopt;

  @override
  Widget build(BuildContext context) {
    if (!open) {
      return child;
    }
    return Stack(
      children: <Widget>[
        child,
        Positioned.fill(
          child: ColoredBox(
            color: Theme.of(context).colorScheme.scrim.withAlpha(60),
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: 336,
                child: Material(
                  elevation: 8,
                  child: Column(
                    children: <Widget>[
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          tooltip: '关闭',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: onClose,
                        ),
                      ),
                      Expanded(
                        child: ConversationContextPanel(
                          workbench: workbench,
                          activeTabNotifier: activeTabNotifier,
                          onAdopt: onAdopt ?? (_) {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 体验版点击受限 PRO 模块时展示的升级引导卡片。
class _ProFeatureGate extends StatelessWidget {
  const _ProFeatureGate({
    required this.title,
    required this.description,
    required this.onUpgrade,
  });

  final String title;
  final String description;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: WorkspaceCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: RelayTheme.actionGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.workspace_premium_rounded, color: Colors.white),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                LuminousGradientButton(
                  label: AppLocale.tr('前往升级套餐', 'View Upgrade Plans'),
                  icon: Icons.rocket_launch_rounded,
                  onPressed: onUpgrade,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶栏一键在线状态切换胶囊（在线接待 / 暂时离开 / 离线）。
class _PresenceSwitcherPill extends StatelessWidget {
  /// 构造在线状态切换胶囊。
  const _PresenceSwitcherPill({required this.workbench});

  /// 工作台全局状态控制器。
  final WorkbenchController workbench;

  @override
  Widget build(BuildContext context) {
    final status = workbench.presence;
    final (label, dotColor, bgColor, textColor) = switch (status) {
      'AWAY' => (
          AppLocale.tr('暂时离开', 'Away'),
          const Color(0xFFF59E0B),
          const Color(0xFFFFFBEB),
          const Color(0xFFB45309),
        ),
      'OFFLINE' => (
          AppLocale.tr('离线', 'Offline'),
          const Color(0xFF68758C),
          const Color(0xFFF1F5F9),
          const Color(0xFF475569),
        ),
      _ => (
          AppLocale.tr('在线接待', 'Online'),
          const Color(0xFF10B981),
          const Color(0xFFECFDF5),
          const Color(0xFF047857),
        ),
    };

    return PopupMenuButton<String>(
      tooltip: AppLocale.tr('切换当前接待状态', 'Switch availability status'),
      offset: const Offset(0, 38),
      elevation: 10,
      shadowColor: const Color(0x26131B2E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE6E4F6)),
      ),
      onSelected: (next) async {
        try {
          await workbench.setPresence(next);
          if (context.mounted) {
            final labelText = switch (next) {
              'AWAY' => AppLocale.tr('已切换为「暂时离开」', 'Switched to Away'),
              'OFFLINE' => AppLocale.tr('已切换为「离线」', 'Switched to Offline'),
              _ => AppLocale.tr('已切换为「在线接待」', 'Switched to Online'),
            };
            showDeskNotice(context, labelText, icon: Icons.check_rounded);
          }
        } catch (error) {
          if (context.mounted) {
            showDeskNotice(
                context, '${AppLocale.tr('切换状态失败', 'Status update failed')}：$error',
                icon: Icons.error_outline, accent: const Color(0xFFE11D48));
          }
        }
      },
      itemBuilder: (_) => [
        _presenceItem('ONLINE', AppLocale.tr('在线接待', 'Online'), const Color(0xFF10B981), status == 'ONLINE'),
        _presenceItem('AWAY', AppLocale.tr('暂时离开', 'Away'), const Color(0xFFF59E0B), status == 'AWAY'),
        _presenceItem('OFFLINE', AppLocale.tr('离线', 'Offline'), const Color(0xFF68758C), status == 'OFFLINE'),
      ],
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: dotColor.withAlpha(80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (workbench.updatingPresence)
              SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: dotColor,
                ),
              )
            else
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: textColor),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _presenceItem(
    String value,
    String label,
    Color color,
    bool selected,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 36,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (selected)
            const Icon(Icons.check_rounded, size: 15, color: RelayTheme.indigo),
        ],
      ),
    );
  }
}

/// 顶栏统一桌面通知与声音提醒浮层入口。
///
/// 集中管理浏览器系统桌面通知权限、声音开关与新访客/新消息独立音色、
/// 标签页标题闪烁、Canvas 红点未读角标及一键测试提醒。
class _DesktopAlertPopoverButton extends StatelessWidget {
  /// 构造统一提醒控制入口。
  const _DesktopAlertPopoverButton({
    required this.api,
    this.onTestInAppPush,
  });

  /// 当前会话接口客户端。
  final dynamic api;

  /// 触发站内测试弹窗的回调。
  final VoidCallback? onTestInAppPush;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        messageSoundListenable,
        deskAlertsListenable,
        tabFlashListenable,
        faviconBadgeListenable,
      ]),
      builder: (context, _) {
        final soundOn = messageSoundEnabled;
        return Tooltip(
          message: soundOn
              ? AppLocale.tr('桌面通知与声音提醒设置', 'Desktop & sound alert settings')
              : AppLocale.tr(
                  '声音提醒已静音（点击打开提醒设置）',
                  'Sound muted (click to open alert settings)',
                ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openAlertSettingsDialog(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: KeenChatColorBadge(
                  icon: soundOn
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded,
                  glyph: soundOn
                      ? KeenChatGlyph.soundOn
                      : KeenChatGlyph.soundMuted,
                  palette: soundOn
                      ? KeenChatIconPalettes.inbox
                      : KeenChatIconPalettes.settings,
                  size: 28,
                  iconSize: 15,
                  radius: 8,
                  elevated: false,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _openAlertSettingsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _UnifiedAlertSettingsDialog(
        api: api,
        onTestInAppPush: onTestInAppPush,
      ),
    );
  }
}

/// 统一桌面通知、声音样式与浏览器标签闪烁配置弹窗。
class _UnifiedAlertSettingsDialog extends StatefulWidget {
  /// 构造统一提醒配置弹窗。
  const _UnifiedAlertSettingsDialog({
    required this.api,
    this.onTestInAppPush,
  });

  final dynamic api;
  final VoidCallback? onTestInAppPush;

  @override
  State<_UnifiedAlertSettingsDialog> createState() =>
      _UnifiedAlertSettingsDialogState();
}

class _UnifiedAlertSettingsDialogState
    extends State<_UnifiedAlertSettingsDialog> {
  String? _statusText;
  bool _testing = false;
  bool _togglingDesktop = false;

  List<LuminousDropdownOption<String>> get _soundOptions => [
        LuminousDropdownOption(
          value: 'tone',
          label: AppLocale.tr('经典提示音', 'Classic chime'),
        ),
        LuminousDropdownOption(
          value: 'message',
          label: AppLocale.tr('语音：你有新的消息来了', 'Voice: New message'),
        ),
        LuminousDropdownOption(
          value: 'customer',
          label: AppLocale.tr('语音：有客户消息，请及时查看', 'Voice: Visitor message'),
        ),
        LuminousDropdownOption(
          value: 'sender',
          label: AppLocale.tr('语音：播报发送者名称', 'Voice: Announce sender'),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        messageSoundListenable,
        deskAlertsListenable,
        tabFlashListenable,
        faviconBadgeListenable,
      ]),
      builder: (context, _) {
        final perm = notificationPermission;
        final permLabel = switch (perm) {
          'granted' => deskAlertsGranted
              ? AppLocale.tr('已开启桌面与后台通知提醒', 'Desktop & background alerts enabled')
              : AppLocale.tr('已暂停桌面与后台通知（可随时重新开启）', 'Desktop alerts paused (toggle to re-enable)'),
          'denied' => AppLocale.tr(
              '浏览器已拦截（请在地址栏锁图标内设为允许）',
              'Blocked by browser (enable in site settings)',
            ),
          'unsupported' => AppLocale.tr(
              '当前环境不支持系统桌面通知',
              'Desktop notifications are not supported here',
            ),
          _ => AppLocale.tr(
              '尚未授权（开启开关即可申请浏览器通知）',
              'Not authorized yet (toggle on to request permission)',
            ),
        };

        return LuminousDialog(
          title: AppLocale.tr('桌面通知与提醒设置', 'Desktop & Alert Settings'),
          subtitle: AppLocale.tr(
            '统一配置系统弹窗、后台提醒、提示音色、标签页闪烁与红点角标',
            'Configure desktop popups, background push, alert tones, tab flash & badge',
          ),
          icon: Icons.notifications_active_rounded,
          palette: KeenChatIconPalettes.inbox,
          width: 520,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _switchRow(
                title: AppLocale.tr('桌面与后台系统通知', 'Desktop & Background Alerts'),
                subtitle: permLabel,
                value: deskAlertsGranted,
                onChanged: (v) async {
                  if (_togglingDesktop) return;
                  setState(() => _togglingDesktop = true);
                  try {
                    if (!v) {
                      setDeskAlertsEnabled(false);
                      String msg = AppLocale.tr('桌面与后台提醒已关闭', 'Desktop alerts turned off');
                      if (widget.api != null) {
                        try {
                          msg = await disableBackgroundPush(widget.api);
                        } catch (_) {}
                      }
                      notifyPushStateChanged();
                      if (mounted) setState(() => _statusText = msg);
                    } else {
                      final next = perm == 'granted'
                          ? 'granted'
                          : await requestNotificationPermission();
                      if (next == 'granted') {
                        setDeskAlertsEnabled(true);
                        String msg = AppLocale.tr('桌面与后台提醒已开启', 'Desktop alerts enabled');
                        if (widget.api != null) {
                          try {
                            msg = await enableBackgroundPush(widget.api);
                          } catch (_) {}
                        }
                        notifyPushStateChanged();
                        if (mounted) setState(() => _statusText = msg);
                      } else {
                        setDeskAlertsEnabled(false);
                        if (mounted) {
                          setState(() {
                            _statusText = AppLocale.tr(
                              '未获得系统通知权限，请在浏览器网站设置中允许通知',
                              'Permission denied; please allow notifications in browser settings',
                            );
                          });
                        }
                      }
                    }
                  } finally {
                    if (mounted) setState(() => _togglingDesktop = false);
                  }
                },
              ),
              const SizedBox(height: 10),
              _switchRow(
                title: AppLocale.tr('声音提醒总开关', 'Sound Alert Master Switch'),
                subtitle: AppLocale.tr(
                  '开启后在收到新访客或新消息时立即播放提示音',
                  'Play an alert sound immediately for incoming visitors or messages',
                ),
                value: messageSoundEnabled,
                onChanged: (v) {
                  toggleMessageSoundEnabled(v);
                  setState(() {});
                },
              ),
              if (messageSoundEnabled) ...[
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: LuminousDropdownField<String>(
                        label: AppLocale.tr('新访客进线音色', 'New Visitor Tone'),
                        value: visitorSoundStyle,
                        options: _soundOptions,
                        onChanged: (v) {
                          setVisitorSoundStyle(v);
                          setState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    LuminousSecondaryButton(
                      label: AppLocale.tr('试听', 'Preview'),
                      height: 42,
                      onPressed: () async {
                        await previewAlertSound(incomingVisitor: true);
                        if (mounted) {
                          setState(() => _statusText = AppLocale.tr(
                                '已试听新访客进线提示音',
                                'Previewed new visitor tone',
                              ));
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: LuminousDropdownField<String>(
                        label: AppLocale.tr('新消息到达音色', 'New Message Tone'),
                        value: messageSoundStyle,
                        options: _soundOptions,
                        onChanged: (v) {
                          setMessageSoundStyle(v);
                          setState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    LuminousSecondaryButton(
                      label: AppLocale.tr('试听', 'Preview'),
                      height: 42,
                      onPressed: () async {
                        await previewAlertSound(incomingVisitor: false);
                        if (mounted) {
                          setState(() => _statusText = AppLocale.tr(
                                '已试听新消息提示音',
                                'Previewed new message tone',
                              ));
                        }
                      },
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              _switchRow(
                title: AppLocale.tr('标签页标题闪烁', 'Browser Tab Title Flash'),
                subtitle: AppLocale.tr(
                  '有未读消息时在浏览器标签页交替闪烁提醒',
                  'Flash unread count in the browser tab title',
                ),
                value: tabFlashEnabled,
                onChanged: (v) {
                  setTabFlashEnabled(v);
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),
              _switchRow(
                title: AppLocale.tr('标签页红点未读角标', 'Favicon Unread Badge'),
                subtitle: AppLocale.tr(
                  '在浏览器标签图标右上角实时绘制未读计数红点',
                  'Draw live unread count badge on the browser tab icon',
                ),
                value: faviconBadgeEnabled,
                onChanged: (v) {
                  setFaviconBadgeEnabled(v);
                  setState(() {});
                },
              ),
              if (_statusText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusText!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: RelayTheme.indigo,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            LuminousSecondaryButton(
              icon: Icons.notifications_none_rounded,
              label: _testing
                  ? AppLocale.tr('发送中…', 'Sending...')
                  : AppLocale.tr('发送测试提醒', 'Send Test Alert'),
              height: 36,
              onPressed: _testing
                  ? null
                  : () async {
                      setState(() => _testing = true);
                      final msg = await sendTestDesktopAndSoundAlert(
                        onInApp: widget.onTestInAppPush,
                      );
                      if (mounted) {
                        setState(() {
                          _testing = false;
                          _statusText = msg;
                        });
                      }
                    },
            ),
            LuminousPrimaryButton(
              label: AppLocale.tr('完成', 'Done'),
              height: 36,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );
      },
    );
  }

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6E4F6)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          LuminousLoadingSwitch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
