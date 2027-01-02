import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/message_sound_card.dart';
import 'package:tongyu_agent_console/src/util/push_bridge_web.dart';
import 'package:web/web.dart' as web;

@JS('Notification')
external JSFunction? get _notificationConstructor;

bool get _supportsNotifications => _notificationConstructor != null;

@JS('window.speechSynthesis')
external web.SpeechSynthesis? get _speechSynthesis;

@JS('tongyuClaimMessageAlert')
external JSPromise<JSBoolean> _claimMessageAlert(JSString name);

bool get _android => web.window.navigator.userAgent.contains('Android');

@JS('tongyuAndroidAlertPrefs')
external void _sendAlertPrefs(JSBoolean sound, JSNumber quietUntil);

void _syncAlertPrefs() {
  if (!_android) return;
  try {
    _sendAlertPrefs(_soundEnabled.value.toJS,
        (_quietUntil?.millisecondsSinceEpoch ?? 0).toJS);
  } catch (_) {} // 更新交接期间可能仍加载着旧版脚本。
}

@JS('tongyuShowDeskNotice')
external void _tongyuShowDeskNotice(
    JSString title, JSString body, JSString tag, JSString target);

/// 系统通知交给已注册的服务工作线程展示。
/// 页面直接创建时，标签开久后浏览器会把后台通知丢掉。
void _showDesktopNotice(String title, String body, String tag,
    {String target = ''}) {
  try {
    _tongyuShowDeskNotice(title.toJS, body.toJS, tag.toJS, target.toJS);
    return;
  } catch (_) {}
  web.Notification(title, web.NotificationOptions(body: body, tag: tag));
}

/// 查询焦点失败时只看可见性。
bool pageVisible() {
  if (web.document.visibilityState != 'visible') return false;
  try {
    return web.document.hasFocus();
  } catch (_) {
    return true;
  }
}

final _audio = web.HTMLAudioElement()
  ..src =
      'data:audio/wav;base64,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';
final _soundEnabled = ValueNotifier<bool>(
    web.window.localStorage.getItem('tongyu.messageSound') != 'off');
const _soundChoices = {
  'tone': '经典提示音',
  'message': '语音：你有新的消息来了',
  'customer': '语音：有客户消息，请及时查看',
  'sender': '语音：播报发送者名称',
};
String _soundChoice = _soundChoices.containsKey(
        web.window.localStorage.getItem('tongyu.messageSoundStyle'))
    ? web.window.localStorage.getItem('tongyu.messageSoundStyle')!
    : 'sender';

/// 新访客进线提示音样式键名，独立于常规新消息提示音。
String _visitorSoundChoice = _soundChoices.containsKey(
        web.window.localStorage.getItem('tongyu.visitorSoundStyle'))
    ? web.window.localStorage.getItem('tongyu.visitorSoundStyle')!
    : 'tone';

/// 浏览器标签页标题闪烁开关状态（默认开启）。
final _tabFlashEnabled = ValueNotifier<bool>(
    web.window.localStorage.getItem('tongyu.tabFlash') != 'off');

/// 浏览器标签页图标红点未读数角标开关状态（默认开启）。
final _faviconBadgeEnabled = ValueNotifier<bool>(
    web.window.localStorage.getItem('tongyu.faviconBadge') != 'off');

Timer? _tabFlashTimer;
bool _tabFlashToggle = false;
int _currentUnreadBadge = 0;
String _baseDocumentTitle = 'KeenChat 坐席工作台';
String? _originalFaviconHref;

/// 当前新消息提示音样式键名。
String get messageSoundStyle => _soundChoice;

/// 当前新访客进线提示音样式键名。
String get visitorSoundStyle => _visitorSoundChoice;

/// 浏览器标签页标题闪烁开关。
bool get tabFlashEnabled => _tabFlashEnabled.value;

/// 浏览器标签页标题闪烁状态可监听对象。
Listenable get tabFlashListenable => _tabFlashEnabled;

