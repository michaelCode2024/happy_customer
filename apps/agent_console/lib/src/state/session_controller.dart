import 'dart:async';
import 'package:tongyu_agent_console/src/util/push_bridge_stub.dart'
    if (dart.library.html) '../util/push_bridge_web.dart';

import 'package:flutter/foundation.dart';

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/state/credential_store.dart';
import 'package:tongyu_agent_console/src/util/console_surface.dart';

/// How long a stored session is trusted locally before the console asks for a
/// password again.
///
/// This is only a courtesy bound: the server remains the authority, and
/// [SessionController.bootstrap] verifies the token on every launch, so a
/// revoked session is discovered immediately rather than after this window.
const int sessionWindowSeconds = 30 * 24 * 3600;

/// Where the console is in its start-up sequence.
enum SessionPhase {
  /// Reading the stored session; the UI shows a splash rather than the login
  /// form, so a signed-in agent never sees a flash of the password field.
  booting,
  loggedOut,
  authenticating,
  loggedIn,
}

/// Owns the session: who is signed in, where the server is, and the one
/// [TongYuApi] the rest of the app talks through.
///
/// The token is deliberately never exposed to widgets. Everything that needs the
/// server goes through [api], which already carries the bearer header, so there
/// is no path by which a screen accidentally forgets to authorize a request.
class SessionController extends ChangeNotifier {
  SessionController({
    CredentialStore? store,
    TongYuApi Function(String server)? apiFactory,
  })  : _store = store ?? const PreferencesCredentialStore(),
        _apiFactory = apiFactory ?? ((server) => TongYuApi(server: server));

  final CredentialStore _store;
  final TongYuApi Function(String server) _apiFactory;

  TongYuApi? _api;
  StoredSession? _session;
  SessionPhase _phase = SessionPhase.booting;
  String? _error;
  bool _busy = false;
  bool _disposed = false;

  SessionPhase get phase => _phase;

  StoredSession? get session => _session;

  AgentProfile? get agent => _session?.agent;

  TenantInfo? get tenant => _session?.tenant ?? _api?.currentTenant;

  /// 当前工作区订阅与配额摘要（来自 `/api/v1/console/me`）。
  Map<String, dynamic>? get subscription => _api?.currentSubscription;

  List<InboxInfo> get inboxes => _session?.inboxes ?? const <InboxInfo>[];

  /// The server address as last used, shown pre-filled on the login form even
  /// when no session could be restored.
  String get serverHint => _session?.server ?? _lastServer;

  String? get error => _error;

  bool get busy => _busy;

  TongYuApi get api {
    final instance = _api;
    if (instance == null) {
      throw StateError('尚未选择服务器');
    }
    return instance;
  }

  bool get isSignedIn => _phase == SessionPhase.loggedIn && _api != null;

  String _lastServer = '';
  Timer? _presenceRefresh;
  Timer? _activityRefresh;
  bool _viewing = true;

