import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/platform/platform_models.dart';

/// The HTTP client for the TongYu operations API.
///
/// This is a second client rather than more methods on [TongYuApi] because
/// the two speak as different principals against disjoint route trees: the agent
/// client is always tenant-scoped and the operator client is never. Keeping them
/// apart means neither can accidentally call the other's endpoints, which is the
/// failure that matters here — an operations screen posting to a tenant route
/// would be a cross-tenant bug, not a typo.
class PlatformApi {
  PlatformApi({required String server, http.Client? client})
      : _server = TongYuApi.normalizeServer(server),
        _client = client ?? http.Client();

  final String _server;
  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 20);

  String get server => _server;

  String token = '';

  bool get hasToken => token.isNotEmpty;

  void close() => _client.close();

  /// ------------------------------------------------------------------ session

  Future<void> login(String email, String password) async {
    final body = await _send('POST', '/api/v1/platform/login',
        body: <String, dynamic>{'email': email.trim(), 'password': password},
        authorized: false);
    token = asString(body['token']);
    if (token.isEmpty) {
      throw const ApiException(
          statusCode: 500, code: 'TOKEN_MISSING', message: '服务器未返回登录凭证');
    }
  }

  /// 探测当前浏览器是否已持有统一认证中心共享会话，命中时返回短期 ssoToken。
  Future<String?> probeSsoSession() async {
    try {
      final body = await _send('GET', '/api/v1/auth/sso-session', authorized: false);
      if (asBool(body['authenticated'])) {
        final ssoToken = asString(body['ssoToken']).trim();
        return ssoToken.isEmpty ? null : ssoToken;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String> ssoLogin(String ssoToken) async {
    final body = await _send('POST', '/api/v1/platform/sso-login',
        body: <String, dynamic>{'ssoToken': ssoToken}, authorized: false);
    token = asString(body['token']);
    if (token.isEmpty) {
      throw const ApiException(
          statusCode: 500, code: 'TOKEN_MISSING', message: '服务器未返回登录凭证');
    }
    final admin = asMap(body['admin']);
    return asString(admin['email']);
  }

  /// 分页查询平台企业服务额度列表并返回全库真实总数。
  Future<Map<String, dynamic>> quotas({
    String query = '',
    int limit = 10,
    int offset = 0,
  }) =>
      _send('GET', '/api/v1/platform/quotas',
          query: {'q': query, 'offset': '$offset', 'limit': '$limit'});
  Future<Map<String, dynamic>> quota(String id) =>
      _send('GET', '/api/v1/platform/tenants/$id/quota');
  Future<Map<String, dynamic>> allocateQuota(
          String id, Map<String, dynamic> body) =>
      _send('POST', '/api/v1/platform/tenants/$id/quota', body: body);

  /// 分页查询平台额度调整记录并返回全库真实总数。
  Future<Map<String, dynamic>> quotaHistory({int limit = 10, int offset = 0}) =>
      _send('GET', '/api/v1/platform/quota-adjustments',
          query: {'offset': '$offset', 'limit': '$limit'});

  /// 获取全平台营收汇总、按日/按月实收趋势、套餐占比、注册渠道分布及跨租户分页订单表。
  Future<Map<String, dynamic>> revenue({
    int days = 30,
    String status = 'ALL',
    String plan = 'ALL',
    String query = '',
    int limit = 10,
    int offset = 0,
    bool ordersOnly = false,
  }) =>
      _send(
        'GET',
        '/api/v1/platform/revenue',
        query: <String, String>{
          'days': '$days',
          'status': status,
          'plan': plan,
          if (query.trim().isNotEmpty) 'q': query.trim(),
          'limit': '$limit',
          'offset': '$offset',
          if (ordersOnly) 'orders_only': '1',
        },
      );

  /// 获取平台安全与运营日志分析聚合数据（含 KPI、高频来源 IP、分类统计及明细）。
  ///
  /// [days] 为统计时间窗天数（1、7 或 30），[category] 为可选分类筛选，
  /// [query] 为关键词过滤条件。
  Future<Map<String, dynamic>> auditAnalytics({
    int days = 7,
    String category = '',
    String query = '',
  }) =>
      _send(
        'GET',
        '/api/v1/platform/audit-analytics',
        query: <String, String>{
          'days': '$days',
          if (category.trim().isNotEmpty) 'category': category.trim(),
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
      );

  /// 读取平台超管后台全部系统公告列表。
  Future<List<Map<String, dynamic>>> listAnnouncements() async {
    final body = await _send('GET', '/api/v1/platform/announcements');
    final raw = body['items'];
    if (raw is List) {
      return raw.map((e) => asMap(e)).toList();
    }
    return const [];
  }

  /// 发布或更新 KeenChat 平台系统公告。
  Future<void> saveAnnouncement(Map<String, dynamic> payload) async {
    await _send('POST', '/api/v1/platform/announcements', body: payload);
  }

  /// 切换指定系统公告的启用或停用状态。
  Future<void> toggleAnnouncement(String id, bool enabled) async {
    await _send('PUT', '/api/v1/platform/announcements/$id', body: {'enabled': enabled});
  }

  /// 删除指定系统公告。
  Future<void> deleteAnnouncement(String id) async {
    await _send('DELETE', '/api/v1/platform/announcements/$id');
  }

  Future<void> logout() async {
    await _send('POST', '/api/v1/platform/logout');
  }

  Future<Map<String, dynamic>> profile() => _send('GET', '/api/v1/platform/me');

  /// 提交公开的平台管理员注册申请，写入待审批状态。
  Future<Map<String, dynamic>> registerApply({
    required String email,
    required String displayName,
    required String password,
    String applyNote = '',
  }) =>
      _send(
        'POST',
        '/api/v1/platform/register-apply',
        body: <String, dynamic>{
          'email': email.trim(),
          'displayName': displayName.trim(),
          'password': password,
          'applyNote': applyNote.trim(),
        },
        authorized: false,
      );

  /// 读取当前平台管理员完整个人中心档案。
  Future<Map<String, dynamic>> accountProfile() =>
      _send('GET', '/api/v1/platform/account/profile');

  /// 读取当前平台管理员最近 10 条中文操作日志。
  Future<List<Map<String, dynamic>>> accountMyLogs() async {
    final body = await _send('GET', '/api/v1/platform/account/my-logs');
    final raw = body['items'];
    if (raw is List) {
      return raw.map((e) => asMap(e)).toList();
    }
    return const [];
  }

  /// 设置或修改当前平台管理员独立登录密码。
  Future<void> changePassword(String current, String next) async {
    await _send('POST', '/api/v1/platform/account/password',
        body: {'currentPassword': current, 'newPassword': next});
  }

  /// 查询全量平台管理员账号与待审批数量（仅超级管理员可用）。
  Future<Map<String, dynamic>> listPlatformAdmins() =>
      _send('GET', '/api/v1/platform/admins');

  /// 由超级管理员直接创建已激活的平台管理员账号。
  Future<Map<String, dynamic>> createPlatformAdmin({
    required String email,
    required String displayName,
    required String password,
    String role = 'ADMIN',
  }) =>
      _send('POST', '/api/v1/platform/admins/create', body: {
        'email': email.trim(),
        'displayName': displayName.trim(),
        'password': password,
        'role': role,
      });

  /// 审批待审核的平台管理员注册申请（approve 或 reject）。
  Future<void> reviewPlatformAdmin({
    required String id,
    required String decision,
    String role = 'ADMIN',
  }) async {
    await _send('POST', '/api/v1/platform/admins/review', body: {
      'id': id,
      'decision': decision,
      'role': role,
    });
  }

  /// 启用或停用指定平台管理员账号。
  Future<void> updatePlatformAdminStatus({
    required String id,
    required String status,
  }) async {
    await _send('POST', '/api/v1/platform/admins/status', body: {
      'id': id,
      'status': status,
    });
  }

  /// 由超级管理员重置指定平台管理员的登录密码。
  Future<void> resetPlatformAdminPassword({
    required String id,
    required String newPassword,
  }) async {
    await _send('POST', '/api/v1/platform/admins/reset-password', body: {
      'id': id,
      'newPassword': newPassword,
    });
  }

  /// Verifies a stored token by making the cheapest authenticated call.
  ///
  /// overview proves the token is accepted and unexpired, which is all the
  /// console needs before it shows anything.
  Future<PlatformOverview> restore(String storedToken) async {
    token = storedToken;
    return overview();
  }

  /// ------------------------------------------------------------------ reading

  Future<PlatformOverview> overview() async {
    final body = await _send('GET', '/api/v1/platform/overview');
    return PlatformOverview.fromJson(body);
  }

  /// 分页查询平台企业租户列表并返回真实全库总数。
  Future<TenantPageResult> tenantsPage({
    String query = '',
    String status = '',
    int limit = 10,
    int offset = 0,
  }) async {
    final body = await _send(
      'GET',
      '/api/v1/platform/tenants',
      query: <String, String>{
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (status.trim().isNotEmpty && status.trim().toUpperCase() != 'ALL')
          'status': status.trim().toUpperCase(),
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    final items = asMapList(body['items']).map(TenantSummary.fromJson).toList();
    final total = body.containsKey('total') ? asInt(body['total']) : items.length;
    return TenantPageResult(
      items: items,
      total: total,
      limit: limit,
      offset: offset,
    );
  }

  Future<List<TenantSummary>> tenants(
      {String query = '', int limit = 100, int offset = 0}) async {
    final res = await tenantsPage(query: query, limit: limit, offset: offset);
    return res.items;
  }

  Future<TenantDetail> tenant(String id) async {
    final body = await _send('GET', '/api/v1/platform/tenants/$id');
    return TenantDetail.fromJson(body);
  }

  Future<PlatformAiUsage> aiUsage({int days = 14}) async {
    final body = await _send(
      'GET',
      '/api/v1/platform/ai-usage',
      query: <String, String>{'days': '$days'},
    );
    return PlatformAiUsage.fromJson(body);
  }

  Future<PlatformMeta> meta() async {
    final body = await _send('GET', '/api/v1/platform/release-notes');
    return PlatformMeta.fromJson(body);
  }

  Future<Map<String, dynamic>> createAgent(
          String tenantId, Map<String, dynamic> data) =>
      _send('POST', '/api/v1/platform/tenants/$tenantId/agents', body: data);

  /// ------------------------------------------------------------------ writing

  Future<CreatedTenant> createTenant({
    required String name,
    String slug = '',
    required String ownerEmail,
    String ownerName = '',
    String ownerPassword = '',
    String inboxName = '',
    String publicKey = '',
    String plan = 'TRIAL',
    int trialDays = 0,
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/platform/tenants',
      body: <String, dynamic>{
        'name': name,
        if (slug.isNotEmpty) 'slug': slug,
        'ownerEmail': ownerEmail,
        if (ownerName.isNotEmpty) 'ownerName': ownerName,
        if (ownerPassword.isNotEmpty) 'ownerPassword': ownerPassword,
        if (inboxName.isNotEmpty) 'inboxName': inboxName,
        if (publicKey.isNotEmpty) 'publicKey': publicKey,
        'plan': plan,
        if (trialDays > 0) 'trialDays': trialDays,
      },
    );
    return CreatedTenant.fromJson(body);
  }

  Future<void> updateTenant(
    String id, {
    String name = '',
    String status = '',
    String plan = '',
    String planStatus = '',
    int? seatLimit,
    int? monthlyMessageLimit,
    int? trialDays,
  }) async {
    await _send(
      'PATCH',
      '/api/v1/platform/tenants/$id',
      body: <String, dynamic>{
        if (name.isNotEmpty) 'name': name,
        if (status.isNotEmpty) 'status': status,
        if (plan.isNotEmpty) 'plan': plan,
        if (planStatus.isNotEmpty) 'planStatus': planStatus,
        if (seatLimit != null && seatLimit > 0) 'seatLimit': seatLimit,
        if (monthlyMessageLimit != null && monthlyMessageLimit > 0)
          'monthlyMessageLimit': monthlyMessageLimit,
        if (trialDays != null && trialDays > 0) 'trialDays': trialDays,
      },
    );
  }

  Future<void> extendTrial(String id, int days) async {
    await _send(
      'POST',
      '/api/v1/platform/tenants/$id/trial',
      body: <String, dynamic>{'days': days},
    );
  }

  /// Replaces a tenant's owner. Returns the password that is now in force, which
  /// the operator has to hand over: only the hash is stored.
  Future<String> resetOwner(
    String id, {
    required String email,
    String password = '',
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/platform/tenants/$id/owner',
      body: <String, dynamic>{
        'email': email,
        if (password.isNotEmpty) 'password': password,
      },
    );
    return asString(body['password']);
  }

  /// ---------------------------------------------------------------- transport

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool authorized = true,
  }) async {
    if (_server.isEmpty) {
      throw const ApiException(
        statusCode: 0,
        code: 'SERVER_REQUIRED',
        message: '请填写服务器地址',
      );
    }
    var uri = Uri.parse('$_server$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: <String, String>{
        ...uri.queryParameters,
        ...query,
      });
    }
    final request = http.Request(method, uri);
    request.headers['Accept'] = 'application/json';
    if (authorized && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      return await _decode(streamed);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        code: 'TIMEOUT',
        message: '请求超时，请检查网络或服务器地址',
      );
    } catch (error) {
      throw ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: '无法连接服务器：$error',
      );
    }
  }

  Future<Map<String, dynamic>> _decode(http.StreamedResponse response) async {
    final raw = await response.stream.bytesToString();
    Map<String, dynamic> decoded = const <String, dynamic>{};
    if (raw.isNotEmpty) {
      try {
        final parsed = jsonDecode(raw);
        if (parsed is Map<String, dynamic>) {
          decoded = parsed;
        }
      } on FormatException {
        // Handled by the status check below.
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    throw ApiException(
      statusCode: response.statusCode,
      code: asString(decoded['code']).isEmpty
          ? 'HTTP_${response.statusCode}'
          : asString(decoded['code']),
      message: asString(decoded['message']).isEmpty
          ? '请求失败（HTTP ${response.statusCode}）'
          : asString(decoded['message']),
    );
  }
}