/// 浏览器标签页图标红点角标开关。
bool get faviconBadgeEnabled => _faviconBadgeEnabled.value;

/// 浏览器标签页图标红点角标状态可监听对象。
Listenable get faviconBadgeListenable => _faviconBadgeEnabled;

/// 切换新消息提示音样式并持久化到本地存储。
void setMessageSoundStyle(String style) {
  if (!_soundChoices.containsKey(style)) return;
  _speechGeneration++;
  _playRequested = false;
  _pendingSound = false;
  _speechSynthesis?.cancel();
  _audio.pause();
  _soundChoice = style;
  web.window.localStorage.setItem('tongyu.messageSoundStyle', style);
}

/// 切换新访客进线提示音样式并持久化到本地存储。
void setVisitorSoundStyle(String style) {
  if (!_soundChoices.containsKey(style)) return;
  _visitorSoundChoice = style;
  web.window.localStorage.setItem('tongyu.visitorSoundStyle', style);
}

/// 开启或关闭浏览器标签页标题闪烁提醒。
void setTabFlashEnabled(bool enabled) {
  web.window.localStorage.setItem('tongyu.tabFlash', enabled ? 'on' : 'off');
  _tabFlashEnabled.value = enabled;
  _syncTabFlashAndFavicon();
}

/// 开启或关闭浏览器标签页动态 Canvas 红点未读角标。
void setFaviconBadgeEnabled(bool enabled) {
  web.window.localStorage
      .setItem('tongyu.faviconBadge', enabled ? 'on' : 'off');
  _faviconBadgeEnabled.value = enabled;
  _syncTabFlashAndFavicon();
}

/// 同步当前工作台未读消息数量至浏览器标签标题闪烁与动态 Canvas 图标角标。
void updateBrowserUnreadBadge(int unreadCount) {
  final next = unreadCount < 0 ? 0 : unreadCount;
  if (_currentUnreadBadge == next && _tabFlashTimer != null) return;
  _currentUnreadBadge = next;
  _syncTabFlashAndFavicon();
}

void _syncTabFlashAndFavicon() {
  if (_originalFaviconHref == null) {
    final existing =
        web.document.querySelector('link[rel*="icon"]') as web.HTMLLinkElement?;
    _originalFaviconHref = existing?.href ?? '/console/icons/Icon-192.png';
  }
  final currentTitle = web.document.title;
  if (currentTitle.isNotEmpty && !currentTitle.startsWith('【')) {
    _baseDocumentTitle = currentTitle;
  }

  _tabFlashTimer?.cancel();
  _tabFlashTimer = null;

  if (_currentUnreadBadge > 0 && _tabFlashEnabled.value) {
    _tabFlashToggle = true;
    web.document.title = '【$_currentUnreadBadge条新消息】KeenChat';
    _tabFlashTimer = Timer.periodic(const Duration(milliseconds: 1100), (_) {
      if (_currentUnreadBadge <= 0 || !_tabFlashEnabled.value) {
        _tabFlashTimer?.cancel();
        _tabFlashTimer = null;
        web.document.title = _baseDocumentTitle;
        return;
      }
      _tabFlashToggle = !_tabFlashToggle;
      web.document.title = _tabFlashToggle
          ? '【$_currentUnreadBadge条新消息】KeenChat'
          : _baseDocumentTitle;
    });
  } else {
    web.document.title = _baseDocumentTitle;
  }

  _renderFaviconBadge(_faviconBadgeEnabled.value ? _currentUnreadBadge : 0);
}

