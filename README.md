# KeenChat AI 客服（TongYuDesk）

> 自营全渠道 AI 智能客服 SaaS 平台，支持多租户隔离、网页悬浮客服组件（Widget）、跨端客服工作台（Flutter）、Telegram/Webhook 实时通知及星汇 7 链自动续费收银。

## 1. 重要分支与环境红线（协作必读）

本仓库包含两个**严格隔离**的分支与部署体系，开发和部署前务必核对当前分支：

| 分支 | 定位 | 运行环境 | 操作规范 |
| --- | --- | --- | --- |
| `keenchat-cloud`（**当前活跃分支**） | 对外商业化云服务 **`KeenChat AI 客服`**（`https://chat.kitspry.com`） | `sg-greencloud`（`/opt/keenchat-cloud`，`127.0.0.1:18090` + PostgreSQL 16） | 所有日常功能迭代、商业收银、UI 升级均在此分支进行 |
| `main`（**冻结分支**） | 原内部生产实例 | 客服机（`/opt/tongyu-isolated`） | **已封存冻结，请勿修改、合并或部署** |

> 品牌规范：对外统一使用 **`KeenChat AI 客服`** 品牌与双环水晶飞翼正圆主标，统一遵循 `@kitspry/ui` 浅色紫靛丝绸流光体系。

## 2. 技术栈与目录结构

- **服务端**：Go 1.27 + `pgx/v5`（PostgreSQL 16 + `pgvector`）+ WebSocket（`coder/websocket`）+ AWS S3/R2 SDK
- **客服工作台**：Flutter 3.x（`apps/agent_console/`，统一覆盖 Web/PWA `/console/`、Android APK、iOS 主屏幕描述文件（`keenchat.mobileconfig`）/Safari PWA 与 Windows/macOS 独立桌面客户端，全端配备消息声音/语音播报、系统桌面弹窗/通知栏提醒、未读角标及基于 `/downloads/release.json` 的客户端在线更新检测）
- **商业官网与文档（标准版）**：Vue 3 + TypeScript + Vite + `@kitspry/ui`（`apps/website-vue/`，包含首页收银、全端下载页与全屏开放接口文档）

```text
TongYuDesk/
├── cmd/                # Go 服务端启动入口
├── internal/           # 核心业务逻辑（租户、会话、AI 回复、星汇收银 checkout.go、Webhook 等）
├── apps/               # 跨端前端工程（agent_console/ Flutter 工作台、website-vue/ Vue 3 + @kitspry/ui 官网与文档）
├── packages/           # 共享前端/组件包（含 widget.js 嵌入式悬浮客服脚本）
├── integrations/       # 第三方生态集成（含 WordPress 官方插件等）
├── sql-migrations/     # PostgreSQL 版本化数据库迁移脚本
├── scripts/            # 构建与控制台打包脚本（含 build-console.sh 等）
├── deploy/             # Docker Compose 与服务部署配置
└── docs/               # 公开帮助中心与文档静态资源
```

## 3. 核心能力与集成

1. **网页嵌入组件**：外部站点通过引入 `widget.js` 即可挂载 3D 悬浮客服吉祥物并接入实时对话。
2. **统一认证与多语种**：支持 6 语种界面切换与 `auth.kitspry.com` Google 单点登录。
3. **自营系统与工单通知联动**：承接全系自营站点（总官网、极速赛云、天问体育、星汇收银、波场能量、UI 组件库、星爱短剧、灵感画坊、橙选商城与皇冠六合）的在线客服及离线留言工单支持，访客新消息与离线工单均同步写入工作台通知中心、触发声音与系统推送，并实时推送至运营 Telegram 频道。
4. **防刷与收银**：匿名首次会话与独立离线留言工单均接入 Cloudflare Turnstile 无感人机校验；套餐升级接入星汇 7 链收银，支持 3 秒自动监听与多付自动顺延天数。

## 4. 本地开发

### 启动 Go 后端

```bash
# 确保本机或容器已运行 PostgreSQL 16（含 pgvector 扩展）并配置好环境变量
go mod download
go run ./cmd/...
```

### 运行/构建 Flutter 工作台

```bash
cd apps/agent_console
flutter pub get
flutter run -d web-server
```

> 生产构建 Web 控制台请优先使用 `scripts/` 下配套构建脚本，确保字体清单（`FontManifest.json`）、`manifest.json` 缓存键及本地中文字体打包完整；全端发行版本号统一在 `apps/agent_console/pubspec.yaml` 与 `apps/agent_console/web/pwa-release.json` 中同步维护。
