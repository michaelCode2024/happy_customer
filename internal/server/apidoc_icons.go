package server

// 两张原图按图标边界取景，保留高光与投影。入口键使用文档 slug，
// 章节键表示业务含义，列表重排不会改变图标。坐标格式为 x y 宽 高。
var docPageBoxes = map[string]string{
	"open-api":        "37 124 260 260",
	"quickstart":      "344 135 240 240",
	"sdk":             "51 440 239 239",
	"webhook":         "343 436 242 242",
	"integrations":    "47 719 241 241",
	"groups-api":      "331 716 248 248",
	"api":             "55 1004 230 230",
	"saas-onboarding": "355 1025 207 207",
	"platform-api":    "49 1255 236 236",
	"changelog":       "346 1272 209 209",
}

var docSectionBoxes = map[string]string{
	"auth":       "20 216 215 215",
	"identity":   "238 213 220 220",
	"session":    "460 215 222 222",
	"message":    "17 528 213 213",
	"visitor":    "237 529 209 209",
	"agent":      "462 529 219 219",
	"statistics": "16 828 218 218",
	"receipt":    "238 829 218 218",
	"group":      "464 823 220 220",
	"ticket":     "16 1132 216 216",
	"error":      "237 1130 217 217",
	"structure":  "460 1126 224 224",
}

// docSectionKey 将同一业务的不同标题映射到同一插图。其余章节沿用所在文档的图标。
func docSectionKey(slug, heading string) string {
	switch heading {
	case "认证与鉴权", "鉴权接口", "认证", "注入鉴权", "1. 创建服务端密钥", "2. 验证密钥", "两套密钥不能互换":
		return "auth"
	case "身份接口", "4. 关联已登录客户", "登录客户", "企业角色简化", "谁可以配置", "从回调找到业务用户":
		return "identity"
	case "会话接口", "会话", "匿名聊天", "嵌入后会话什么时候结束":
		return "session"
	case "消息接口", "投递请求", "反馈渠道":
		return "message"
	case "访客接口":
		return "visitor"
	case "坐席接口", "语音通话接入", "重置客服主管":
		return "agent"
	case "统计接口", "手工分配额度（暂不接支付）":
		return "statistics"
	case "未读与回执接口", "未读与已读", "单人未读角标", "接收方要返回的状态", "验收":
		return "receipt"
	case "群聊接口", "群聊与本站用户", "商城、店主与福利群接入（2026-10-14）":
		return "group"
	case "访客交互与工单":
		return "ticket"
	case "错误码", "常见问题", "常见卡点", "弃用流程":
		return "error"
	case "数据结构", "接口目录", "通用约定":
		return "structure"
	case "Webhook 回调", "5. 接收事件":
		return "webhook"
	case "嵌入方式与职责划分", "业务系统 iframe 嵌入", "3. 把聊天入口放到页面上":
		return "integrations"
	case "最小接入流程", "初始化", "下一步":
		return "quickstart"
	case "变更记录", "升级检查清单", "升级时怎么办":
		return "changelog"
	case "开通企业", "0. 准备一个测试企业", "旧接入迁移":
		return "saas-onboarding"
	case "两种后台", "套餐与服务状态联动":
		return "platform-api"
	case "实时连接", "接口":
		return "open-api"
	}
	return slug
}

// docIcon 只拼接内置图集与坐标。标题和路由仅用于查表，未知文档回退到开放接口图标。
func docIcon(slug, heading string) string {
	key := docSectionKey(slug, heading)
	box, section := docSectionBoxes[key]
	image := `<image href="/docs/icons-sections.png" width="1086" height="1448"/>`
	if !section {
		box = docPageBoxes[key]
		if box == "" {
			box = docPageBoxes["open-api"]
		}
		image = `<image href="/docs/icons-pages.png" width="1024" height="1536"/>`
	}
	if key == "platform-api" {
		// 横向仪表盘上下邻近其他图注，只显示表盘所在的水平区域。
		image = `<image href="/docs/icons-pages.png" width="1024" height="1536" style="clip-path:inset(1275px 0 59px)"/>`
	}
	return `<svg class="doc-icon" aria-hidden="true" focusable="false" viewBox="` + box + `">` + image + `</svg>`
}