/// 使用离屏 Canvas 在品牌图标右上角绘制实时红点未读计数并写回 favicon。
void _renderFaviconBadge(int count) {
  try {
    var link =
        web.document.querySelector('link[rel*="icon"]') as web.HTMLLinkElement?;
    if (link == null) {
      link = web.HTMLLinkElement()..rel = 'icon';
      web.document.head?.appendChild(link);
    }
    if (count <= 0) {
      if (_originalFaviconHref != null && _originalFaviconHref!.isNotEmpty) {
        link.href = _originalFaviconHref!;
      }
      return;
    }
    final canvas = web.HTMLCanvasElement()
      ..width = 64
      ..height = 64;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    // 绘制紫靛圆底与白色几何标识
    ctx.fillStyle = '#635BFF'.toJS;
    ctx.beginPath();
    ctx.arc(32, 32, 30, 0, 6.2831853);
    ctx.fill();
    ctx.fillStyle = '#FFFFFF'.toJS;
    ctx.font = 'bold 28px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('K', 26, 35);
    // 右上角绘制红色未读气泡
    final badgeText = count > 99 ? '99' : '$count';
    ctx.fillStyle = '#E11D48'.toJS;
    ctx.beginPath();
    ctx.arc(46, 18, 16, 0, 6.2831853);
    ctx.fill();
    ctx.strokeStyle = '#FFFFFF'.toJS;
    ctx.lineWidth = 3;
    ctx.stroke();
    ctx.fillStyle = '#FFFFFF'.toJS;
    ctx.font = badgeText.length > 1
        ? 'bold 17px -apple-system, BlinkMacSystemFont, sans-serif'
        : 'bold 20px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.fillText(badgeText, 46, 19);
    link.type = 'image/png';
    link.href = canvas.toDataURL('image/png');
  } catch (_) {
    // 浏览器限制 Canvas 导出时静默回退默认图标。
  }
}

/// 立即试听指定场景提示音（[incomingVisitor] 为 true 时试听新访客进线音）。
Future<bool> previewAlertSound({bool incomingVisitor = false}) async {
  if (incomingVisitor) {
    if (_visitorSoundChoice == 'tone') {
      playClassifiedAlertSound('ORDER');
      return true;
    }
    final prev = _soundChoice;
    _soundChoice = _visitorSoundChoice;
    _pendingSender = '新访客';
    _pendingSpoken = _visitorSoundChoice == 'sender' ? '有新访客进入咨询' : '';
    await _playSound();
    _soundChoice = prev;
    return _ready;
  }
  _pendingSender = '张先生';
  _pendingSpoken = '';
  await _playSound();
  return _ready;
}

/// 一键触发完整的测试提醒（声音 + 桌面系统通知 + 站内弹窗 + 短暂标签闪烁）。
Future<String> sendTestDesktopAndSoundAlert({VoidCallback? onInApp}) async {
  onInApp?.call();
  if (_soundEnabled.value) {
    await previewAlertSound(incomingVisitor: false);
  }
  if (_tabFlashEnabled.value && _currentUnreadBadge == 0) {
    final prevTitle = _baseDocumentTitle;
    web.document.title = '【1条新消息】KeenChat';
    Timer(const Duration(seconds: 3), () {
      if (_currentUnreadBadge == 0) {
        web.document.title = prevTitle;
      }
    });
  }
  if (_desktopNoticeOn()) {
    _showDesktopNotice(
      'KeenChat 测试提醒',
      '桌面通知、声音提示与标签页提醒工作正常',
      'tongyu-test-${DateTime.now().millisecondsSinceEpoch}',
    );
    return '已发送测试提醒（桌面通知 + 声音 + 标签闪烁）';
  }
  if (_supportsNotifications && web.Notification.permission != 'granted') {
    return '已触发声音与页内测试提醒；如需系统桌面通知，请先点击授权浏览器通知权限';
  }
  return '已触发声音与标签测试提醒';
}

/// 切换全局消息声音开关。
void toggleMessageSoundEnabled(bool enabled) => _setSoundEnabled(enabled);
String _pendingSender = '';
String _pendingSpoken = '';
DateTime? _quietUntil;

bool get androidAlertsQuiet =>
    _android && _quietUntil?.isAfter(DateTime.now()) == true;

void setMessageQuietUntil(DateTime? until) {
  _quietUntil = until;
  _syncAlertPrefs();
}

int _speechGeneration = 0;
bool _initialized = false;
bool _ready = false;
bool _priming = false;
bool _playRequested = false;
bool _pendingSound = false;
DateTime _last = DateTime(2000);

