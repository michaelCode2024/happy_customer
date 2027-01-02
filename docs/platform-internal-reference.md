# KeenChat 运营后台补充接口

本文仅供平台运维查阅，未加入在线开发者文档。企业、套餐及额度操作见 [运营 API](platform-api.md)。下表的路径统一加 `/api/v1/platform` 前缀。除登录和申请外，使用平台账号的 Bearer 令牌，不能使用企业密钥或访客令牌。

## 账号与会话

| 方法 | 路径 | 用途及字段 |
| --- | --- | --- |
| POST | `/sso-login` | 使用 `ssoToken` 登录 |
| POST | `/register-apply` | 提交申请，字段有 email、username、displayName、password 和 applyNote |
| POST | `/account/password` | 与 `/me/password` 共用处理逻辑，提交 currentPassword 和 newPassword |
| GET | `/account/profile` | 查询本人资料 |
| GET | `/account/my-logs` | 查询本人操作记录 |
| POST | `/token` | 已停用，返回 410 |

## 运营查询

| 方法 | 路径 | 用途及字段 |
| --- | --- | --- |
| GET | `/revenue` | 营收记录，days 默认 30，支持 status、plan 和 q |
| GET | `/audit-analytics` | 审计统计，支持 days、category 和 q |
| GET | `/announcements` | 查询公告 |

## 超级管理员操作

| 方法 | 路径 | 用途及字段 |
| --- | --- | --- |
| GET | `/admins` | 查询管理员列表 |
| POST | `/admins/create` | 创建管理员，字段有 email、displayName、password 和 role |
| POST | `/admins/review` | 审核申请，传 id、decision（approve 或 reject）及 role |
| POST | `/admins/status` | 传 id 和 status（ACTIVE 或 DISABLED），不能停用自己 |
| POST | `/admins/reset-password` | 传 id 和 newPassword |
| POST | `/announcements` | 新增或更新公告，字段有 id、title、content、level、displayMode、linkUrl、linkText 和 enabled |
| PUT | `/announcements/{id}` | 通过 enabled 启用或停用公告 |
| DELETE | `/announcements/{id}` | 删除指定公告 |
| POST | `/marketplaces` | 创建商城，字段有 name 和 plan |
| PATCH | `/marketplaces/{id}` | 设置 status 为 ACTIVE 或 DISABLED |