  /// Restores a stored session, then verifies it against the server.
  ///
  /// The verification matters: a token can be revoked server-side (an admin
  /// reset the password), and finding that out on the first message send is far
  /// worse than finding it out during start-up.
  Future<void> bootstrap() async {
    consumeSsoFlagsFromUrl();
    final ssoToken = consumeSsoTokenFromUrl('agent');
    if (ssoToken != null) {
      if (await _signInWithSsoToken(ssoToken)) {
        return;
      }
    }
    _lastServer = await _store.loadServer() ?? '';
    final stored = await _store.load();
    if (stored == null) {
      if (await _tryWebAutoSso()) {
        return;
      }
      _setPhase(SessionPhase.loggedOut);
      return;
    }
    final api = _apiFactory(stored.server)..token = stored.token;
    api.configureOffline(tenant: stored.tenant.id, agent: stored.agent.id);
    _api = api;
    _session = stored;
    try {
      final profile = await api.me();
      final inboxes = await api.inboxes();
      _session = stored.copyWith(
          agent: profile, inboxes: inboxes, tenant: api.currentTenant);
      // Re-stamped with the same window used at login. A literal 0 here would
      // mark the session as already expired and sign the agent out on the very
      // next launch.
      await _store.save(_session!, sessionWindowSeconds);
      _setPhase(SessionPhase.loggedIn);
    } on ApiException catch (failure) {
      if (failure.isUnauthorized) {
        // The stored session is no longer valid; start clean but keep the
        // server address so the form is only missing credentials.
        await api.clearOfflineData();
        await disableBackgroundAlerts();
        await _store.clear();
        _api?.close();
        _api = null;
        _session = null;
        _lastServer = stored.server;
        if (await _tryWebAutoSso()) {
          return;
        }
        _setPhase(SessionPhase.loggedOut);
        return;
      }
      // A network failure is not a reason to sign the agent out: the token is
      // probably still good and the server is simply unreachable right now.
      _error = failure.message;
      _setPhase(SessionPhase.loggedIn);
    }
  }

  /// 使用统一登录中心签发的短期 ssoToken 换取企业坐席会话并进入工作台。
  Future<bool> _signInWithSsoToken(String ssoToken) async {
    final origin = TongYuApi.normalizeServer(currentBrowserOrigin());
    if (origin.isEmpty) {
      return false;
    }
    final api = _apiFactory(origin);
    try {
      final signedIn = await api.ssoLogin(server: origin, ssoToken: ssoToken);
      api.configureOffline(tenant: signedIn.tenant.id, agent: signedIn.agent.id);
      await _store.save(signedIn, sessionWindowSeconds);
      await _store.saveServer(origin);
      clearSsoSessionFlags();
      _api = api;
      _lastServer = origin;
      _session = signedIn;
      _newlyProvisioned = api.lastLoginNewlyProvisioned;
      _error = null;
      _setPhase(SessionPhase.loggedIn);
      return true;
    } on ApiException catch (failure) {
      api.close();
      _error = failure.message;
      return false;
    }
  }

  /// 在 Web 客服门面未登录时探测共享根域 SSO 会话，命中则免跳转直进内页，否则发起单次静默探测。
  Future<bool> _tryWebAutoSso() async {
    if (!kIsWeb) return false;
    final activeSurface = loadTabConsoleSurface() ?? 'agent';
    if (activeSurface != 'agent' || !shouldAttemptAutoSso()) {
      return false;
    }
    final origin = TongYuApi.normalizeServer(currentBrowserOrigin());
    if (origin.isEmpty) return false;
    final probeApi = _apiFactory(origin);
    try {
      final probedToken = await probeApi.probeSsoSession();
      if (probedToken != null && await _signInWithSsoToken(probedToken)) {
        return true;
      }
    } finally {
      probeApi.close();
    }
    if (_error == null && shouldAttemptSilentRedirect()) {
      startSilentSsoRedirect('agent');
      return true;
    }
    return false;
  }

  Future<bool> login({
    required String server,
    required String email,
    required String password,
    required String tenantSlug,
  }) async {
    final origin = TongYuApi.normalizeServer(server);
    if (origin.isEmpty) {
      _error = '请填写服务器地址';
      _notify();
      return false;
    }
    _busy = true;
    _error = null;
    _setPhase(SessionPhase.authenticating);
    _api?.close();
    final api = _apiFactory(origin);
    _api = api;
    try {
      final signedIn = await api.login(
        server: origin,
        email: email,
        password: password,
        tenantSlug: tenantSlug,
      );
      // The stored expiry is deliberately generous: the server is the authority
      // on whether the token is still valid, and re-checking on every launch
      // (in bootstrap) is cheaper than forcing a re-login mid-shift.
      api.configureOffline(
          tenant: signedIn.tenant.id, agent: signedIn.agent.id);
      await _store.save(signedIn, sessionWindowSeconds);
      await _store.saveServer(origin);
      _lastServer = origin;
      _session = signedIn;
      _newlyProvisioned = api.lastLoginNewlyProvisioned;
      _busy = false;
      _setPhase(SessionPhase.loggedIn);
      return true;
    } on ApiException catch (failure) {
      _error = failure.isNetworkFailure
          ? '${failure.message}\n请确认服务器地址与网络连通性。'
          : failure.message;
      _busy = false;
      _setPhase(SessionPhase.loggedOut);
      return false;
    }
  }