void _attachAudio() {
  if (_audio.parentNode != null) return;
  _audio.id = 'tongyu-message-sound';
  _audio.hidden = true.toJS;
  _audio.preload = 'auto';
  web.document.body?.appendChild(_audio);
  _audio.onEnded.listen((_) => _audio.dataset['playback'] = 'ended');
}

/// 浏览器只允许在真实点击或按键中启动音频；进入工作台后首次操作先静音解锁。
void initializeMessageAlerts() {
  if (_initialized) return;
  _initialized = true;
  _syncAlertPrefs();
  _attachAudio();
  web.EventStreamProviders.clickEvent
      .forTarget(web.document)
      .listen((_) => unawaited(_unlockAudio()));
  web.EventStreamProviders.keyDownEvent
      .forTarget(web.document)
      .listen((_) => unawaited(_unlockAudio()));
}

Future<void> _unlockAudio() async {
  if (_ready || _priming || _playRequested || !_soundEnabled.value) return;
  if (_pendingSound) {
    await _playSound();
    return;
  }
  _priming = true;
  _audio.volume = 0;
  try {
    await _audio.play().toDart;
    _audio.pause();
    _audio.currentTime = 0;
    _ready = true;
    _audio.dataset['unlocked'] = 'true';
    _audio.dataset['playback'] = 'ready';
  } catch (_) {
    _audio.dataset['playback'] = 'blocked';
  } finally {
    _audio.volume = 0.65;
    _priming = false;
    if (_pendingSound && _soundEnabled.value) unawaited(_playSound());
  }
}

// 语音由浏览器/操作系统提供，优先本机中文声音；不播报客户消息正文。
// 连续消息替换旧播报，避免后台累积一长串语音；不可用时回退现有铃声。
Future<void> _playSound() async {
  if (_soundChoice == 'tone') return _playTone();
  final synthesis = _speechSynthesis;
  if (synthesis == null) return _playTone();
  final pendingGeneration = _speechGeneration;
  // 首次点击先解锁备用铃声，语音异步失败后仍能播放，不丢失用户手势授权。
  if (!_ready && !_priming) {
    _priming = true;
    _audio.volume = 0;
    try {
      await _audio.play().toDart;
      _audio.pause();
      _audio.currentTime = 0;
    } catch (_) {
      // 自动消息可能发生在首次点击前，后续页面交互仍可重试。
    } finally {
      _audio.volume = 0.65;
      _priming = false;
    }
  }
  if (pendingGeneration != _speechGeneration) return;
  final generation = ++_speechGeneration;
  _ready = false;
  _playRequested = true;
  synthesis.cancel();
  _audio.pause();
  final spoken = _pendingSpoken.trim().replaceAll(RegExp(r'[\r\n\t]'), ' ');
  _pendingSpoken = '';
  final name = _pendingSender.trim().replaceAll(RegExp(r'[\r\n\t]'), ' ');
  final shortName = String.fromCharCodes(name.runes.take(30));
  // 待接待传入入口名。已分配给自己的消息仍走下面的原有播报。
  final text = spoken.isNotEmpty
      ? spoken
      : switch (_soundChoice) {
          'customer' => '有客户消息，请及时查看',
          'sender' when shortName.isNotEmpty => '$shortName 给你发来了新消息',
          _ => '你有新的消息来了',
        };
  final utterance = web.SpeechSynthesisUtterance(text)
    ..lang = 'zh-CN'
    ..rate = 1
    ..volume = 0.65;
  final voices =
      synthesis.getVoices().toDart.where((v) => v.lang.startsWith('zh'));
  final localVoices = voices.where((v) => v.localService == true);
  if (localVoices.isNotEmpty) {
    utterance.voice = localVoices.first;
  } else if (voices.isNotEmpty) {
    utterance.voice = voices.first;
  }
  final completed = Completer<void>();
  void finish() {
    if (!completed.isCompleted) completed.complete();
  }

  var spoke = false;
  var fellBack = false;
  Future<void> fallBack() async {
    if (fellBack ||
        spoke ||
        generation != _speechGeneration ||
        !_soundEnabled.value) {
      return;
    }
    fellBack = true;
    synthesis.cancel();
    await _playTone();
  }

  utterance.addEventListener(
      'start',
      ((web.Event _) {
        if (generation != _speechGeneration) return;
        spoke = true;
        _ready = true;
        _pendingSound = false;
        _audio.dataset['playback'] = 'speaking';
        _audio.dataset['speechText'] = text;
      }).toJS);
  utterance.addEventListener(
      'end',
      ((web.Event _) {
        if (generation == _speechGeneration) {
          _audio.dataset['playback'] = 'ended';
        }
        finish();
      }).toJS);
  utterance.addEventListener(
      'error',
      ((web.Event _) {
        unawaited(fallBack());
        finish();
      }).toJS);
  try {
    synthesis.speak(utterance);
    // 语音迟迟不开口时改响铃声。有的电脑没有中文语音，会一直静音。
    await Future.any<void>([
      completed.future,
      Future<void>.delayed(const Duration(milliseconds: 800)),
    ]);
    if (!spoke) {
      await fallBack();
    } else {
      await completed.future.timeout(const Duration(seconds: 12));
    }
  } catch (_) {
    await fallBack();
  } finally {
    if (generation == _speechGeneration) _playRequested = false;
  }
}

