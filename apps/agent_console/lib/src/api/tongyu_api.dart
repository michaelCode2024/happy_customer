import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:tongyu_agent_console/src/state/offline_store.dart';
import 'package:tongyu_agent_console/src/util/pwa_bridge.dart';

import 'package:http/http.dart' as http;

import 'package:tongyu_agent_console/src/api/api_exception.dart';
import 'package:tongyu_agent_console/src/api/models.dart';

/// Result of uploading an attachment.
class UploadedFile {
  const UploadedFile({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    required this.url,
  });

  factory UploadedFile.fromJson(Map<String, dynamic> json) => UploadedFile(
        id: asString(json['id']),
        fileName: asString(json['fileName']),
        contentType: asString(json['contentType']),
        sizeBytes: asInt(json['sizeBytes']),
        url: asString(json['url']),
      );

  final String id;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final String url;
}

/// One page of messages plus the conversation's current sequence, which is the
/// cursor the console stores so a reconnect only asks for what it missed.
class MessagePage {
  const MessagePage({
    required this.items,
    required this.lastSequence,
    required this.agentUnread,
    this.hasMore = false,
    this.hasOlder = false,
    this.firstSequence = 0,
    this.lastReadSequence = 0,
    this.visitorUnread = 0,
    this.visitorLastReadSequence = 0,
    this.visitorLastDeliveredSequence = 0,
  });

  final List<ChatMessage> items;
  final int lastSequence;
  final int agentUnread;

  /// There is a newer slice than this one, which the console reaches with
  /// `after:`.
  final bool hasMore;

  /// There is an older slice, which the console reaches with `before:` when the
  /// agent scrolls back.
  final bool hasOlder;

  /// Sequence bounds of this page. `firstSequence` is what a "load older" call
  /// passes back as its cursor.
  final int firstSequence;

  /// This agent's read cursor, which is where the "以下为新消息" divider belongs.
  final int lastReadSequence;

  /// How many messages the visitor has not read, shown on the thread header.
  final int visitorUnread;

  /// 访客已读到的最大序号，用于坐席气泡「已读」。
  final int visitorLastReadSequence;

  /// 访客端已收到的最大序号，用于坐席气泡「已送达」。
  final int visitorLastDeliveredSequence;
}

class ConversationPage {
  const ConversationPage({
    required this.items,
    required this.queued,
    this.unread = 0,
    this.receptionWaiting = 0,
  });

  final List<Conversation> items;

  /// 待接待（未分配）会话数；与未读消息数无关。
  final int queued;
  final int receptionWaiting;

  /// 当前坐席可见入口下，所有未解决会话的 agent_unread 合计。
  final int unread;
}

/// The HTTP client for the agent console.
///
/// One instance per session. It owns the server origin and the bearer token, so
/// no call site has to thread either through. Requests that mutate state return
/// the parsed body; requests whose body the UI ignores still return it, so a
/// future screen can use it without touching this layer.
class TongYuApi {
  TongYuApi({required String server, http.Client? client})
      : _server = normalizeServer(server),
        _client = client ?? http.Client();

  final String _server;
  final http.Client _client;
  OfflineStore? offlineStore;
  final offline = ValueNotifier<bool>(false);
  VoidCallback? onSessionRejected;
  void configureOffline({required String tenant, required String agent}) {
    if (tenant.isNotEmpty && agent.isNotEmpty) {
      offlineStore = OfflineStore(server, tenant, agent);
    }
  }

  Future<void> clearOfflineData() async => offlineStore?.clear();
  bool get isOffline => browserOffline || offline.value;

  bool _canCache(String path) =>
      const [
        '/api/v1/console/inboxes',
        '/api/v1/console/agents',
        '/api/v1/console/canned-responses',
        '/api/v1/console/tags',
        '/api/v1/console/entitlements'
      ].contains(path) ||
      RegExp(r'^/api/v1/console/conversations(?:/[a-zA-Z0-9-]+(?:/(?:messages|pins))?)?$')
          .hasMatch(path);

  static const Duration _timeout = Duration(seconds: 20);
  static const Duration _uploadTimeout = Duration(minutes: 5);

  /// The origin every path is relative to, without a trailing slash.
  String get server => _server;

  /// The bearer token, set once at sign-in and cleared on sign-out.
  String token = '';

  Future<Map<String, dynamic>> groupRequest(String method, String path,
          {Map<String, dynamic>? body}) =>
      _send(method, '/api/v1/groups$path', body: body);

  bool get hasToken => token.isNotEmpty;

  Future<Map<String, dynamic>> notificationRequest(String method, String path,
          {Map<String, dynamic>? body}) =>
      _send(method, '/api/v1/console/notifications$path', body: body);
  Future<Map<String, dynamic>> pushRequest(String method, String path,
          {Map<String, dynamic>? body}) =>
      _send(method, '/api/v1/console/push$path', body: body);

