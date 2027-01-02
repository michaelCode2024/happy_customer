import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) '../util/message_alert_web.dart';
import 'package:tongyu_agent_console/src/util/push_bridge_stub.dart'
    if (dart.library.html) '../util/push_bridge_web.dart';

/// 站内消息通知中心组件：通知记录由服务端统一持久化，同时承载客户会话提醒与离线留言工单提醒。
class NotificationCenter extends StatefulWidget {
  /// 构造顶栏通知中心按钮与弹窗入口。
  const NotificationCenter({
    super.key,
    required this.api,
    required this.onConversation,
    this.onTicket,
    this.listenable,
    this.revisionGetter,
    this.mobileToolbar = false,
  });

  final bool mobileToolbar;

  /// 坐席端接口客户端。
  final TongYuApi api;

  /// 点击会话类通知或未单独传入 [onTicket] 时的路由跳转回调。
  final ValueChanged<String> onConversation;

  /// 点击离线工单类通知时跳转至工单中心详情的回调。
  final ValueChanged<String>? onTicket;

  /// 可选的外部实时事件监听器，配合 [revisionGetter] 在工单事件到达时立即刷新未读数。
  final Listenable? listenable;

  /// 读取外部实时通知版本号的函数，版本号变化时立即拉取最新通知列表。
  final int Function()? revisionGetter;

  @override
  State<NotificationCenter> createState() => _NotificationCenterState();
}

class _NotificationCenterState extends State<NotificationCenter> {
  Timer? _timer;
  List<Map<String, dynamic>> _items = [];
  int _unread = 0;
  int? _lastRevision;
  String? _error, _pushStatus;
  bool _busy = false;
  DateTime? _quietUntil;

  String _displayTime(dynamic value) {
    final date = DateTime.tryParse(asString(value))?.toLocal();
    if (date == null) return '';
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${date.year}-${pad(date.month)}-${pad(date.day)} ${pad(date.hour)}:${pad(date.minute)}';
  }

  @override
  void initState() {
    super.initState();
    _lastRevision = widget.revisionGetter?.call();
    widget.listenable?.addListener(_onExternalRevisionChanged);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void didUpdateWidget(covariant NotificationCenter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable?.removeListener(_onExternalRevisionChanged);
      _lastRevision = widget.revisionGetter?.call();
      widget.listenable?.addListener(_onExternalRevisionChanged);
    }
  }

