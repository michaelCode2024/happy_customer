import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/util/message_sound_card.dart';

const _channel = MethodChannel('tongyu/alerts');
final _enabled = ValueNotifier<bool>(true);
String _style = 'sender';
String _visitorStyle = 'tone';
final _tabFlash = ValueNotifier<bool>(true);
final _faviconBadge = ValueNotifier<bool>(true);
final _deskAlerts = ValueNotifier<bool>(true);

bool _initialized = false;
bool _nativeWindowFocused = true;
Timer? _focusPollTimer;
DateTime? _quietUntil;

bool get androidAlertsQuiet =>
    defaultTargetPlatform == TargetPlatform.android && _quietUntil?.isAfter(DateTime.now()) == true;


const _prefSoundEnabledKey = 'keenchat.native.soundEnabled';
const _prefSoundStyleKey = 'keenchat.native.soundStyle';
const _prefVisitorStyleKey = 'keenchat.native.visitorSoundStyle';
const _prefDesktopAlertsKey = 'keenchat.native.desktopAlerts';

bool get _supportsNativeAlertChannel =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS;

bool get _isDesktopNative =>
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// 当前新消息提示音样式键名。
String get messageSoundStyle => _style;

/// 当前新访客进线提示音样式键名。
String get visitorSoundStyle => _visitorStyle;

/// 标题栏/标签页未读提示开关。
bool get tabFlashEnabled => _tabFlash.value;

/// 标题栏/标签页未读提示状态监听对象。
Listenable get tabFlashListenable => _tabFlash;

/// 应用未读角标开关。
bool get faviconBadgeEnabled => _faviconBadge.value;

/// 应用未读角标状态监听对象。
Listenable get faviconBadgeListenable => _faviconBadge;

/// 全局消息声音提醒是否开启。
bool get messageSoundEnabled => _enabled.value;

/// 全局消息声音提醒状态监听对象。
Listenable get messageSoundListenable => _enabled;

/// 原生桌面或系统通知开关是否开启。
bool get deskAlertsGranted => _deskAlerts.value;

/// 原生桌面或系统通知状态监听对象。
Listenable get deskAlertsListenable => _deskAlerts;

/// 原生客户端走操作系统级通知通道，无需弹出浏览器通知权限引导条。
bool get notificationPermissionMissing => false;

/// 原生客户端通知权限标识，默认返回已授权。
String get notificationPermission => 'granted';

/// 原生客户端请求通知权限接口，保持与 Web 端签名一致。
Future<String> requestNotificationPermission() async => 'granted';

/// 同步已授权桌面通知状态（原生客户端空操作兼容）。
void adoptGrantedDeskAlerts() {}

/// 监听页面可见性同步桌面通知状态（原生客户端空操作兼容）。
void watchDeskAlerts() {}

/// 记录桌面通知开启偏好（原生客户端同步开启状态）。
void rememberDeskAlerts() {
  // Android 已由后台服务和系统授权的查询结果同步。
  if (defaultTargetPlatform != TargetPlatform.android) setDeskAlertsEnabled(true);
}

Future<void> _persistNativePrefs() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefSoundEnabledKey, _enabled.value);
    await prefs.setString(_prefSoundStyleKey, _style);
    await prefs.setString(_prefVisitorStyleKey, _visitorStyle);
    await prefs.setBool(_prefDesktopAlertsKey, _deskAlerts.value);
  } catch (_) {}
}

/// 切换新消息提示音样式并同步至本机持久化配置与原生通道。
void setMessageSoundStyle(String style) {
  _style = style;
  unawaited(_persistNativePrefs());
  if (defaultTargetPlatform == TargetPlatform.android) {
    _channel.invokeMethod<void>(
        'saveSettings', {'enabled': _enabled.value, 'style': _style}).catchError((_) {});
  }
}

/// 切换新访客进线提示音样式并持久化。
void setVisitorSoundStyle(String style) {
  _visitorStyle = style;
  unawaited(_persistNativePrefs());
}

/// 开启或关闭窗口标题未读提示。
void setTabFlashEnabled(bool enabled) => _tabFlash.value = enabled;

