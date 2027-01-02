import 'package:tongyu_agent_console/src/ui/app_safe_area.dart';
import 'package:tongyu_agent_console/src/ui/browser_back_page_route.dart';
import 'package:tongyu_agent_console/src/util/activity_monitor.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/browser_history.dart';
import 'package:tongyu_agent_console/src/util/browser_theme.dart';
import 'dart:async';
import 'package:tongyu_agent_console/src/util/host_session.dart';
import 'package:tongyu_agent_console/src/util/console_surface.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/platform/platform_api.dart';
import 'package:tongyu_agent_console/src/util/app_platform.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:tongyu_agent_console/src/platform/platform_controller.dart';
import 'package:tongyu_agent_console/src/state/credential_store.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/login_page.dart';
import 'package:tongyu_agent_console/src/ui/must_change_password_page.dart';
import 'package:tongyu_agent_console/src/ui/pwa_panel.dart';
import 'package:tongyu_agent_console/src/ui/platform_login_page.dart';
import 'package:tongyu_agent_console/src/ui/platform_page.dart';
import 'package:tongyu_agent_console/src/ui/product_brand.dart';
import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/notice_hub.dart';
import 'package:tongyu_agent_console/src/ui/workbench_page.dart';
import 'package:tongyu_agent_console/src/util/notice.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/web_emoji_font.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (runningOnAndroid) {
    // 手势条/导航键区域与白色底部导航栏一体：旧系统给实色白；
    // Android 15+ 强制全面屏会忽略实色并自动加半透明对比遮罩，这里关掉遮罩露出应用白底。
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarDividerColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ));
  }
  runApp(const TongYuConsoleApp());
}

/// 同一安装包里的两套门面：客服工作台与平台运营后台。
enum ConsoleSurface { agent, platform }

/// 应用根：按「已登录 → 主页 / 未登录 → 登录页」路由，并记住上次门面。
class TongYuConsoleApp extends StatefulWidget {
  const TongYuConsoleApp(
      {super.key, this.credentials, this.platformApiFactory});

  final CredentialStore? credentials;
  final PlatformApi Function(String server)? platformApiFactory;

  @override
  State<TongYuConsoleApp> createState() => _TongYuConsoleAppState();
}

