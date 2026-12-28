/**
 * KeenChat 开放接口文档分组与接口定义，供全屏三栏文档壳层渲染。
 */
export const KEENCHAT_API_DOC_GROUPS = [
  {
    key: 'quickstart',
    title: '快速接入',
    glyph: 'spark' as const,
    tone: 'indigo' as const,
    items: [
      {
        key: 'embed-widget',
        title: '网页一行代码嵌入',
        summary: '在目标站点 <head> 或 <body> 末尾引入 KeenChat 访客挂件脚本，即可启用多语言 AI 接待与人工坐席转接。',
        method: 'GET' as const,
        endpoint: 'https://chat.kitspry.com/widget.js',
        keywords: ['widget', 'embed', 'sdk', '脚本'],
        params: [
          { name: 'inboxKey', type: 'string', required: true, description: '控制台签发的渠道收件箱唯一标识。' },
          { name: 'lang', type: 'string', required: false, defaultVal: 'auto', description: '界面语言代码（zh / en / es / ja / ko / pt）。' },
          { name: 'externalId', type: 'string', required: false, description: '业务系统已登录用户唯一 ID，用于跨设备续接历史会话。' }
        ],
        codeSamples: [
          {
            lang: 'HTML',
            code: `<script>
  window.TongYuSettings = {
    endpoint: 'https://chat.kitspry.com',
    inboxKey: 'your-inbox-key',
    lang: 'auto'
  };
</script>
<script src="https://chat.kitspry.com/widget.js" defer></script>`
          },
          {
            lang: 'cURL',
            code: `curl -I "https://chat.kitspry.com/widget.js"`
          }
        ],
        responseJson: `{\n  "product": "KeenChat",\n  "widget": "https://chat.kitspry.com/widget.js",\n  "status": "ready"\n}`
      },
      {
        key: 'auth-token',
        title: 'API 密钥鉴权',
        summary: '所有开放平台服务端接口均通过请求头 X-API-Key 鉴权，支持租户级速率限制与审计追踪。',
        method: 'GET' as const,
        endpoint: '/api/v1/meta',
        keywords: ['auth', 'key', 'header', '鉴权'],
        params: [
          { name: 'X-API-Key', type: 'header', required: true, description: '控制台「开放接口」页签签发的租户密钥。' }
        ],
        codeSamples: [
          {
            lang: 'cURL',
            code: `curl -H "X-API-Key: kc_live_xxx" "https://chat.kitspry.com/api/v1/meta"`
          },
          {
            lang: 'Node.js',
            code: `const res = await fetch('https://chat.kitspry.com/api/v1/meta', {\n  headers: { 'X-API-Key': process.env.KEENCHAT_API_KEY }\n});\nconsole.log(await res.json());`
          }
        ],
        responseJson: `{\n  "productEn": "KeenChat",\n  "aiEnabled": true,\n  "checkoutEnabled": true\n}`
      }
    ]
  },
  {
    key: 'conversations',
    title: '会话与消息',
    glyph: 'chat' as const,
    tone: 'blue' as const,
    items: [
      {
        key: 'list-conversations',
        title: '查询会话列表',
        summary: '按状态与渠道分页查询租户下的访客会话记录，返回未读计数与最近一条消息摘要。',
        method: 'GET' as const,
        endpoint: '/api/v1/open/conversations',
        keywords: ['conversation', 'list', '会话', '分页'],
        params: [
          { name: 'status', type: 'string', required: false, defaultVal: 'OPEN', description: '会话状态筛选：OPEN / PENDING / RESOLVED。' },
          { name: 'limit', type: 'number', required: false, defaultVal: '20', description: '单页返回条数，范围 1 至 100。' }
        ],
        codeSamples: [
          {
            lang: 'cURL',
            code: `curl -H "X-API-Key: kc_live_xxx" "https://chat.kitspry.com/api/v1/open/conversations?status=OPEN&limit=10"`
          },
          {
            lang: 'Python',
            code: `import requests\nresp = requests.get(\n    "https://chat.kitspry.com/api/v1/open/conversations",\n    headers={"X-API-Key": "kc_live_xxx"},\n    params={"status": "OPEN", "limit": 10}\n)\nprint(resp.json())`
          }
        ],
        responseJson: `{\n  "items": [\n    {\n      "id": "conv_9f3c2a",\n      "status": "OPEN",\n      "visitorName": "Guest #4091",\n      "agentUnread": 2\n    }\n  ]\n}`
      },
      {
        key: 'send-message',
        title: '服务端推送客服消息',
        summary: '通过服务端向指定会话主动推送文本或通知卡片消息，实时广播至访客端与坐席工作台。',
        method: 'POST' as const,
        endpoint: '/api/v1/open/conversations/{id}/messages',
        keywords: ['message', 'send', '推送'],
        params: [
          { name: 'id', type: 'path', required: true, description: '目标会话 UUID。' },
          { name: 'content', type: 'string', required: true, description: '消息正文内容，最长 4000 字符。' }
        ],
        codeSamples: [
          {
            lang: 'cURL',
            code: `curl -X POST -H "X-API-Key: kc_live_xxx" -H "Content-Type: application/json" \\\n  -d '{"content":"您的订单已自动开通，请刷新工作台查看。"}' \\\n  "https://chat.kitspry.com/api/v1/open/conversations/conv_9f3c2a/messages"`
          }
        ],
        responseJson: `{\n  "id": "msg_881a02",\n  "sequence": 14,\n  "delivered": true\n}`
      }
    ]
  },
  {
    key: 'checkout',
    title: '套餐与收银回调',
    glyph: 'wallet' as const,
    tone: 'emerald' as const,
    items: [
      {
        key: 'checkout-plans',
        title: '获取公开商业套餐',
        summary: '拉取月付、云托管年付及私有化部署三档实时报价与多链收银可用状态。',
        method: 'GET' as const,
        endpoint: '/api/v1/checkout/plans',
        keywords: ['plan', 'pricing', 'checkout', '套餐'],
        params: [],
        codeSamples: [
          {
            lang: 'cURL',
            code: `curl "https://chat.kitspry.com/api/v1/checkout/plans"`
          }
        ],
        responseJson: `{\n  "plans": [\n    { "key": "monthly", "usd": 29 },\n    { "key": "annual", "usd": 299 },\n    { "key": "private", "usd": 1499 }\n  ]\n}`
      }
    ]
  }
]