  /// Accepts what a human types: `chat.example.com`, `http://localhost:8080/`,
  /// or a full URL with a path. A bare host gets `https://`, except localhost,
  /// which is certainly a development server.
  static String normalizeServer(String input) {
    var value = input.trim();
    if (value.isEmpty) {
      return '';
    }
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      final isLocal = value.startsWith('localhost') ||
          value.startsWith('127.0.0.1') ||
          value.startsWith('10.0.2.2');
      value = '${isLocal ? 'http' : 'https'}://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  void close() => _client.close();

  /// Absolute URL of a stored file, carrying the token so an <img> can load it
  /// without an Authorization header.
  String fileUrl(String url) {
    if (url.isEmpty) {
      return '';
    }
    final absolute = url.startsWith('http') ? url : '$_server$url';
    final separator = absolute.contains('?') ? '&' : '?';
    return '$absolute${separator}token=${Uri.encodeQueryComponent(token)}';
  }

  /// The WebSocket endpoint. Flutter has no Origin header to spoof, so the
  /// token alone authorizes the upgrade.
  Uri socketUri() {
    final base = _server.replaceFirst(RegExp('^http'), 'ws');
    return Uri.parse(
        '$base/ws/console?token=${Uri.encodeQueryComponent(token)}');
  }

  /// Tenant developer console. These endpoints require SUPERVISOR.
  Future<Map<String, dynamic>> entitlements() =>
      _send('GET', '/api/v1/console/entitlements');

  /// 换一个 /docs 作用域的短期 Cookie 并拿回文档地址。
  /// 不公开接口文档的实例靠这个 Cookie 放行，所以每次打开文档前都要重新取一次。
  Future<Map<String, dynamic>> docsAccess() =>
      _send('POST', '/api/v1/console/docs-access');

  Future<Map<String, dynamic>> adminGet(String resource) =>
      _send('GET', '/api/v1/admin/$resource');

  Future<Map<String, dynamic>> adminWrite(
          String method, String resource, Map<String, dynamic> body) =>
      _send(method, '/api/v1/admin/$resource', body: body);

  Future<List<Map<String, dynamic>>> integrationInboxes() async =>
      asMapList((await _send('GET', '/api/v1/admin/inboxes'))['items']);

  Future<Map<String, dynamic>> inboxSnippet(String id) =>
      _send('GET', '/api/v1/admin/inboxes/${Uri.encodeComponent(id)}/snippet');

  Future<List<Map<String, dynamic>>> integrationKeys() async =>
      asMapList((await _send('GET', '/api/v1/admin/api-keys'))['items']);

  Future<Map<String, dynamic>> createIntegrationKey(
          String name, List<String> scopes) =>
      _send('POST', '/api/v1/admin/api-keys', body: <String, dynamic>{
        'name': name,
        'scopes': scopes,
      });

  Future<void> revokeIntegrationKey(String id) async {
    await _send('DELETE', '/api/v1/admin/api-keys/${Uri.encodeComponent(id)}');
  }

  Future<Map<String, dynamic>> integrationWebhooks() =>
      _send('GET', '/api/v1/admin/webhooks');

  Future<Map<String, dynamic>> createIntegrationWebhook(
          String url, List<String> events) =>
      _send('POST', '/api/v1/admin/webhooks', body: <String, dynamic>{
        'url': url,
        'events': events,
      });

  Future<void> deleteIntegrationWebhook(String id) async {
    await _send('DELETE', '/api/v1/admin/webhooks/${Uri.encodeComponent(id)}');
  }

  Future<void> testIntegrationWebhook(String id) async {
    await _send(
        'POST', '/api/v1/admin/webhooks/${Uri.encodeComponent(id)}/test');
  }

  Future<List<Map<String, dynamic>>> webhookDeliveries(String id) async =>
      asMapList((await _send('GET',
              '/api/v1/admin/webhooks/${Uri.encodeComponent(id)}/deliveries'))[
          'items']);

  /// 分页查询工单列表（`GET /api/v1/console/tickets`），默认每页 10 条。
  Future<TicketPage> tickets({
    int page = 1,
    int pageSize = 10,
    String? status,
    String? priority,
    String? assigneeId,
    String? query,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (status != null && status.isNotEmpty) 'status': status,
      if (priority != null && priority.isNotEmpty) 'priority': priority,
      if (assigneeId != null && assigneeId.isNotEmpty) 'assigneeId': assigneeId,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    };
    final body = await _send('GET', '/api/v1/console/tickets', query: params);
    return TicketPage.fromJson(body);
  }

  /// 创建新工单或将当前会话转为工单（`POST /api/v1/console/tickets`）。
  Future<SupportTicket> createTicket({
    String? conversationId,
    required String subject,
    String description = '',
    String priority = 'NORMAL',
    String? assigneeId,
    String contactName = '',
    String contactEmail = '',
    String contactPhone = '',
  }) async {
    final body = await _send('POST', '/api/v1/console/tickets', body: {
      if (conversationId != null && conversationId.isNotEmpty)
        'conversationId': conversationId,
      'subject': subject,
      'description': description,
      'priority': priority,
      if (assigneeId != null && assigneeId.isNotEmpty) 'assigneeId': assigneeId,
      if (contactName.isNotEmpty) 'contactName': contactName,
      if (contactEmail.isNotEmpty) 'contactEmail': contactEmail,
      if (contactPhone.isNotEmpty) 'contactPhone': contactPhone,
    });
    return SupportTicket.fromJson(body);
  }

  /// 获取单个工单详情及评论时间线（`GET /api/v1/console/tickets/{id}`）。
  Future<TicketDetail> ticketDetail(String id) async {
    final body = await _send(
      'GET',
      '/api/v1/console/tickets/${Uri.encodeComponent(id)}',
    );
    return TicketDetail.fromJson(body);
  }

  /// 更新工单状态、优先级、负责人或主题描述（`PATCH /api/v1/console/tickets/{id}`）。
  Future<SupportTicket> updateTicket(
    String id, {
    String? status,
    String? priority,
    String? assigneeId,
    String? subject,
    String? description,
  }) async {
    final body = await _send(
      'PATCH',
      '/api/v1/console/tickets/${Uri.encodeComponent(id)}',
      body: {
        if (status != null) 'status': status,
        if (priority != null) 'priority': priority,
        if (assigneeId != null) 'assigneeId': assigneeId,
        if (subject != null) 'subject': subject,
        if (description != null) 'description': description,
      },
    );
    return SupportTicket.fromJson(body);
  }

  /// 为指定工单追加公开跟进回复或内部备注（`POST /api/v1/console/tickets/{id}/comments`）。
  Future<TicketComment> addTicketComment(
    String id, {
    required String bodyText,
    bool isInternal = false,
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/tickets/${Uri.encodeComponent(id)}/comments',
      body: {
        'body': bodyText,
        'isInternal': isInternal,
      },
    );
    return TicketComment.fromJson(body);
  }

  /// 分页查询客户名录与实时在线访客（`GET /api/v1/console/visitors`）。
  Future<ConsoleVisitorPage> visitors({
    bool onlineOnly = false,
    String? country,
    String? query,
    int page = 1,
    int pageSize = 10,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (onlineOnly) 'onlineOnly': 'true',
      if (country != null && country.trim().isNotEmpty)
        'country': country.trim(),
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    };
    final body = await _send('GET', '/api/v1/console/visitors', query: params);
    return ConsoleVisitorPage.fromJson(body);
  }

  /// 抓取公开网页并提取结构化知识草稿（`POST /api/v1/admin/knowledge/crawl-preview`）。
  Future<CrawlPreviewResult> crawlKnowledgePreview({
    required String url,
    int maxPages = 1,
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/admin/knowledge/crawl-preview',
      body: {
        'url': url,
        'maxPages': maxPages,
      },
    );
    return CrawlPreviewResult.fromJson(body);
  }

  /// ------------------------------------------------------------------ session

  Future<StoredSession> login({
    required String server,
    required String email,
    required String password,
    required String tenantSlug,
  }) async {
    final origin = normalizeServer(server);
    final body = await _send(
      'POST',
      '/api/v1/console/login',
      origin: origin,
      body: <String, dynamic>{
        'email': email,
        'password': password,
        'tenantSlug': tenantSlug,
      },
      authorized: false,
    );
    token = asString(body['token']);
    return StoredSession(
      server: origin,
      token: token,
      agent: AgentProfile.fromJson(asMap(body['agent'])),
      tenant: TenantInfo.fromJson(asMap(body['tenant'])),
      inboxes: asMapList(body['inboxes']).map(InboxInfo.fromJson).toList(),
    );
  }

  /// 探测当前浏览器是否已持有统一认证中心共享会话，命中时返回短期 ssoToken。
  Future<String?> probeSsoSession() async {
    try {
      final body = await _send(
        'GET',
        '/api/v1/auth/sso-session',
        authorized: false,
      );
      if (asBool(body['authenticated'])) {
        final ssoToken = asString(body['ssoToken']).trim();
        return ssoToken.isEmpty ? null : ssoToken;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 最近一次登录或注册是否为系统自动新建的免费体验企业。
  bool lastLoginNewlyProvisioned = false;

  /// 自助注册 7 天免费体验企业并直接返回已签发的坐席会话。
  Future<StoredSession> signup({
    required String server,
    required String companyName,
    required String email,
    required String password,
    String displayName = '',
  }) async {
    final origin = normalizeServer(server);
    final body = await _send(
      'POST',
      '/api/v1/console/signup',
      origin: origin,
      body: <String, dynamic>{
        'companyName': companyName,
        'email': email,
        'password': password,
        'displayName': displayName,
      },
      authorized: false,
    );
    token = asString(body['token']);
    lastLoginNewlyProvisioned = asBool(body['newlyProvisioned']);
    return StoredSession(
      server: origin,
      token: token,
      agent: AgentProfile.fromJson(asMap(body['agent'])),
      tenant: TenantInfo.fromJson(asMap(body['tenant'])),
      inboxes: asMapList(body['inboxes']).map(InboxInfo.fromJson).toList(),
    );
  }

  Future<StoredSession> ssoLogin({
    required String server,
    required String ssoToken,
  }) async {
    final origin = normalizeServer(server);
    final body = await _send(
      'POST',
      '/api/v1/console/sso-login',
      origin: origin,
      body: <String, dynamic>{'ssoToken': ssoToken},
      authorized: false,
    );
    token = asString(body['token']);
    lastLoginNewlyProvisioned = asBool(body['newlyProvisioned']);
    return StoredSession(
      server: origin,
      token: token,
      agent: AgentProfile.fromJson(asMap(body['agent'])),
      tenant: TenantInfo.fromJson(asMap(body['tenant'])),
      inboxes: asMapList(body['inboxes']).map(InboxInfo.fromJson).toList(),
    );
  }

  Future<void> logout() async {
    await _send('POST', '/api/v1/console/logout',
        body: const <String, dynamic>{});
  }

  Future<AgentProfile> me() async {
    final body = await _send('GET', '/api/v1/console/me');
    if (body['tenant'] != null) {
      currentTenant = TenantInfo.fromJson(asMap(body['tenant']));
    }
    if (body['subscription'] != null) {
      currentSubscription = asMap(body['subscription']);
    }
    return AgentProfile.fromJson(body);
  }

  TenantInfo? currentTenant;
  Map<String, dynamic>? currentSubscription;

  /// The presence call returns 200 and the console treats it as fire and forget:
  /// a dropped status update must never block the UI.
  Future<void> setPresence(String status) async {
    await _send(
      'POST',
      '/api/v1/console/me/presence',
      body: <String, dynamic>{'status': status},
    );
  }

  /// 上报工作台是否正被看着。推送不因人在看工作台而延后，页面声音和手机一起响。
  Future<void> reportActivity(bool visible) async {
    await _send(
      'POST',
      '/api/v1/console/me/activity',
      body: <String, dynamic>{'visible': visible},
    );
  }

  /// 获取当前坐席本人最近 10 条中文操作日志。
  Future<List<Map<String, dynamic>>> myAuditLogs() async {
    final body = await _send('GET', '/api/v1/console/me/logs');
    final raw = body['items'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  Future<void> updateProfile(String displayName) async {
    await _send(
      'PATCH',
      '/api/v1/console/me',
      body: <String, dynamic>{'displayName': displayName},
    );
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _send(
      'POST',
      '/api/v1/console/me/password',
      body: <String, dynamic>{
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
  }

  Future<List<InboxInfo>> inboxes() async {
    final body = await _send('GET', '/api/v1/console/inboxes');
    return asMapList(body['items']).map(InboxInfo.fromJson).toList();
  }

  /// ------------------------------------------------------------- conversations

  Future<ConversationPage> conversations({
    String filter = 'mine',
    String? inboxId,
    String? status,
    String? query,
    int limit = 30,
  }) async {
    final body = await _send(
      'GET',
      '/api/v1/console/conversations',
      query: <String, String>{
        'filter': filter,
        if (inboxId != null && inboxId.isNotEmpty) 'inboxId': inboxId,
        if (status != null && status.isNotEmpty) 'status': status,
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        'limit': '$limit',
      },
    );
    return ConversationPage(
      items: asMapList(body['items']).map(Conversation.fromJson).toList(),
      queued: asInt(body['queued']),
      unread: asInt(body['unread']),
      receptionWaiting: asInt(body['receptionWaiting'] ?? body['queued']),
    );
  }

  Future<MessagePage> channelMessages(String inboxId, String conversationId,
      {int after = 0}) async {
    final body = await adminGet(
        'inboxes/${Uri.encodeComponent(inboxId)}/conversations/${Uri.encodeComponent(conversationId)}/messages?after=$after');
    return MessagePage(
        items: asMapList(body['items'])
            .map((item) => ChatMessage.fromJson(item, selfId: ''))
            .toList(),
        lastSequence: asInt(body['lastSequence']),
        agentUnread: 0,
        hasMore: asBool(body['hasMore']));
  }

  Future<ConversationDetail> conversation(String id) async {
    final body = await _send('GET', '/api/v1/console/conversations/$id');
    return ConversationDetail.fromJson(body);
  }

  /// Messages after [after] in ascending order, or the slice preceding [before]
  /// when the agent scrolls back through history. `after: 0` returns the oldest
  /// window, which is how the console fills a freshly opened thread.
  Future<MessagePage> messages(
    String id, {
    int after = 0,
    int before = 0,
    int limit = 50,
    String selfId = '',
  }) async {
    final body = await _send(
      'GET',
      '/api/v1/console/conversations/$id/messages',
      query: <String, String>{
        'after': '$after',
        if (before > 0) 'before': '$before',
        'limit': '$limit',
      },
    );
    return MessagePage(
      items: asMapList(body['items'])
          .map((item) => ChatMessage.fromJson(item, selfId: selfId))
          .toList(),
      lastSequence: asInt(body['lastSequence']),
      agentUnread: asInt(body['agentUnread']),
      hasMore: asBool(body['hasMore']),
      hasOlder: asBool(body['hasOlder']),
      firstSequence: asInt(body['firstSequence']),
      lastReadSequence: asInt(body['lastReadSequence']),
      visitorUnread: asInt(body['visitorUnread']),
      visitorLastReadSequence: asInt(body['visitorLastReadSequence']),
      visitorLastDeliveredSequence: asInt(body['visitorLastDeliveredSequence']),
    );
  }

  /// Searches the open thread. The server returns excerpts with the matched
  /// terms already wrapped in `<< >>`, having run the same tokenizer that
  /// indexed the message, so the highlight is exactly what was matched rather
  /// than a client-side guess at Chinese word boundaries.
  Future<List<SearchHit>> searchConversation(
    String id, {
    required String query,
    int limit = 30,
  }) async {
    final body = await _send(
      'GET',
      '/api/v1/console/conversations/$id/search',
      query: <String, String>{'q': query, 'limit': '$limit'},
    );
    return asMapList(body['items']).map(SearchHit.fromJson).toList();
  }

  /// The pinned messages of a conversation, used to draw the pin bar before any
  /// messages have loaded.
  Future<List<ChatMessage>> pins(String id, {String selfId = ''}) async {
    final body = await _send(
      'GET',
      '/api/v1/console/conversations/$id/pins',
    );
    return asMapList(body['items'])
        .map((item) => ChatMessage.fromJson(item, selfId: selfId))
        .toList();
  }

  /// Pins or unpins a message. Returns the resulting pin bar so the caller
  /// re-renders from authoritative state rather than from the request it made.
  Future<List<ChatMessage>> setPinned(
    String conversationId,
    String messageId, {
    required bool pinned,
    String selfId = '',
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/messages/$messageId/pin',
      body: <String, dynamic>{'pinned': pinned},
    );
    return asMapList(body['items'])
        .map((item) => ChatMessage.fromJson(item, selfId: selfId))
        .toList();
  }

  /// Toggles one emoji on a message. The endpoint removes the reaction when it
  /// is already there, so the same call adds and removes, and the response
  /// carries the full aggregate for the message.
  Future<List<MessageReaction>> toggleReaction(
    String conversationId,
    String messageId, {
    required String emoji,
    String selfId = '',
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/messages/$messageId/reactions',
      body: <String, dynamic>{'emoji': emoji},
    );
    return asMapList(body['reactions'])
        .map((item) => MessageReaction.fromJson(item, selfId))
        .toList();
  }

  /// Rewrites the text of a message the caller wrote. The server refuses an edit
  /// by anyone but the author, and a tenant manager correcting a record.
  Future<ChatMessage> editMessage(
    String conversationId,
    String messageId, {
    required String content,
    String selfId = '',
  }) async {
    final body = await _send(
      'PATCH',
      '/api/v1/console/conversations/$conversationId/messages/$messageId',
      body: <String, dynamic>{'content': content},
    );
    return ChatMessage.fromJson(body, selfId: selfId);
  }

  /// Recalls a message. It keeps its row and its sequence so a client that
  /// already rendered it replaces the bubble instead of shifting the transcript.
  Future<ChatMessage> deleteMessage(
    String conversationId,
    String messageId, {
    String selfId = '',
  }) async {
    final body = await _send(
      'DELETE',
      '/api/v1/console/conversations/$conversationId/messages/$messageId',
    );
    return ChatMessage.fromJson(body, selfId: selfId);
  }

  /// The draft this agent left in a conversation, so switching threads does not
  /// lose a half-written answer.
  Future<String> draft(String conversationId) async {
    return asString((await draftData(conversationId))['content']);
  }

  /// 只读服务端草稿。本机不保留副本，避免离线缓存挡住后续更新。
  Future<Map<String, dynamic>> draftData(String conversationId) async {
    return await _send(
        'GET', '/api/v1/console/conversations/$conversationId/draft');
  }

  /// 只把草稿更新到服务端。网络失败不落本机，也不补发消息。
  Future<void> saveDraft(String conversationId, String content,
      {String? assistInteractionId}) async {
    final data = <String, dynamic>{
      'content': content,
      if (assistInteractionId != null)
        'assistInteractionId': assistInteractionId
    };
    try {
      await _send('PUT', '/api/v1/console/conversations/$conversationId/draft',
          body: data);
    } on ApiException catch (failure) {
      // 草稿是便利功能：网络失败不抛到界面，也不在本机留副本。
      if (!failure.isNetworkFailure) rethrow;
    }
  }

  /// Reports the highest sequence this console holds, which lets the agent's
  /// screen distinguish "delivered" from "read" for the visitor. Delivery is
  /// separate from reading: a thread opened in a background tab has received
  /// the message without anyone having looked at it.
  Future<void> markDelivered(String conversationId, {int sequence = 0}) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/delivered',
      body: <String, dynamic>{'sequence': sequence},
    );
  }

  /// Copies a message into another conversation, recording where it came from.
  Future<ChatMessage> forwardMessage(
    String conversationId,
    String messageId, {
    required String targetConversationId,
    String note = '',
    String selfId = '',
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/messages/$messageId/forward',
      body: <String, dynamic>{
        'conversationId': targetConversationId,
        'note': note,
      },
    );
    return ChatMessage.fromJson(body, selfId: selfId);
  }

  /// Sends a reply. [clientMessageId] makes the send idempotent, so a retry
  /// after a timeout cannot post the same answer twice. [replyToId] turns the
  /// send into a quote.
  Future<ChatMessage> send({
    required String conversationId,
    required String content,
    required String clientMessageId,
    String messageType = 'TEXT',
    List<String> attachmentIds = const <String>[],
    bool private = false,
    String? replyToId,
    Map<String, dynamic>? metadata,
    String selfId = '',
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/messages',
      body: <String, dynamic>{
        'content': content,
        'clientMessageId': clientMessageId,
        'messageType': messageType,
        'attachmentIds': attachmentIds,
        'private': private,
        if (replyToId != null && replyToId.isNotEmpty) 'replyToId': replyToId,
        if (metadata != null) 'metadata': metadata,
      },
    );
    return ChatMessage.fromJson(body, selfId: selfId);
  }

  /// Claims the conversation for the caller. The endpoint answers with a bare
  /// acknowledgement, so the caller re-reads the conversation for the new
  /// assignee rather than guessing it from the reply.
  ///
  /// Throws a 409 [ApiException] when somebody else got there first, which is
  /// information an agent needs rather than an error to swallow.
  Future<void> claim(String conversationId) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/claim',
      body: const <String, dynamic>{},
    );
  }

  Future<void> transfer({
    required String conversationId,
    required String agentId,
    String note = '',
  }) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/transfer',
      body: <String, dynamic>{'agentId': agentId, 'note': note},
    );
  }

  Future<void> setStatus(String conversationId, String status) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/status',
      body: <String, dynamic>{'status': status},
    );
  }

