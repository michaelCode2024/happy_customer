// Everything an embedding page can influence. The embed script turns data-*
// attributes and window.TongYuSettings into this shape, and a page that
// imports the module configures the element directly.

import { widgetStrings, type WidgetLang } from './i18n.js';

export interface TongYuWidgetOptions {
  /** Origin of the TongYu server, for example https://chat.example.com. */
  endpoint: string;
  /** Public key of the inbox the conversation belongs to. */
  inboxKey: string;
  /** Stable id for the visitor from the host application (user id, phone...). */
  externalId?: string;
  /** 客户后端签发的短期身份票据，API Key 不得传到客户端。 */
  identityToken?: string;
  displayName?: string;
  email?: string;
  phone?: string;
  locale?: string;
  /** Extra attributes stored on the visitor, useful for segmentation. */
  attributes?: Record<string, unknown>;
  referrer?: string;
  /** Header text of the panel and the title of the launcher. */
  title?: string;
  titleZh?: string;
  titleEn?: string;
  subtitle?: string;
  subtitleZh?: string;
  subtitleEn?: string;
  /** 消息列表打开指定历史会话，身份与可见范围仍由服务端验证。 */
  conversationId?: string;
  welcomeMessage?: string;
  welcomeMessageZh?: string;
  welcomeMessageEn?: string;
  quickPrompts?: string[];
  quickPromptsZh?: string[];
  quickPromptsEn?: string[];
  offlineMessage?: string;
  offlineMessageZh?: string;
  offlineMessageEn?: string;
  placeholder?: string;
  placeholderZh?: string;
  placeholderEn?: string;
  primaryColor?: string;
  /** Brand image shown in the launcher and panel header (overrides the icon). */
  logoUrl?: string;
  /** Brand image used as the agent avatar in the thread and welcome screen. */
  avatarUrl?: string;
  /** Raw CSS injected into the widget's shadow root; scoped to the widget only. */
  customCss?: string;
  /** Font family for the panel; falls back to the system stack when empty. */
  fontFamily?: string;
  /** Bubble corner radius in pixels (default 12). */
  bubbleRadius?: number;
  /** 'right' | 'left' pins the launcher and the panel. */
  position?: 'right' | 'left';
  theme?: 'light' | 'dark';
  launcher?: 'bubble' | 'bar' | 'none';
  zIndex?: number;
  /** Open the panel as soon as the element connects. */
  autoOpen?: boolean;
  /** Pre-filled subject of the first conversation. */
  subject?: string;
  /** localStorage key prefix; set to '' to keep the session in memory only. */
  storage?: string;
  /** Skip the launcher and speak to the host page, for App WebView embeds. */
  embedded?: boolean;
  /** Hides the subtle "Powered by" footer badge in Pro edition. */
  hidePoweredBy?: boolean;
  /** Link opened when clicking the Lite edition footer badge. */
  poweredByUrl?: string;
  /** Cloudflare Turnstile 公钥，由服务端按入口动态下发，非空时在首条建会话前完成人机核验。 */
  turnstileSiteKey?: string;
  /** 会话来源用于渠道统计，H5 页面默认 H5，App WebView 可指定 APP。 */
  source?: "WEB" | "H5" | "APP" | "PC";
  /**
   * Target origin for window.parent.postMessage when the widget runs inside an
   * iframe. Defaults to '*' so a host product can listen without pre-sharing
   * origins; tighten this in production (e.g. https://app.example.com).
   */
  parentOrigin?: string;
  onEvent?: (event: WidgetEvent) => void;
  bridge?: WidgetBridge;
}

export interface WidgetEvent {
  type:
    | 'ready'
    | 'open'
    | 'close'
    | 'message'
    | 'sent'
    | 'failed'
    | 'conversation'
    | 'rating'
    | 'unread'
    | 'error'
    | 'resize'
    | 'message-updated';
  data?: unknown;
}