class _TongYuConsoleAppState extends State<TongYuConsoleApp>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _hostSession;
  late final CredentialStore _store;
  late final SessionController _session;
  late final PlatformController _platform;

  bool _startupComplete = false;
  ThemeMode _themeMode = ThemeMode.light;
  ConsoleSurface _surface = ConsoleSurface.agent;

  /// 平台 bootstrap 完成前不暴露「平台管理员登录」，避免点进去还在闪 splash。
  bool _platformResolved = false;

  /// 门面偏好读完前先挡一层，避免先闪客服登录再跳运营台。
  bool _surfaceRestored = false;
  bool _manualSurface = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  final NoticeHubController _noticeHub = NoticeHubController();
  late final ThemeData _theme = _buildTheme();
  String? _lastBrowserThemeKey;

  /// 构建并缓存全局浅色主题，避免语言或状态重建时重复生成新 [ThemeData] 实例。
  ///
  /// 网页上 iOS 转场不再叠加边缘手势，由浏览器历史直接接管。
  ThemeData _buildTheme() {
    final theme = RelayTheme.light();
    if (!kIsWeb) return theme;
    return theme.copyWith(
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.iOS: WebSlideTransitionsBuilder(),
          TargetPlatform.macOS: WebSlideTransitionsBuilder(),
        },
      ),
    );
  }

  /// 仅在配色实际变化时同步浏览器顶栏/底栏主题色，避免每次重建重复写入 DOM。
  void _syncBrowserThemeIfChanged(
    int rgb,
    bool dark, {
    int? topRgb,
    int? bottomRgb,
  }) {
    final key = '$rgb|$dark|$topRgb|$bottomRgb';
    if (_lastBrowserThemeKey == key) return;
    _lastBrowserThemeKey = key;
    syncBrowserTheme(rgb, dark, topRgb: topRgb, bottomRgb: bottomRgb);
  }

  @override
  void initState() {
    super.initState();
    _store = widget.credentials ??
        (isHostedConsole
            ? MemoryCredentialStore()
            : const PreferencesCredentialStore());
    _manualSurface = isHostedConsole || loadTabConsoleSurface() != null;
    _session = SessionController(store: _store)..addListener(_onSessionChanged);
    _platform =
        PlatformController(store: _store, apiFactory: widget.platformApiFactory)
          ..addListener(_onPlatformChanged);
    unawaited(_restorePrefs());
    if (isHostedConsole) {
      _hostSession = hostSessions().listen((token) =>
          unawaited(_session.adoptHostSession(Uri.base.origin, token)));
    } else {
      unawaited(_session.bootstrap());
    }
    if (!isHostedConsole) unawaited(_platform.bootstrap());
    if (isHostedConsole) _platformResolved = true;
    WidgetsBinding.instance.addObserver(this);
    startActivityMonitor(_session.setViewing);
  }

  @override
  Future<bool> didPushRouteInformation(
      RouteInformation routeInformation) async {
    // 网页引擎把后退到 flutter 历史当成「再推一个命名路由」。工作台不用地址路由，
    // 吃掉它，否则同一次手势会先退一层再推进来一页。
    if (!kIsWeb) return false;
    consumeBrowserEnginePopSuppression();
    return true;
  }

  @override
  Future<bool> didPopRoute() async {
    if (!kIsWeb) return false;
    // 这一层已经卸过（页内按钮的 history.back，或手势监听先到）。引擎再要一次 pop 时直接吃掉。
    if (consumeBrowserEnginePopSuppression()) return true;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return false;
    // 页面自己的 popstate 监听若已经卸过这一下，不要再卸一层。
    if (!claimSingleBrowserPop()) return true;
    // 浏览器滑动已经播过，这里瞬时卸页，避免再播一段 Flutter 转场。
    return popNavigatorWithoutTransition(navigator);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 原生端没有网页可见性事件，用前台/后台生命周期上报同一件事。
    _session.setViewing(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    stopActivityMonitor();
    WidgetsBinding.instance.removeObserver(this);
    _hostSession?.cancel();
    _session.removeListener(_onSessionChanged);
    _platform.removeListener(_onPlatformChanged);
    _session.dispose();
    _platform.dispose();
    _noticeHub.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    final pendingPassword = _session.agent?.mustChangePassword == true;
    if (_session.phase == SessionPhase.loggedIn && !pendingPassword) {
      _session.startPresenceHeartbeat();
    } else {
      _session.stopPresenceHeartbeat();
    }
    // 客服会话变化时也要刷新根路由（例如退出后回登录页）。
    setState(() {});
  }

  void _onPlatformChanged() {
    if (!_platformResolved && _platform.phase != PlatformPhase.booting) {
      _platformResolved = true;
    }
    setState(() {});
  }

  Future<void> _restorePrefs() async {
    await AppLocale.restore();
    // Light theme only — clear any legacy dark/system preference.
    unawaited(_store.saveThemeMode('light'));
    final storedSurface =
        loadTabConsoleSurface() ?? await _store.loadConsoleSurface();
    final surface = switch (storedSurface) {
      'platform' => ConsoleSurface.platform,
      'agent' => ConsoleSurface.agent,
      _ => ConsoleSurface.agent,
    };
    if (!mounted) return;
    setState(() {
      _themeMode = ThemeMode.light;
      _surface = isHostedConsole ? ConsoleSurface.agent : surface;
      _surfaceRestored = true;
    });
  }

  void _setThemeMode(ThemeMode mode) {
    // Ignore dark/system from older builds; product is light-only.
    setState(() => _themeMode = ThemeMode.light);
    unawaited(_store.saveThemeMode('light'));
  }

  void _openPlatformConsole() {
    _manualSurface = true;
    saveTabConsoleSurface('platform');
    setState(() => _surface = ConsoleSurface.platform);
    unawaited(_store.saveConsoleSurface('platform'));
  }

  void _openAgentConsole() {
    _manualSurface = true;
    saveTabConsoleSurface('agent');
    setState(() => _surface = ConsoleSurface.agent);
    unawaited(_store.saveConsoleSurface('agent'));
  }

  @override
  Widget build(BuildContext context) {
    // 表情字体就绪后重建，避免会话气泡里已画成的方框一直留着。
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, _, __) => ValueListenableBuilder<bool>(
        valueListenable: webEmojiFontReady,
        builder: (context, _, __) => MaterialApp(
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,
          title: ProductBrand.displayConsoleTitle,
          locale: AppLocale.flutterLocale,
          supportedLocales: const <Locale>[
            Locale('zh', 'CN'),
            Locale('en', 'US'),
          ],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: _theme,
        darkTheme: _theme,
        themeMode: ThemeMode.light,
        // 关闭主题插值动画，避免中英文切换时整页文字与卡片经历 200ms 逐帧闪烁。
        themeAnimationDuration: Duration.zero,
        builder: (context, child) {
          final theme = Theme.of(context);
          final activeReady = _surfaceRestored &&
              (_surface == ConsoleSurface.platform
                  ? _platform.phase != PlatformPhase.booting
                  : _session.phase != SessionPhase.booting);
          if (!_startupComplete && activeReady) {
            _startupComplete = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => markAppReady());
          }
          return ValueListenableBuilder<Color?>(
            valueListenable: BrowserChrome.top,
            builder: (context, top, _) {
              return ValueListenableBuilder<Color?>(
                valueListenable: BrowserChrome.bottom,
                builder: (context, bottomBar, _) {
                  // 顶栏跟着登录头部/滚上来的卡片变。底部不整页留白，
                  // Home 条颜色只同步给真正贴底的那条栏。
                  _syncBrowserThemeIfChanged(
                    theme.colorScheme.surface.toARGB32(),
                    theme.brightness == Brightness.dark,
                    topRgb: top?.toARGB32(),
                    bottomRgb: bottomBar?.toARGB32(),
                  );
                  final topColor = top ?? theme.colorScheme.surface;
                  return DeskNoticeScope(
                    hub: _noticeHub,
                    child: AnnotatedRegion<SystemUiOverlayStyle>(
                      value: BrowserChrome.overlayFor(topColor),
                      child: ColoredBox(
                        color: topColor,
                        child: ValueListenableBuilder<EdgeInsets>(
                          valueListenable: browserSafeInsets,
                          builder: (context, insets, content) => AppSafeArea(
                            browserInsets: isHostedConsole ? EdgeInsets.zero : insets,
                            child: content!,
                          ),
                          child: ColoredBox(
                            color: bottomBar ?? theme.colorScheme.surface,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                wrapWithWebEmojiFallback(
                                    child ?? const SizedBox.shrink()),
                                Positioned.fill(
                                  child: NoticeHub(controller: _noticeHub),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
        home: _withUpdatePrompt(isHostedConsole
            ? Scaffold(
                appBar: AppBar(
                    leading: const IconButton(
                        icon: Icon(Icons.arrow_back),
                        tooltip: '返回商城',
                        onPressed: closeHostedConsole),
                    title: const Text('店铺消息与群聊')),
                body: _home(),
              )
            : _home()),
        ),
      ),
    );
  }

  /// 登录页没有工作台那条更新条。提示挂在根上，未进入工作台也能看到新版本。
  Widget _withUpdatePrompt(Widget page) {
    if (!kIsWeb) return page;
    return Stack(
      fit: StackFit.expand,
      children: [
        page,
        PwaPanel(
          api: _session.isSignedIn ? _session.api : null,
          hideUpdateBanner: true,
        ),
      ],
    );
  }

  Widget _home() {
    // 仅等待当前目标门面完成鉴权恢复，避免打开坐席台时被超管接口拖慢首屏。
    final activeBooting = !_surfaceRestored ||
        (_surface == ConsoleSurface.platform
            ? _platform.phase == PlatformPhase.booting
            : _session.phase == SessionPhase.booting);
    if (activeBooting) {
      return const _Splash();
    }

    if (!_manualSurface) {
      if (_surface == ConsoleSurface.agent &&
          _session.phase == SessionPhase.loggedOut &&
          _platform.phase == PlatformPhase.ready) {
        _surface = ConsoleSurface.platform;
        saveTabConsoleSurface('platform');
      } else if (_surface == ConsoleSurface.platform &&
          _platform.phase == PlatformPhase.locked &&
          _session.phase == SessionPhase.loggedIn) {
        _surface = ConsoleSurface.agent;
        saveTabConsoleSurface('agent');
      }
    }
    if (_surface == ConsoleSurface.platform) {
      return ListenableBuilder(
        listenable: _platform,
        builder: (context, _) {
          // 已登录 → 运营主页；未登录 / 登录中 → 登录页；启动校验中 → splash。
          switch (_platform.phase) {
            case PlatformPhase.booting:
              return const _Splash();
            case PlatformPhase.ready:
              return PlatformPage(
                controller: _platform,
                onAgentLogin: _openAgentConsole,
              );
            case PlatformPhase.locked:
            case PlatformPhase.signingIn:
              return PlatformLoginPage(
                controller: _platform,
                onAgentLogin: _openAgentConsole,
              );
          }
        },
      );
    }

    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        switch (_session.phase) {
          case SessionPhase.booting:
            return const _Splash();
          case SessionPhase.loggedOut:
          case SessionPhase.authenticating:
            return LoginPage(
              session: _session,
              onPlatformLogin: _platformResolved ? _openPlatformConsole : null,
            );
          case SessionPhase.loggedIn:
            if (_session.agent?.mustChangePassword == true) {
              return MustChangePasswordPage(session: _session);
            }
            final agentId = _session.agent?.id ?? '';
            return WorkbenchPage(
              key: ValueKey<String>('workbench-$agentId'),
              session: _session,
              noticeHub: _noticeHub,
              themeMode: _themeMode,
              onThemeModeChanged: _setThemeMode,
            );
        }
      },
    );
  }
}

/// 启动鉴权阶段的无缝品牌加载页，复用与首屏 HTML 相同的正圆 3D 品牌图标与浅紫画布，
/// 避免首屏与 Flutter 挂载之间出现双加载页或方底图标闪烁。
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF141824) : const Color(0xFFFAF8FF),
      body: Center(
        child: Transform.translate(
          offset: const Offset(0, -20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: Center(
                  child: ClipOval(
                    child: Image.asset(
                      'assets/brand/keenchat_logo_v2.png',
                      width: 82,
                      height: 82,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'KeenChat',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  height: 1.4,
                  color: dark ? Colors.white : const Color(0xFF131B2E),
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                'KITSPRY CLOUD',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3.0,
                  color: Color(0xFF5347EE),
                ),
              ),
              const SizedBox(height: 29),
              Text(
                '让每一次咨询，都有回应。',
                style: TextStyle(
                  fontSize: 13,
                  letterSpacing: 0.5,
                  color: dark
                      ? Colors.white.withAlpha(180)
                      : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 34),
              SizedBox(
                width: 70,
                height: 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: const LinearProgressIndicator(
                    backgroundColor: Color(0xFFE2E7FF),
                    color: Color(0xFF635BFF),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