/// 开启或关闭应用图标未读角标。
void setFaviconBadgeEnabled(bool enabled) => _faviconBadge.value = enabled;

/// 同步未读消息总数至 Android 桌面角标、Windows 窗口标题或 macOS 程序坞角标。
void updateBrowserUnreadBadge(int unreadCount) {
  if (!_supportsNativeAlertChannel) return;
  final count = (_faviconBadge.value || _tabFlash.value)
      ? (unreadCount < 0 ? 0 : unreadCount)
      : 0;
  _channel.invokeMethod<void>('setBadge', {'count': count}).catchError((_) {});
}

/// 切换全局消息声音开关并持久化。
void toggleMessageSoundEnabled(bool enabled) {
  _enabled.value = enabled;
  unawaited(_persistNativePrefs());
  if (defaultTargetPlatform == TargetPlatform.android) {
    _channel.invokeMethod<void>(
        'saveSettings', {'enabled': enabled, 'style': _style}).catchError((_) {});
  }
}

/// 快速开启消息声音提醒。
void turnMessageSoundOn() {
  if (_enabled.value) return;
  toggleMessageSoundEnabled(true);
}

/// 切换原生桌面系统通知开关并持久化。
void setDeskAlertsEnabled(bool enabled) {
  _deskAlerts.value = enabled;
  unawaited(_persistNativePrefs());
}

/// 立即试听提示音或语音播报。
Future<bool> previewAlertSound({bool incomingVisitor = false}) async {
  if (!_supportsNativeAlertChannel) return true;
  if (defaultTargetPlatform == TargetPlatform.android) {
    await _channel.invokeMethod<void>('test').catchError((_) {});
    return true;
  }
  final chosenStyle = incomingVisitor ? _visitorStyle : _style;
  await _channel.invokeMethod<void>('test', {
    'style': chosenStyle,
    'sound': true,
    'desktop': false,
  }).catchError((_) {});
  return true;
}

/// 触发一键全链路测试提醒（站内卡片 + 原生提示音/语音 + Windows/macOS 系统桌面通知）。
Future<String> sendTestDesktopAndSoundAlert({VoidCallback? onInApp}) async {
  onInApp?.call();
  if (_isDesktopNative) {
    await _channel.invokeMethod<void>('test', {
      'style': _style,
      'sound': _enabled.value,
      'desktop': _deskAlerts.value,
    }).catchError((_) {});
    return '已触发测试提醒（桌面系统通知 + 声音提示）';
  }
  await previewAlertSound();
  return '已触发测试提醒';
}

/// 设置全局免打扰截止时间并同步至 Android 后台值班服务。
void setMessageQuietUntil(DateTime? until) {
  _quietUntil = until;
  if (defaultTargetPlatform == TargetPlatform.android) {
    _channel.invokeMethod<void>('quiet',
        {'until': until?.millisecondsSinceEpoch ?? 0}).catchError((_) {});
  }
}

/// 判断当前客户端窗口是否处于前台可见聚焦状态。
///
/// 当桌面客户端被最小化或切换到其他软件窗口时返回 false，确保新消息正常响铃并弹出操作系统桌面通知。
bool pageVisible() {
  final lifecycle = WidgetsBinding.instance.lifecycleState;
  if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
    return false;
  }
  if (_isDesktopNative) {
    return _nativeWindowFocused;
  }
  return true;
}

Future<void> _refreshDesktopFocusState() async {
  if (!_isDesktopNative) return;
  try {
    final focused = await _channel.invokeMethod<bool>('windowFocused');
    if (focused != null) {
      _nativeWindowFocused = focused;
    }
  } catch (_) {}
}