  /// 是否刚通过自助注册或 Google 首次登录开通免费体验空间（用于展示首次嵌入代码引导）。
  bool _newlyProvisioned = false;
  bool get newlyProvisioned => _newlyProvisioned;

  /// 消费首次开户引导标记，避免刷新或切页重复弹出。
  void consumeNewlyProvisioned() {
    if (!_newlyProvisioned) return;
    _newlyProvisioned = false;
    _notify();
  }

  /// 提交公开邮箱自助注册并直接进入新建的 7 天免费体验工作台。
  Future<bool> signup({
    required String server,
    required String companyName,
    required String email,
    required String password,
  }) async {
    final origin = TongYuApi.normalizeServer(server);
    if (origin.isEmpty) {
      _error = '请填写服务器地址';
      _notify();
      return false;
    }
    _busy = true;
    _error = null;
    _setPhase(SessionPhase.authenticating);
    _api?.close();
    final api = _apiFactory(origin);
    _api = api;
    try {
      final signedIn = await api.signup(
        server: origin,
        companyName: companyName,
        email: email,
        password: password,
      );
      api.configureOffline(
          tenant: signedIn.tenant.id, agent: signedIn.agent.id);
      await _store.save(signedIn, sessionWindowSeconds);
      await _store.saveServer(origin);
      _lastServer = origin;
      _session = signedIn;
      _newlyProvisioned = true;
      _busy = false;
      _setPhase(SessionPhase.loggedIn);
      return true;
    } on ApiException catch (failure) {
      _error = failure.isNetworkFailure
          ? '${failure.message}\n请确认服务器地址与网络连通性。'
          : failure.message;
      _busy = false;
      _setPhase(SessionPhase.loggedOut);
      return false;
    }
  }

  /// 宿主后端签发的店员会话仍须向 SaaS 验证，不信任前端传来的角色。
  Future<void> adoptHostSession(String server, String token) async {
    if (_busy) return;
    _busy = true;
    _api?.close();
    _api = null;
    _session = null;
    _setPhase(SessionPhase.authenticating);
    final api = _apiFactory(server)..token = token;
    try {
      final agent = await api.me();
      final inboxes = await api.inboxes();
      final tenant = api.currentTenant;
      if (tenant == null) throw StateError('店铺身份无效');
      _api?.close();
      _api = api;
      _session = StoredSession(
          server: server,
          token: token,
          agent: agent,
          tenant: tenant,
          inboxes: inboxes);
      // 宿主会话仅在内存中使用，避免切换商城账号后复用旧店员身份。
      _error = null;
      _setPhase(SessionPhase.loggedIn);
    } catch (_) {
      api.close();
      _error = '店铺接待身份验证失败，请返回后重新进入';
      _setPhase(SessionPhase.loggedOut);
    } finally {
      _busy = false;
    }
  }

  /// Signs out. The socket is closed by [WorkbenchController] before this runs,
  /// so a presence event does not race the revocation.
  Future<void> logout() async {
    await disableBackgroundAlerts();
    _presenceRefresh?.cancel();
    _activityRefresh?.cancel();
    final api = _api;
    if (api != null) {
      try {
        await api.logout();
      } on ApiException {
        // Signing out locally must succeed even if the server is unreachable.
      }
      api.close();
    }
    await api?.clearOfflineData();
    await _store.clear();
    _api = null;
    _session = null;
    _error = null;
    _setPhase(SessionPhase.loggedOut);
    if (kIsWeb) {
      redirectSsoLogout('agent');
    }
  }