  Future<void> markRead(String conversationId, {int sequence = 0}) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/read',
      body: <String, dynamic>{'sequence': sequence},
    );
  }

  Future<void> typing(String conversationId) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/typing',
      body: const <String, dynamic>{},
    );
  }

  Future<List<String>> setTags(String conversationId, List<String> tags) async {
    final body = await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/tags',
      body: <String, dynamic>{'tags': tags},
    );
    return (body['tags'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<String>()
        .toList(growable: false);
  }

  Future<void> setPriority(String conversationId, int priority) async {
    await _send(
      'POST',
      '/api/v1/console/conversations/$conversationId/priority',
      body: <String, dynamic>{'priority': priority},
    );
  }

  /// -------------------------------------------------------------- attachments

  Future<UploadedFile> upload({
    required String conversationId,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_server/api/v1/uploads?conversationId=$conversationId'),
    );
    if (token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
        contentType: _parseMediaType(contentType),
      ),
    );
    try {
      final streamed = await _client.send(request).timeout(_uploadTimeout);
      final body = await _decode(streamed);
      return UploadedFile.fromJson(body);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        code: 'TIMEOUT',
        message: '上传超时，请检查网络后重试',
      );
    } catch (error) {
      final text = error.toString();
      if (text.contains('Failed to fetch') || text.contains('ClientException')) {
        throw const ApiException(
          statusCode: 0,
          code: 'NETWORK_ERROR',
          message: '上传没有得到服务器回应。文件可能超过网关允许的大小，或网络中断',
        );
      }
      rethrow;
    }
  }

  /// --------------------------------------------------------- customer records

  Future<VisitorProfile> visitor(String id) async {
    final body = await _send('GET', '/api/v1/console/visitors/$id');
    return VisitorProfile.fromJson(body);
  }

  Future<void> updateVisitor({
    required String id,
    String displayName = '',
    Map<String, dynamic>? attributes,
  }) async {
    await _send(
      'PATCH',
      '/api/v1/console/visitors/$id',
      body: <String, dynamic>{
        'displayName': displayName,
        if (attributes != null) 'attributes': attributes,
      },
    );
  }

  Future<List<Conversation>> visitorConversations(String id) async {
    final body =
        await _send('GET', '/api/v1/console/visitors/$id/conversations');
    return asMapList(body['items']).map(Conversation.fromJson).toList();
  }

  Future<VisitorNote> addNote(String visitorId, String content) async {
    final body = await _send(
      'POST',
      '/api/v1/console/visitors/$visitorId/notes',
      body: <String, dynamic>{'content': content},
    );
    return VisitorNote.fromJson(body);
  }

  Future<List<VisitorNote>> notes(String visitorId) async {
    final body =
        await _send('GET', '/api/v1/console/visitors/$visitorId/notes');
    return asMapList(body['items']).map(VisitorNote.fromJson).toList();
  }

  /// ------------------------------------------------------------- productivity

  Future<List<CannedResponse>> cannedResponses() async {
    final body = await _send('GET', '/api/v1/console/canned-responses');
    return asMapList(body['items']).map(CannedResponse.fromJson).toList();
  }

  Future<CannedResponse> createCannedResponse({
    required String title,
    required String content,
    String? inboxId,
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/canned-responses',
      body: <String, dynamic>{
        'title': title,
        'content': content,
        if (inboxId != null && inboxId.isNotEmpty) 'inboxId': inboxId,
      },
    );
    return CannedResponse.fromJson(body);
  }

  Future<void> updateCannedResponse({
    required String id,
    String title = '',
    String content = '',
  }) async {
    await _send(
      'PATCH',
      '/api/v1/console/canned-responses/$id',
      body: <String, dynamic>{'title': title, 'content': content},
    );
  }

  Future<void> deleteCannedResponse(String id) async {
    await _send('DELETE', '/api/v1/console/canned-responses/$id');
  }

  Future<List<TagInfo>> tags() async {
    final body = await _send('GET', '/api/v1/console/tags');
    return asMapList(body['items']).map(TagInfo.fromJson).toList();
  }

  Future<List<AgentSummary>> agents() async {
    final body = await _send('GET', '/api/v1/console/agents');
    return asMapList(body['items']).map(AgentSummary.fromJson).toList();
  }

  Future<StatsOverview> stats({int days = 14}) async {
    final body = await _send(
      'GET',
      '/api/v1/console/stats/overview',
      query: <String, String>{'days': '$days'},
    );
    return StatsOverview.fromJson(body);
  }

  /// ----------------------------------------------------------------- knowledge

  Future<List<KnowledgeEntry>> knowledge({String query = ''}) async {
    final body = await _send(
      'GET',
      '/api/v1/console/knowledge',
      query: <String, String>{if (query.trim().isNotEmpty) 'q': query.trim()},
    );
    return asMapList(body['items']).map(KnowledgeEntry.fromJson).toList();
  }

  /// Creates an entry and returns its id. The server stores the example
  /// phrasings as one newline-separated block of text, so the list is joined
  /// here; the console is the only place that thinks of them as separate lines.
  Future<List<Map<String, dynamic>>> knowledgeCategories() async {
    final body = await _send('GET', '/api/v1/console/knowledge-categories');
    return asMapList(body['items']);
  }

  Future<String> createKnowledge({
    required String title,
    String categoryId = '',
    required String content,
    List<String> questionExamples = const <String>[],
    String sourceQuestion = '',
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/knowledge',
      body: <String, dynamic>{
        'title': title,
        'categoryId': categoryId,
        'content': content,
        'questionExamples': joinExamples(questionExamples),
        if (sourceQuestion.isNotEmpty) 'sourceQuestion': sourceQuestion,
      },
    );
    return asString(body['id']);
  }

  Future<void> updateKnowledge({
    required String id,
    String? categoryId,
    String? status,
    String title = '',
    String content = '',
    List<String>? questionExamples,
  }) async {
    await _send(
      'PATCH',
      '/api/v1/console/knowledge/$id',
      body: <String, dynamic>{
        'title': title,
        if (categoryId != null) 'categoryId': categoryId,
        if (status != null) 'status': status,
        'content': content,
        if (questionExamples != null)
          'questionExamples': joinExamples(questionExamples),
      },
    );
  }

  Future<void> deleteKnowledge(String id) async {
    await _send('DELETE', '/api/v1/console/knowledge/$id');
  }

  /// Asks the AI to answer a question, spending a model call. Used to verify the
  /// knowledge base before going live.
  Future<KnowledgeAnswer> previewAnswer(String question) async {
    final body = await _send(
      'POST',
      '/api/v1/console/knowledge/search',
      body: <String, dynamic>{'question': question},
    );
    return KnowledgeAnswer.fromJson(body);
  }

  /// Runs retrieval without a model call, answering "would the knowledge base
  /// have anything for this?" for free.
  Future<List<KnowledgeHit>> previewRetrieval(String question) async {
    final body = await _send(
      'POST',
      '/api/v1/console/knowledge/preview',
      body: <String, dynamic>{'question': question},
    );
    return asMapList(body['items']).map(KnowledgeHit.fromJson).toList();
  }

  /// 调用坐席 AI 助手。task 取 SUGGEST / SUMMARIZE / SENTIMENT / TRANSLATE /
  /// POLISH / NEXT_ACTION；conversationId 用于让服务端拉取上下文，question 为
  /// 建议/翻译/润色的素材文本。返回结果均为草稿，需坐席手动采纳后才发送。
  Future<void> assistFeedback(String id, String action) async {
    await _send('POST', '/api/v1/console/assist/$id/feedback',
        body: {'action': action});
  }

  Future<Map<String, dynamic>> assistFeedbackSummary() =>
      _send('GET', '/api/v1/console/assist/feedback-summary');

  Future<AssistResult> assist({
    required String task,
    required String conversationId,
    String question = '',
    String language = '',
    String tone = '',
    int historyTurns = 20,
  }) async {
    final body = await _send(
      'POST',
      '/api/v1/console/assist',
      body: <String, dynamic>{
        'task': task,
        'conversationId': conversationId,
        'question': question,
        'language': language,
        'tone': tone,
        'historyTurns': historyTurns,
      },
    );
    return AssistResult.fromJson(body);
  }

  /// ---------------------------------------------------------------- transport

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    String? origin,
    bool authorized = true,
  }) async {
    final store = offlineStore;
    final key = Uri(path: path, queryParameters: query).toString();
    final cacheable = authorized &&
        hasToken &&
        store != null &&
        method == 'GET' &&
        _canCache(path);
    try {
      if (browserOffline) {
        throw const ApiException(
            statusCode: 0, code: 'OFFLINE', message: '当前离线，请联网后重试');
      }
      final data = await _sendOnline(method, path,
          body: body, query: query, origin: origin, authorized: authorized);
      offline.value = false;
      if (cacheable) await store.write(key, data);
      return data;
    } on ApiException catch (failure) {
      if (authorized &&
          (failure.isUnauthorized ||
              failure.statusCode == 403 ||
              failure.code == 'CONVERSATION_NOT_FOUND')) {
        await clearOfflineData();
        // 单个资源被拒绝时清除旧快照，但后续有权访问的会话仍可重新缓存。
        // 旧请求持有的 store 已退役，不能把被清除的数据写回。
        if (!failure.isUnauthorized && identical(offlineStore, store)) {
          offlineStore = store?.fresh();
        }
        if (failure.isUnauthorized) onSessionRejected?.call();
      }
      if (failure.isNetworkFailure) {
        offline.value = true;
        if (cacheable) {
          final saved = await store.read(key);
          if (saved != null) return saved;
        }
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _sendOnline(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    String? origin,
    bool authorized = true,
  }) async {
    final base = origin ?? _server;
    if (base.isEmpty) {
      throw const ApiException(
        statusCode: 0,
        code: 'SERVER_REQUIRED',
        message: '请填写服务器地址',
      );
    }
    var uri = Uri.parse('$base$path');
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

  /// Turns a response into a map, or into an [ApiException] carrying the
  /// server's machine-readable code.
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
        // A non-JSON body only matters when the status is bad; below, the code
        // falls back to the HTTP status.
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

/// Builds a content type for multipart uploads without pulling in the `http_parser`
/// dependency for one line of parsing.
http.MediaType? _parseMediaType(String value) {
  final parts = value.split('/');
  if (parts.length != 2) {
    return null;
  }
  return http.MediaType(parts[0], parts[1]);
}