Future<void> _playTone() async {
  _attachAudio();
  _playRequested = true;
  _audio.volume = 0.65;
  _audio.currentTime = 0;
  try {
    await _audio.play().toDart;
    _ready = true;
    _pendingSound = false;
    _audio.dataset['unlocked'] = 'true';
    _audio.dataset['playback'] = 'playing';
    _audio.dataset['playCount'] =
        '${(int.tryParse(_audio.getAttribute('data-play-count') ?? '') ?? 0) + 1}';
  } catch (_) {
    _ready = false;
    _pendingSound = true;
    _audio.dataset['playback'] = 'blocked';
  } finally {
    _playRequested = false;
  }
}

void _setSoundEnabled(bool enabled) {
  web.window.localStorage
      .setItem('tongyu.messageSound', enabled ? 'on' : 'off');
  _soundEnabled.value = enabled;
  _syncAlertPrefs();
  if (!enabled) {
    _pendingSound = false;
    _speechGeneration++;
    _playRequested = false;
    _speechSynthesis?.cancel();
    _audio.pause();
  } else {
    unawaited(_playSound());
  }
}

bool get messageSoundEnabled => _soundEnabled.value;
Listenable get messageSoundListenable => _soundEnabled;
void turnMessageSoundOn() {
  if (!_soundEnabled.value) _setSoundEnabled(true);
}

web.AudioContext? _classifiedAudioCtx;

/// 根据通知级别或业务分类播放对应频段的 Web Audio 合成提示音。
///
/// 支持 `ORDER`（订阅订单）、`FINANCE`（资金/额度）、`WARN`（风控告警）、
/// `ERROR`（异常错误）与 `INFO`（常规动态）；浏览器禁用音频上下文时静默忽略。
void playClassifiedAlertSound(String levelOrCategory) {
  if (!_soundEnabled.value) return;
  try {
    final ctx = _classifiedAudioCtx ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    final normalized = levelOrCategory.trim().toUpperCase();
    final List<double> freqs;
    final String waveType;
    final double stepSec;
    final double peakGain;

    switch (normalized) {
      case 'ORDER':
        freqs = const [880.0, 1174.66];
        waveType = 'triangle';
        stepSec = 0.14;
        peakGain = 0.16;
      case 'FINANCE':
        freqs = const [659.25, 987.77, 1318.51];
        waveType = 'sine';
        stepSec = 0.13;
        peakGain = 0.16;
      case 'WARN':
        freqs = const [523.25, 440.0];
        waveType = 'triangle';
        stepSec = 0.16;
        peakGain = 0.15;
      case 'ERROR':
        freqs = const [360.0, 300.0, 240.0];
        waveType = 'square';
        stepSec = 0.14;
        peakGain = 0.10;
      default:
        freqs = const [740.0, 932.33];
        waveType = 'sine';
        stepSec = 0.12;
        peakGain = 0.13;
    }

    final baseTime = ctx.currentTime;
    for (var i = 0; i < freqs.length; i++) {
      final start = baseTime + i * stepSec;
      final end = start + stepSec * 0.85;
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.type = waveType;
      osc.frequency.setValueAtTime(freqs[i], start);
      gain.gain.setValueAtTime(0.001, start);
      gain.gain.exponentialRampToValueAtTime(peakGain, start + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.001, end);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(start);
      osc.stop(end + 0.01);
    }
  } catch (_) {
    unawaited(_playTone());
  }
}