  /// Re-reads the profile, used after changing a display name.
  Future<void> refreshProfile() async {
    final api = _api;
    if (api == null) {
      return;
    }
    try {
      final profile = await api.me();
      final current = _session;
      if (current != null) {
        _session = current.copyWith(agent: profile);
        _notify();
      }
    } on ApiException {
      // Ignored: a failed refresh leaves the previous profile on screen.
    }
  }

  /// Publishes the agent's status. Failures are swallowed on purpose — an agent
  /// should never see an error because their "away" flag did not stick.
  Future<void> setPresence(String status) async {
    final api = _api;
    final current = _session;
    if (api == null || current == null) {
      return;
    }
    _session = current.copyWith(
      agent: AgentProfile(
        id: current.agent.id,
        email: current.agent.email,
        displayName: current.agent.displayName,
        avatarUrl: current.agent.avatarUrl,
        role: current.agent.role,
        presence: status,
        mustChangePassword: current.agent.mustChangePassword,
        authMethod: current.agent.authMethod,
        hasCustomPassword: current.agent.hasCustomPassword,
        createdAt: current.agent.createdAt,
      ),
    );
    _notify();
    try {
      await api.setPresence(status);
    } on ApiException {
      // Ignored by design.
    }
  }

  /// Keeps the presence row fresh while the app is in the foreground, so a
  /// supervisor's view of "online" does not go stale on a long shift.
  void startPresenceHeartbeat() {
    _presenceRefresh?.cancel();
    _presenceRefresh = Timer.periodic(
      const Duration(minutes: 4),
      (_) => setPresence(_session?.agent.presence ?? 'ONLINE'),
    );
    // 可见状态单独上报，不改坐席自己选的在线或离开。推送不因人在看工作台而延后。
    _activityRefresh?.cancel();
    _activityRefresh = Timer.periodic(
      const Duration(seconds: 45),
      (_) => reportActivity(_viewing),
    );
    reportActivity(_viewing);
  }

  void stopPresenceHeartbeat() {
    _presenceRefresh?.cancel();
    _presenceRefresh = null;
    _activityRefresh?.cancel();
    _activityRefresh = null;
  }

  /// 工作台可见性变化时立即上报，不等下一个心跳。
  void setViewing(bool viewing) {
    if (_viewing == viewing) return;
    _viewing = viewing;
    if (_phase == SessionPhase.loggedIn) unawaited(reportActivity(viewing));
  }

  /// 上报失败按设计吞掉：活跃状态只是省一次重复提醒，不能影响接待。
  Future<void> reportActivity(bool visible) async {
    final api = _api;
    if (api == null || _session == null) return;
    try {
      await api.reportActivity(visible);
    } on ApiException {
      // Ignored by design.
    }
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      _notify();
    }
  }

  void _setPhase(SessionPhase phase) {
    _phase = phase;
    if (phase == SessionPhase.loggedIn) {
      final current = _api;
      current?.onSessionRejected = () {
        if (_api == current && !_disposed) {
          unawaited(_clearRejectedSession(current));
        }
      };
    }
    _notify();
  }

  Future<void> _clearRejectedSession(TongYuApi api) async {
    api.onSessionRejected = null;
    await disableBackgroundAlerts();
    await api.clearOfflineData();
    await _store.clear();
    if (_api != api || _disposed) return;
    _presenceRefresh?.cancel();
    _activityRefresh?.cancel();
    _api = null;
    _session = null;
    api.close();
    _error = '登录已失效，请重新登录';
    _setPhase(SessionPhase.loggedOut);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _presenceRefresh?.cancel();
    _activityRefresh?.cancel();
    _api?.close();
    super.dispose();
  }
}