/// 初始化原生端声音、系统通知偏好与桌面窗口焦点同步器。
void initializeMessageAlerts() {
  if (_initialized) return;
  _initialized = true;

  unawaited(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(_prefSoundEnabledKey)) {
        _enabled.value = prefs.getBool(_prefSoundEnabledKey) ?? true;
      }
      final savedStyle = prefs.getString(_prefSoundStyleKey);
      if (savedStyle != null && savedStyle.isNotEmpty) {
        _style = savedStyle;
      }
      final savedVisitor = prefs.getString(_prefVisitorStyleKey);
      if (savedVisitor != null && savedVisitor.isNotEmpty) {
        _visitorStyle = savedVisitor;
      }
      if (prefs.containsKey(_prefDesktopAlertsKey)) {
        _deskAlerts.value = prefs.getBool(_prefDesktopAlertsKey) ?? true;
      }
    } catch (_) {}

    if (defaultTargetPlatform == TargetPlatform.android) {
      _channel.invokeMapMethod<String, dynamic>('settings').then((value) {
        if (value != null) {
          _style = value['style'] as String? ?? _style;
          _enabled.value = value['enabled'] != false;
        }
      }).catchError((_) {});
    }
  }());

  if (_isDesktopNative) {
    unawaited(_refreshDesktopFocusState());
    _focusPollTimer?.cancel();
    _focusPollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refreshDesktopFocusState()),
    );
  }
}

/// 播放通知中心分类事件提醒音效（Android 与 Windows/macOS 原生音频通道）。
void playClassifiedAlertSound(String levelOrCategory) {
  if (!_enabled.value || !_supportsNativeAlertChannel) return;
  if (_quietUntil?.isAfter(DateTime.now()) == true) return;
  if (_isDesktopNative) {
    _channel.invokeMethod<void>('tone').catchError((_) {});
  } else if (defaultTargetPlatform == TargetPlatform.android) {
    _channel.invokeMethod<void>(
        'alert', {'id': levelOrCategory, 'sender': '系统通知', 'body': ''}).catchError((_) {});
  }
}

String _resolveNavigationTarget(String alertId, String explicitConversationId) {
  if (explicitConversationId.trim().isNotEmpty) {
    return explicitConversationId.trim();
  }
  if (alertId.startsWith('ticket-') && alertId.length > 7) {
    return 'ticket:${alertId.substring(7)}';
  }
  for (final prefix in const ['transfer-', 'assigned-', 'reception-']) {
    if (alertId.startsWith(prefix) && alertId.length > prefix.length) {
      return alertId.substring(prefix.length);
    }
  }
  return '';
}

/// 触发跨平台新消息/工单/转接提醒（覆盖 Android、Windows 与 macOS 原生声音播报及后台桌面系统通知）。
void messageAlert(
  String name,
  String body, {
  String senderName = '',
  String conversationId = '',
  bool foregroundNotice = false,
  bool suppressSound = false,
  String spoken = '',
}) {
  if (_quietUntil?.isAfter(DateTime.now()) == true) return;
  if (!_supportsNativeAlertChannel) return;
  initializeMessageAlerts();

  final navTarget = _resolveNavigationTarget(name, conversationId);

  if (defaultTargetPlatform == TargetPlatform.android) {
    if (!_enabled.value || suppressSound) return;
    _channel.invokeMethod<void>('alert', {
      'id': name,
      'conversationId': navTarget,
      'sender': senderName,
      'body': body,
      'foreground': foregroundNotice,
      if (spoken.trim().isNotEmpty) 'spoken': spoken.trim(),
    }).catchError((_) {});
    return;
  }

  if (_isDesktopNative) {
    if (!_enabled.value && !_deskAlerts.value) return;
    unawaited(() async {
      await _refreshDesktopFocusState();
      await _channel.invokeMethod<void>('alert', {
        'id': name,
        'conversationId': navTarget,
        'sender': senderName,
        'body': body,
        'style': _style,
        'suppressSound': !_enabled.value || suppressSound,
        'desktop': _deskAlerts.value,
        'foreground': foregroundNotice,
        if (spoken.trim().isNotEmpty) 'spoken': spoken.trim(),
      }).catchError((_) {});
    }());
  }
}

/// 查询 Android 客户端是否已获系统电池优化豁免；非 Android 端默认返回 true。
Future<bool> isBatteryOptimizationExempt() async {
  if (defaultTargetPlatform != TargetPlatform.android) return true;
  try {
    final value = await _channel
        .invokeMapMethod<String, dynamic>('batteryOptimizationState');
    return value?['exempt'] == true;
  } catch (_) {
    return false;
  }
}