  /// 当外部工单实时版本号递增时立即刷新通知中心未读计数与列表。
  void _onExternalRevisionChanged() {
    final nextRev = widget.revisionGetter?.call();
    if (nextRev != null && nextRev != _lastRevision) {
      _lastRevision = nextRev;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    widget.listenable?.removeListener(_onExternalRevisionChanged);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final data = await widget.api.notificationRequest('GET', '');
      if (mounted) {
        setState(() {
          _quietUntil = DateTime.tryParse(asString(data['quietUntil']));
          setMessageQuietUntil(_quietUntil);
          _items = asMapList(data['items']);
          _unread = asInt(data['unread']);
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '消息暂未加载，请重试');
    } finally {
      _busy = false;
    }
  }

  Future<void> _read({String? id}) async {
    await widget.api.notificationRequest('POST', '/read',
        body: id == null ? {'all': true} : {'id': id});
    await _load();
  }

  Future<void> _open() async {
    await _load();
    if (!mounted) return;
    var filterUnreadOnly = false;
    await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
              final displayedItems = filterUnreadOnly
                  ? _items.where((i) => i['readAt'] == null).toList()
                  : _items;

              final isQuiet = _quietUntil?.isAfter(DateTime.now()) == true;
              final soundOn = messageSoundEnabled;
              final desktopOn = deskAlertsGranted;

              return LuminousDialog(
                title: AppLocale.tr('消息通知中心', 'Notification Center'),
                subtitle: _unread > 0
                    ? AppLocale.tr('$_unread 条新消息待查看', '$_unread unread notices')
                    : AppLocale.tr('实时掌握新咨询与转接提醒', 'Live visitor inquiries & transfer alerts'),
                asset3d: KeenChat3dAsset.bellNotify,
                width: 540,
                scrollable: false,
                contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                content: SizedBox(
                    height: 500,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 单行底线 Tab 栏 + 全部已读
                          Container(
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: Color(0xFFE6E4F6)),
                              ),
                            ),
                            child: Row(
                              children: [
                                if (MobileWorkspaceTabs.forPhone(ctx))
                                  Expanded(
                                    child: MobileWorkspaceTabs(
                                      selectedIndex: filterUnreadOnly ? 1 : 0,
                                      onSelected: (i) => refresh(() => filterUnreadOnly = i == 1),
                                      specs: [
                                        LuminousSegmentedTabSpec(
                                          label: "${AppLocale.tr('全部', 'All')} (${_items.length})",
                                          icon: Icons.notifications_rounded,
                                          palette: KeenChatIconPalettes.inbox,
                                        ),
                                        LuminousSegmentedTabSpec(
                                          label: "${AppLocale.tr('未读', 'Unread')} ($_unread)",
                                          icon: Icons.mark_email_unread_rounded,
                                          palette: KeenChatIconPalettes.warning,
                                        ),
                                      ],
                                    ),
                                  )
                                else ...[
                                  for (final tab in [
                                    (false, '${AppLocale.tr('全部', 'All')} (${_items.length})'),
                                    (true, '${AppLocale.tr('未读', 'Unread')} ($_unread)'),
                                  ])
                                    InkWell(
                                      onTap: () => refresh(() => filterUnreadOnly = tab.$1),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            bottom: BorderSide(
                                              color: filterUnreadOnly == tab.$1
                                                  ? const Color(0xFF701CEB)
                                                  : Colors.transparent,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          tab.$2,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: filterUnreadOnly == tab.$1
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: filterUnreadOnly == tab.$1
                                                ? const Color(0xFF701CEB)
                                                : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    ),
                                  const Spacer(),
                                ],
                                if (_unread > 0)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.standard,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                      minimumSize: const Size(48, 30),
                                    ),
                                    icon: const Icon(Icons.done_all,
                                        size: 15, color: Color(0xFF701CEB)),
                                    label: Text(
                                      AppLocale.tr('全部已读', 'Mark all read'),
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF701CEB)),
                                    ),
                                    onPressed: () async {
                                      try {
                                        await _read();
                                        refresh(() {});
                                      } catch (_) {
                                        refresh(() => _error = AppLocale.tr(
                                              '标记失败，请重试',
                                              'Failed to mark read, please retry',
                                            ));
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          // 直观外露的提醒控制栏：免打扰 / 声音 / 后台提醒状态一目了然，一点即开即关
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _quickToggleChip(
                                active: isQuiet,
                                activeColor: const Color(0xFFD97706),
                                activeBg: const Color(0xFFFFFBEB),
                                icon: isQuiet
                                    ? Icons.notifications_off_rounded
                                    : Icons.do_not_disturb_on_outlined,
                                label: isQuiet
                                    ? AppLocale.tr('免打扰中 · 点击关闭', 'DND On · Turn Off')
                                    : AppLocale.tr('免打扰 1 小时', 'Mute 1h'),
                                onTap: () async {
                                  try {
                                    await widget.api.notificationRequest(
                                        'POST', '/quiet',
                                        body: {'minutes': isQuiet ? 0 : 60});
                                    await _load();
                                    if (ctx.mounted) refresh(() {});
                                  } catch (_) {
                                    if (ctx.mounted) {
                                      refresh(() => _error = AppLocale.tr(
                                            '保存免打扰失败，请重试',
                                            'Failed to update mute status',
                                          ));
                                    }
                                  }
                                },
                              ),
                              _quickToggleChip(
                                active: soundOn,
                                activeColor: const Color(0xFF059669),
                                activeBg: const Color(0xFFECFDF5),
                                icon: soundOn
                                    ? Icons.volume_up_rounded
                                    : Icons.volume_off_rounded,
                                label: soundOn
                                    ? AppLocale.tr('声音提醒：已开', 'Sound: On')
                                    : AppLocale.tr('声音提醒：已关', 'Sound: Off'),
                                onTap: () {
                                  toggleMessageSoundEnabled(!soundOn);
                                  refresh(() {});
                                },
                              ),
                              _quickToggleChip(
                                active: desktopOn,
                                activeColor: const Color(0xFF701CEB),
                                activeBg: const Color(0xFFF2EFFF),
                                icon: desktopOn
                                    ? Icons.bolt_rounded
                                    : Icons.notifications_paused_outlined,
                                label: desktopOn
                                    ? (androidPushUnconfirmed
                                        ? AppLocale.tr('仅在线提醒', 'Online only')
                                        : AppLocale.tr('后台提醒：已开', 'Push: On'))
                                    : AppLocale.tr('后台提醒：已关', 'Push: Off'),
                                onTap: () async {
                                  if (desktopOn) {
                                    setDeskAlertsEnabled(false);
                                    final status =
                                        await disableBackgroundPush(widget.api);
                                    notifyPushStateChanged();
                                    if (mounted && ctx.mounted) {
                                      setState(() => _pushStatus = status);
                                      refresh(() {});
                                    }
                                  } else {
                                    final status =
                                        await enableBackgroundPush(widget.api);
                                    rememberDeskAlerts();
                                    notifyPushStateChanged();
                                    if (mounted && ctx.mounted) {
                                      setState(() => _pushStatus = status);
                                      refresh(() {});
                                    }
                                  }
                                },
                              ),
                              if (desktopOn && androidPushUnconfirmed)
                                _quickToggleChip(
                                  active: false,
                                  activeColor: const Color(0xFF701CEB),
                                  activeBg: const Color(0xFFF2EFFF),
                                  icon: Icons.refresh_rounded,
                                  label: AppLocale.tr('重试后台推送', 'Retry push'),
                                  onTap: () async {
                                    final status = await enableBackgroundPush(widget.api);
                                    if (!mounted || !ctx.mounted) return;
                                    notifyPushStateChanged();
                                    refresh(() => _pushStatus = status);
                                  },
                                ),
                            ],
                          ),
                          if (_pushStatus != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(_pushStatus!,
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF5A6E85)))),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: TextButton(
                                  onPressed: () async {
                                    await _load();
                                    if (ctx.mounted) refresh(() {});
                                  },
                                  child: Text('$_error · 点击重试',
                                      style: const TextStyle(fontSize: 12))),
                            ),
                          const SizedBox(height: 10),
                          Expanded(
                              child: displayedItems.isEmpty
                                  ? Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFD),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                            color: const Color(0xFFE8EEF5)),
                                      ),
                                      padding: const EdgeInsets.all(24),
                                      child: Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 52,
                                              height: 52,
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(
                                                            alpha: 0.04),
                                                    blurRadius: 8,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Icon(
                                                Icons
                                                    .chat_bubble_outline_rounded,
                                                size: 26,
                                                color: Color(0xFF68758C),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              filterUnreadOnly
                                                  ? AppLocale.tr('暂无未读消息', 'No unread messages')
                                                  : AppLocale.tr('暂无消息提醒', 'No notifications yet'),
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF334155),
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              AppLocale.tr(
                                                '当客户发来咨询或需要人工接待时，会在这里显示',
                                                'New visitor inquiries and handoff alerts will appear here',
                                              ),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF68758C),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: displayedItems.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (context, index) {
                                        final item = displayedItems[index];
                                        final isUnread = item['readAt'] == null;
                                        final title = asString(item['title']);
                                        final kind =
                                            asString(item['kind']).toUpperCase();
                                        final ticketId =
                                            asString(item['ticketId']).trim();
                                        final conversationId =
                                            asString(item['conversationId'])
                                                .trim();
                                        final isTicket = kind == 'TICKET' ||
                                            (ticketId.isNotEmpty &&
                                                conversationId.isEmpty);
                                        // 提取发件人名字或工单标题摘要
                                        final senderName = title
                                                .contains(' 发来了新消息')
                                            ? title.replaceAll(' 发来了新消息', '')
                                            : title;

                                        return Material(
                                          color: isUnread
                                              ? const Color(0xFFFFF7F7)
                                              : Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            side: BorderSide(
                                              color: isUnread
                                                  ? const Color(0xFFFFCDD2)
                                                  : const Color(0xFFE2E8F0),
                                              width: isUnread ? 1.2 : 1,
                                            ),
                                          ),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            onTap: () async {
                                              try {
                                                await _read(
                                                    id: asString(item['id']));
                                                if (!mounted || !ctx.mounted) {
                                                  return;
                                                }
                                                Navigator.pop(ctx);
                                                if (isTicket &&
                                                    ticketId.isNotEmpty) {
                                                  if (widget.onTicket != null) {
                                                    widget.onTicket!(ticketId);
                                                  } else {
                                                    widget.onConversation(
                                                        'ticket:$ticketId');
                                                  }
                                                } else if (conversationId
                                                    .isNotEmpty) {
                                                  widget.onConversation(
                                                      conversationId);
                                                }
                                              } catch (_) {
                                                if (ctx.mounted) {
                                                  refresh(() => _error =
                                                      isTicket
                                                          ? '打开工单失败，请重试'
                                                          : '打开会话失败，请重试');
                                                }
                                              }
                                            },
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 11),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  // IM 对话头像
                                                  Stack(
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      Container(
                                                        width: 42,
                                                        height: 42,
                                                        decoration:
                                                            BoxDecoration(
                                                          gradient:
                                                              LinearGradient(
                                                            begin: Alignment
                                                                .topLeft,
                                                            end: Alignment
                                                                .bottomRight,
                                                            colors: isUnread
                                                                ? const [
                                                                    Color(
                                                                        0xFFFF7043),
                                                                    Color(
                                                                        0xFFE53935)
                                                                  ]
                                                                : const [
                                                                    Color(
                                                                        0xFF60A5FA),
                                                                    Color(
                                                                        0xFF2563EB)
                                                                  ],
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(12),
                                                        ),
                                                        child: Center(
                                                          child: Text(
                                                            senderName
                                                                    .isNotEmpty
                                                                ? senderName
                                                                    .characters
                                                                    .first
                                                                : '客',
                                                            style:
                                                                const TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              fontSize: 16,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (isUnread)
                                                        Positioned(
                                                          top: -2,
                                                          right: -2,
                                                          child: Container(
                                                            width: 10,
                                                            height: 10,
                                                            decoration:
                                                                BoxDecoration(
                                                              color: const Color(
                                                                  0xFFE53935),
                                                              shape: BoxShape
                                                                  .circle,
                                                              border:
                                                                  Border.all(
                                                                color: Colors
                                                                    .white,
                                                                width: 2,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(width: 12),
                                                  // 消息发送人与内容预览
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Expanded(
                                                              child: Text(
                                                                senderName,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    TextStyle(
                                                                  fontSize: 14,
                                                                  fontWeight: isUnread
                                                                      ? FontWeight
                                                                          .w700
                                                                      : FontWeight
                                                                          .w600,
                                                                  color: const Color(
                                                                      0xFF0F172A),
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                width: 8),
                                                            Text(
                                                              _displayTime(item[
                                                                  'createdAt']),
                                                              style: TextStyle(
                                                                fontSize: 11,
                                                                fontWeight: isUnread
                                                                    ? FontWeight
                                                                        .w600
                                                                    : FontWeight
                                                                        .normal,
                                                                color: isUnread
                                                                    ? const Color(
                                                                        0xFFE53935)
                                                                    : const Color(
                                                                        0xFF68758C),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(
                                                            height: 3),
                                                        Row(
                                                          children: [
                                                            Expanded(
                                                              child: Text(
                                                                isTicket
                                                                    ? AppLocale.tr(
                                                                        '离线留言工单，点击前往工单中心处理',
                                                                        'Offline ticket — click to view in Tickets',
                                                                      )
                                                                    : AppLocale.tr(
                                                                        '发来了新消息，点击快速接入对话',
                                                                        'New message — click to open conversation',
                                                                      ),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    TextStyle(
                                                                  fontSize: 12,
                                                                  color: isUnread
                                                                      ? const Color(
                                                                          0xFF475569)
                                                                      : const Color(
                                                                          0xFF68758C),
                                                                ),
                                                              ),
                                                            ),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          6,
                                                                      vertical:
                                                                          2),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: isUnread
                                                                    ? const Color(
                                                                        0xFFFFEBEE)
                                                                    : const Color(
                                                                        0xFFF1F5F9),
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            4),
                                                              ),
                                                              child: Text(
                                                                isUnread
                                                                    ? '未读'
                                                                    : '已读',
                                                                style:
                                                                    TextStyle(
                                                                  fontSize: 10,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: isUnread
                                                                      ? const Color(
                                                                          0xFFC62828)
                                                                      : const Color(
                                                                          0xFF64748B),
                                                                ),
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
                                      },
                                    )),
                        ])),
                actions: [
                  OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('关闭'))
                ],
              );
            }));
  }

  /// 渲染消息中心顶部直观可见的提醒状态切换芯片（开启/关闭状态一目了然，一点即切换）。
  Widget _quickToggleChip({
    required bool active,
    required Color activeColor,
    required Color activeBg,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: active ? activeBg : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active
                  ? activeColor.withValues(alpha: 0.35)
                  : const Color(0xFFE6E4F6),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A131B2E),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? activeColor : const Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? activeColor : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _unread > 0;
    final theme = Theme.of(context);
    if (widget.mobileToolbar) {
      return IconButton(
        key: const ValueKey('desk-notifications-open'),
        tooltip: hasUnread ? '消息中心，$_unread 条未读' : '消息中心',
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        onPressed: _open,
        icon: Badge.count(
          count: _unread,
          maxCount: 99,
          isLabelVisible: hasUnread,
          child: Icon(Icons.notifications_none_rounded,
              size: 25, color: theme.colorScheme.onSurface),
        ),
      );
    }
    final dark = theme.brightness == Brightness.dark;
    final bg = hasUnread
        ? (dark ? const Color(0xFF3B121D) : const Color(0xFFFFF1F2))
        : Colors.transparent;

    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, _, __) => Semantics(
        button: true,
        label: hasUnread ? '消息中心，$_unread 条未读' : '消息中心',
        identifier: 'desk.notifications.open',
        child: Tooltip(
          message: AppLocale.tr(
              '消息通知中心 · $_unread 条未读', 'Notifications · $_unread unread'),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('desk-notifications-open'),
              borderRadius: BorderRadius.circular(8),
              hoverColor: theme.colorScheme.onSurface.withAlpha(12),
              onTap: _open,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 30,
                padding: EdgeInsets.symmetric(horizontal: hasUnread ? 4 : 0),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KeenChat3dGlassIcon(
                      asset: KeenChat3dAsset.bellNotify,
                      size: 30,
                      active: hasUnread,
                    ),
                    if (hasUnread) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE11D48),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _unread > 99 ? '99+' : '$_unread',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