/** Implemented by the host page so a WebView can react to widget state. */
export interface WidgetBridge {
  postMessage?: (payload: string) => void;
  onMessage?: (handler: (payload: string) => void) => void;
  /** Native clients can supply the visitor identity directly. */
  getVisitor?: () => { externalId?: string; identityToken?: string; displayName?: string; email?: string; phone?: string } | undefined;
}

const PRODUCT_WINDOW_TITLES = new Set([
  '通语客服',
  '语聊客服',
  'KeenChat 在线客服',
  'KeenChat Support',
  'Live Support',
  'Soporte KeenChat',
  'KeenChat サポート',
  'KeenChat 고객지원',
  'Suporte KeenChat',
]);

/**
 * 嵌入页顶部名称。宿主用 title 指定时优先于入口里的聊天窗口名称。
 * 未指定时，嵌入页回落到入口名称，再没有则按当前语种显示默认标题。
 */
export function windowTitle(
  hostTitle: string | undefined,
  channelTitle: string | undefined,
  embedded: boolean,
  lang: WidgetLang = 'zh',
): string {
  const s = widgetStrings(lang);
  const host = hostTitle?.trim() ?? '';
  if (host && !PRODUCT_WINDOW_TITLES.has(host)) return host;
  const channel = channelTitle?.trim() ?? '';
  if (channel && !(lang !== 'zh' && /[\u4e00-\u9fff]/.test(channel))) return channel;
  if (embedded) return s.defaultEmbeddedTitle;
  return lang === 'zh' ? (host || s.defaultTitle) : s.defaultTitle;
}

export const DEFAULTS = {
  title: 'KeenChat 在线客服',
  subtitle: 'KeenChat 为您服务',
  welcomeMessage: '',
  offlineMessage: '',
  placeholder: '请输入消息…',
  // 默认使用 KitSpry Luminous 品牌靛紫；接入企业可覆盖，不改已有自定义主题。
  primaryColor: '#635BFF',
  logoUrl: '',
  avatarUrl: '',
  customCss: '',
  fontFamily: '',
  bubbleRadius: 12,
  position: 'right' as const,
  theme: 'light' as const,
  launcher: 'bubble' as const,
  zIndex: 2147483000,
  storage: 'tongyu.widget',
  autoOpen: false,
  embedded: false,
  hidePoweredBy: false,
  poweredByUrl: 'https://kitspry.com/keenchat/',
  parentOrigin: '*',
};

export type ResolvedOptions = Omit<
  Required<TongYuWidgetOptions>,
  'onEvent' | 'bridge' | 'attributes' | 'quickPrompts' | 'quickPromptsZh' | 'quickPromptsEn'
> &
  Pick<TongYuWidgetOptions, 'onEvent' | 'bridge' | 'attributes' | 'quickPrompts' | 'quickPromptsZh' | 'quickPromptsEn'>;

/** Fills in every optional field so the rest of the code never re-checks. */
export function resolveOptions(input: TongYuWidgetOptions): ResolvedOptions {
  if (!input.endpoint) {
    throw new Error('TongYu: endpoint is required');
  }
  if (!input.inboxKey) {
    throw new Error('TongYu: inboxKey is required');
  }
  return {
    ...DEFAULTS,
    ...(input as TongYuWidgetOptions),
    endpoint: input.endpoint.replace(/\/+$/, ''),
    inboxKey: input.inboxKey,
  } as ResolvedOptions;
}

export const OFFICIAL_SUPPORT_INBOX = 'tongyu-official-support';

/** 官方机器人只用于欢迎、AI 与自动回复。其他收件箱仍使用商户品牌。 */
export function brandImageUrl(
  { inboxKey, endpoint, logoUrl, avatarUrl }: ResolvedOptions,
  role: 'header' | 'bot' | 'agent',
): string {
  if (inboxKey === OFFICIAL_SUPPORT_INBOX) {
    if (role === 'bot') return `${endpoint}/website/mascot-keenchat-anim.webp`;
    if (role === 'agent' && avatarUrl) return avatarUrl;
    return `${endpoint}/website/logo.png`;
  }
  return role === 'header' ? logoUrl || avatarUrl : avatarUrl || logoUrl;
}
