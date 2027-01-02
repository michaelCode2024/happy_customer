# Widget HTTP 与实时消息 API

基础地址为目标实例的 `{BASE_URL}`；生产使用 HTTPS 和 WSS。本机端口应从实际实例取得，不使用文档端口推定运行状态。

## 初始化

`POST /api/v1/widget/bootstrap`

```json
{
  "inboxKey": "网站公开入口 Key",
  "identityToken": "业务后端签发的身份票据（关联账号时提供）",
  "displayName": "访客昵称（可选）"
}
```

响应中的 `token` 用于后续请求：`Authorization: Bearer <token>`。

匿名咨询仅需 inboxKey。关联已登录账号，由客户业务后端使用 write 权限的 APIKey 调用 `POST /api/v1/open/visitor-identity`，提交 inboxKey、externalId、displayName，取得 5 分钟有效的 identityToken。前端不能再单独提交裸 externalId；详见 [接入指南](integrations.md)。

## 会话

- `POST /api/v1/widget/conversations`：创建会话
- `GET /api/v1/widget/conversations`：访客的会话列表
- `GET /api/v1/widget/conversations/{id}/messages?after=0`：增量拉取消息，最多 100 条
- `POST /api/v1/widget/conversations/{id}/messages`：发送文本消息
- `GET /api/v1/widget/conversations/{id}`：会话详情
- `GET /api/v1/widget/conversations/{id}/search`：查询参数 `q` 必填，`limit` 默认 30，最多 100，返回 `items` 和 `query`
- `POST /api/v1/widget/conversations/{id}/delivered`：消息进入本地列表后上报送达，正文 `{"sequence":12}`
- `POST /api/v1/widget/conversations/{id}/read`：用户实际看到消息后上报已读，正文 `{"sequence":12}`

发送消息示例：

```json
{
  "clientMessageId": "浏览器生成的幂等 ID",
  "content": "你好，我需要帮助"
}
```

## 访客交互与工单

以下请求使用 `Authorization: Bearer <访客令牌>`。`{id}` 为当前访客在本入口的会话 ID。请求体使用 JSON。

### 记录页面访问

`POST /api/v1/widget/pageview`

url 必填，最多 1024 字符。title 和 referrer 可选，分别保留 200 和 1024 字符。访客和入口取自令牌。

字段包括 `url`、`title`、`referrer`、`visitorId`、`inboxId`。

```json
{"url": "https://example.org/help"}
```

HTTP 200，返回字段包括 `status`、`recentCount`。

### 提交离线工单

`POST /api/v1/widget/tickets`

subject（180 字）和 description（4000 字）至少填一项。可传联系人姓名、邮箱、电话及本人会话 ID。priority 可选 LOW、NORMAL、HIGH 或 URGENT。

字段包括 `subject`、`description`、`contactName`、`contactEmail`、`contactPhone`、`priority`、`conversationId`。

```json
{"subject": "订单咨询"}
```

HTTP 201，返回字段包括 `id`、`ticketNo`、`subject`、`status`、`priority`。

### 上报输入状态

`POST /api/v1/widget/conversations/{id}/typing`

typing 默认为 true，停止时传 false。可选 draft 会发给坐席，最多 200 字，避免传递敏感内容。

字段包括 `typing`、`draft`。

```json
{"typing": false}
```

HTTP 202，返回字段包括 `status`。

### 提交会话评价

`POST /api/v1/widget/conversations/{id}/rating`

score 必填，取 1 至 5 的整数。comment 可选，最多保留 500 字。重复提交更新原评价。

字段包括 `score`、`comment`。

```json
{"score": 5}
```

HTTP 201，返回字段包括 `status`、`score`、`createdAt`。

### 请求转人工

`POST /api/v1/widget/conversations/{id}/handoff`

无需请求体。若已暂停 AI 回复，重复调用仍会返回成功。

HTTP 200，返回字段包括 `status`。

## 实时连接

连接 `wss://<客服域名>/ws/widget?token=<token>`。以下事件仅展示字段形式，完整结构以当前接口返回为准：

```json
{
  "type": "message.created",
  "data": {
    "conversationId": "...",
    "sequence": 1,
    "content": "你好，我需要帮助"
  }
}
```

Token 放在查询参数是浏览器原生 WebSocket API 的兼容方案。生产日志和反向代理必须关闭或脱敏该路径的查询参数。