bool _deskGrantedNow() {
  if (!_supportsNotifications) return false;
  if (web.Notification.permission != 'granted') return false;
  // 坐席在工作台关掉桌面提醒时保留关闭；没记过则视为已经允许。
  return web.window.localStorage.getItem('tongyu.desktopAlerts') != 'off';
}

final _deskAlerts = ValueNotifier<bool>(_deskGrantedNow());
bool get deskAlertsGranted => _deskAlerts.value;
Listenable get deskAlertsListenable => _deskAlerts;

bool get notificationPermissionMissing {
  if (!_supportsNotifications) return false;
  return web.Notification.permission != 'granted';
}

/// 浏览器通知权限：granted / denied / default / unsupported。
/// denied 之后 JS 无法再弹授权框，只能引导用户去站点或系统设置里改。
String get notificationPermission {
  if (!_supportsNotifications) return 'unsupported';
  return web.Notification.permission;
}

/// 主动请求通知权限。必须由点击事件触发，否则 Safari 会丢弃手势授权。
Future<String> requestNotificationPermission() async {
  if (!_supportsNotifications) return 'unsupported';
  final current = web.Notification.permission;
  if (current != 'default') return current;
  try {
    return await web.Notification.requestPermission()
        .toDart
        .then((v) => v.toDart)
        .timeout(const Duration(seconds: 8),
            onTimeout: () => web.Notification.permission);
  } catch (_) {
    return web.Notification.permission;
  }
}

void _publishDeskAlerts() {
  final next = _deskGrantedNow();
  if (_deskAlerts.value != next) _deskAlerts.value = next;
}

/// 浏览器已经允许、工作台没有关掉时，把桌面提醒记上。
/// 只改本地开关，不覆盖坐席主动关闭。
void adoptGrantedDeskAlerts() {
  if (!_supportsNotifications) return;
  if (web.Notification.permission != 'granted') {
    _publishDeskAlerts();
    return;
  }
  if (web.window.localStorage.getItem('tongyu.desktopAlerts') != 'off') {
    web.window.localStorage.setItem('tongyu.desktopAlerts', 'on');
  }
  _publishDeskAlerts();
}

bool _deskWatching = false;
void watchDeskAlerts() {
  if (_deskWatching) return;
  _deskWatching = true;
  web.document.onVisibilityChange.listen((_) {
    if (web.document.visibilityState == 'visible') adoptGrantedDeskAlerts();
  });
}

void rememberDeskAlerts() {
  if (_supportsNotifications && web.Notification.permission == 'granted') {
    web.window.localStorage.setItem('tongyu.desktopAlerts', 'on');
  }
  _publishDeskAlerts();
}

/// 切换桌面系统通知本地开关状态并同步通知所有监听控件。
void setDeskAlertsEnabled(bool enabled) {
  web.window.localStorage
      .setItem('tongyu.desktopAlerts', enabled ? 'on' : 'off');
  _publishDeskAlerts();
}

void messageAlert(String name, String body,
    {String senderName = '',
    String conversationId = '',
    bool foregroundNotice = false,
    bool suppressSound = false,
    String spoken = ''}) {
  unawaited(_dispatchMessageAlert(name, body,
      conversationId: conversationId,
      senderName: senderName,
      foregroundNotice: foregroundNotice,
      suppressSound: suppressSound,
      spoken: spoken));
}