/// 打开 Android 系统电池优化设置页，引导坐席将 KeenChat 设为无限制后台运行。
Future<bool> openBatteryOptimizationSettings() async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    await _channel.invokeMethod<void>('openBatterySettings');
    return true;
  } catch (_) {
    return false;
  }
}

/// 构建顶栏声音快捷开关胶囊按钮。
Widget messageSoundButton({
  TongYuApi? api,
  VoidCallback? onTestInAppPush,
  bool mobileToolbar = false,
}) =>
    ValueListenableBuilder<bool>(
      valueListenable: _enabled,
      builder: (context, enabled, _) => MessageSoundPillButton(
        mobileToolbar: mobileToolbar,
        enabled: enabled,
        tooltip: enabled
            ? '声音提醒与发送者播报已开启（点击左侧快速静音）'
            : '声音提醒已静音（点击左侧快速开启）',
        onToggleEnabled: () => toggleMessageSoundEnabled(!enabled),
        onOpenSettings: () => showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('声音与桌面提醒'),
            content: SizedBox(
              width: 430,
              child: SingleChildScrollView(
                child: messageAlertSettings(
                  api: api,
                  onTestInAppPush: onTestInAppPush == null
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          onTestInAppPush();
                        },
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('完成'),
              ),
            ],
          ),
        ),
      ),
    );

/// 构建原生客户端消息声音、系统桌面通知与 Android 电池保活设置面板。
Widget messageAlertSettings({
  TongYuApi? api,
  VoidCallback? onTestInAppPush,
  bool frameless = false,
}) =>
    StatefulBuilder(
      builder: (context, refresh) => ValueListenableBuilder<bool>(
        valueListenable: _enabled,
        builder: (context, enabled, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MessageSoundCard(
              enabled: enabled,
              choice: _style,
              onEnabled: toggleMessageSoundEnabled,
              onChoice: (v) {
                refresh(() => setMessageSoundStyle(v));
              },
              onTest: () => unawaited(
                sendTestDesktopAndSoundAlert(onInApp: onTestInAppPush),
              ),
              onTestInAppPush: onTestInAppPush,
              frameless: frameless,
            ),
            if (_isDesktopNative)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _deskAlerts,
                  builder: (context, deskOn, _) => SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: Color(0xFFE2E7FF)),
                    ),
                    title: const Text(
                      '后台桌面弹窗与任务栏提醒',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      '窗口最小化或切到其他软件时，弹出系统通知并闪烁任务栏图标',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: deskOn,
                    onChanged: setDeskAlertsEnabled,
                  ),
                ),
              ),
            const _BatteryOptimizationCard(),
          ],
        ),
      ),
    );

class _BatteryOptimizationCard extends StatefulWidget {
  const _BatteryOptimizationCard();

  @override
  State<_BatteryOptimizationCard> createState() =>
      _BatteryOptimizationCardState();
}

class _BatteryOptimizationCardState extends State<_BatteryOptimizationCard>
    with WidgetsBindingObserver {
  bool? _exempt;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.android) {
      WidgetsBinding.instance.addObserver(this);
      _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final exempt = await isBatteryOptimizationExempt();
    if (mounted) setState(() => _exempt = exempt);
  }

  Future<void> _openDetails() async {
    try {
      await _channel.invokeMethod<void>('openAppDetails');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('请在系统设置中打开 KeenChat 的应用详情')),
      );
    }
  }

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      await openBatteryOptimizationSettings();
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final exempt = _exempt == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(10),
            border:
                Border.all(color: theme.colorScheme.primary.withValues(alpha: .22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.battery_charging_full_outlined,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exempt ? '已允许后台运行' : '建议允许后台运行',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          exempt
                              ? '进程被清理后，提醒能否恢复还取决于系统的自启动设置。'
                              : '允许后台运行可减少锁屏后提醒中断。',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'OPPO 手机请在「应用详情 → 耗电管理」开启「允许应用自启动」。强行停止后，需重新打开应用才能恢复提醒。',
                style: TextStyle(fontSize: 12),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _openDetails,
                  child: const Text('打开应用详情'),
                ),
              ),
              if (!exempt) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: _busy ? null : _open,
                    child: Text(_busy ? '正在打开设置…' : '去设置无限制'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