bool _desktopNoticeOn() =>
    _supportsNotifications &&
    web.Notification.permission == 'granted' &&
    web.window.localStorage.getItem('tongyu.desktopAlerts') != 'off';

Future<void> _dispatchMessageAlert(String name, String body,
    {String conversationId = '',
    String senderName = '',
    bool foregroundNotice = false,
    bool suppressSound = false,
    String spoken = ''}) async {
  if (_quietUntil?.isAfter(DateTime.now()) == true) return;
  initializeMessageAlerts();
  if (name.isNotEmpty) {
    try {
      final claimed = (await _claimMessageAlert(name.toJS).toDart).toDart;
      if (!claimed) return;
    } catch (_) {/* 老页面缺少桥接时沿用原去重。 */}
    if (web.window.localStorage.getItem('tongyu.lastMessageAlert') == name) {
      return;
    }
    web.window.localStorage.setItem('tongyu.lastMessageAlert', name);
  }
  // 消息突发合并提醒，试听不受消息节流影响。
  if (name.isNotEmpty &&
      DateTime.now().difference(_last).inMilliseconds < 1500) {
    return;
  }
  _last = DateTime.now();
  // 安卓前台由应用提示，后台交给通知频道，避免同一条消息响两次。
  final visible = pageVisible();
  if (_soundEnabled.value && !suppressSound &&
      (!_android || visible || !_desktopNoticeOn())) {
    if (_android && visible) {
      try {
        web.window.navigator.vibrate(160.toJS);
      } catch (_) {}
    }
    _pendingSender = senderName;
    _pendingSpoken = spoken;
    _pendingSound = true;
    if (!_priming) unawaited(_playSound());
  }
  if ((!visible || (foregroundNotice && !_android)) && _desktopNoticeOn()) {
    // 页面还在、只是切到后台时，系统通知和手机推送用同一套：谁发的、发了什么。
    final sender = senderName.trim().isEmpty ? '客户' : senderName.trim();
    final text = body.trim().isEmpty ? '发来一条消息' : body.trim();
    _showDesktopNotice(sender, text, 'tongyu-$name', target: conversationId);
  }
}

Widget messageSoundButton({
  TongYuApi? api,
  VoidCallback? onTestInAppPush,
  bool mobileToolbar = false,
}) =>
    ValueListenableBuilder<bool>(
      valueListenable: _soundEnabled,
      builder: (context, enabled, _) => MessageSoundPillButton(
        mobileToolbar: mobileToolbar,
        enabled: enabled,
        tooltip: enabled
            ? '声音提醒：${_soundChoices[_soundChoice]}（点击左侧快速静音，右侧调音色）'
            : '声音提醒已静音（点击左侧快速开启，右侧调音色）',
        onToggleEnabled: () => _setSoundEnabled(!enabled),
        onOpenSettings: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                  title: const Text('消息与声音提醒'),
                  content: SizedBox(
                      width: 430,
                      child: SingleChildScrollView(
                          child: messageAlertSettings(
                              api: api,
                              onTestInAppPush: onTestInAppPush == null
                                  ? null
                                  : () {
                                      // 浮层在工作台 body（对话框之下），先关弹窗再弹卡片。
                                      Navigator.pop(ctx);
                                      onTestInAppPush();
                                    }))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('完成'))
                  ],
                )),
      ),
    );

/// 构建网页端消息声音与桌面通知设置面板。
///
/// [frameless] 为 true 时隐藏外层白卡边框，供设置页直接内嵌在统一卡片中。
Widget messageAlertSettings({
  TongYuApi? api,
  VoidCallback? onTestInAppPush,
  bool frameless = false,
}) =>
    _AlertSettings(
      api: api,
      onTestInAppPush: onTestInAppPush,
      frameless: frameless,
    );

class _AlertSettings extends StatefulWidget {
  const _AlertSettings({
    this.api,
    this.onTestInAppPush,
    this.frameless = false,
  });
  final TongYuApi? api;
  final VoidCallback? onTestInAppPush;
  final bool frameless;
  @override
  State<_AlertSettings> createState() => _AlertSettingsState();
}

class _AlertSettingsState extends State<_AlertSettings> {
  String? _status;
  String? _soundStatus;
  bool _togglingDesktop = false;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
      valueListenable: _soundEnabled,
      builder: (context, enabled, _) => Column(children: [
            MessageSoundCard(
              enabled: enabled,
              choice: _soundChoice,
              onEnabled: _setSoundEnabled,
              onChoice: (value) {
                _speechGeneration++;
                _playRequested = false;
                _pendingSound = false;
                _speechSynthesis?.cancel();
                _audio.pause();
                setState(() {
                  _soundChoice = value;
                  _soundStatus = null;
                  web.window.localStorage
                      .setItem('tongyu.messageSoundStyle', value);
                });
              },
              onTest: () async {
                _pendingSender = '张先生';
                await _playSound();
                if (mounted) {
                  setState(() => _soundStatus =
                      _ready ? '试听已触发，请确认是否听到声音' : '浏览器暂未允许声音，请点击页面后重试');
                }
              },
              onTestInAppPush: widget.onTestInAppPush,
              status: _soundStatus,
              frameless: widget.frameless,
            ),
            const SizedBox(height: 12),
            Builder(builder: (context) {
              final theme = Theme.of(context);
              final scheme = theme.colorScheme;
              final desktopEnabled = _supportsNotifications &&
                  web.window.localStorage.getItem('tongyu.desktopAlerts') ==
                      'on' &&
                  web.Notification.permission == 'granted';
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: widget.frameless
                      ? scheme.surfaceContainerHighest.withAlpha(45)
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: scheme.outlineVariant
                          .withAlpha(widget.frameless ? 120 : 255)),
                ),
                child: Row(
                  children: [
                    const KeenChatColorBadge(
                      icon: Icons.desktop_windows_outlined,
                      glyph: KeenChatGlyph.bellInbox,
                      palette: KeenChatIconPalettes.overview,
                      size: 32,
                      iconSize: 16,
                      radius: 9,
                      elevated: false,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '桌面通知',
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _status ?? '离开当前页面时提醒。允许后会同时打开浏览器推送，关掉标签也能收到',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    LuminousLoadingSwitch(
                      value: desktopEnabled,
                      loading: _togglingDesktop,
                      onChanged: (v) async {
                        if (_togglingDesktop) return;
                        if (!v) {
                          setState(() {
                            _togglingDesktop = true;
                            web.window.localStorage
                                .setItem('tongyu.desktopAlerts', 'off');
                          });
                          _publishDeskAlerts();
                          final api = widget.api;
                          if (api == null) {
                            if (mounted) {
                              setState(() => _togglingDesktop = false);
                            }
                            return;
                          }
                          final message = await disableBackgroundPush(api);
                          if (!mounted) return;
                          if (message != '后台消息提醒已关闭') {
                            web.window.localStorage
                                .setItem('tongyu.desktopAlerts', 'on');
                            _publishDeskAlerts();
                          }
                          setState(() {
                            _status = message;
                            _togglingDesktop = false;
                          });
                          notifyPushStateChanged();
                          return;
                        }
                        if (!_supportsNotifications) {
                          setState(() => _status = '当前浏览器不支持桌面通知');
                          return;
                        }
                        final api = widget.api;
                        if (api == null) return;
                        setState(() {
                          _togglingDesktop = true;
                          _status = '请在浏览器弹窗中允许通知';
                        });
                        final message = await enableBackgroundPush(api);
                        if (!mounted) return;
                        rememberDeskAlerts();
                        if (!mounted) return;
                        setState(() {
                          _status = message;
                          _togglingDesktop = false;
                        });
                        notifyPushStateChanged();
                      },
                    ),
                  ],
                ),
              );
            }),
          ]));
}
