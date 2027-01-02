import type { ChannelItem } from "./types.js";
// Shadow-DOM renderer. Two rules keep it usable inside someone else's page:
// every style is scoped to the shadow root, and the composer is a persistent
// node that re-renders only patch the message list, so typing is never
// interrupted and the caret never jumps.

import { requestMicrophone, collectRecordingChunks } from './recording.js';
import { brandImageUrl, DEFAULTS, OFFICIAL_SUPPORT_INBOX, windowTitle, type ResolvedOptions } from './config.js';
import {
  WIDGET_LANGS,
  getWidgetLangSubLabel,
  isSupportedWidgetLang,
  loadSavedWidgetLang,
  saveWidgetLang,
  widgetStrings,
  type WidgetLang,
} from './i18n.js';
import { type ChatStore, type OfflineTicketFormInput, type Snapshot } from './store.js';
import type { ChatMessage, Conversation, SearchHit } from './types.js';

type WelcomeSnapshot = Pick<Snapshot, 'messages' | 'loadingThread' | 'conversations' | 'activeId'>;

/** 欢迎页只在确实没有历史时出现；加载中不能闪默认话术。 */
export function welcomeVisible(snapshot: WelcomeSnapshot): boolean {
  if (snapshot.messages.length > 0 || snapshot.loadingThread) {
    return false;
  }
  const active = snapshot.conversations.find((item) => item.id === snapshot.activeId);
  // 会话列表已知道有消息序号，历史还在路上：继续等，不画欢迎语。
  return !(active && (active.lastSequence ?? 0) > 0);
}

/**
 * 底部渠道条（智能菜单 / 快捷方式 / 智能引流）的可见性。
 * 欢迎页已经渲染引导问题或图文卡片时不再重复铺一层 chips；否则必须显示——
 * 只配菜单、不配引导问题的入口，首屏会一个入口都没有。
 */
export function channelBarVisible(
  snapshot: WelcomeSnapshot & Pick<Snapshot, 'automation'>,
  itemCount: number,
): boolean {
  if (itemCount === 0) return false;
  if (snapshot.conversations.length > 1 && !snapshot.activeId) return false;
  const c = snapshot.automation;
  const welcomeHasActions = Boolean(c && ((c.guideQuestions?.length ?? 0) > 0 || (c.cards?.length ?? 0) > 0));
  return !(welcomeVisible(snapshot) && welcomeHasActions);
}

export type HoldTouchDecision = 'begin' | 'recover' | 'ignore';

/**
 * 「按住说话」的一次 touchstart 该怎么处置还挂着的按下状态。
 * 嵌进别人的 iframe/WebView 时，宿主弹窗、切后台、iframe 被重排都可能把 touchend/touchcancel
 * 吞掉，按下状态就永久停在 true，之后每一下都被「已经在录」挡掉——用户只觉越来越点不动。
 * 屏幕上只剩这一个新触点时，上一根手指必然早就离开了，可以直接收尾重开；
 * 还留着两个触点就分不清是误触第二根手指还是丢事件，宁可不动作。
 */
export function holdTouchDecision(fingerDown: boolean, touches: number, changed: number): HoldTouchDecision {
  if (changed !== 1) return 'ignore';
  if (touches === 1) return fingerDown ? 'recover' : 'begin';
  return 'ignore';
}

type WaitingSnapshot = Pick<Conversation, 'status' | 'acceptedAt' | 'handoffRequestedAt' | 'assigneeName'>;

/**
 * 访客已要求人工、但客服还没确认接单时的提示文案。
 * 这段时间界面上原先毫无痕迹：会话已经落到某个人名下，只等对方点「确认接单」，
 * 访客看到的却是自己说的话石沉大海，只能反复发「有人在吗」。
 * 返回空串表示不需要提示——没转人工、客服已接单、或会话已结束。
 */
export function waitingForAgentHint(conversation: WaitingSnapshot | undefined, lang: WidgetLang = 'zh'): string {
  if (!conversation || conversation.status === 'RESOLVED') {
    return '';
  }
  if (!conversation.handoffRequestedAt || conversation.acceptedAt) {
    return '';
  }
  const s = widgetStrings(lang);
  const name = conversation.assigneeName?.trim();
  return name ? s.waitingNamed(name) : s.waitingGeneric;
}

/** 键盘至少占掉这么多高度才算「弹起来了」，避免把安全区或导航栏的抖动当成键盘。 */
const KEYBOARD_MIN_HEIGHT = 120;

/**
 * 宿主说键盘已打开时，iframe 盒子必须真的变矮，组件才能停掉自己的 visualViewport 跟随。
 * 只发消息、布局高度仍是整屏时不接：H5 PWA 里焦点在跨域 iframe，父页可视区经常不变，
 * 提前接管会把输入栏留在键盘底下。innerHeight 在 iOS 上可能滞后，客户区或宿主传入的像素高
 * 已经落在收起基线 120px 以下时同样算变矮。
 */
export function hostViewportTrusted(
  baselineHeight: number,
  innerHeight: number,
  keyboardOpen: boolean,
  clientHeight = 0,
  boxHeight = 0,
): boolean {
  if (!keyboardOpen) return true;
  const baseline = baselineHeight > 0 ? baselineHeight : innerHeight;
  if (baseline <= 0) return false;
  if (innerHeight > 0 && innerHeight < baseline - KEYBOARD_MIN_HEIGHT) return true;
  if (clientHeight > 0 && clientHeight < baseline - KEYBOARD_MIN_HEIGHT) return true;
  return boxHeight > 0
    && boxHeight < baseline - KEYBOARD_MIN_HEIGHT
    && clientHeight > 0
    && clientHeight <= boxHeight + 24;
}

/** 键盘弹起时由谁负责面板高度：视口模型 + 宿主托管状态。 */
export interface KeyboardMetrics {
  /** 键盘收起时量到的布局视口高度，0 表示还没量到。 */
  baselineHeight: number;
  innerHeight: number;
  /** visualViewport.height，浏览器不支持时传 0。 */
  visualHeight: number;
  visualOffsetTop: number;
  /** visualViewport.scale，用于识别 iOS 聚焦自动放大。 */
  scale: number;
  /** 宿主已经按键盘改过 iframe 盒子，组件只填满容器。 */
  hostManaged?: boolean;
  /** 判断「键盘占了 ≥N px」的阈值，默认 120。 */
  threshold?: number;
}

export type KeyboardLayoutPlan =
  | { mode: 'host' }
  | { mode: 'none' }
  | { mode: 'zoom' }
  | { mode: 'layout'; keyboardOpen: boolean }
  | { mode: 'visual'; height: number; top: number; keyboardOpen: boolean };

/**
 * 键盘弹起后弹层该怎么摆。同一段代码要同时活在三套模型里：
 *
 * - 宿主托管（`host-viewport`）：盒子已经是宿主按键盘改过的，组件再补偿一次就是「补两遍」。
 * - iOS PWA / Android WebView：键盘会真的缩布局视口（innerHeight 变小），面板填满容器就够，
 *   再按 visualViewport 缩一遍，输入框会和光标算在两套坐标里，这就是光标乱飘的主因。
 * - Safari 标签页：布局视口不变、只缩视觉视口，必须自己跟 visualViewport。
 *
 * 判定不看浏览器版本，只看「哪一个高度真的变了」，比按 UA 猜稳。
 */
export function keyboardViewportPlan(input: KeyboardMetrics): KeyboardLayoutPlan {
  const threshold = input.threshold ?? KEYBOARD_MIN_HEIGHT;
  if (input.hostManaged) {
    return { mode: 'host' };
  }
  // 页面被放大时视觉视口本来就比布局视口小，当成键盘会让面板随缩放一起缩。
  if (input.scale > 1.05) {
    return { mode: 'zoom' };
  }
  const layoutShrank = input.baselineHeight > 0 && input.innerHeight < input.baselineHeight - threshold;
  if (layoutShrank) {
    // 布局视口已经跟键盘走了，面板填满容器，键盘盖住的部分由浏览器自己裁。
    return { mode: 'layout', keyboardOpen: true };
  }
  if (input.visualHeight <= 0) {
    return { mode: 'none' };
  }
  const height = Math.round(input.visualHeight);
  const top = Math.max(0, Math.round(input.visualOffsetTop));
  const keyboardOpen = height < input.innerHeight - threshold || top > 0;
  return { mode: 'visual', height, top, keyboardOpen };
}

const ICONS = {
  plus: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><circle cx="12" cy="12" r="9"/><path d="M12 7v10M7 12h10"/></svg>',
  smile: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><circle cx="12" cy="12" r="9"/><path d="M7.5 14a5 5 0 0 0 9 0"/><circle cx="8.5" cy="9" r=".7"/><circle cx="15.5" cy="9" r=".7"/></svg>',
  image: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="8" cy="8" r="1.5"/><path d="m3 17 5-5 4 4 4-6 5 7"/></svg>',
  camera: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M3 7h4l2-3h6l2 3h4v13H3z"/><circle cx="12" cy="13" r="4"/></svg>',
  chat: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"></path></svg>',
  close: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>',
  minimize: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M5 12h14"/></svg>',
  headset: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 13v-2a8 8 0 0 1 16 0v2M4 12H3v7h4v-7H4Zm16 0h1v7h-4v-7h3ZM20 19c0 3-4 3-8 3"/></svg>',
  send: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="22" y1="2" x2="11" y2="13"></line><polygon points="22 2 15 22 11 13 2 9 22 2"></polygon></svg>',
  clip: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21.44 11.05l-9.19 9.19a6 6 0 0 1-8.49-8.49l9.19-9.19a4 4 0 0 1 5.66 5.66l-9.2 9.19a2 2 0 0 1-2.83-2.83l8.49-8.48"></path></svg>',
  back: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="19" y1="12" x2="5" y2="12"></line><polyline points="12 19 5 12 12 5"></polyline></svg>',
  retry: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 4 23 10 17 10"></polyline><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"></path></svg>',
  // 单勾=未读、双勾=已送达/已读，与坐席控制台三态一致。
  done: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"></polyline></svg>',
  doneAll: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="7 13 10 16 18 7"></polyline><polyline points="2 13 5 16"></polyline><polyline points="13 7 15.5 9.5"></polyline></svg>',
  star: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"></polygon></svg>',
  search: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"></circle><line x1="21" y1="21" x2="16.65" y2="16.65"></line></svg>',
  quote: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 21c3 0 7-1 7-8V5c0-1.25-.756-2.017-2-2H4c-1.25 0-2 .75-2 1.972V11c0 1.25.75 2 2 2 1 0 1 0 1 1v1c0 1-1 2-2 2s-1 .008-1 1.031V20c0 1 0 1 1 1z"></path><path d="M15 21c3 0 7-1 7-8V5c0-1.25-.757-2.017-2-2h-4c-1.25 0-2 .75-2 1.972V11c0 1.25.75 2 2 2h.75c0 2.25.25 4-2.75 4v3c0 1 0 1 1 1z"></path></svg>',
  pin: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="12" y1="17" x2="12" y2="22"></line><path d="M5 17h14v-1.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V6h1a2 2 0 0 0 0-4H8a2 2 0 0 0 0 4h1v4.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24Z"></path></svg>',
  mic: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 1a3 3 0 0 0-3 3v8a3 3 0 0 0 6 0V4a3 3 0 0 0-3-3z"></path><path d="M19 10v2a7 7 0 0 1-14 0v-2"></path><line x1="12" y1="19" x2="12" y2="23"></line><line x1="8" y1="23" x2="16" y2="23"></line></svg>',
  keyboard: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="20" height="12" rx="2"></rect><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M7 14h10"></path></svg>',
  trash: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"></polyline><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"></path><line x1="10" y1="11" x2="10" y2="17"></line><line x1="14" y1="11" x2="14" y2="17"></line></svg>',
};

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/** Linkifies plain text without ever injecting markup from a message. */
function formatText(value: string): string {
  return escapeHtml(value)
    .replace(/(https?:\/\/[^\s<]+)/g, '<a href="$1" target="_blank" rel="noopener noreferrer">$1</a>')
    .replace(/\n/g, '<br>');
}

/** 自动回复：首段作结论，其余作分点，避免整段灰字像系统公告。 */
function formatAutomationBody(value: string): string {
  const parts = value
    .split(/\n+/)
    .map((line) => line.trim())
    .filter(Boolean);
  if (parts.length === 0) return '';
  const lead = parts[0] ?? '';
  if (parts.length === 1) return `<p class="rd-auto-lead">${formatText(lead)}</p>`;
  const steps = parts.slice(1);
  return `<p class="rd-auto-lead"><strong>${escapeHtml(lead)}</strong></p><ul class="rd-auto-steps">${steps
    .map((step) => `<li>${escapeHtml(step)}</li>`)
    .join('')}</ul>`;
}

/**
 * Renders a server-built excerpt. The server wraps each matched term in << >>,
 * having run the same tokenizer that indexed the message, so the highlight is
 * exactly what was matched rather than a client-side guess at Chinese word
 * boundaries. Markers are escaped first and replaced after, so a message that
 * literally contains "<<" cannot forge a highlight.
 */
function formatExcerpt(value: string): string {
  return escapeHtml(value)
    .replace(/&lt;&lt;/g, '<mark>')
    .replace(/&gt;&gt;/g, '</mark>')
    .replace(/\n/g, ' ');
}

function formatSize(bytes: number): string {
  if (bytes < 1024) {
    return bytes + ' B';
  }
  if (bytes < 1024 * 1024) {
    return (bytes / 1024).toFixed(1) + ' KB';
  }
  return (bytes / 1024 / 1024).toFixed(1) + ' MB';
}

function escapeAttr(value: string): string {
  return escapeHtml(value);
}

/** 解析 #RGB / #RRGGBB，失败返回 null。 */
function parseHexColor(value: string): [number, number, number] | null {
  const raw = value.trim().replace(/^#/, '');
  if (!/^[0-9a-fA-F]{3}$|^[0-9a-fA-F]{6}$/.test(raw)) return null;
  const hex = raw.length === 3
    ? raw.split('').map((c) => c + c).join('')
    : raw;
  return [
    Number.parseInt(hex.slice(0, 2), 16),
    Number.parseInt(hex.slice(2, 4), 16),
    Number.parseInt(hex.slice(4, 6), 16),
  ];
}

/** 相对亮度（sRGB），用于判断浅色主色不能当白底字色。 */
function relativeLuminance(rgb: [number, number, number]): number {
  const linear = rgb.map((channel) => {
    const s = channel / 255;
    return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * linear[0]! + 0.7152 * linear[1]! + 0.0722 * linear[2]!;
}

/**
 * 铺在主色底上的字色：浅黄/奶油用深墨，通语蓝等深色用白。
 * 渠道 customCss 可再覆盖 --rd-accent-ink。
 */
function onAccentInk(accent: string, lightTheme: boolean): string {
  const rgb = parseHexColor(accent);
  if (!rgb) return lightTheme ? '#ffffff' : '#eef2f1';
  return relativeLuminance(rgb) > 0.55 ? '#171717' : '#ffffff';
}

/**
 * 白底/淡染芯片字色：浅主色用深墨（彩站黄），深主色仍用主色本身（通语蓝）。
 * 与 onAccentInk 分开，避免蓝主题芯片变成「白字浅底」。
 */
function chipInk(accent: string, lightTheme: boolean): string {
  const rgb = parseHexColor(accent);
  if (!rgb) return lightTheme ? '#1F2329' : '#eef2f1';
  return relativeLuminance(rgb) > 0.55 ? '#171717' : accent;
}

function timeLabel(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) {
    return '';
  }
  const today = new Date();
  const sameDay = date.toDateString() === today.toDateString();
  const time = `${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;
  return sameDay ? time : `${date.getMonth() + 1}/${date.getDate()} ${time}`;
}

function durationLabel(ms: number): string {
  const total = Math.max(Math.round(ms / 1000), 0);
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}

function dayLabel(iso: string, lang: WidgetLang = 'zh'): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) {
    return '';
  }
  const s = widgetStrings(lang);
  const today = new Date();
  const yesterday = new Date(today.getTime() - 86_400_000);
  if (date.toDateString() === today.toDateString()) {
    return s.today;
  }
  if (date.toDateString() === yesterday.toDateString()) {
    return s.yesterday;
  }
  return s.formatDate(date);
}

export interface UiHandlers {
  onToggle: () => void;
  onClose: () => void;
  onSend: (text: string) => void;
  onFiles: (files: FileList) => void;
  onRetry: (localId: string) => void;
  onSelectConversation: (id: string) => void;
  onBeginNew: () => void;
  onBack: () => void;
  onRate: (score: number) => void;
  /** Reports live visitor draft text for typing sneak-peek (empty string clears). */
  onTyping: (draft: string) => void;
  /** Quotes a message, so the next send is a reply to it. */
  onQuote: (messageId: string) => void;
  /** Asks a human agent to take over an AI-generated reply. */
  onHandoff: (messageId: string) => void;
  onClearQuote: () => void;
  onSearch: (query: string) => void;
  onClearSearch: () => void;
  onVoice: (blob: Blob, durationMs: number) => void;
  onLoadOlder: () => void;
  /** Opens the offline leave-a-message / ticket submission card. */
  onOpenOfflineTicket: () => void;
  /** Closes the offline ticket card and returns to the chat view. */
  onCloseOfflineTicket: () => void;
  /** Resets a confirmed ticket card to compose another offline ticket. */
  onResetOfflineTicket: () => void;
  /** Submits an offline ticket form payload. */
  onSubmitOfflineTicket: (input: OfflineTicketFormInput) => void;
}

export class WidgetView {
  readonly #root: ShadowRoot;
  readonly #options: ResolvedOptions;
  readonly #store: ChatStore;
  readonly #handlers: UiHandlers;
  #launcher?: HTMLButtonElement;
  #composer?: HTMLFormElement;
  #input?: HTMLTextAreaElement;
  #messagesNode?: HTMLDivElement;
  #typingNode?: HTMLDivElement;
  #endedNode?: HTMLDivElement;
  #waitingNode?: HTMLDivElement;
  #offlineBar?: HTMLDivElement;
  #ticketView?: HTMLDivElement;
  #ticketRenderKey = '';
  #listNode?: HTMLDivElement;
  #replyBar?: HTMLDivElement;
  #searchBar?: HTMLDivElement;
  #searchInput?: HTMLInputElement;
  #resultsNode?: HTMLDivElement;
  #pinnedBar?: HTMLDivElement;
  #holdButton?: HTMLButtonElement;
  #voiceMask?: HTMLDivElement;
  #voiceToast?: HTMLDivElement;
  #voiceToastTimer?: ReturnType<typeof setTimeout>;
  #voiceMode = false;
  #fingerDown = false;
  #holdCancel = false;
  #holdStartY = 0;
  #holdGen = 0;
  #holdPointerId?: number;
  #holdWatch?: (event: PointerEvent) => void;
  #holdTouchWatch?: (event: TouchEvent) => void;
  #audioContext?: AudioContext;
  #monitorStream?: MediaStream;
  #levelTimer?: ReturnType<typeof setInterval>;
  #canMeter = false;
  #heardSound = false;
  #holdInterrupted = false;
  #reportHoldEnd = false;
  #lastSnapshot?: Snapshot;
  #renderedConversation?: string;
  /** 正在拉回的进行中会话，避免没有选中项时反复点开同一条。 */
  #resumeId?: string;
  #atBottom = true;
  #searchOpen = false;
  #recorder?: MediaRecorder;
  #recordChunks: Blob[] = [];
  #recordStartedAt = 0;
  #recordTimer?: ReturnType<typeof setInterval>;
  #recording = false;
  #requestingMicrophone = false;
  #emojiNode?: HTMLDivElement;
  #lightbox?: HTMLDivElement;
  #lightboxImage?: HTMLImageElement;
  #lightboxDownload?: HTMLAnchorElement;
  #msgMenu?: HTMLDivElement;
  #msgMenuTargetId?: string;
  #onLightboxKey?: (event: KeyboardEvent) => void;
  #longPressTimer?: ReturnType<typeof setTimeout>;
  /** 全屏嵌入只绑一次，白标重建面板后仍用同一套监听。 */
  #keyboardPinBound = false;
  #hostViewportManaged = false;
  #hostKeyboardOpen = false;
  /** 宿主最近一次声明键盘已打开。盒子没变矮之前不能据此停掉自己的跟随。 */
  #hostWantsKeyboard = false;
  /** 宿主当前把 iframe 收成的像素高，0 表示没带。 */
  #hostBoxHeight = 0;
  /**
   * 宿主固定 iframe 不动、只告诉我们可视区（相对 iframe 的 top/height）。
   * iOS 不会同步被移动的跨域 iframe 里的光标，所以位移全在框内做。
   */
  #hostFrame?: { top: number; height: number; keyboardOpen: boolean };
  #stopKeyboardPin?: () => void;
  /** 按住收尾的页面级兜底同样只绑一次。 */
  #holdSafetyBound = false;
  /** 键盘收起时的布局视口高度，用来分辨「浏览器缩了布局视口」还是「只缩了视觉视口」。 */
  #baselineHeight = 0;
  /** 上一次应用的面板盒子，只有真的变了才去强制重绘光标。 */
  #lastPanelBox = '';
  #caretReseatTimer?: ReturnType<typeof setTimeout>;
  /** 输入法组字期间不能碰 selection，否则中文会断字。 */
  #composing = false;
  #lang: WidgetLang = 'zh';

  constructor(root: ShadowRoot, options: ResolvedOptions, store: ChatStore, handlers: UiHandlers) {
    this.#root = root;
    this.#options = options;
    this.#store = store;
    this.#handlers = handlers;
    this.#lang = loadSavedWidgetLang(options.storage, options.locale);
  }

  render(snapshot: Snapshot): void {
    const first = !this.#lastSnapshot;
    this.#lastSnapshot = snapshot;
    if (first) {
      const customCss = this.#options.customCss
        ? `<style>${this.#sanitizeCss(this.#options.customCss)}</style>`
        : '';
      this.#root.innerHTML = `<style>${this.#styles()}</style>${customCss}<div class="rd-launcher-slot"></div><div class="rd-panel-slot"></div>`;
      this.#buildLauncher();
      this.#buildPanel();
    }
    this.#syncLauncher(snapshot);
    this.#syncPanel(snapshot);
    if (first) this.#autoGrow();
  }

  /** Re-brands the widget from server-side white-label config delivered on bootstrap. */
  applyWhiteLabel(config: Partial<ResolvedOptions>): void {
    this.#abandonRecording();
    Object.assign(this.#options, config);
    const customCss = this.#options.customCss
      ? `<style class="rd-extra-style">${this.#sanitizeCss(this.#options.customCss)}</style>`
      : '';
    this.#root.innerHTML = `<style class="rd-main-style">${this.#styles()}</style>${customCss}<div class="rd-launcher-slot"></div><div class="rd-panel-slot"></div>`;
    this.#buildLauncher();
    this.#buildPanel();
    if (this.#lastSnapshot) {
      this.#syncLauncher(this.#lastSnapshot);
      this.#syncPanel(this.#lastSnapshot);
    }
  }

  /** Scrolls the thread to the newest message after a render. */
  scrollToBottom(behavior: ScrollBehavior = 'smooth'): void {
    if (!this.#messagesNode) {
      return;
    }
    this.#messagesNode.scrollTo({ top: this.#messagesNode.scrollHeight, behavior });
  }

  focusInput(): void {
    this.#input?.focus();
  }

  setInputValue(value: string): void {
    if (this.#input) {
      this.#input.value = value;
      this.#autoGrow();
      if (typeof requestAnimationFrame === 'function') {
        requestAnimationFrame(() => this.#autoGrow());
      }
      this.#syncSendButton();
    }
  }

  /** True while the microphone is capturing or the permission prompt is open. */
  get recording(): boolean {
    return this.#recording || this.#requestingMicrophone;
  }

  /** 重建组件前移除旧视口监听，避免旧回调再次改写新输入栏的位置。 */
  disposeViewport(): void {
    this.#stopKeyboardPin?.();
    this.#stopKeyboardPin = undefined;
    if (this.#caretReseatTimer) {
      window.clearTimeout(this.#caretReseatTimer);
      this.#caretReseatTimer = undefined;
    }
  }

  /** 宿主声明键盘状态。盒子没变矮时不接管，输入栏继续跟 iframe 自己的可视区。 */
  setHostViewport(keyboardOpen: boolean, boxHeight = 0): void {
    if (!this.#options.embedded || window.parent === window || this.#hostFrame) return;
    this.#hostWantsKeyboard = keyboardOpen;
    this.#hostBoxHeight = boxHeight;
    this.#reconcileHostViewport();
  }

  /** 宿主固定 iframe 模式：父页和框内可视区取交集，iframe 自身不移动。 */
  setHostFrameViewport(top: number, height: number, keyboardOpen: boolean): void {
    if (!this.#options.embedded || window.parent === window) return;
    if (!(height > 0)) return;
    if (this.#hostViewportManaged) {
      this.disposeViewport();
      this.#hostViewportManaged = false;
      this.#keyboardPinBound = false;
    }
    this.#hostFrame = { top: Math.max(0, Math.round(top)), height: Math.round(height), keyboardOpen };
    // 跨域输入时父页可能收不到视口变化，保留框内监听作为可视区补充。
    this.#bindKeyboardPin();
    this.#pinComposerToKeyboard();
  }

  #viewportClientHeight(): number {
    return document.documentElement?.clientHeight || window.innerHeight;
  }

  /** 记下收起时的布局高度，并判断宿主这只盒子是不是已经让开键盘。 */
  #hostBoxIsShort(): boolean {
    if (!this.#baselineHeight) {
      this.#baselineHeight = window.innerHeight;
    } else if (window.innerHeight > this.#baselineHeight) {
      this.#baselineHeight = window.innerHeight;
    }
    return hostViewportTrusted(
      this.#baselineHeight,
      window.innerHeight,
      true,
      this.#viewportClientHeight(),
      this.#hostBoxHeight,
    );
  }

  /**
   * keyboardOpen false，或盒子仍是整屏：交还 visualViewport 跟随。
   * 只有盒子确认变矮才停掉跟随并填满 iframe，避免和宿主各缩一次。
   */
  #reconcileHostViewport(): void {
    const takeOver = this.#hostWantsKeyboard && this.#hostBoxIsShort();
    if (!takeOver) {
      if (this.#hostViewportManaged) {
        this.#hostViewportManaged = false;
        this.#hostKeyboardOpen = false;
        this.#keyboardPinBound = false;
        this.#stopKeyboardPin?.();
        this.#stopKeyboardPin = undefined;
        this.#bindKeyboardPin();
      }
      this.#pinComposerToKeyboard();
      return;
    }
    if (!this.#hostViewportManaged) this.disposeViewport();
    this.#hostViewportManaged = true;
    this.#hostKeyboardOpen = true;
    this.#pinComposerToKeyboard();
  }

  /**
   * 键盘弹起后由谁摆弹层，取决于「哪一个视口真的变了」，而不是浏览器版本：
   * iOS PWA / Android WebView 会缩布局视口，Safari 标签页只缩视觉视口，宿主还可能已经
   * 自己改过 iframe 盒子。三套模型里补错一次（补两遍），输入框和光标就分处两套坐标，
   * 用户看到的就是「点这儿、光标在那儿」。
   */
  #bindKeyboardPin(): void {
    if (this.#keyboardPinBound || this.#hostViewportManaged || !this.#options.embedded || !window.visualViewport) {
      return;
    }
    this.#keyboardPinBound = true;
    const pin = () => this.#pinComposerToKeyboard();
    window.visualViewport.addEventListener('resize', pin);
    window.visualViewport.addEventListener('scroll', pin);
    window.addEventListener('scroll', pin);
    const pending = new Set<number>();
    const later = (delay: number) => {
      const timer = window.setTimeout(() => {
        pending.delete(timer);
        pin();
      }, delay);
      pending.add(timer);
    };
    // 键盘动画晚于 focus，顶层页面在动画结束后重新对齐。
    const focusIn = () => {
      pin();
      later(80);
      later(320);
    };
    const focusOut = () => later(80);
    window.addEventListener('focusin', focusIn);
    window.addEventListener('focusout', focusOut);
    this.#stopKeyboardPin = () => {
      window.visualViewport?.removeEventListener('resize', pin);
      window.visualViewport?.removeEventListener('scroll', pin);
      window.removeEventListener('scroll', pin);
      window.removeEventListener('focusin', focusIn);
      window.removeEventListener('focusout', focusOut);
      for (const timer of pending) window.clearTimeout(timer);
      pending.clear();
    };
    pin();
  }

  #pinComposerToKeyboard(): void {
    const panel = this.#root.querySelector('.rd-panel') as HTMLElement | null;
    if (!panel || panel.hidden) return;
    if (this.#hostFrame) {
      const frame = this.#hostFrame;
      const vv = window.visualViewport;
      const localVisible = vv && vv.height > 0 && Math.abs(vv.scale - 1) < 0.01;
      const top = localVisible ? Math.max(frame.top, vv.offsetTop) : frame.top;
      const bottom = localVisible
        ? Math.min(frame.top + frame.height, vv.offsetTop + vv.height)
        : frame.top + frame.height;
      // 两个可视区取交集，不能把两边的键盘高度相加。
      if (bottom <= top) return;
      const keyboardOpen = frame.keyboardOpen ||
        !!(localVisible && window.innerHeight - vv.height > 120);
      this.#applyPanelBox(panel, `${bottom - top}px`, top, keyboardOpen);
      // iOS 聚焦时可能把框内文档滚走，面板坐标按 0 滚动算。
      if (window.scrollY !== 0) window.scrollTo(0, 0);
      return;
    }
    // 宿主消息可能早于 iframe 布局。盒子随后变矮时再交出去，避免一直按旧的可视区缩。
    if (this.#hostWantsKeyboard && !this.#hostViewportManaged && this.#hostBoxIsShort()) {
      this.#reconcileHostViewport();
      return;
    }
    if (this.#hostViewportManaged) {
      // 外层已缩到键盘上沿，不能再用 iframe 内尚未同步的 visualViewport 缩第二次。
      this.#applyPanelBox(panel, '100%', 0, this.#hostKeyboardOpen);
      return;
    }
    if (!this.#baselineHeight) {
      this.#baselineHeight = window.innerHeight;
    } else if (window.innerHeight > this.#baselineHeight) {
      this.#baselineHeight = window.innerHeight;
    }
    const vv = window.visualViewport;
    const plan = keyboardViewportPlan({
      baselineHeight: this.#baselineHeight,
      innerHeight: window.innerHeight,
      visualHeight: vv ? vv.height : 0,
      visualOffsetTop: vv ? vv.offsetTop : 0,
      scale: vv ? vv.scale : 1,
    });
    switch (plan.mode) {
      case 'host':
        this.#applyPanelBox(panel, '100%', 0, this.#hostKeyboardOpen);
        return;
      case 'none':
        return;
      case 'zoom':
        // 页面被用户放大：面板保持布局尺寸，跟着视觉视口缩只会更错。
        this.#applyPanelBox(panel, '100%', 0, false);
        return;
      case 'layout':
        // 布局视口已经随键盘缩小，面板填满容器就位，键盘盖住的部分由浏览器自己裁。
        this.#applyPanelBox(panel, '100%', 0, plan.keyboardOpen);
        return;
      case 'visual':
        this.#applyPanelBox(panel, `${plan.height}px`, plan.top, plan.keyboardOpen);
        if (window.scrollY !== 0) {
          window.scrollTo(0, 0);
        }
        return;
    }
  }

  /**
   * 只改盒子，绝不用 transform：变换会把 WebKit 绘制光标的坐标系和控件本身拉开，
   * 而且键盘动画期间每帧更新一次位移，光标就跟着一跳一跳。
   */
  #applyPanelBox(panel: HTMLElement, height: string, top: number, keyboardOpen: boolean): void {
    const key = `${height}|${top}|${keyboardOpen}`;
    const changed = key !== this.#lastPanelBox;
    this.#lastPanelBox = key;
    panel.style.top = `${top}px`;
    panel.style.bottom = height === '100%' ? '0px' : 'auto';
    panel.style.height = height;
    panel.style.transform = '';
    // 键盘盖住底边时不再留 Home 条，否则输入栏会悬在键盘上方一截。
    panel.classList.toggle('is-keyboard', keyboardOpen);
    if (changed) {
      this.#scheduleCaretReseat();
    }
  }

  /**
   * 键盘动画里 WKWebView 会留着一张旧的 caret 矩形：盒子已经换了位置，光标却不重画，
   * 看起来就是「光标悬在原来的地方」。把当前光标原地重设一次是最轻的强制重绘——
   * 不动文字、不改变选区起止，只是让内核重新算一次光标位置。
   */
  #scheduleCaretReseat(): void {
    if (this.#caretReseatTimer) {
      window.clearTimeout(this.#caretReseatTimer);
    }
    this.#caretReseatTimer = window.setTimeout(() => {
      this.#caretReseatTimer = undefined;
      const input = this.#input;
      // 输入框在组件的 ShadowRoot 内；document.activeElement 只会得到组件宿主。
      if (!input || this.#composing || this.#root.activeElement !== input) {
        return;
      }
      const start = input.selectionStart;
      const end = input.selectionEnd;
      // 组字中和有选区时都不碰：前者会打断中文输入，后者会把选中范围收成光标。
      if (start === null || end === null || start !== end) {
        return;
      }
      try {
        input.setSelectionRange(start, end);
      } catch {
        // type=search 等类型可能不支持 setSelectionRange，忽略即可。
      }
    }, 160);
  }

  /**
   * 嵌入宿主页面时最容易丢松手事件：切后台、原生授权框、宿主重排 iframe 都可能让
   * touchend/touchcancel 永远送不回来。页面一离开视野就先收尾，回到前台还能正常再按。
   */
  #bindHoldSafety(): void {
    if (this.#holdSafetyBound) {
      return;
    }
    this.#holdSafetyBound = true;
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'hidden') this.#releaseStuckHold();
    });
    window.addEventListener('pagehide', () => this.#releaseStuckHold());
  }

  #buildLauncher(): void {
    const slot = this.#root.querySelector('.rd-launcher-slot');
    if (!slot || this.#options.embedded || this.#options.launcher === 'none') {
      return;
    }
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'rd-launcher';
    button.setAttribute('aria-label', this.#options.title);
    button.innerHTML = `<span class="rd-launcher-icon">${this.#options.logoUrl ? `<img class="rd-launcher-logo" src="${escapeAttr(this.#options.logoUrl)}" alt="">` : ICONS.chat}</span><span class="rd-launcher-label">${escapeHtml(this.#options.title)}</span><span class="rd-launcher-badge" hidden>0</span>`;
    button.addEventListener('click', () => this.#handlers.onToggle());
    slot.appendChild(button);
    this.#launcher = button;
  }

  #buildPanel(): void {
    const slot = this.#root.querySelector('.rd-panel-slot');
    if (!slot) {
      return;
    }
    // 面板刚建时键盘还没弹起，先记下「满高」是多少，后面就靠它判断键盘到底改了哪一层。
    if (!this.#baselineHeight) {
      this.#baselineHeight = window.innerHeight;
    }
    const panel = document.createElement('section');
    // PC 后台嵌在自己的页签里：铺满内容区，不画手机浮窗，也没有可返回的上一页。
    const desktopEmbed = this.#options.embedded && this.#options.source === 'PC';
    panel.className = `rd-panel${this.#options.embedded ? ' is-embedded' : ''}${desktopEmbed ? ' is-desktop' : ''}`;
    panel.classList.toggle('is-keenchat-support', this.#officialSupport);
    panel.setAttribute('role', this.#options.embedded ? 'region' : 'dialog');
    panel.setAttribute('aria-label', this.#resolvedTitle());
    panel.hidden = true;
    const s = widgetStrings(this.#lang);
    const subtitleText = this.#resolvedSubtitle();
    const inputPlaceholder = this.#resolvedPlaceholder();
    const windowControls = desktopEmbed
      ? ''
      : this.#options.embedded
        ? `<button type="button" class="rd-icon rd-page-back" title="${escapeAttr(s.back)}" aria-label="${escapeAttr(s.back)}">${ICONS.back}</button>`
        : `<button type="button" class="rd-icon rd-minimize" title="${escapeAttr(s.minimize)}" aria-label="${escapeAttr(s.minimize)}">${ICONS.minimize}</button><button type="button" class="rd-icon rd-close" title="${escapeAttr(s.close)}" aria-label="${escapeAttr(s.close)}">${ICONS.close}</button>`;
/** 渲染指定 6 语种对应的 24x18 彩色国旗 SVG 徽标（无 clipPath ID）。 */
function widgetFlagSvg(lang: WidgetLang): string {
  switch (lang) {
    case 'zh':
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#DE2910"/><g fill="#FFDE00"><polygon points="5.2,2.8 5.85,4.8 7.95,4.8 6.25,6.05 6.9,8.05 5.2,6.8 3.5,8.05 4.15,6.05 2.45,4.8 4.55,4.8"/><circle cx="9.6" cy="2.6" r="0.8"/><circle cx="11.1" cy="4.3" r="0.8"/><circle cx="11.1" cy="6.6" r="0.8"/><circle cx="9.6" cy="8.3" r="0.8"/></g></svg>';
    case 'es':
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#AA151B"/><rect y="4.5" width="24" height="9" fill="#F1BF00"/><rect x="5" y="7" width="3" height="4" rx="0.8" fill="#AA151B"/></svg>';
    case 'ja':
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><circle cx="12" cy="9" r="4.8" fill="#BC002D"/></svg>';
    case 'ko':
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><circle cx="12" cy="9" r="4.2" fill="#CD2E3A"/><path d="M7.8,9 A4.2,4.2 0 0,0 16.2,9 A2.1,2.1 0 0,0 12,9 A2.1,2.1 0 0,1 7.8,9 Z" fill="#0047A0"/><g stroke="#111827" stroke-width="1" stroke-linecap="round"><line x1="4" y1="3.8" x2="6.6" y2="5.4"/><line x1="3.3" y1="5.2" x2="5.9" y2="6.8"/><line x1="17.4" y1="5.4" x2="20" y2="3.8"/><line x1="18.1" y1="6.8" x2="20.7" y2="5.2"/><line x1="3.3" y1="12.8" x2="5.9" y2="11.2"/><line x1="4" y1="14.2" x2="6.6" y2="12.6"/><line x1="18.1" y1="11.2" x2="20.7" y2="12.8"/><line x1="17.4" y1="12.6" x2="20" y2="14.2"/></g></svg>';
    case 'pt':
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#009C3B"/><polygon points="12,2.4 21.2,9 12,15.6 2.8,9" fill="#FFDF00"/><circle cx="12" cy="9" r="3.4" fill="#002776"/><path d="M8.9,8.4 Q12,7.2 15.1,9.5" fill="none" stroke="#FFFFFF" stroke-width="0.9"/></svg>';
    case 'en':
    default:
      return '<svg class="ks-lang-flag" viewBox="0 0 24 18" aria-hidden="true"><rect width="24" height="18" rx="2.5" fill="#FFFFFF"/><g fill="#B22234"><rect y="0" width="24" height="1.5"/><rect y="2.8" width="24" height="1.4"/><rect y="5.6" width="24" height="1.4"/><rect y="8.4" width="24" height="1.4"/><rect y="11.2" width="24" height="1.4"/><rect y="14.0" width="24" height="1.4"/><rect y="16.6" width="24" height="1.4"/></g><rect width="10.8" height="9.8" rx="1.2" fill="#3C3B6E"/><g fill="#FFFFFF"><circle cx="2.2" cy="2.1" r="0.65"/><circle cx="4.6" cy="2.1" r="0.65"/><circle cx="7.0" cy="2.1" r="0.65"/><circle cx="9.2" cy="2.1" r="0.65"/><circle cx="3.4" cy="4.0" r="0.65"/><circle cx="5.8" cy="4.0" r="0.65"/><circle cx="8.1" cy="4.0" r="0.65"/><circle cx="2.2" cy="5.9" r="0.65"/><circle cx="4.6" cy="5.9" r="0.65"/><circle cx="7.0" cy="5.9" r="0.65"/><circle cx="9.2" cy="5.9" r="0.65"/><circle cx="3.4" cy="7.8" r="0.65"/><circle cx="5.8" cy="7.8" r="0.65"/><circle cx="8.1" cy="7.8" r="0.65"/></g></svg>';
  }
}

    const langFlag = widgetFlagSvg(this.#lang);
    const langTriggerText = WIDGET_LANGS.find((item) => item.code === this.#lang)?.label ?? 'English';
    const langMenuItems = WIDGET_LANGS.map((item) => {
      const active = item.code === this.#lang;
      const sub = getWidgetLangSubLabel(item.code, this.#lang);
      const subHtml = sub ? `<span class="rd-lang-sub">${escapeHtml(sub)}</span>` : '';
      return `<button type="button" class="rd-lang-item${active ? ' is-active' : ''}" role="menuitemradio" aria-checked="${active ? 'true' : 'false'}" data-lang-opt="${item.code}"><span class="rd-lang-left">${widgetFlagSvg(item.code)}<span>${escapeHtml(item.label)}</span>${subHtml}</span><span class="rd-lang-check" aria-hidden="true">✓</span></button>`;
    }).join('');
    /**
     * 渲染客服面板主体结构：顶部渐变栏集成搜索与 6 语种国旗切换器，底部为双层输入卡片与悬浮表情面板。
     */
    panel.innerHTML = `
      <header class="rd-header">
        <div class="rd-header-main">
          <span class="rd-avatar">${this.#brandImg('header')}</span>
          <div class="rd-heading">
            <div class="rd-title-row">
              <strong>${escapeHtml(this.#windowTitle())}</strong>
              <span class="rd-ai-pill" hidden>AI+</span>
            </div>
            <span class="rd-service-subtitle">${escapeHtml(subtitleText)}</span>
            <span class="rd-subtitle"></span>
          </div>
        </div>
        <div class="rd-header-actions">
          <button type="button" class="rd-icon rd-history" title="${escapeAttr(s.history)}" aria-label="${escapeAttr(s.history)}">${ICONS.search}</button>
          <div class="rd-lang-dd">
            <button type="button" class="rd-lang-toggle" title="${escapeAttr(s.langToggleTitle)}" aria-label="${escapeAttr(s.langToggleTitle)}" aria-haspopup="menu" aria-expanded="false">${langFlag}<span>${escapeHtml(langTriggerText)}</span><span class="rd-lang-chev" aria-hidden="true">▾</span></button>
            <div class="rd-lang-menu" role="menu" hidden>${langMenuItems}</div>
          </div>
          <button type="button" class="rd-icon rd-back" title="${escapeAttr(s.backToList)}" hidden>${ICONS.back}</button>
          ${windowControls}
        </div>
      </header>
      <div class="rd-searchbar" hidden>
        <input type="search" class="rd-search-input" placeholder="${escapeAttr(s.searchPlaceholder)}" maxlength="64">
        <button type="button" class="rd-icon rd-search-close" title="${escapeAttr(s.closeSearch)}">${ICONS.close}</button>
      </div>
      <div class="rd-body">
        <div class="rd-list" hidden></div>
        <div class="rd-thread">
          <div class="rd-pinned" hidden></div>
          <div class="rd-messages" role="log" aria-live="polite"></div>
          <div class="rd-results" hidden></div>
          <div class="rd-voice-mask" hidden>
            <div class="rd-voice-card">
              <div class="rd-voice-waves" aria-hidden="true"><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i></div>
              <span class="rd-voice-cancel" hidden>${ICONS.close}</span>
              <b class="rd-voice-count" hidden>10</b>
            </div>
            <p class="rd-voice-tip">${escapeHtml(s.swipeUpCancel)}</p>
          </div>
        </div>
        <div class="rd-ticket-view" hidden></div>
      </div>
      <div class="rd-typing" hidden><span></span><span></span><span></span><em>${escapeHtml(s.typing)}</em></div>
      <div class="rd-waiting" hidden aria-live="polite"></div>
      <div class="rd-ended" hidden></div>
      <div class="rd-offline-bar" hidden></div>
      <form class="rd-composer">
        <div class="rd-reply" hidden>
          <span class="rd-reply-icon">${ICONS.quote}</span>
          <span class="rd-reply-body"><strong></strong><small></small></span>
          <button type="button" class="rd-icon rd-reply-close" title="${escapeAttr(s.cancelQuote)}">${ICONS.close}</button>
        </div>
        <div class="rd-emojis" role="dialog" aria-label="${escapeAttr(s.emojiPickerLabel)}" hidden>
          <div class="rd-emoji-head">
            <span>😊 ${escapeHtml(s.emojiPopoverTitle)}</span>
            <small>${escapeHtml(s.emojiClickHint)}</small>
          </div>
          <div class="rd-emoji-frequent">
            <span class="rd-emoji-freq-label">${escapeHtml(s.emojiFrequentLabel)}</span>
            <div class="rd-emoji-freq-row">
              <button type="button" class="rd-emoji" aria-label="😀">😀</button><button type="button" class="rd-emoji" aria-label="😊">😊</button><button type="button" class="rd-emoji" aria-label="😂">😂</button><button type="button" class="rd-emoji" aria-label="👍">👍</button><button type="button" class="rd-emoji" aria-label="🙏">🙏</button><button type="button" class="rd-emoji" aria-label="❤️">❤️</button><button type="button" class="rd-emoji" aria-label="🎉">🎉</button><button type="button" class="rd-emoji" aria-label="🚀">🚀</button>
            </div>
          </div>
          <div class="rd-emoji-tabs" role="tablist" aria-label="${escapeAttr(s.emojiCategoriesLabel)}"><button type="button" role="tab" aria-selected="true" data-emoji-category="0">${escapeHtml(s.emojiCatSmileys)}</button><button type="button" role="tab" aria-selected="false" data-emoji-category="2">${escapeHtml(s.emojiCatGestures)}</button><button type="button" role="tab" aria-selected="false" data-emoji-category="1">${escapeHtml(s.emojiCatMood)}</button><button type="button" role="tab" aria-selected="false" data-emoji-category="3">${escapeHtml(s.emojiCatDaily)}</button></div>
          <div class="rd-emoji-grid" data-emoji-group="0"><button type="button" class="rd-emoji" aria-label="😀">😀</button><button type="button" class="rd-emoji" aria-label="😃">😃</button><button type="button" class="rd-emoji" aria-label="😄">😄</button><button type="button" class="rd-emoji" aria-label="😁">😁</button><button type="button" class="rd-emoji" aria-label="😆">😆</button><button type="button" class="rd-emoji" aria-label="😅">😅</button><button type="button" class="rd-emoji" aria-label="😂">😂</button><button type="button" class="rd-emoji" aria-label="🤣">🤣</button><button type="button" class="rd-emoji" aria-label="😊">😊</button><button type="button" class="rd-emoji" aria-label="🙂">🙂</button><button type="button" class="rd-emoji" aria-label="🙃">🙃</button><button type="button" class="rd-emoji" aria-label="😉">😉</button><button type="button" class="rd-emoji" aria-label="😌">😌</button><button type="button" class="rd-emoji" aria-label="😍">😍</button><button type="button" class="rd-emoji" aria-label="🥰">🥰</button><button type="button" class="rd-emoji" aria-label="😘">😘</button><button type="button" class="rd-emoji" aria-label="😋">😋</button><button type="button" class="rd-emoji" aria-label="😛">😛</button><button type="button" class="rd-emoji" aria-label="😜">😜</button><button type="button" class="rd-emoji" aria-label="🤪">🤪</button><button type="button" class="rd-emoji" aria-label="🤔">🤔</button><button type="button" class="rd-emoji" aria-label="🤭">🤭</button><button type="button" class="rd-emoji" aria-label="🤫">🤫</button><button type="button" class="rd-emoji" aria-label="🫡">🫡</button></div>
          <div class="rd-emoji-grid" data-emoji-group="1" hidden><button type="button" class="rd-emoji" aria-label="😎">😎</button><button type="button" class="rd-emoji" aria-label="🤩">🤩</button><button type="button" class="rd-emoji" aria-label="🥳">🥳</button><button type="button" class="rd-emoji" aria-label="😏">😏</button><button type="button" class="rd-emoji" aria-label="😒">😒</button><button type="button" class="rd-emoji" aria-label="😔">😔</button><button type="button" class="rd-emoji" aria-label="😢">😢</button><button type="button" class="rd-emoji" aria-label="😭">😭</button><button type="button" class="rd-emoji" aria-label="😤">😤</button><button type="button" class="rd-emoji" aria-label="😠">😠</button><button type="button" class="rd-emoji" aria-label="😡">😡</button><button type="button" class="rd-emoji" aria-label="🤯">🤯</button><button type="button" class="rd-emoji" aria-label="😳">😳</button><button type="button" class="rd-emoji" aria-label="🥺">🥺</button><button type="button" class="rd-emoji" aria-label="😱">😱</button><button type="button" class="rd-emoji" aria-label="😨">😨</button><button type="button" class="rd-emoji" aria-label="😰">😰</button><button type="button" class="rd-emoji" aria-label="😥">😥</button><button type="button" class="rd-emoji" aria-label="😓">😓</button><button type="button" class="rd-emoji" aria-label="🤗">🤗</button><button type="button" class="rd-emoji" aria-label="🥱">🥱</button><button type="button" class="rd-emoji" aria-label="😴">😴</button><button type="button" class="rd-emoji" aria-label="😷">😷</button><button type="button" class="rd-emoji" aria-label="🤒">🤒</button></div>
          <div class="rd-emoji-grid" data-emoji-group="2" hidden><button type="button" class="rd-emoji" aria-label="👍">👍</button><button type="button" class="rd-emoji" aria-label="👎">👎</button><button type="button" class="rd-emoji" aria-label="👏">👏</button><button type="button" class="rd-emoji" aria-label="🙌">🙌</button><button type="button" class="rd-emoji" aria-label="👐">👐</button><button type="button" class="rd-emoji" aria-label="🤝">🤝</button><button type="button" class="rd-emoji" aria-label="🙏">🙏</button><button type="button" class="rd-emoji" aria-label="💪">💪</button><button type="button" class="rd-emoji" aria-label="👌">👌</button><button type="button" class="rd-emoji" aria-label="✌️">✌️</button><button type="button" class="rd-emoji" aria-label="🤞">🤞</button><button type="button" class="rd-emoji" aria-label="🤟">🤟</button><button type="button" class="rd-emoji" aria-label="🤘">🤘</button><button type="button" class="rd-emoji" aria-label="🤙">🤙</button><button type="button" class="rd-emoji" aria-label="👋">👋</button><button type="button" class="rd-emoji" aria-label="🤚">🤚</button><button type="button" class="rd-emoji" aria-label="✋">✋</button><button type="button" class="rd-emoji" aria-label="🖐️">🖐️</button><button type="button" class="rd-emoji" aria-label="👊">👊</button><button type="button" class="rd-emoji" aria-label="✊">✊</button><button type="button" class="rd-emoji" aria-label="🤛">🤛</button><button type="button" class="rd-emoji" aria-label="🤜">🤜</button><button type="button" class="rd-emoji" aria-label="🙋">🙋</button><button type="button" class="rd-emoji" aria-label="🫶">🫶</button></div>
          <div class="rd-emoji-grid" data-emoji-group="3" hidden><button type="button" class="rd-emoji" aria-label="❤️">❤️</button><button type="button" class="rd-emoji" aria-label="🧡">🧡</button><button type="button" class="rd-emoji" aria-label="💛">💛</button><button type="button" class="rd-emoji" aria-label="💚">💚</button><button type="button" class="rd-emoji" aria-label="💙">💙</button><button type="button" class="rd-emoji" aria-label="💜">💜</button><button type="button" class="rd-emoji" aria-label="🖤">🖤</button><button type="button" class="rd-emoji" aria-label="🤍">🤍</button><button type="button" class="rd-emoji" aria-label="💕">💕</button><button type="button" class="rd-emoji" aria-label="💖">💖</button><button type="button" class="rd-emoji" aria-label="💯">💯</button><button type="button" class="rd-emoji" aria-label="✅">✅</button><button type="button" class="rd-emoji" aria-label="🎉">🎉</button><button type="button" class="rd-emoji" aria-label="🎊">🎊</button><button type="button" class="rd-emoji" aria-label="🎁">🎁</button><button type="button" class="rd-emoji" aria-label="🌹">🌹</button><button type="button" class="rd-emoji" aria-label="🌸">🌸</button><button type="button" class="rd-emoji" aria-label="☀️">☀️</button><button type="button" class="rd-emoji" aria-label="🌈">🌈</button><button type="button" class="rd-emoji" aria-label="⭐">⭐</button><button type="button" class="rd-emoji" aria-label="🔥">🔥</button><button type="button" class="rd-emoji" aria-label="☕">☕</button><button type="button" class="rd-emoji" aria-label="🍰">🍰</button><button type="button" class="rd-emoji" aria-label="🎈">🎈</button></div>
        </div>
        <div class="rd-composer-card">
          <div class="rd-composer-top">
            <textarea class="rd-input" rows="1" placeholder="${escapeAttr(inputPlaceholder)}" maxlength="4000"></textarea>
            <button type="button" class="rd-hold" hidden aria-live="polite" aria-label="${escapeAttr(s.holdToTalk)}">${escapeHtml(s.holdToTalk)}</button>
          </div>
          <div class="rd-composer-bar">
            <div class="rd-composer-tools">
              <button type="button" class="rd-tool-btn rd-emoji-toggle" title="${escapeAttr(s.emoji)}" aria-label="${escapeAttr(s.emoji)}" aria-expanded="false">${ICONS.smile}</button>
              <button type="button" class="rd-tool-btn" data-picker="image" title="${escapeAttr(s.image)}" aria-label="${escapeAttr(s.image)}">${ICONS.image}</button>
              <button type="button" class="rd-tool-btn" data-picker="file" title="${escapeAttr(s.file)}" aria-label="${escapeAttr(s.file)}">${ICONS.clip}</button>
              <button type="button" class="rd-tool-btn rd-mic" title="${escapeAttr(s.voice)}" aria-label="${escapeAttr(s.voice)}" aria-pressed="false">${ICONS.mic}</button>
            </div>
            <button type="submit" class="rd-send" title="${escapeAttr(s.send)}" aria-label="${escapeAttr(s.send)}" disabled><span>${escapeHtml(s.send)}</span></button>
          </div>
        </div>
        <div class="rd-upload-status" role="status" hidden></div>
        <input type="file" class="rd-upload-input" data-kind="file" multiple hidden>
        <input type="file" class="rd-upload-input" data-kind="image" accept="image/*" multiple hidden>
        <input type="file" class="rd-upload-input" data-kind="camera" accept="image/*" capture="environment" hidden>
        ${!this.#options.hidePoweredBy && !this.#options.embedded ? `<div class="rd-powered"><a href="${escapeAttr(this.#options.poweredByUrl || 'https://kitspry.com/keenchat/')}" target="_blank" rel="noopener noreferrer">⚡ ${escapeHtml(s.poweredByPrefix)} <b>${escapeHtml(s.brandName)}</b></a></div>` : ''}
      </form>
      <div class="rd-voice-toast" hidden role="status"><b>!</b><span></span></div>
      <div class="rd-msg-menu" hidden role="menu" aria-label="${escapeAttr(s.messageActions)}">
        <button type="button" role="menuitem" data-msg-action="copy">${escapeHtml(s.copy)}</button>
        <button type="button" role="menuitem" data-msg-action="quote">${escapeHtml(s.quote)}</button>
      </div>
      <div class="rd-lightbox" hidden role="dialog" aria-modal="true" aria-label="${escapeAttr(s.viewImage)}">
        <div class="rd-lightbox-toolbar">
          <a class="rd-lightbox-download" href="#" download target="_blank" rel="noopener noreferrer">${escapeHtml(s.download)}</a>
          <button type="button" class="rd-lightbox-close" title="${escapeAttr(s.close)}" aria-label="${escapeAttr(s.close)}">${ICONS.close}</button>
        </div>
        <img class="rd-lightbox-img" alt="">
      </div>`;

    this.#composer = panel.querySelector('.rd-composer') as HTMLFormElement;
    this.#lightbox = panel.querySelector('.rd-lightbox') as HTMLDivElement;
    this.#lightboxImage = panel.querySelector('.rd-lightbox-img') as HTMLImageElement;
    this.#lightboxDownload = panel.querySelector('.rd-lightbox-download') as HTMLAnchorElement;
    this.#msgMenu = panel.querySelector('.rd-msg-menu') as HTMLDivElement;
    this.#lightbox.querySelector('.rd-lightbox-close')?.addEventListener('click', (event) => {
      event.stopPropagation();
      this.#closeLightbox();
    });
    // 点遮罩关闭；点图片本身不关闭，方便看细节。
    this.#lightbox.addEventListener('click', (event) => {
      if (event.target === this.#lightbox) {
        this.#closeLightbox();
      }
    });
    this.#msgMenu.querySelectorAll<HTMLButtonElement>('[data-msg-action]').forEach((button) => {
      button.addEventListener('click', () => {
        const action = button.dataset.msgAction;
        const id = this.#msgMenuTargetId;
        this.#hideMsgMenu();
        if (!id || !action) {
          return;
        }
        if (action === 'quote') {
          this.#handlers.onQuote(id);
          return;
        }
        if (action === 'copy') {
          void this.#copyMessage(id);
        }
      });
    });
    panel.addEventListener('pointerdown', (event) => {
      const target = event.target as Node | null;
      if (this.#msgMenu && !this.#msgMenu.hidden && target && !this.#msgMenu.contains(target)) {
        this.#hideMsgMenu();
      }
    });
    this.#input = panel.querySelector('.rd-input') as HTMLTextAreaElement;
    this.#messagesNode = panel.querySelector('.rd-messages') as HTMLDivElement;
    this.#typingNode = panel.querySelector('.rd-typing') as HTMLDivElement;
    this.#waitingNode = panel.querySelector('.rd-waiting') as HTMLDivElement;
    this.#endedNode = panel.querySelector('.rd-ended') as HTMLDivElement;
    this.#offlineBar = panel.querySelector('.rd-offline-bar') as HTMLDivElement;
    this.#ticketView = panel.querySelector('.rd-ticket-view') as HTMLDivElement;
    this.#ticketRenderKey = '';
    this.#listNode = panel.querySelector('.rd-list') as HTMLDivElement;
    this.#replyBar = panel.querySelector('.rd-reply') as HTMLDivElement;
    this.#searchBar = panel.querySelector('.rd-searchbar') as HTMLDivElement;
    this.#searchInput = panel.querySelector('.rd-search-input') as HTMLInputElement;
    this.#resultsNode = panel.querySelector('.rd-results') as HTMLDivElement;
    this.#pinnedBar = panel.querySelector('.rd-pinned') as HTMLDivElement;
    this.#holdButton = panel.querySelector('.rd-hold') as HTMLButtonElement;
    this.#voiceMask = panel.querySelector('.rd-voice-mask') as HTMLDivElement;
    this.#voiceToast = panel.querySelector('.rd-voice-toast') as HTMLDivElement;

    this.#emojiNode = panel.querySelector('.rd-emojis') as HTMLDivElement;
    const emojiToggle = panel.querySelector('.rd-emoji-toggle') as HTMLButtonElement;
    /** 收起悬浮表情面板并同步触发按钮状态。 */
    const closePanels = () => {
      this.#emojiNode!.hidden = true;
      emojiToggle.setAttribute('aria-expanded', 'false');
    };
    /** 点击消息区空白处自动收起悬浮表情面板。 */
    const thread = panel.querySelector('.rd-thread') as HTMLDivElement;
    thread.addEventListener('pointerdown', () => {
      if (this.#emojiNode!.hidden) return;
      closePanels();
    });
    // 防止触屏点击工具按钮时抢占焦点导致软键盘闪烁。
    [emojiToggle, panel.querySelector('.rd-mic') as HTMLButtonElement].forEach(button => button.addEventListener('pointerdown', event => event.preventDefault()));
    panel.querySelectorAll<HTMLButtonElement>('[data-emoji-category]').forEach(button => {
      button.addEventListener('pointerdown', event => event.preventDefault());
      button.addEventListener('click', () => {
        panel.querySelectorAll<HTMLButtonElement>('[data-emoji-category]').forEach(tab => tab.setAttribute('aria-selected', String(tab === button)));
        panel.querySelectorAll<HTMLElement>('[data-emoji-group]').forEach(group => { group.hidden = group.dataset.emojiGroup !== button.dataset.emojiCategory; });
      });
    });
    /** 点击表情图标直接切换悬浮表情面板显示状态，并同步更新定位高度变量。 */
    emojiToggle.addEventListener('click', () => {
      if (this.#voiceMode) this.#setVoiceMode(false);
      const open = this.#emojiNode!.hidden;
      if (open) {
        this.#input?.blur();
        this.#syncComposerHeight();
      }
      closePanels();
      this.#emojiNode!.hidden = !open;
      emojiToggle.setAttribute('aria-expanded', String(open));
    });
    panel.querySelectorAll<HTMLButtonElement>('[data-picker]').forEach(button => button.addEventListener('click', () => {
      closePanels();
      const picker = panel.querySelector<HTMLInputElement>(`input[data-kind="${button.dataset.picker}"]`);
      picker?.click();
    }));
    panel.querySelectorAll<HTMLInputElement>('.rd-upload-input').forEach(fileInput => fileInput.addEventListener('change', () => {
      if (fileInput.files?.length) {
        this.#handlers.onFiles(fileInput.files);
        closePanels();
      }
      fileInput.value = '';
    }));
    panel.querySelector('.rd-history')?.addEventListener('click', () => {
      closePanels();
      this.#searchOpen = true;
      this.#syncSearchBar();
      if (this.#lastSnapshot) this.#renderResults(this.#lastSnapshot);
      this.#searchInput?.focus();
    });
    panel.querySelectorAll<HTMLButtonElement>('.rd-emoji').forEach(button => button.addEventListener('click', () => {
      const input = this.#input!;
      // 在当前光标位置插入表情，保留已输入的咨询文本。
      const emoji = button.textContent ?? '';
      if (input.value.length - (input.selectionEnd - input.selectionStart) + emoji.length > input.maxLength) return;
      input.setRangeText(emoji, input.selectionStart, input.selectionEnd, 'end');
      input.dispatchEvent(new Event('input', { bubbles: true }));
    }));
    this.#input.addEventListener('focus', closePanels);
    this.#input.addEventListener('compositionstart', () => {
      this.#composing = true;
    });
    this.#input.addEventListener('compositionend', () => {
      this.#composing = false;
    });
    this.#bindKeyboardPin();
    this.#bindHoldSafety();

    this.#composer.addEventListener('submit', (event) => {
      event.preventDefault();
      const text = this.#input?.value ?? '';
      if (!text.trim()) {
        return;
      }
      this.#handlers.onSend(text);
      closePanels();
      if (this.#input) {
        this.#input.value = '';
        this.#autoGrow();
        this.#syncSendButton();
        this.#handlers.onTyping('');
      }
    });
    this.#input.addEventListener('input', () => {
      this.#autoGrow();
      this.#syncSendButton();
      this.#handlers.onTyping(this.#input?.value ?? '');
    });
    this.#input.addEventListener('keydown', (event) => {
      // 移动端软键盘 Enter 默认换行，桌面端 Enter 发送（Shift+Enter 换行）。
      const coarse = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;
      if (event.key === 'Enter' && !event.shiftKey && !event.isComposing && !coarse) {
        event.preventDefault();
        this.#composer?.requestSubmit();
      }
      if (event.key === 'Escape') {
        if (!this.#lightbox?.hidden) {
          this.#closeLightbox();
          return;
        }
        if (!this.#msgMenu?.hidden) {
          this.#hideMsgMenu();
          return;
        }
        if (!this.#emojiNode?.hidden) {
          closePanels();
          return;
        }
        if (!this.#replyBar?.hidden) {
          this.#handlers.onClearQuote();
        }
      }
    });
    // 剪贴板里的截图直接发出去，少走一遍「更多 → 图片」。
    this.#input.addEventListener('paste', (event) => {
      const files = event.clipboardData?.files;
      if (!files?.length) {
        return;
      }
      const images = Array.from(files).filter((file) => file.type.startsWith('image/'));
      if (!images.length) {
        return;
      }
      event.preventDefault();
      const transfer = new DataTransfer();
      images.forEach((file) => transfer.items.add(file));
      this.#handlers.onFiles(transfer.files);
    });
    (panel.querySelector('.rd-reply-close') as HTMLButtonElement).addEventListener('click', () =>
      this.#handlers.onClearQuote(),
    );

    // 点麦克风切到「按住 说话」；按住录音，松开发送，上滑取消。
    const mic = panel.querySelector('.rd-mic') as HTMLButtonElement;
    const hold = this.#holdButton as HTMLButtonElement;
    mic.hidden = false;
    mic.addEventListener('click', () => {
      if (this.#recording || this.#requestingMicrophone || this.#fingerDown) return;
      if (!this.#voiceMode && !this.#canRecord()) {
        this.#flashRecordingError(widgetStrings(this.#lang).micNotSupported);
        return;
      }
      const next = !this.#voiceMode;
      if (next) {
        closePanels();
        this.#input?.blur();
      }
      this.#setVoiceMode(next);
      if (!next) this.#input?.focus();
    });
    // 安卓 WebView 里只在 pointerdown 上 preventDefault，系统仍把按住当成滑动并立刻 pointercancel，
    // 按钮来不及变色。触摸必须在 touchstart 上取消默认行为；鼠标继续走指针。
    hold.addEventListener('pointerdown', (event) => {
      if (event.pointerType === 'touch') return;
      if (event.button !== 0) return;
      event.preventDefault();
      closePanels();
      this.#beginHold(event.pointerId, event.clientY, 'mouse');
    });
    hold.addEventListener('contextmenu', (event) => event.preventDefault());
    hold.addEventListener('pointermove', (event) => {
      if (event.pointerType === 'touch') return;
      this.#moveHold(event);
    });
    hold.addEventListener('pointerup', (event) => {
      if (event.pointerType === 'touch') return;
      this.#finishHold(event.pointerId, false);
    });
    hold.addEventListener('pointercancel', (event) => {
      if (event.pointerType === 'touch') return;
      this.#finishHold(event.pointerId, true);
    });
    hold.addEventListener('touchstart', (event) => {
      const decision = holdTouchDecision(this.#fingerDown, event.touches.length, event.changedTouches.length);
      if (decision === 'ignore') return;
      event.preventDefault();
      const touch = event.changedTouches[0];
      if (!touch) return;
      // 上一根手指早已离开屏幕，只是松手事件没送回来；不收尾就再也按不动了。
      if (decision === 'recover') this.#releaseStuckHold();
      closePanels();
      this.#beginHold(touch.identifier, touch.clientY, 'touch');
    }, { passive: false });

    let searchTimer: ReturnType<typeof setTimeout> | undefined;
    (panel.querySelector('.rd-search-close') as HTMLButtonElement).addEventListener('click', () => {
      if (searchTimer) clearTimeout(searchTimer);
      this.#searchOpen = false;
      this.#handlers.onClearSearch();
      if (this.#searchInput) {
        this.#searchInput.value = '';
      }
      this.#syncSearchBar();
    });
    this.#searchInput.addEventListener('input', () => {
      const query = this.#searchInput?.value ?? '';
      if (searchTimer) {
        clearTimeout(searchTimer);
      }
      // Debounced: a Chinese query is typed character by character and each
      // keystroke would otherwise be a full-text query against the transcript.
      searchTimer = setTimeout(() => this.#handlers.onSearch(query), 250);
    });
    this.#searchInput.addEventListener('keydown', (event) => {
      if (event.key === 'Enter') {
        event.preventDefault();
        if (searchTimer) clearTimeout(searchTimer);
        this.#handlers.onSearch(this.#searchInput?.value ?? '');
      }
      if (event.key === 'Escape') {
        (panel.querySelector('.rd-search-close') as HTMLButtonElement).click();
      }
    });

    const langToggle = panel.querySelector<HTMLButtonElement>('.rd-lang-toggle');
    const langMenu = panel.querySelector<HTMLDivElement>('.rd-lang-menu');
    const closeLangMenu = () => {
      if (langMenu) langMenu.hidden = true;
      langToggle?.setAttribute('aria-expanded', 'false');
    };
    langToggle?.addEventListener('click', (event) => {
      event.stopPropagation();
      if (!langMenu) return;
      const open = langMenu.hidden;
      langMenu.hidden = !open;
      langToggle.setAttribute('aria-expanded', String(open));
    });
    langMenu?.querySelectorAll<HTMLButtonElement>('[data-lang-opt]').forEach((opt) => {
      opt.addEventListener('click', (event) => {
        event.stopPropagation();
        const chosen = opt.dataset.langOpt;
        closeLangMenu();
        if (!isSupportedWidgetLang(chosen) || chosen === this.#lang) return;
        this.#lang = chosen;
        saveWidgetLang(this.#options.storage, this.#lang);
        this.applyWhiteLabel({});
      });
    });
    panel.addEventListener('pointerdown', (event) => {
      const target = event.target as Node | null;
      const langDd = panel.querySelector('.rd-lang-dd');
      if (langMenu && !langMenu.hidden && target && langDd && !langDd.contains(target)) {
        closeLangMenu();
      }
    });
    panel.querySelector('.rd-close')?.addEventListener('click', () => this.#handlers.onClose());
    panel.querySelector('.rd-minimize')?.addEventListener('click', () => this.#handlers.onClose());
    panel.querySelector('.rd-page-back')?.addEventListener('click', () => {
      // 返回离开当前页。转接和历史会话都不在这里切成会话列表。
      if (window.parent === window && window.history.length > 1) {
        window.history.back();
      } else {
        this.#handlers.onClose();
      }
    });
    (panel.querySelector('.rd-back') as HTMLButtonElement).addEventListener('click', () => this.#handlers.onBack());
    this.#messagesNode.addEventListener('scroll', () => {
      const node = this.#messagesNode;
      if (!node) {
        return;
      }
      this.#atBottom = node.scrollHeight - node.scrollTop - node.clientHeight < 60;
      if (node.scrollTop < 40 && this.#lastSnapshot?.hasMore) {
        this.#handlers.onLoadOlder();
      }
    });
    // Dropping a file anywhere on the thread is the gesture phone and desktop
    // users try first, so it is wired explicitly.
    this.#messagesNode.addEventListener('dragover', (event) => {
      event.preventDefault();
    });
    this.#messagesNode.addEventListener('drop', (event) => {
      event.preventDefault();
      if (event.dataTransfer?.files.length) {
        this.#handlers.onFiles(event.dataTransfer.files);
      }
    });

    slot.appendChild(panel);
  }

  /**
   * 同步发送按钮可用状态：语音模式下隐藏，文本模式常驻显示并在空白输入时置灰禁用。
   */
  #syncSendButton(): void {
    const hasText = Boolean(this.#input?.value.trim());
    const send = this.#composer?.querySelector<HTMLButtonElement>('.rd-send');
    if (send) {
      send.hidden = this.#voiceMode;
      send.disabled = !hasText;
    }
    this.#syncComposerHeight();
  }

  #syncLauncher(snapshot: Snapshot): void {
    if (!this.#launcher) {
      return;
    }
    const badge = this.#launcher.querySelector('.rd-launcher-badge') as HTMLElement;
    badge.hidden = snapshot.unread === 0;
    badge.textContent = snapshot.unread > 99 ? '99+' : String(snapshot.unread);
    this.#launcher.classList.toggle('is-open', snapshot.open);
    this.#launcher.setAttribute('aria-expanded', String(snapshot.open));
  }

  #syncPanel(snapshot: Snapshot): void {
    const panel = this.#root.querySelector('.rd-panel') as HTMLElement | null;
    if (!panel) {
      return;
    }
    panel.hidden = !snapshot.open;
    if (!snapshot.open) {
      return;
    }
    if (this.#hostViewportManaged || this.#hostFrame) this.#pinComposerToKeyboard();
    const subtitle = panel.querySelector('.rd-subtitle') as HTMLElement;
    subtitle.textContent = this.#subtitle(snapshot);
    const serviceSubtitle = panel.querySelector('.rd-service-subtitle') as HTMLElement;
    serviceSubtitle.textContent = snapshot.automation?.channelSubtitle || this.#options.subtitle;
    subtitle.classList.toggle(
      'is-online',
      snapshot.acceptingLiveChat &&
        snapshot.agentsOnline > 0 &&
        snapshot.conversations.find((item) => item.id === snapshot.activeId)?.status !== 'RESOLVED',
    );

    const back = panel.querySelector('.rd-back') as HTMLElement;
    // 多条历史不再盖住聊天。进行中的一轮留在当前界面，转接只走底部提示。
    back.hidden = true;
    this.#listNode!.hidden = true;
    this.#resumeOpenConversation(snapshot);

    this.#renderThread(snapshot);
    this.#syncReplyBar(snapshot);
    this.#syncSearchBar();
    this.#renderResults(snapshot);
    this.#renderPinned(snapshot);
    this.#syncWaitingNotice(snapshot);
    this.#syncEndedNotice(snapshot);
    this.#syncOfflineBar(snapshot);
    this.#syncTicketView(snapshot);
    const active = snapshot.conversations.find((item) => item.id === snapshot.activeId);
    const ended = active?.status === 'RESOLVED';
    if (ended || snapshot.offlineTicket.open) {
      this.#setVoiceMode(false);
    }
    const composer = this.#composer as HTMLFormElement;
    composer.hidden = ended || snapshot.offlineTicket.open;
    const aiPill = panel.querySelector('.rd-ai-pill') as HTMLElement | null;
    if (aiPill) {
      aiPill.hidden = !snapshot.aiEnabled;
    }
    this.#syncComposerHeight();
    const uploadStatus = composer.querySelector('.rd-upload-status') as HTMLElement;
    uploadStatus.hidden = snapshot.uploading === 0;
    uploadStatus.textContent = snapshot.uploading
      ? widgetStrings(this.#lang).uploadingAttachments(snapshot.uploading)
      : '';
  }

  /** 解析当前语言下的面板标题（优先语言专属配置，非中文态过滤纯中文默认标题）。 */
  #resolvedTitle(): string {
    const s = widgetStrings(this.#lang);
    const byLang = this.#lang === 'zh' ? this.#options.titleZh : this.#options.titleEn;
    if (this.#lang === 'zh' || this.#lang === 'en') {
      if (byLang?.trim()) return byLang.trim();
    }
    if (this.#lang !== 'zh' && (this.#options.title === DEFAULTS.title || this.#options.title === '通语客服' || /[\u4e00-\u9fff]/.test(this.#options.title))) {
      return s.defaultTitle;
    }
    if (this.#lang === 'zh' && this.#options.title === 'KeenChat Support') {
      return s.defaultTitle;
    }
    return this.#options.title;
  }

  /** 解析当前语言下的副标题，非中文态自动回退到当前语种默认副标题。 */
  #resolvedSubtitle(): string {
    const s = widgetStrings(this.#lang);
    const byLang = this.#lang === 'zh' ? this.#options.subtitleZh : this.#options.subtitleEn;
    if (this.#lang === 'zh' || this.#lang === 'en') {
      if (byLang?.trim()) return byLang.trim();
    }
    if (this.#lang !== 'zh' && (this.#options.subtitle === DEFAULTS.subtitle || this.#options.subtitle === '通语为您服务' || /[\u4e00-\u9fff]/.test(this.#options.subtitle))) {
      return s.defaultSubtitle;
    }
    if (this.#lang === 'zh' && this.#options.subtitle === 'We typically reply in a few minutes') {
      return s.defaultSubtitle;
    }
    return this.#options.subtitle;
  }

  /** 解析当前语言下的输入框占位提示，非中文态自动回退到当前语种默认提示。 */
  #resolvedPlaceholder(): string {
    const s = widgetStrings(this.#lang);
    const byLang = this.#lang === 'zh' ? this.#options.placeholderZh : this.#options.placeholderEn;
    if (this.#lang === 'zh' || this.#lang === 'en') {
      if (byLang?.trim()) return byLang.trim();
    }
    if (this.#lang !== 'zh' && (this.#options.placeholder === DEFAULTS.placeholder || this.#options.placeholder === '请输入消息…' || /[\u4e00-\u9fff]/.test(this.#options.placeholder))) {
      return s.placeholder;
    }
    if (this.#lang === 'zh' && this.#options.placeholder === 'Type a message…') {
      return s.placeholder;
    }
    return this.#options.placeholder;
  }

  /** 解析当前语言下的欢迎语，非中文态自动过滤纯中文服务端默认欢迎语。 */
  #resolvedWelcomeMessage(snapshot: Snapshot): string {
    const s = widgetStrings(this.#lang);
    const byLang = this.#lang === 'zh' ? this.#options.welcomeMessageZh : this.#options.welcomeMessageEn;
    if (this.#lang === 'zh' || this.#lang === 'en') {
      if (byLang?.trim()) return byLang.trim();
    }
    const raw = (snapshot.automation?.openReply || snapshot.welcomeMessage || this.#options.welcomeMessage || '').trim();
    if (!raw) return s.welcomeFallback;
    if (this.#lang !== 'zh' && /[\u4e00-\u9fff]/.test(raw)) return s.welcomeFallback;
    return raw;
  }

  /** 解析当前语言下的离线提示语，非中文态自动过滤纯中文服务端默认离线提示。 */
  #resolvedOfflineMessage(snapshot: Snapshot): string {
    const s = widgetStrings(this.#lang);
    const byLang = this.#lang === 'zh' ? this.#options.offlineMessageZh : this.#options.offlineMessageEn;
    if (this.#lang === 'zh' || this.#lang === 'en') {
      if (byLang?.trim()) return byLang.trim();
    }
    const raw = (snapshot.offlineMessage || this.#options.offlineMessage || '').trim();
    if (!raw) return s.statusOfflineDefault;
    if (this.#lang !== 'zh' && /[\u4e00-\u9fff]/.test(raw)) return s.statusOfflineDefault;
    return raw;
  }

  #subtitle(snapshot: Snapshot): string {
    const s = widgetStrings(this.#lang);
    if (snapshot.status === 'BOOTSTRAPPING') {
      return s.statusConnecting;
    }
    if (snapshot.status === 'FAILED') {
      return snapshot.error ?? s.statusConnectFailed;
    }
    if (snapshot.offline || !snapshot.acceptingLiveChat) {
      return this.#resolvedOfflineMessage(snapshot);
    }
    if (snapshot.connection !== 'OPEN') {
      return s.statusReconnecting;
    }
    // 会话结束时先说状态，在线/离线只是客服侧信息，不能盖住「已结束」。
    const active = snapshot.conversations.find((item) => item.id === snapshot.activeId);
    if (active?.status === 'RESOLVED') {
      return s.statusEnded;
    }
    // 已转人工但客服还没接单，这段时间比「在线」更要紧，先说等待。
    if (waitingForAgentHint(active, this.#lang)) {
      return s.statusTransferring;
    }
    if (snapshot.agentsOnline > 0) {
      return s.statusOnline;
    }
    return s.statusOffline;
  }

  /** 没有选中会话时回到进行中的那一轮，已结束的历史不再铺成列表。 */
  #resumeOpenConversation(snapshot: Snapshot): void {
    if (snapshot.activeId) {
      if (this.#resumeId === snapshot.activeId) {
        this.#resumeId = undefined;
      }
      return;
    }
    const open = snapshot.conversations.find((item) => item.status !== 'RESOLVED');
    if (!open || this.#resumeId === open.id) {
      return;
    }
    this.#resumeId = open.id;
    this.#handlers.onSelectConversation(open.id);
  }

  #channelItemHtml(i: ChannelItem): string {
    return i.action === 'LINK' && /^https?:\/\//i.test(i.value)
      ? `<a class="rd-channel-chip" href="${escapeAttr(i.value)}" target="_blank" rel="noopener noreferrer">${escapeHtml(i.title)}</a>`
      : `<button type="button" class="rd-channel-chip" data-channel="${escapeAttr(i.id)}">${escapeHtml(i.title)}</button>`;
  }

  #bindChannelActions(node: HTMLElement, snapshot: Snapshot): void {
    const c=snapshot.automation;
    const items=[...(c?.menuItems??[]),...(c?.quickLinks??[]),...(c?.diversionLinks??[]),...(c?.cards??[])];
    node.querySelectorAll<HTMLButtonElement>('[data-question]').forEach(b=>b.onclick=()=>this.#handlers.onSend(b.dataset.question!));
    node.querySelectorAll<HTMLButtonElement>('[data-channel]').forEach(b=>b.onclick=()=>{
      const item=items.find(i=>i.id===b.dataset.channel);if(item)void this.#store.selectChannelItem(item);
    });
  }

  /**
   * 解析当前语言下的预设快捷问题列表，作为服务端未配置引导问题时的本地兜底。
   */
  #resolvedQuickPrompts(): string[] {
    const byLang = this.#lang === 'zh' ? this.#options.quickPromptsZh : this.#options.quickPromptsEn;
    if (byLang?.length) return byLang;
    return this.#options.quickPrompts ?? [];
  }

  /**
   * 渲染欢迎卡片内的引导问题胶囊与入口卡片；若服务端未返回问题则回退到本地预设问题。
   */
  #welcomeSuggestions(snapshot: Snapshot): string {
    const s = widgetStrings(this.#lang);
    const c = snapshot.automation;
    const questions = c?.guideQuestions?.length ? c.guideQuestions : this.#resolvedQuickPrompts();
    const cards = c?.cards ?? [];
    if (!c?.guideText && !questions.length && !cards.length) return '';
    return `<div class="rd-welcome-suggestions">${c?.guideText || questions.length ? `<div class="rd-guide-title">${escapeHtml(c?.guideText || s.guideTitleDefault)}</div>` : ''}
      <div class="rd-channel-row">${questions.map(q => `<button type="button" class="rd-channel-chip" data-question="${escapeAttr(q)}">${escapeHtml(q)}</button>`).join('')}</div>
      ${cards.map(i => `<div class="rd-channel-card">${i.imageUrl && /^https?:\/\//i.test(i.imageUrl) ? `<img src="${escapeAttr(i.imageUrl)}" alt="" loading="lazy">` : ''}<div><strong>${escapeHtml(i.title)}</strong><p>${escapeHtml(i.description || '')}</p>${this.#channelItemHtml(i)}</div></div>`).join('')}</div>`;
  }

  #welcomeHtml(snapshot: Snapshot): string {
    const s = widgetStrings(this.#lang);
    const brand = this.#windowTitle(snapshot.automation?.channelTitle);
    const body = this.#resolvedWelcomeMessage(snapshot);
    const greeting = this.#officialSupport && this.#lang === 'zh'
      ? '需要哪方面的帮助？'
      : s.welcomeGreeting(brand);
    return `<div class="rd-empty">
      <span class="rd-avatar lg">${this.#brandImg('bot')}</span>
      <div class="rd-welcome-body"><strong>${escapeHtml(greeting)}</strong><p>${escapeHtml(body)}</p>${this.#welcomeSuggestions(snapshot)}</div>
    </div>`;
  }

  /** 有历史时不要再插欢迎语；加载中用占位，避免刷新闪默认客服话术。 */
  #shouldShowWelcome(snapshot: Snapshot): boolean {
    return welcomeVisible(snapshot);
  }

  #threadLoadingHtml(): string {
    return `<div class="rd-thread-loading" aria-live="polite">${escapeHtml(widgetStrings(this.#lang).loadingMessages)}</div>`;
  }

  #renderChannel(snapshot: Snapshot): void {
    let panel=this.#root.querySelector<HTMLDivElement>('.rd-channel');
    if(!panel){panel=document.createElement('div');panel.className='rd-channel';this.#messagesNode?.after(panel);}
    const c=snapshot.automation;if(!c){panel.hidden=true;return;}
    const title=this.#root.querySelector<HTMLElement>('.rd-heading strong');
    const heading = this.#windowTitle(c.channelTitle);
    if(title)title.textContent=heading;
    this.#root.querySelector('.rd-panel')?.setAttribute('aria-label', heading);
    const items=[...(c.menuItems??[]),...(c.quickLinks??[]),...(c.diversionLinks??[])];
    panel.innerHTML=`<div class="rd-channel-row">${items.map(i=>this.#channelItemHtml(i)).join('')}</div>`;
    // 欢迎页已有引导问题/卡片时，底部再铺一层相同 chips 会重复；没有这些入口时必须显示，
    // 否则菜单类配置在首屏等于不存在。
    panel.hidden = !channelBarVisible(snapshot, items.length);
    this.#bindChannelActions(panel,snapshot);
  }

  #renderThread(snapshot: Snapshot): void {
    const node = this.#messagesNode;
    if (!node) {
      return;
    }
    const conversationChanged = this.#renderedConversation !== snapshot.activeId;
    this.#renderChannel(snapshot);
    this.#renderedConversation = snapshot.activeId;
    const previousCount = node.querySelectorAll('.rd-msg').length;
    const shouldStick = this.#atBottom || conversationChanged || snapshot.messages.length > previousCount;

    const rating = this.#ratingHtml(snapshot);
    if (snapshot.messages.length === 0) {
      // 刷新后短暂无消息：有历史则显示加载，全新会话才显示欢迎语。
      node.innerHTML = (this.#shouldShowWelcome(snapshot)
        ? this.#welcomeHtml(snapshot)
        : this.#threadLoadingHtml()) + rating;
      this.#bindChannelActions(node,snapshot);
    } else {
      // 已有聊天记录时不再置顶欢迎语，避免老会话每次刷新都像新客服开场。
      const s = widgetStrings(this.#lang);
      const parts: string[] = [];
      if (snapshot.hasMore) {
        parts.push(`<button type="button" class="rd-more" data-more="1">${escapeHtml(s.loadEarlierMessages)}</button>`);
      }
      let lastDay = '';
      let lastTime = 0;
      for (const message of snapshot.messages) {
        const day = dayLabel(message.createdAt, this.#lang);
        if (day && day !== lastDay) {
          parts.push(`<div class="rd-day">${escapeHtml(day)}</div>`);
          lastDay = day;
        }
        const createdTime = new Date(message.createdAt).getTime();
        if (Number.isFinite(createdTime) && (!lastTime || createdTime - lastTime >= 300_000)) {
          parts.push(`<div class="rd-time-separator">${escapeHtml(timeLabel(message.createdAt))}</div>`);
        }
        lastTime = createdTime;
        // The divider sits on the boundary the server reported at load time:
        // everything above it was seen, everything below arrived after.
        if (snapshot.readBoundary > 0 && message.sequence === snapshot.readBoundary && message !== snapshot.messages.at(-1)) {
          parts.push(`<div class="rd-unread"><span>${escapeHtml(s.newMessagesDivider)}</span></div>`);
        }
        parts.push(this.#messageHtml(snapshot, message));
      }
      if (rating) {
        parts.push(rating);
      }
      node.innerHTML = parts.join('');
      this.#bindChannelActions(node, snapshot);
      node.querySelectorAll<HTMLElement>('[data-retry]').forEach((button) => {
        button.addEventListener('click', () => {
          const id = button.dataset.retry;
          if (id) {
            this.#handlers.onRetry(id);
          }
        });
      });
      node.querySelectorAll<HTMLElement>('[data-quote]').forEach((button) => {
        button.addEventListener('click', () => {
          const id = button.dataset.quote;
          if (id) {
            this.#handlers.onQuote(id);
          }
        });
      });
      node.querySelectorAll<HTMLElement>('[data-handoff]').forEach((button) => {
        button.addEventListener('click', () => {
          const id = button.dataset.handoff;
          if (id) {
            this.#handlers.onHandoff(id);
          }
        });
      });
      node.querySelectorAll<HTMLElement>('[data-more]').forEach((button) => {
        button.addEventListener('click', () => this.#handlers.onLoadOlder());
      });
      this.#bindMessageImages(node);
      this.#bindMessageGestures(node);
    }
    this.#bindRating(node);
    this.#typingNode!.hidden = !snapshot.agentTyping;
    if (shouldStick) {
      requestAnimationFrame(() => this.scrollToBottom(conversationChanged ? 'auto' : 'smooth'));
    }
  }

  #messageHtml(snapshot: Snapshot, message: ChatMessage): string {
    const s = widgetStrings(this.#lang);
    const mine = message.senderType === 'VISITOR';
    const system = message.senderType === 'SYSTEM';
    const automation = system && message.metadata?.automation === true;
    // 自动回复按友商（美洽等）做法：与客服消息同一行布局——客服头像 + 气泡，
    // 仅加「自动回复」角标；系统灰字只留给分配/转接等状态事件。
    if (automation) {
      const name = this.#automationSenderName(snapshot, message);
      return `<div class="rd-row rd-msg is-theirs is-auto">
        ${this.#peerAvatarHtml(true)}
        <div class="rd-bubble-group">
          <span class="rd-sender">${escapeHtml(name)}<span class="rd-auto-badge">${escapeHtml(s.autoReplyBadge)}</span></span>
          <div class="rd-bubble-wrap">
            <div class="rd-bubble is-auto">${formatAutomationBody(message.content)}</div>
          </div>
          <span class="rd-time">${escapeHtml(timeLabel(message.createdAt))}</span>
        </div>
      </div>`;
    }
    if (system) {
      return `<div class="rd-sys">${formatText(message.content)}</div>`;
    }
    if (message.deletedAt) {
      return `<div class="rd-row rd-msg ${mine ? 'is-mine' : 'is-theirs'}">
        <div class="rd-bubble-group"><div class="rd-bubble is-recalled">${escapeHtml(s.messageRecalled)}</div></div>
      </div>`;
    }
    const state =
      message.delivery === 'SENDING'
        ? `<span class="rd-state">${escapeHtml(s.sending)}</span>`
        : message.delivery === 'FAILED'
          ? `<button type="button" class="rd-state is-failed" data-retry="${escapeAttr(message.localId)}" title="${escapeAttr(message.error || s.sendFailed)}">${ICONS.retry}${escapeHtml(message.error || s.sendFailed)} · ${escapeHtml(s.retry)}</button>`
          : mine
            ? this.#receiptHtml(snapshot, message)
            : '';
    const edited = message.editedAt ? `<span class="rd-edited">${escapeHtml(s.edited)}</span>` : '';
    const pinned = message.pinnedAt ? `<span class="rd-pinned-mark" title="${escapeAttr(s.pinned)}">${ICONS.pin}</span>` : '';
    const forward = message.forwardedFromId ? `<span class="rd-forwarded">${escapeHtml(s.forwarded)}</span>` : '';
    const quote = message.replyTo ? this.#quoteHtml(message.replyTo) : '';
    const reactions = this.#reactionsHtml(message);
    // AI 自动回复对访客透明化：明确身份 + 免责声明 + 一键转人工，避免「在跟机器人聊」的迷惑感。
    const isAI = !mine && message.metadata?.ai === true && message.metadata?.handoff !== true;
    const aiBadge = isAI ? `<span class="rd-ai-badge" title="${escapeAttr(s.aiBadgeTitle)}">AI</span>` : '';
    const aiFooter = isAI
      ? `<span class="rd-ai-note">${escapeHtml(s.aiNote)}<button type="button" class="rd-handoff-btn" data-handoff="${escapeAttr(message.id)}">${escapeHtml(s.handoffToAgent)}</button></span>`
      : '';
    // data-copy 供长按菜单复制；无正文时用类型占位，避免剪贴板空串。
    const copyText =
      message.content?.trim() ||
      (message.messageType === 'IMAGE'
        ? s.tagImage
        : message.messageType === 'AUDIO'
          ? s.tagVoice
          : message.attachments?.length
            ? s.tagFile
            : '');
    const peerName = mine ? '' : this.#peerSenderName(snapshot, message);
    return `<div class="rd-row rd-msg ${mine ? 'is-mine' : 'is-theirs'}${isAI ? ' is-ai' : ''}" data-message="${escapeAttr(message.id)}" data-copy="${escapeAttr(copyText)}">
      ${mine ? '' : this.#peerAvatarHtml(isAI)}
      <div class="rd-bubble-group">
        ${mine || !peerName ? '' : `<span class="rd-sender">${escapeHtml(peerName)}${aiBadge}</span>`}
        <div class="rd-bubble-wrap">
          <div class="rd-bubble">${quote}${forward}${this.#bodyHtml(message)}</div>
          <button type="button" class="rd-quote-btn" data-quote="${escapeAttr(message.id)}" title="${escapeAttr(s.quoteReply)}">${ICONS.quote}</button>
        </div>
        ${reactions}
        <span class="rd-time">${escapeHtml(timeLabel(message.createdAt))}${edited}${pinned}${state}</span>
        ${aiFooter}
      </div>
    </div>`;
  }

  /**
   * 访客自己发出的消息回执：未读（单勾灰）→ 已送达（双勾灰）→ 已读（双勾主色）。
   * 坐席消息不展示回执；发送中 / 失败由调用方先处理。
   */
  #receiptHtml(snapshot: Snapshot, message: ChatMessage): string {
    const s = widgetStrings(this.#lang);
    const sequence = message.sequence;
    if (sequence <= 0) {
      return `<span class="rd-receipt">${ICONS.done}${escapeHtml(s.receiptUnread)}</span>`;
    }
    if (sequence <= snapshot.agentLastReadSequence) {
      return `<span class="rd-receipt is-read">${ICONS.doneAll}${escapeHtml(s.receiptRead)}</span>`;
    }
    if (sequence <= snapshot.agentLastDeliveredSequence) {
      return `<span class="rd-receipt is-delivered">${ICONS.doneAll}${escapeHtml(s.receiptDelivered)}</span>`;
    }
    return `<span class="rd-receipt">${ICONS.done}${escapeHtml(s.receiptUnread)}</span>`;
  }

  /** The quoted excerpt shown above a reply inside its bubble. */
  #quoteHtml(quote: NonNullable<ChatMessage['replyTo']>): string {
    const s = widgetStrings(this.#lang);
    const label = quote.senderType === 'VISITOR' ? s.meLabel : quote.senderName || s.agentLabel;
    const body = quote.deletedAt
      ? s.messageRecalled
      : quote.messageType === 'TEXT'
        ? quote.content
        : quote.messageType === 'IMAGE'
          ? s.tagImage
          : quote.messageType === 'AUDIO'
            ? s.tagVoice
            : s.tagFile;
    return `<span class="rd-quote">
      <strong>${escapeHtml(label)}</strong>
      <em>${escapeHtml(body.slice(0, 120))}</em>
    </span>`;
  }

  #reactionsHtml(message: ChatMessage): string {
    const reactions = message.reactions ?? [];
    if (!reactions.length) {
      return '';
    }
    const labels = widgetStrings(this.#lang).reactionLabels;
    return `<span class="rd-reactions">${reactions
      .map(
        (reaction) =>
          `<span class="rd-reaction" title="${escapeAttr((labels[reaction.emoji] ?? '') + ' ' + reaction.actors.join('、'))}">${escapeHtml(reaction.emoji)}<b>${reaction.count}</b></span>`,
      )
      .join('')}</span>`;
  }

  #bodyHtml(message: ChatMessage): string {
    const s = widgetStrings(this.#lang);
    const card = message.metadata?.card as Record<string, unknown> | undefined;
    if (message.messageType === 'CARD' && card && ['PRODUCT', 'ORDER'].includes(String(card.kind))) {
      const amount = Number(card.amountMinor);
      const price = Number.isSafeInteger(amount) && amount >= 0 ? `${Math.floor(amount / 100)}.${String(amount % 100).padStart(2, '0')}` : '';
      const safe = (value: unknown) => typeof value === 'string' && /^https?:\/\//i.test(value) ? value : '';
      const image = safe(card.imageUrl), link = safe(card.url);
      return `<div class="rd-commerce-card">${image ? `<img src="${escapeAttr(image)}" alt="${escapeAttr(s.productImageAlt)}" style="width:100%;max-height:160px;object-fit:contain" loading="lazy">` : ''}<strong>${escapeHtml(String(card.title || ''))}</strong>${card.kind === 'ORDER' ? `<div>${escapeHtml(s.orderNumberLabel(String(card.orderNumber || '')))}</div><div>${escapeHtml(String(card.status || ''))}</div>` : ''}<div>${escapeHtml(String(card.currency || ''))} ${price}</div>${link ? `<a href="${escapeAttr(link)}" target="_blank" rel="noopener noreferrer">${escapeHtml(card.kind === 'ORDER' ? s.viewOrder : s.viewProduct)}</a>` : ''}</div>`;
    }
    const attachments = message.attachments ?? [];
    if (attachments.length) {
      if (message.messageType === 'AUDIO') {
        return this.#voiceHtml(message, attachments);
      }
      const media = attachments.map((attachment) => this.#attachmentHtml(attachment)).join('');
      const raw = message.content?.trim() ?? '';
      // 服务端常把图片 content 填成文件名；再当 caption 画一遍会显得像重复标签。
      const filenameOnly =
        Boolean(raw) &&
        attachments.some((attachment) => attachment.fileName === raw) &&
        (message.messageType === 'IMAGE' ||
          attachments.every((attachment) => attachment.contentType.startsWith('image/')));
      // 附件消息若带真正的说明文字，必须一起展示；只渲染附件会丢掉访客写的 caption。
      const caption = raw && !filenameOnly ? `<div class="rd-caption">${formatText(raw)}</div>` : '';
      return `${media}${caption}`;
    }
    return formatText(message.content);
  }

  /**
   * A voice note renders as a player plus the duration the sender's device
   * measured, because the audio element cannot report a duration for a stream
   * it has not buffered yet and a player that shows 0:00 until pressed reads as
   * broken.
   */
  /** 聊天图片组件内预览：遮罩 + 大图，Esc / 点遮罩 / 关闭按钮退出。 */
  #openLightbox(src: string, alt: string): void {
    if (!this.#lightbox || !this.#lightboxImage) {
      return;
    }
    this.#hideMsgMenu();
    this.#lightboxImage.src = src;
    this.#lightboxImage.alt = alt;
    if (this.#lightboxDownload) {
      // blob: 不能加 download 查询；远端文件带 download=1 方便直存。
      const href = src.startsWith('blob:') ? src : `${src}${src.includes('?') ? '&' : '?'}download=1`;
      this.#lightboxDownload.href = href;
      this.#lightboxDownload.download = alt && alt !== '图片' ? alt : 'image';
    }
    this.#lightbox.hidden = false;
    this.#root.host.classList.add('rd-lightbox-open');
    (this.#lightbox.querySelector('.rd-lightbox-close') as HTMLButtonElement | null)?.focus();
    this.#onLightboxKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        this.#closeLightbox();
      }
    };
    document.addEventListener('keydown', this.#onLightboxKey);
  }

  #closeLightbox(): void {
    if (!this.#lightbox || !this.#lightboxImage) {
      return;
    }
    this.#lightbox.hidden = true;
    this.#lightboxImage.removeAttribute('src');
    this.#root.host.classList.remove('rd-lightbox-open');
    if (this.#lightboxDownload) {
      this.#lightboxDownload.removeAttribute('href');
    }
    if (this.#onLightboxKey) {
      document.removeEventListener('keydown', this.#onLightboxKey);
      this.#onLightboxKey = undefined;
    }
  }

  /** 懒加载图片，失败时给出可点重试，避免灰块/裂图无反馈。 */
  #bindMessageImages(node: HTMLElement): void {
    node.querySelectorAll<HTMLImageElement>('img[data-src]').forEach((image) => {
      const src = image.dataset.src;
      if (src) {
        image.src = src;
        image.removeAttribute('data-src');
      }
      image.addEventListener('error', () => {
        const wrap = image.closest<HTMLElement>('.rd-image');
        if (!wrap) {
          return;
        }
        wrap.classList.add('is-broken');
        image.hidden = true;
        if (!wrap.querySelector('.rd-image-fallback')) {
          const fallback = document.createElement('span');
          fallback.className = 'rd-image-fallback';
          fallback.textContent = widgetStrings(this.#lang).loadFailedRetry;
          wrap.appendChild(fallback);
        }
      });
      image.addEventListener('load', () => {
        const wrap = image.closest<HTMLElement>('.rd-image');
        wrap?.classList.remove('is-broken');
        image.hidden = false;
        wrap?.querySelector('.rd-image-fallback')?.remove();
      });
    });
    // 气泡内图片点开组件内灯箱，不依赖浏览器新标签（H5 / iframe 里经常被拦）。
    node.querySelectorAll<HTMLElement>('[data-lightbox]').forEach((thumb) => {
      thumb.addEventListener('click', (event) => {
        event.preventDefault();
        const src = thumb.dataset.lightbox;
        if (!src) {
          return;
        }
        // 裂图先重试加载，成功后再允许进灯箱。
        if (thumb.classList.contains('is-broken')) {
          const image = thumb.querySelector('img');
          if (image) {
            const bust = `${src}${src.includes('?') ? '&' : '?'}r=${Date.now()}`;
            image.hidden = false;
            image.src = bust;
            thumb.dataset.lightbox = src;
            thumb.querySelector('.rd-image-fallback')?.remove();
            thumb.classList.remove('is-broken');
          }
          return;
        }
        this.#openLightbox(src, thumb.getAttribute('aria-label') || '图片');
      });
    });
  }

  /**
   * 触屏没有 hover，引用按钮常年看不见；长按气泡弹出「复制 / 引用」。
   * 桌面仍可用悬停出现的引用按钮。
   */
  #bindMessageGestures(node: HTMLElement): void {
    node.querySelectorAll<HTMLElement>('.rd-msg[data-message]').forEach((row) => {
      const clearTimer = () => {
        if (this.#longPressTimer) {
          clearTimeout(this.#longPressTimer);
          this.#longPressTimer = undefined;
        }
      };
      row.addEventListener('pointerdown', (event) => {
        if (event.pointerType === 'mouse' && event.button !== 0) {
          return;
        }
        // 点引用按钮 / 链接触发时不要抢长按菜单。
        const target = event.target as HTMLElement | null;
        if (target?.closest('a, button, audio, video, .rd-image')) {
          return;
        }
        clearTimer();
        const id = row.dataset.message;
        if (!id) {
          return;
        }
        this.#longPressTimer = setTimeout(() => {
          this.#showMsgMenu(row, id);
        }, 480);
      });
      row.addEventListener('pointerup', clearTimer);
      row.addEventListener('pointercancel', clearTimer);
      row.addEventListener('pointerleave', clearTimer);
      row.addEventListener('contextmenu', (event) => {
        // 桌面右键也走同一菜单，避免只剩原生「复制图片」。
        const id = row.dataset.message;
        if (!id) {
          return;
        }
        event.preventDefault();
        this.#showMsgMenu(row, id, event.clientX, event.clientY);
      });
    });
  }

  #showMsgMenu(row: HTMLElement, messageId: string, clientX?: number, clientY?: number): void {
    const menu = this.#msgMenu;
    const panel = this.#root.querySelector('.rd-panel') as HTMLElement | null;
    if (!menu || !panel) {
      return;
    }
    this.#msgMenuTargetId = messageId;
    menu.hidden = false;
    const panelRect = panel.getBoundingClientRect();
    const rowRect = row.getBoundingClientRect();
    const x = (clientX ?? rowRect.left + rowRect.width / 2) - panelRect.left;
    const y = (clientY ?? rowRect.top) - panelRect.top - 8;
    menu.style.left = `${Math.max(8, Math.min(x - 40, panelRect.width - 120))}px`;
    menu.style.top = `${Math.max(8, y - 40)}px`;
    row.classList.add('is-actions-open');
    panel.querySelectorAll('.rd-msg.is-actions-open').forEach((item) => {
      if (item !== row) {
        item.classList.remove('is-actions-open');
      }
    });
  }

  #hideMsgMenu(): void {
    if (this.#msgMenu) {
      this.#msgMenu.hidden = true;
    }
    this.#msgMenuTargetId = undefined;
    this.#root.querySelectorAll('.rd-msg.is-actions-open').forEach((item) => {
      item.classList.remove('is-actions-open');
    });
  }

  async #copyMessage(messageId: string): Promise<void> {
    const row = this.#messagesNode?.querySelector<HTMLElement>(`.rd-msg[data-message="${CSS.escape(messageId)}"]`);
    const text = row?.dataset.copy?.trim();
    if (!text) {
      return;
    }
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      // 部分 WebView 禁 clipboard，降级选中文本由用户手动复制。
      const range = document.createRange();
      const bubble = row?.querySelector('.rd-bubble');
      if (bubble) {
        range.selectNodeContents(bubble);
        const selection = window.getSelection();
        selection?.removeAllRanges();
        selection?.addRange(range);
      }
    }
  }

  #voiceHtml(message: ChatMessage, attachments: ChatMessage['attachments']): string {
    const attachment = attachments[0];
    if (!attachment) {
      return formatText(message.content);
    }
    const url = attachment.url.startsWith('blob:') ? attachment.url : this.#store.fileUrl(attachment.url);
    const recorded = message.metadata?.durationMs;
    const seconds =
      typeof recorded === 'number' && recorded > 0
        ? Math.max(Math.round(recorded / 1000), 1)
        : 0;
    return `<span class="rd-voice">
      <audio controls preload="metadata" src="${escapeAttr(url)}"></audio>
      <small>${escapeHtml(seconds ? durationLabel(seconds * 1000) : widgetStrings(this.#lang).voiceLabel)}</small>
    </span>`;
  }

  #attachmentHtml(attachment: ChatMessage['attachments'][number]): string {
    const s = widgetStrings(this.#lang);
    const url = attachment.url.startsWith('blob:') ? attachment.url : this.#store.fileUrl(attachment.url);
    if (attachment.contentType.startsWith('image/')) {
      return `<button type="button" class="rd-image" data-lightbox="${escapeAttr(url)}" aria-label="${escapeAttr(attachment.fileName || s.viewImage)}" title="${escapeAttr(s.clickToZoom)}">
        <img data-src="${escapeAttr(url)}" alt="${escapeAttr(attachment.fileName)}" loading="lazy">
      </button>`;
    }
    if (attachment.contentType.startsWith('video/')) {
      return `<video class="rd-video" controls preload="metadata" src="${escapeAttr(url)}"></video>`;
    }
    if (attachment.contentType.startsWith('audio/')) {
      return `<audio class="rd-audio" controls preload="metadata" src="${escapeAttr(url)}"></audio>`;
    }
    const downloadUrl = url.startsWith('blob:') ? url : `${url}${url.includes('?') ? '&' : '?'}download=1`;
    return `<a class="rd-file" href="${escapeAttr(downloadUrl)}" download="${escapeAttr(attachment.fileName)}" rel="noopener noreferrer">
      <span class="rd-file-name">${escapeHtml(attachment.fileName)}</span>
      <span class="rd-file-size">${escapeHtml(formatSize(attachment.sizeBytes))}</span>
    </a>`;
  }

  #syncReplyBar(snapshot: Snapshot): void {
    const bar = this.#replyBar;
    if (!bar) {
      return;
    }
    const quote = snapshot.replyTo;
    bar.hidden = !quote;
    if (!quote) {
      return;
    }
    const s = widgetStrings(this.#lang);
    const label = quote.senderType === 'VISITOR' ? s.meLabel : quote.senderName || s.agentLabel;
    const body = quote.deletedAt
      ? s.messageRecalled
      : quote.messageType === 'TEXT'
        ? quote.content
        : quote.messageType === 'IMAGE'
          ? s.tagImage
          : quote.messageType === 'AUDIO'
            ? s.tagVoice
            : s.tagFile;
    (bar.querySelector('strong') as HTMLElement).textContent = s.quotePrefix(label);
    (bar.querySelector('small') as HTMLElement).textContent = body.slice(0, 120);
    this.#input?.focus();
  }

  #syncSearchBar(): void {
    const bar = this.#searchBar;
    const panel = this.#root.querySelector('.rd-panel') as HTMLElement | null;
    if (!bar || !panel) {
      return;
    }
    bar.hidden = !this.#searchOpen;
    (panel.querySelector('.rd-avatar') as HTMLElement).hidden = this.#searchOpen;
  }

  #renderResults(snapshot: Snapshot): void {
    const node = this.#resultsNode;
    if (!node) {
      return;
    }
    const s = widgetStrings(this.#lang);
    const { search } = snapshot;
    if (this.#searchOpen && !search.query) {
      node.hidden = false;
      node.innerHTML = `<div class="rd-results-head">${escapeHtml(s.searchHeading)}</div><div class="rd-results-head">${escapeHtml(s.searchHint)}</div>`;
      return;
    }
    if (!this.#searchOpen) {
      node.hidden = true;
      node.innerHTML = '';
      return;
    }
    node.hidden = false;
    if (search.running && !search.hits.length) {
      node.innerHTML = `<div class="rd-results-head">${escapeHtml(s.searching)}</div>`;
      return;
    }
    if (search.error) {
      node.innerHTML = `<div class="rd-results-head">${escapeHtml(search.error)}</div>`;
      return;
    }
    if (!search.hits.length) {
      node.innerHTML = `<div class="rd-results-head">${escapeHtml(s.searchEmpty(search.query))}</div>`;
      return;
    }
    node.innerHTML =
      `<div class="rd-results-head">${escapeHtml(s.searchCount(search.hits.length))}</div>` +
      search.hits.map((hit) => this.#resultHtml(hit)).join('');
    node.querySelectorAll<HTMLElement>('[data-jump]').forEach((item) => {
      item.addEventListener('click', () => {
        const id = item.dataset.jump;
        const target = this.#messagesNode?.querySelector<HTMLElement>(`[data-message="${id}"]`);
        if (!target) {
          return;
        }
        this.#searchOpen = false;
        this.#syncSearchBar();
        node.hidden = true;
        this.#handlers.onClearSearch();
        target.scrollIntoView({ block: 'center', behavior: 'smooth' });
        target.classList.add('is-flash');
        setTimeout(() => target.classList.remove('is-flash'), 1_600);
      });
    });
  }

  #resultHtml(hit: SearchHit): string {
    const s = widgetStrings(this.#lang);
    const mine = hit.senderType === 'VISITOR';
    return `<button type="button" class="rd-result" data-jump="${escapeAttr(hit.messageId)}">
      <span class="rd-result-main">
        <strong>${escapeHtml(mine ? s.meLabel : hit.senderName || s.agentLabel)}</strong>
        <span class="rd-result-excerpt">${formatExcerpt(hit.excerpt)}</span>
      </span>
      <time>${escapeHtml(timeLabel(hit.createdAt))}</time>
    </button>`;
  }

  #renderPinned(snapshot: Snapshot): void {
    const bar = this.#pinnedBar;
    if (!bar) {
      return;
    }
    const pinned = snapshot.messages.filter((message) => message.pinnedAt && !message.deletedAt);
    const latest = pinned.at(-1);
    if (!latest) {
      bar.hidden = true;
      bar.innerHTML = '';
      return;
    }
    const s = widgetStrings(this.#lang);
    bar.hidden = false;
    bar.innerHTML = `<span class="rd-pinned-icon">${ICONS.pin}</span>
      <span class="rd-pinned-body">${escapeHtml(latest.content.slice(0, 90) || s.tagMedia)}</span>
      ${pinned.length > 1 ? `<span class="rd-pinned-count">${escapeHtml(s.pinnedCount(pinned.length))}</span>` : ''}
      <button type="button" class="rd-icon rd-pinned-jump" title="${escapeAttr(s.viewPinnedMessage)}">${ICONS.back}</button>`;
    (bar.querySelector('.rd-pinned-jump') as HTMLButtonElement).addEventListener('click', () => {
      const target = this.#messagesNode?.querySelector<HTMLElement>(`[data-message="${latest.id}"]`);
      target?.scrollIntoView({ block: 'center', behavior: 'smooth' });
      target?.classList.add('is-flash');
      setTimeout(() => target?.classList.remove('is-flash'), 1_600);
    });
  }

  /**
   * 已结束时评价卡跟在消息流末尾：未评可点星，已评只留下结果。
   * 原先贴在输入框之下，嵌入后输入框自己占了安全区，评价会落进 Home 指示条。
   */
  #ratingHtml(snapshot: Snapshot): string {
    const active = snapshot.conversations.find((item) => item.id === snapshot.activeId);
    if (!active || active.status !== 'RESOLVED') {
      return '';
    }
    const s = widgetStrings(this.#lang);
    if (snapshot.rated) {
      const stars = [1, 2, 3, 4, 5]
        .map((score) => `<span class="rd-star${score <= snapshot.rated! ? ' is-on' : ''}" aria-hidden="true">${ICONS.star}</span>`)
        .join('');
      return `<div class="rd-rate is-done" role="status"><p>${escapeHtml(s.ratingThanks(snapshot.rated))}</p><span class="rd-stars">${stars}</span></div>`;
    }
    const stars = [1, 2, 3, 4, 5]
      .map((score) => `<button type="button" class="rd-star" data-score="${score}" title="${escapeAttr(s.ratingScoreTitle(score))}">${ICONS.star}</button>`)
      .join('');
    return `<div class="rd-rate"><p>${escapeHtml(s.ratingPrompt)}</p><span class="rd-stars">${stars}</span></div>`;
  }

  #bindRating(node: HTMLElement): void {
    node.querySelectorAll<HTMLElement>('[data-score]').forEach((star) => {
      star.addEventListener('click', () => {
        const score = Number(star.dataset.score);
        if (score >= 1 && score <= 5) {
          this.#handlers.onRate(score);
        }
      });
    });
  }

  /** 转人工后、客服接单前给访客一条等待提示，别让人对着没人应的气泡反复问「在吗」。 */
  #syncWaitingNotice(snapshot: Snapshot): void {
    const node = this.#waitingNode;
    if (!node) {
      return;
    }
    const hint = waitingForAgentHint(snapshot.conversations.find((item) => item.id === snapshot.activeId), this.#lang);
    node.hidden = hint === '';
    node.textContent = hint;
  }

  /** 已结束时收起输入，只留重新发起。继续咨询会另开一轮。 */
  #syncEndedNotice(snapshot: Snapshot): void {
    const node = this.#endedNode;
    if (!node) {
      return;
    }
    const active = snapshot.conversations.find((item) => item.id === snapshot.activeId);
    const ended = active?.status === 'RESOLVED' && !snapshot.offlineTicket.open;
    node.hidden = !ended;
    if (!ended) {
      node.replaceChildren();
      return;
    }
    if (node.querySelector('.rd-begin-new')) {
      return;
    }
    const s = widgetStrings(this.#lang);
    const text = document.createElement('span');
    text.textContent = s.conversationEnded;
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'rd-begin-new';
    button.textContent = s.restartConversation;
    button.addEventListener('click', () => this.#handlers.onBeginNew());
    node.replaceChildren(text, button);
  }

  /**
   * Renders the compact offline quick-entry bar above the composer whenever
   * live chat is unavailable or no agents are online, giving visitors a direct
   * trigger to open the offline leave-a-message / ticket form.
   */
  #syncOfflineBar(snapshot: Snapshot): void {
    const node = this.#offlineBar;
    if (!node) {
      return;
    }
    const isOffline = !snapshot.acceptingLiveChat || snapshot.agentsOnline === 0 || snapshot.offline;
    const visible = snapshot.status === 'READY' && isOffline && !snapshot.offlineTicket.open;
    node.hidden = !visible;
    if (!visible) {
      return;
    }
    const s = widgetStrings(this.#lang);
    const labelText = !snapshot.acceptingLiveChat ? this.#resolvedOfflineMessage(snapshot) : s.offlineBarText;
    const existingBtn = node.querySelector<HTMLButtonElement>('.rd-offline-ticket-btn');
    const existingText = node.querySelector<HTMLSpanElement>('.rd-offline-bar-text');
    if (existingBtn && existingText && existingBtn.textContent === s.offlineLeaveMessage && existingText.textContent === labelText) {
      return;
    }
    node.innerHTML = `<span class="rd-offline-bar-text">${escapeHtml(labelText)}</span><button type="button" class="rd-offline-ticket-btn">${escapeHtml(s.offlineLeaveMessage)}</button>`;
    node.querySelector<HTMLButtonElement>('.rd-offline-ticket-btn')?.addEventListener('click', () => {
      this.#handlers.onOpenOfflineTicket();
    });
  }

  /**
   * Renders and synchronizes the Luminous-styled 6-language offline ticket form
   * and post-submission confirmation card displaying the server-issued ticketNo.
   */
  #syncTicketView(snapshot: Snapshot): void {
    const node = this.#ticketView;
    if (!node) {
      return;
    }
    const ticket = snapshot.offlineTicket;
    node.hidden = !ticket.open;
    if (!ticket.open) {
      return;
    }
    const renderKey = [
      this.#lang,
      ticket.submitting ? '1' : '0',
      ticket.error ?? '',
      ticket.submitted?.ticketNo ?? '',
      snapshot.acceptingLiveChat ? '1' : '0',
    ].join('|');
    if (renderKey === this.#ticketRenderKey) {
      return;
    }
    const prevName = node.querySelector<HTMLInputElement>('[name="contactName"]')?.value;
    const prevContact = node.querySelector<HTMLInputElement>('[name="contact"]')?.value;
    const prevSubject = node.querySelector<HTMLInputElement>('[name="subject"]')?.value;
    const prevDescription = node.querySelector<HTMLTextAreaElement>('[name="description"]')?.value;
    this.#ticketRenderKey = renderKey;
    const s = widgetStrings(this.#lang);

    if (ticket.submitted) {
      const ticketNo = ticket.submitted.ticketNo || 'TK-OK';
      node.innerHTML = `
        <div class="rd-ticket-card rd-ticket-success" role="status" aria-live="polite">
          <div class="rd-ticket-success-badge" aria-hidden="true">✓</div>
          <h3>${escapeHtml(s.ticketSuccessTitle)}</h3>
          <p class="rd-ticket-desc">${escapeHtml(s.ticketSuccessDesc)}</p>
          <div class="rd-ticket-no-box">
            <span>${escapeHtml(s.ticketNoLabel)}</span>
            <strong>${escapeHtml(ticketNo)}</strong>
          </div>
          <div class="rd-ticket-actions">
            <button type="button" class="rd-ticket-submit" data-ticket-action="another">${escapeHtml(s.ticketSubmitAnother)}</button>
            <button type="button" class="rd-ticket-secondary" data-ticket-action="close">${escapeHtml(s.ticketBackToChat)}</button>
          </div>
        </div>`;
      node.querySelector<HTMLButtonElement>('[data-ticket-action="another"]')?.addEventListener('click', () => {
        this.#handlers.onResetOfflineTicket();
      });
      node.querySelector<HTMLButtonElement>('[data-ticket-action="close"]')?.addEventListener('click', () => {
        this.#handlers.onCloseOfflineTicket();
      });
      return;
    }

    const nameVal = prevName ?? this.#options.displayName ?? '';
    const contactVal = prevContact ?? this.#options.email ?? this.#options.phone ?? '';
    const subjectVal = prevSubject ?? '';
    const descVal = prevDescription ?? '';
    const errorHtml = ticket.error
      ? `<div class="rd-ticket-error" role="alert">${escapeHtml(ticket.error)}</div>`
      : '';

    node.innerHTML = `
      <form class="rd-ticket-card" novalidate>
        <div class="rd-ticket-head">
          <div>
            <h3>${escapeHtml(s.ticketTitle)}</h3>
            <p class="rd-ticket-desc">${escapeHtml(s.ticketSubtitle)}</p>
          </div>
          <button type="button" class="rd-ticket-close" data-ticket-action="close" title="${escapeAttr(s.ticketBackToChat)}" aria-label="${escapeAttr(s.ticketBackToChat)}">${ICONS.close}</button>
        </div>
        ${errorHtml}
        <label class="rd-ticket-field">
          <span>${escapeHtml(s.ticketNameLabel)} <b>*</b></span>
          <input type="text" name="contactName" maxlength="80" placeholder="${escapeAttr(s.ticketNamePlaceholder)}" value="${escapeAttr(nameVal)}" ${ticket.submitting ? 'disabled' : ''} required>
        </label>
        <label class="rd-ticket-field">
          <span>${escapeHtml(s.ticketContactLabel)} <b>*</b></span>
          <input type="text" name="contact" maxlength="120" placeholder="${escapeAttr(s.ticketContactPlaceholder)}" value="${escapeAttr(contactVal)}" ${ticket.submitting ? 'disabled' : ''} required>
        </label>
        <label class="rd-ticket-field">
          <span>${escapeHtml(s.ticketSubjectLabel)}</span>
          <input type="text" name="subject" maxlength="120" placeholder="${escapeAttr(s.ticketSubjectPlaceholder)}" value="${escapeAttr(subjectVal)}" ${ticket.submitting ? 'disabled' : ''}>
        </label>
        <label class="rd-ticket-field">
          <span>${escapeHtml(s.ticketQuestionLabel)} <b>*</b></span>
          <textarea name="description" rows="3" maxlength="2000" placeholder="${escapeAttr(s.ticketQuestionPlaceholder)}" ${ticket.submitting ? 'disabled' : ''} required>${escapeHtml(descVal)}</textarea>
        </label>
        <div class="rd-ticket-actions">
          <button type="submit" class="rd-ticket-submit" ${ticket.submitting ? 'disabled' : ''}>${ticket.submitting ? `<span class="rd-ticket-spinner" aria-hidden="true"></span>${escapeHtml(s.ticketSubmitting)}` : escapeHtml(s.ticketSubmit)}</button>
          <button type="button" class="rd-ticket-secondary" data-ticket-action="close" ${ticket.submitting ? 'disabled' : ''}>${escapeHtml(s.ticketBackToChat)}</button>
        </div>
      </form>`;

    node.querySelectorAll<HTMLButtonElement>('[data-ticket-action="close"]').forEach((button) => {
      button.addEventListener('click', () => this.#handlers.onCloseOfflineTicket());
    });
    node.querySelector<HTMLFormElement>('.rd-ticket-card')?.addEventListener('submit', (event) => {
      event.preventDefault();
      if (ticket.submitting) {
        return;
      }
      const contactName = node.querySelector<HTMLInputElement>('[name="contactName"]')?.value ?? '';
      const contact = node.querySelector<HTMLInputElement>('[name="contact"]')?.value ?? '';
      const subject = node.querySelector<HTMLInputElement>('[name="subject"]')?.value ?? '';
      const description = node.querySelector<HTMLTextAreaElement>('[name="description"]')?.value ?? '';
      this.#handlers.onSubmitOfflineTicket({ contactName, contact, subject, description });
    });
  }

  #canRecord(): boolean {
    return typeof MediaRecorder !== 'undefined' && typeof navigator.mediaDevices?.getUserMedia === 'function';
  }

  #setVoiceMode(on: boolean): void {
    if (!on) {
      this.#releaseStuckHold();
    }
    if (on === this.#voiceMode) return;
    this.#voiceMode = on;
    this.#syncVoiceChrome();
  }

  /**
   * 松手事件丢了必须强制收尾：按下状态一直挂着的话，之后每一下都被 #beginHold 静默挡掉。
   * 按取消处理——松手时刻未知，把这段不知道多长的音频发出去更糟。
   */
  #releaseStuckHold(): void {
    if (!this.#fingerDown && !this.#recording && !this.#requestingMicrophone) return;
    this.#fingerDown = false;
    this.#holdCancel = false;
    this.#holdGen += 1;
    this.#reportHoldEnd = false;
    this.#unwatchHoldPointer();
    if (this.#recording) this.#stopRecording(true);
    else this.#releaseLevelMeter();
    this.#paintVoice();
  }

  /** 换肤会拆掉面板，先停掉还在进行的录音，避免麦克风停不下来。 */
  #abandonRecording(): void {
    this.#releaseStuckHold();
    if (this.#voiceToastTimer) {
      clearTimeout(this.#voiceToastTimer);
      this.#voiceToastTimer = undefined;
    }
    this.#voiceMode = false;
  }

  #syncVoiceChrome(): void {
    const mic = this.#root.querySelector('.rd-mic') as HTMLButtonElement | null;
    if (mic) {
      const s = widgetStrings(this.#lang);
      mic.innerHTML = this.#voiceMode ? ICONS.keyboard : ICONS.mic;
      const label = this.#voiceMode ? s.keyboard : s.voice;
      mic.title = label;
      mic.setAttribute('aria-label', label);
      mic.setAttribute('aria-pressed', this.#voiceMode ? 'true' : 'false');
    }
    if (this.#input) this.#input.hidden = this.#voiceMode;
    if (this.#holdButton) this.#holdButton.hidden = !this.#voiceMode;
    this.#syncSendButton();
    this.#paintVoice();
  }

  #beginHold(pointerId: number, clientY: number, source: 'mouse' | 'touch'): void {
    if (this.#fingerDown || this.#recording) return;
    if (!this.#canRecord()) {
      this.#flashRecordingError(widgetStrings(this.#lang).micNotSupported);
      return;
    }
    this.#fingerDown = true;
    this.#holdCancel = false;
    this.#holdInterrupted = false;
    this.#reportHoldEnd = false;
    this.#heardSound = false;
    this.#canMeter = false;
    this.#holdStartY = clientY;
    this.#holdGen += 1;
    const gen = this.#holdGen;
    if (source === 'mouse') {
      const hold = this.#holdButton;
      if (hold) {
        try {
          hold.setPointerCapture(pointerId);
        } catch {
          // 指针可能在按下的同一瞬间已经结束。
        }
      }
      this.#watchHoldPointer(pointerId);
    } else {
      this.#watchHoldTouch(pointerId);
    }
    this.#armLevelMeter();
    this.#paintVoice();
    if (this.#requestingMicrophone) {
      void this.#startRecordingWhenIdle(gen);
      return;
    }
    void this.#startRecording(gen);
  }

  /** 上一次开麦还没返回时又按住了，等那次结束再开始这一次。 */
  async #startRecordingWhenIdle(gen: number): Promise<void> {
    while (this.#requestingMicrophone && gen === this.#holdGen) {
      await new Promise((resolve) => setTimeout(resolve, 40));
    }
    if (gen !== this.#holdGen || this.#recording) return;
    if (!this.#fingerDown) {
      if (this.#reportHoldEnd) {
        this.#reportHoldEnd = false;
        this.#paintVoice();
        this.#flashHoldEnd();
      }
      return;
    }
    await this.#startRecording(gen);
  }

  #watchHoldPointer(pointerId: number): void {
    this.#unwatchHoldPointer();
    this.#holdPointerId = pointerId;
    this.#holdWatch = (watchEvent: PointerEvent) => {
      if (watchEvent.pointerId !== pointerId) return;
      if (watchEvent.type === 'pointermove') {
        this.#moveHold(watchEvent);
        return;
      }
      this.#finishHold(watchEvent.pointerId, watchEvent.type === 'pointercancel');
    };
    window.addEventListener('pointermove', this.#holdWatch, true);
    window.addEventListener('pointerup', this.#holdWatch, true);
    window.addEventListener('pointercancel', this.#holdWatch, true);
  }

  #watchHoldTouch(pointerId: number): void {
    this.#unwatchHoldPointer();
    this.#holdPointerId = pointerId;
    this.#holdTouchWatch = (event: TouchEvent) => {
      const ended = event.type === 'touchend' || event.type === 'touchcancel';
      const list = ended ? event.changedTouches : event.touches;
      const mine = Array.from(list).find((item) => item.identifier === pointerId);
      if (!mine) return;
      if (event.type === 'touchmove') {
        event.preventDefault();
        this.#moveHoldY(mine.clientY);
        return;
      }
      this.#finishHold(pointerId, event.type === 'touchcancel');
    };
    window.addEventListener('touchmove', this.#holdTouchWatch, { capture: true, passive: false });
    window.addEventListener('touchend', this.#holdTouchWatch, { capture: true, passive: false });
    window.addEventListener('touchcancel', this.#holdTouchWatch, { capture: true, passive: false });
  }

  #unwatchHoldPointer(): void {
    if (this.#holdWatch) {
      window.removeEventListener('pointermove', this.#holdWatch, true);
      window.removeEventListener('pointerup', this.#holdWatch, true);
      window.removeEventListener('pointercancel', this.#holdWatch, true);
      this.#holdWatch = undefined;
    }
    if (this.#holdTouchWatch) {
      window.removeEventListener('touchmove', this.#holdTouchWatch, true);
      window.removeEventListener('touchend', this.#holdTouchWatch, true);
      window.removeEventListener('touchcancel', this.#holdTouchWatch, true);
      this.#holdTouchWatch = undefined;
    }
    this.#holdPointerId = undefined;
  }

  #moveHold(event: PointerEvent): void {
    if (this.#holdPointerId != null && event.pointerId !== this.#holdPointerId) return;
    this.#moveHoldY(event.clientY);
  }

  #moveHoldY(clientY: number): void {
    if (!this.#fingerDown) return;
    const cancel = this.#holdStartY - clientY > 80;
    if (cancel === this.#holdCancel) return;
    this.#holdCancel = cancel;
    this.#paintVoice(this.#recording ? Date.now() - this.#recordStartedAt : undefined);
  }

  #finishHold(pointerId: number, interrupted: boolean): void {
    if (this.#holdPointerId != null && pointerId !== this.#holdPointerId) return;
    if (!this.#fingerDown && !this.#recording) return;
    this.#unwatchHoldPointer();
    const recording = this.#recording;
    this.#fingerDown = false;
    if (interrupted) this.#holdInterrupted = true;
    if (recording) {
      this.#stopRecording(this.#holdCancel);
      return;
    }
    this.#paintVoice();
    // 麦克风还在打开时，等请求结束再提示，避免和失败文案叠在一起。
    if (this.#requestingMicrophone) {
      this.#reportHoldEnd = true;
      return;
    }
    this.#flashHoldEnd();
  }

  #flashHoldEnd(): void {
    const s = widgetStrings(this.#lang);
    if (this.#holdCancel) {
      this.#flashRecordingError(s.micCancelled);
      return;
    }
    if (this.#holdInterrupted) {
      this.#flashRecordingError(s.micNotStarted);
      return;
    }
    this.#flashRecordingError(s.micHoldUntilRecording);
  }

  #paintVoice(elapsedMs?: number): void {
    const s = widgetStrings(this.#lang);
    const holding = this.#fingerDown || this.#recording;
    const cancel = holding && this.#holdCancel;
    const silent = this.#recording && this.#canMeter && !this.#heardSound;
    this.#composer?.classList.toggle('is-holding', holding && !cancel && !silent);
    this.#composer?.classList.toggle('is-silent', holding && !cancel && silent);
    this.#composer?.classList.toggle('is-cancel', cancel);
    const hold = this.#holdButton;
    if (hold) {
      const label = cancel
        ? s.holdReleaseCancel
        : !holding
          ? s.holdToTalk
          : !this.#recording
            ? s.micOpening
            : silent
              ? s.micNoSound
              : s.micRecording;
      hold.textContent = label;
      hold.setAttribute('aria-label', label.replace(/\s/g, ''));
      hold.setAttribute('aria-pressed', holding ? 'true' : 'false');
    }
    const mask = this.#voiceMask;
    if (!mask) return;
    mask.hidden = !holding;
    mask.classList.toggle('is-cancel', cancel);
    mask.classList.toggle('is-silent', silent);
    mask.classList.toggle('is-live', this.#recording && this.#canMeter && this.#heardSound && !cancel);
    const tip = mask.querySelector('.rd-voice-tip');
    if (tip) {
      tip.textContent = cancel
        ? s.holdReleaseCancelTip
        : !this.#recording
          ? s.micOpeningTip
          : silent
            ? s.micNoSoundTip
            : s.micRecordingTip;
    }
    const waves = mask.querySelector('.rd-voice-waves') as HTMLElement | null;
    const cancelIcon = mask.querySelector('.rd-voice-cancel') as HTMLElement | null;
    const count = mask.querySelector('.rd-voice-count') as HTMLElement | null;
    const left = elapsedMs == null ? Number.POSITIVE_INFINITY : Math.max(0, 60_000 - elapsedMs);
    const showCount = this.#recording && !cancel && left <= 10_000;
    if (cancelIcon) cancelIcon.hidden = !cancel;
    if (count) {
      count.hidden = !showCount;
      if (showCount) count.textContent = String(Math.max(1, Math.ceil(left / 1000)));
    }
    if (waves) waves.hidden = cancel || showCount;
  }

  #armLevelMeter(): void {
    if (this.#audioContext) {
      void this.#audioContext.resume();
      return;
    }
    const Ctor = window.AudioContext
      ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctor) return;
    try {
      this.#audioContext = new Ctor();
      void this.#audioContext.resume();
    } catch {
      this.#audioContext = undefined;
    }
  }

  #attachLevelMeter(stream: MediaStream): void {
    const ctx = this.#audioContext;
    if (!ctx) return;
    // 音量只看复制出来的音轨，避免和录音抢同一路麦克风。
    const monitor = stream.clone();
    this.#monitorStream = monitor;
    const gen = this.#holdGen;
    void ctx.resume().then(() => {
      if (gen !== this.#holdGen || !this.#recording || this.#monitorStream !== monitor || ctx.state !== 'running') {
        monitor.getTracks().forEach((track) => track.stop());
        if (this.#monitorStream === monitor) this.#monitorStream = undefined;
        return;
      }
      try {
        const source = ctx.createMediaStreamSource(monitor);
        const analyser = ctx.createAnalyser();
        analyser.fftSize = 256;
        source.connect(analyser);
        const bins = new Uint8Array(analyser.fftSize);
        const bars = this.#voiceMask?.querySelectorAll<HTMLElement>('.rd-voice-waves i');
        this.#canMeter = true;
        this.#levelTimer = setInterval(() => {
          if (!this.#recording) return;
          analyser.getByteTimeDomainData(bins);
          let sum = 0;
          for (let index = 0; index < bins.length; index += 1) {
            const sample = ((bins[index] ?? 128) - 128) / 128;
            sum += sample * sample;
          }
          const rms = Math.sqrt(sum / bins.length);
          if (rms > 0.015 && !this.#heardSound) {
            this.#heardSound = true;
            this.#paintVoice(Date.now() - this.#recordStartedAt);
          }
          const heard = this.#heardSound;
          bars?.forEach((bar, index) => {
            if (!heard) {
              bar.style.transform = '';
              return;
            }
            const value = bins[Math.min(bins.length - 1, Math.floor((index + 0.5) * bins.length / bars.length))] ?? 128;
            const amp = Math.min(1, Math.abs(value - 128) / 32);
            bar.style.transform = `scaleY(${(0.35 + amp * 2.2).toFixed(2)})`;
          });
        }, 80);
        this.#paintVoice(Date.now() - this.#recordStartedAt);
      } catch {
        this.#canMeter = false;
        monitor.getTracks().forEach((track) => track.stop());
        if (this.#monitorStream === monitor) this.#monitorStream = undefined;
      }
    }).catch(() => {
      this.#canMeter = false;
      monitor.getTracks().forEach((track) => track.stop());
      if (this.#monitorStream === monitor) this.#monitorStream = undefined;
    });
  }

  #releaseLevelMeter(): void {
    if (this.#levelTimer) {
      clearInterval(this.#levelTimer);
      this.#levelTimer = undefined;
    }
    this.#canMeter = false;
    this.#heardSound = false;
    this.#monitorStream?.getTracks().forEach((track) => track.stop());
    this.#monitorStream = undefined;
    this.#voiceMask?.classList.remove('is-live');
    this.#voiceMask?.querySelectorAll<HTMLElement>('.rd-voice-waves i').forEach((bar) => {
      bar.style.transform = '';
    });
    const ctx = this.#audioContext;
    this.#audioContext = undefined;
    if (ctx && ctx.state !== 'closed') void ctx.close();
  }

  async #startRecording(gen: number): Promise<void> {
    if (this.#recording || this.#requestingMicrophone) return;
    this.#requestingMicrophone = true;
    let stream: MediaStream;
    try {
      stream = await requestMicrophone(() => navigator.mediaDevices.getUserMedia({ audio: true }));
    } catch (error) {
      const s = widgetStrings(this.#lang);
      const message = error instanceof Error && error.message.includes('授权未完成')
        ? error.message
        : s.micPermissionDenied;
      const newerHold = gen !== this.#holdGen && this.#fingerDown;
      if (!newerHold) {
        if (gen === this.#holdGen) {
          this.#fingerDown = false;
          this.#unwatchHoldPointer();
        }
        this.#reportHoldEnd = false;
        this.#releaseLevelMeter();
        this.#paintVoice();
        this.#flashRecordingError(message);
      }
      return;
    } finally {
      this.#requestingMicrophone = false;
    }
    if (gen !== this.#holdGen || !this.#fingerDown) {
      stream.getTracks().forEach((track) => track.stop());
      const newerHold = gen !== this.#holdGen && this.#fingerDown;
      if (!newerHold) this.#releaseLevelMeter();
      const endedThisGesture = gen === this.#holdGen && !this.#fingerDown;
      if (endedThisGesture || (this.#reportHoldEnd && !this.#fingerDown && !this.#recording)) {
        this.#reportHoldEnd = false;
        this.#paintVoice();
        this.#flashHoldEnd();
      }
      return;
    }
    let recorder: MediaRecorder;
    try {
      const mimeType = ['audio/webm;codecs=opus', 'audio/webm', 'audio/mp4'].find((type) =>
        MediaRecorder.isTypeSupported(type),
      );
      recorder = new MediaRecorder(stream, mimeType ? { mimeType } : undefined);
    } catch {
      stream.getTracks().forEach((track) => track.stop());
      this.#fingerDown = false;
      this.#unwatchHoldPointer();
      this.#releaseLevelMeter();
      this.#paintVoice();
      this.#flashRecordingError(widgetStrings(this.#lang).micCannotStart);
      return;
    }
    this.#recorder = recorder;
    this.#recordChunks = collectRecordingChunks(recorder);
    recorder.addEventListener('stop', () => {
      stream.getTracks().forEach((track) => track.stop());
    });
    try {
      recorder.start(200);
    } catch {
      if (recorder.state === 'inactive') {
        try {
          recorder.start();
        } catch {
          // 分片启动失败时再试一次；仍失败则按未开始处理。
        }
      }
    }
    const started = recorder.state === 'recording';
    if (!started) {
      stream.getTracks().forEach((track) => track.stop());
      this.#fingerDown = false;
      this.#unwatchHoldPointer();
      this.#releaseLevelMeter();
      this.#recorder = undefined;
      this.#recordChunks = [];
      this.#paintVoice();
      this.#flashRecordingError(widgetStrings(this.#lang).micCannotStart);
      return;
    }
    this.#recording = true;
    this.#recordStartedAt = Date.now();
    this.#attachLevelMeter(stream);
    this.#paintVoice(0);
    this.#recordTimer = setInterval(() => {
      const elapsed = Date.now() - this.#recordStartedAt;
      if (elapsed >= 60_000) {
        this.#fingerDown = false;
        this.#holdCancel = false;
        this.#unwatchHoldPointer();
        this.#stopRecording(false);
        return;
      }
      this.#paintVoice(elapsed);
    }, 200);
    if (!this.#fingerDown) this.#stopRecording(this.#holdCancel);
  }

  #stopRecording(cancel: boolean): void {
    const recorder = this.#recorder;
    if (!recorder || !this.#recording) return;
    const elapsed = Date.now() - this.#recordStartedAt;
    const silent = this.#canMeter && !this.#heardSound;
    this.#recording = false;
    this.#holdCancel = false;
    if (this.#recordTimer) {
      clearInterval(this.#recordTimer);
      this.#recordTimer = undefined;
    }
    this.#releaseLevelMeter();
    this.#paintVoice();
    this.#recorder = undefined;
    const chunks = this.#recordChunks;
    this.#recordChunks = [];
    const deliver = !cancel && elapsed >= 1_000 && !silent;
    const tooShort = elapsed < 1_000;
    recorder.addEventListener('stop', () => {
      if (cancel) return;
      if (!deliver || chunks.length === 0) {
        const s = widgetStrings(this.#lang);
        this.#flashRecordingError(tooShort ? s.micTooShort : s.micNoAudio);
        return;
      }
      this.#handlers.onVoice(new Blob(chunks, { type: recorder.mimeType || 'audio/webm' }), elapsed);
    });
    try {
      recorder.stop();
    } catch {
      const s = widgetStrings(this.#lang);
      if (!cancel) this.#flashRecordingError(tooShort ? s.micTooShort : s.micNoAudio);
    }
  }

  #flashRecordingError(message: string): void {
    const toast = this.#voiceToast;
    if (!toast) return;
    const text = toast.querySelector('span');
    if (text) text.textContent = message;
    toast.hidden = false;
    if (this.#voiceToastTimer) clearTimeout(this.#voiceToastTimer);
    this.#voiceToastTimer = setTimeout(() => {
      toast.hidden = true;
    }, message.length > 12 ? 2_200 : 1_400);
  }

  #autoGrow(): void {
    const input = this.#input;
    if (!input) {
      return;
    }
    input.style.height = 'auto';
    input.style.overflowY = 'hidden';
    // border-box 的 scrollHeight 不包含边框，少算边框会让单行内容也溢出。
    const style = getComputedStyle(input);
    const border = (parseFloat(style.borderTopWidth) || 0)
      + (parseFloat(style.borderBottomWidth) || 0);
    const height = input.scrollHeight + border;
    input.style.height = Math.min(height, 120) + 'px';
    input.style.overflowY = height > 120 ? 'auto' : 'hidden';
    this.#syncComposerHeight();
  }

  /**
   * 同步底部输入区高度 CSS 变量，确保悬浮表情面板始终贴合输入框上方而不遮挡输入内容。
   */
  #syncComposerHeight(): void {
    const composer = this.#composer;
    if (!composer) return;
    const h = composer.offsetHeight || 112;
    composer.style.setProperty('--rd-composer-h', `${h}px`);
  }

  #sanitizeCss(css: string): string {
    // The widget lives in its own shadow root, so host CSS cannot leak out. We
    // still strip tags that could prematurely close the <style> element.
    return css.replace(/<\/(style|script)/gi, '').replace(/<script/gi, '');
  }

  get #officialSupport(): boolean {
    return this.#options.inboxKey === OFFICIAL_SUPPORT_INBOX;
  }

  #brandImg(role: 'header' | 'bot' | 'agent'): string {
    const src = brandImageUrl(this.#options, role);
    if (!src) return role === 'header' ? ICONS.chat : ICONS.headset;
    const mascot = this.#officialSupport && role === 'bot';
    const alt = this.#officialSupport && role === 'header' ? 'KeenChat' : '';
    return `<img class="rd-brand-img${mascot ? ' rd-mascot' : ''}" src="${escapeAttr(src)}" alt="${alt}" decoding="async">`;
  }

  #peerAvatarHtml(automated: boolean): string {
    return `<span class="rd-avatar sm">${this.#brandImg(automated ? 'bot' : 'agent')}</span>`;
  }

  /** 产品内部称呼，不能出现在访客侧回复人名。 */
  #isProductSenderName(name: string): boolean {
    const n = name.trim();
    if (!n) return true;
    return (
      n === '通语助手' ||
      n === '语聊助手' ||
      n === '通语客服' ||
      n === '语聊客服' ||
      n === 'AI 助手' ||
      n === 'AI助手' ||
      n === '客服助手'
    );
  }

  /** 嵌入页顶部名称。宿主 title 优先于入口聊天窗口名称。 */
  #windowTitle(channelTitle?: string): string {
    return windowTitle(this.#resolvedTitle(), channelTitle, this.#options.embedded, this.#lang);
  }

  /** 嵌入方对外名称：窗口名 →「在线客服」/ Live Support。 */
  #embedSenderName(snapshot: Snapshot): string {
    const name = this.#windowTitle(snapshot.automation?.channelTitle);
    if (name && !this.#isProductSenderName(name)) {
      return name;
    }
    return widgetStrings(this.#lang).defaultEmbeddedTitle;
  }

  /** 自动回复展示名：嵌入给谁就显示谁，不用产品品牌名。 */
  #automationSenderName(snapshot: Snapshot, message: ChatMessage): string {
    const meta =
      typeof message.metadata?.senderName === 'string' ? message.metadata.senderName.trim() : '';
    if (meta && !this.#isProductSenderName(meta)) {
      return meta;
    }
    return this.#embedSenderName(snapshot);
  }

  /** 人工 / AI 消息：真人姓名保留；产品内部名换成嵌入方名称。 */
  #peerSenderName(snapshot: Snapshot, message: ChatMessage): string {
    const raw = message.senderName?.trim() || '';
    if (raw && !this.#isProductSenderName(raw)) {
      return raw;
    }
    return this.#embedSenderName(snapshot);
  }

  #styles(): string {
    const light = this.#options.theme !== 'dark';
    const accent = this.#options.primaryColor;
    const actionFill = accent.toLowerCase() === '#635bff'
      ? 'linear-gradient(110deg, #773cff, #6904dc)'
      : `linear-gradient(110deg, ${accent}, color-mix(in srgb, ${accent} 92%, black))`;
    // 浅色品牌主色（彩站黄/奶油顶栏）不能直接当字色，否则常见问题芯片白底上看不见。
    const accentInk = onAccentInk(accent, light);
    const questionInk = chipInk(accent, light);
    const radius = this.#options.bubbleRadius ?? 12;
    const fontStack = this.#options.fontFamily ||
      'system-ui, -apple-system, "Segoe UI", "PingFang SC", "Microsoft YaHei", "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif';
    const side = this.#options.position === 'left' ? 'left' : 'right';
    return `
:host { all: initial; }
:host { --rd-accent: ${accent}; --rd-accent-ink: ${accentInk}; --rd-chip-ink: ${questionInk}; --rd-radius: ${radius}px; --rd-radius-sm: ${Math.max(0, radius - 8)}px; --rd-font: ${fontStack}; }
* { box-sizing: border-box; }
/* 隐藏属性必须压过组件布局，避免文件输入框或导航按钮泄漏到界面。 */
[hidden] { display: none !important; }
.rd-launcher-slot, .rd-panel-slot { position: fixed; z-index: ${this.#options.zIndex}; ${side}: 20px; }
.rd-launcher-slot { bottom: calc(20px + var(--kc-bottom-clearance, 0px)); }
.rd-panel-slot { bottom: 20px; }
.rd-launcher {
  display: inline-flex; align-items: center; gap: 8px; border: 1px solid var(--rd-accent, ${accent}); cursor: pointer;
  border-radius: var(--rd-radius, 12px); padding: 10px 14px; font: 600 14px/1.2 var(--rd-font);
  color: var(--rd-accent-ink, ${accentInk}); background: var(--rd-accent, ${accent});
}
.rd-launcher:hover { filter: brightness(1.05); }
.rd-launcher:focus-visible { outline: 2px solid ${accent}; outline-offset: 2px; }
.rd-launcher-icon svg { width: 20px; height: 20px; fill: none; stroke: currentColor; stroke-width: 1.8; display: block; }
.rd-launcher-badge {
  position: absolute; top: -6px; ${side === 'right' ? 'right: -4px' : 'left: -4px'};
  min-width: 20px; height: 20px; padding: 0 6px; border-radius: 999px; background: #ff4d4f; color: #fff;
  font: 600 12px/20px system-ui, sans-serif; text-align: center;
}
.rd-launcher.is-open .rd-launcher-label { display: none; }
.rd-panel {
  position: fixed; bottom: 20px; ${side}: 20px; width: 400px; max-width: calc(100vw - 32px);
  height: min(640px, calc(100vh - 40px)); display: flex; flex-direction: column; overflow: hidden;
  border-radius: 12px; background: ${light ? '#ffffff' : '#171b24'}; color: ${light ? '#1f2329' : '#eef2f1'};
  border: 1px solid ${light ? '#e5e6eb' : '#2a3431'}; box-shadow: 0 8px 40px rgba(31,35,41,.12);
  font: 14px/1.55 var(--rd-font);
}
.rd-panel[hidden] { display: none; }
${this.#options.embedded ? `
/* 嵌入 iframe 时必须跟宿主盒子走 100%，不能用 vw/vh/dvh：
   宿主（尤其 Flutter Web）常把 iframe 裁成安全区高度，dvh 仍按整屏算会导致
   内部布局比看得见的区域更高，常见问题按钮和输入框都点空。 */
.rd-panel-slot, .rd-panel { top: 0; right: 0; bottom: 0; left: 0; width: 100%; max-width: none; height: 100%; max-height: none; border: 0; border-radius: 0; box-shadow: none; }
` : ''}
.rd-header {
  display: flex; align-items: center; justify-content: space-between; gap: 12px;
  padding: 14px 18px; background: ${light ? '#ffffff' : '#1e1f24'}; color: ${light ? '#111827' : '#ffffff'};
  border-bottom: 1px solid ${light ? '#f3f4f6' : '#2b2f37'};
}
.rd-header-main { display: flex; align-items: center; gap: 12px; min-width: 0; }
.rd-heading { display: flex; flex-direction: column; min-width: 0; gap: 2px; }
.rd-service-subtitle { display: none; }
.rd-heading strong { font-size: 16px; font-weight: 600; letter-spacing: -0.01em; }
.rd-subtitle { font-size: 13px; color: ${light ? '#6b7280' : '#9ca3af'}; display: flex; align-items: center; gap: 6px; }
.rd-subtitle.is-online::before { content: ''; width: 8px; height: 8px; border-radius: 50%; background: #10b981; }
.rd-header-actions { display: flex; flex: none; align-items: center; gap: 8px; }
.rd-avatar {
  display: inline-flex; align-items: center; justify-content: center; width: 36px; height: 36px; flex: none;
  border-radius: 6px; background: ${accent}; color: #ffffff;
}
.rd-avatar svg { width: 20px; height: 20px; fill: none; stroke: currentColor; stroke-width: 2; }
.rd-avatar.lg { width: 52px; height: 52px; background: ${accent}1a; color: ${accent}; }
.rd-avatar.lg svg { width: 26px; height: 26px; }
.rd-avatar.sm { width: 28px; height: 28px; background: color-mix(in srgb, var(--rd-accent, ${accent}) 10%, transparent); color: var(--rd-accent, ${accent}); align-self: flex-end; }
.rd-avatar.sm svg { width: 15px; height: 15px; }
.rd-brand-img { width: 100%; height: 100%; object-fit: cover; border-radius: inherit; display: block; }
.rd-launcher-logo { width: 24px; height: 24px; border-radius: 6px; object-fit: cover; display: block; }
.rd-icon {
  display: inline-flex; align-items: center; justify-content: center; width: 36px; height: 36px; padding: 0;
  border: 0; border-radius: 10px; background: transparent; color: inherit; cursor: pointer; transition: background-color 0.12s, color 0.12s, border-color 0.12s;
}
.rd-icon svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; }
.rd-icon:hover { background: ${light ? '#f3f4f6' : '#374151'}; color: ${accent}; }
.rd-panel .rd-attach:hover, .rd-panel .rd-mic:hover { background: ${light ? '#f3f4f6' : '#374151'}; color: ${accent}; }
.rd-searchbar { display: flex; align-items: center; gap: 8px; padding: 12px 16px; border-bottom: 1px solid ${light ? '#f3f4f6' : '#2b2f37'}; }
.rd-searchbar[hidden] { display: none; }
.rd-search-input {
  flex: 1; border: 1px solid ${light ? '#e5e7eb' : '#374151'}; border-radius: 12px; padding: 8px 14px;
  font: inherit; font-size: 16px; background: ${light ? '#f9fafb' : '#1f2937'}; color: inherit; outline: none; transition: background-color 0.12s, color 0.12s, border-color 0.12s;
}
.rd-search-input:focus { border-color: ${accent}; background: ${light ? '#ffffff' : '#111827'}; }
.rd-body { position: relative; flex: 1; min-height: 0; display: flex; overflow: hidden; background: ${light ? '#f9fafb' : '#111827'}; }
.rd-thread { position: relative; flex: 1; display: flex; flex-direction: column; min-height: 0; }
.rd-messages { background: ${light ? '#f7f8fa' : '#171b24'}; flex: 1; overflow-y: auto; padding: 20px 18px 12px; display: flex; flex-direction: column; gap: 16px; scrollbar-width: thin; }
.rd-messages::-webkit-scrollbar { width: 6px; }
.rd-messages::-webkit-scrollbar-thumb { background: ${light ? '#d1d5db' : '#4b5563'}; border-radius: 3px; }
.rd-channel{padding:10px 16px;border-top:1px solid #edf0f5;background:${light ? '#fff' : '#1f2937'};max-height:104px;overflow:auto;flex-shrink:0}.rd-channel[hidden]{display:none}.rd-channel-row{display:flex;gap:8px;flex-wrap:wrap}.rd-channel-chip{font:inherit;font-size:12px;color:var(--rd-chip-ink,${questionInk});background:color-mix(in srgb,var(--rd-accent,${accent}) 16%,${light ? '#ffffff' : '#171b24'});border:1px solid color-mix(in srgb,var(--rd-accent,${accent}) 40%,transparent);border-radius:6px;padding:7px 10px;text-decoration:none;cursor:pointer;touch-action:manipulation;-webkit-tap-highlight-color:transparent}.rd-welcome-suggestions{margin:12px 0 20px 38px}.rd-guide-title{color:#6b7280;font-size:12px;margin-bottom:8px}.rd-channel-card{display:flex;gap:12px;border:1px solid #edf0f5;border-radius:8px;padding:12px;margin:8px 0}.rd-channel-card img{width:56px;height:56px;object-fit:cover;border-radius:6px}.rd-channel-card p{font-size:12px;color:#6b7280;margin:5px 0}.rd-empty { display: flex; align-items: flex-start; gap: 10px; color: inherit; padding: 12px 0; }
.rd-empty p { margin: 0; max-width: 280px; line-height: 1.8; padding: 12px 14px; border-radius: 3px 12px 12px; background: ${light ? '#ffffff' : '#1f2937'}; border: 1px solid ${light ? '#eef0f1' : '#374151'}; }
.rd-empty small { display: block; max-width: 280px; margin-top: 12px; font-size: 11px; line-height: 1.7; color: ${light ? '#858d97' : '#a8aebb'}; }
.rd-empty .rd-avatar { align-self: flex-start; }
.rd-more { align-self: center; border: 1px solid ${light ? '#e5e6eb' : '#2a3431'}; background: ${light ? '#ffffff' : '#1f2329'}; color: ${accent}; font: 500 13px system-ui; cursor: pointer; padding: 5px 12px; border-radius: 6px; }
.rd-more:hover { background: ${accent}0a; }
.rd-day { align-self: center; font-size: 12px; font-weight: 500; color: ${light ? '#6b7280' : '#9ca3af'}; margin: 8px 0; }
.rd-thread-loading { align-self: center; margin: 28px 0; font-size: 12px; color: ${light ? '#8c93a3' : '#8b91a0'}; }
.rd-unread { display: flex; align-items: center; gap: 12px; font-size: 12px; font-weight: 500; color: #ef4444; margin: 8px 0; }
.rd-unread::before, .rd-unread::after { content: ''; flex: 1; height: 1px; background: #ef444433; }
.rd-row { display: flex; gap: 10px; align-items: flex-end; }
.rd-row.is-mine { justify-content: flex-end; }
.rd-bubble-group { display: flex; flex-direction: column; gap: 6px; max-width: 80%; }
.rd-row.is-mine .rd-bubble-group { align-items: flex-end; }
.rd-sender { font-size: 13px; font-weight: 500; color: ${light ? '#6b7280' : '#9ca3af'}; margin-bottom: 2px; }
  .rd-ai-badge { display: inline-flex; align-items: center; justify-content: center; margin-left: 6px; padding: 0 6px; height: 16px; font-size: 10px; font-weight: 700; line-height: 1; color: #fff; background: ${accent}; border-radius: 4px; vertical-align: middle; letter-spacing: .5px; }
  .rd-ai-note { font-size: 11px; color: ${light ? '#9ca3af' : '#8b91a0'}; display: inline-flex; align-items: center; gap: 6px; margin-top: 2px; }
  .rd-handoff-btn { border: 1px solid ${accent}; color: ${accent}; background: transparent; border-radius: 999px; padding: 1px 10px; font-size: 11px; line-height: 1.6; cursor: pointer; transition: background .15s, color .15s; }
  .rd-handoff-btn:hover { background: ${accent}; color: #fff; }
.rd-bubble-wrap { position: relative; display: flex; align-items: center; gap: 6px; max-width: 100%; }
.rd-row.is-mine .rd-bubble-wrap { flex-direction: row-reverse; }
  .rd-bubble {
  padding: 8px 12px; border-radius: var(--rd-radius, 12px); background: ${light ? '#ffffff' : '#1f2937'};
  color: ${light ? '#111827' : '#f9fafb'}; word-break: break-word; white-space: normal;
  min-width: 0; border: 1px solid ${light ? '#e5e6eb' : '#374151'};
  user-select: text; -webkit-user-select: text;
}
.rd-row.is-mine .rd-bubble { background: ${light ? accent + "14" : accent + "38"}; color: ${light ? "#1f2329" : "#eef2f6"}; border-color: ${light ? accent + "20" : accent + "44"}; }
.rd-bubble a { color: inherit; text-decoration: underline; }
.rd-bubble img, .rd-bubble video { display: block; max-width: 100%; border-radius: 10px; }
.rd-bubble audio { width: 100%; }
.rd-bubble.is-recalled { font-size: 12px; opacity: .7; font-style: normal; }
.rd-caption { margin-top: 8px; line-height: 1.55; }
.rd-quote-btn {
  opacity: 0; border: 1px solid ${light ? '#e5e6eb' : '#2a3431'}; background: ${light ? '#ffffff' : '#1f2937'}; color: ${light ? '#6b7280' : '#9ca3af'}; cursor: pointer;
  width: 28px; height: 28px; border-radius: 6px; flex: none;
  display: flex; align-items: center; justify-content: center;
}
.rd-quote-btn svg { width: 14px; height: 14px; fill: none; stroke: currentColor; stroke-width: 2; }
.rd-row:hover .rd-quote-btn, .rd-row.is-actions-open .rd-quote-btn { opacity: 1; transform: scale(1); }
.rd-row .rd-quote-btn { transform: scale(0.8); }
.rd-quote-btn:hover { color: ${accent}; }
/* 触屏无 hover：引用按钮常显半透明，避免「功能像没做」。 */
@media (hover: none) {
  .rd-quote-btn { opacity: .55; transform: scale(1); }
}
.rd-quote { display: flex; flex-direction: column; gap: 4px; padding: 6px 10px; margin-bottom: 6px; border-left: 3px solid ${light ? '#d1d5db' : '#4b5563'}; border-radius: 6px; background: ${light ? 'rgba(0,0,0,0.03)' : 'rgba(255,255,255,0.05)'}; font-size: 12px; }
.rd-quote strong { font-weight: 600; opacity: .85; }
.rd-quote em { font-style: normal; opacity: .75; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
.rd-forwarded { display: block; font-size: 11px; opacity: .7; margin-bottom: 4px; }
.rd-image {
  display: block; margin: -4px; padding: 0; border: 0; background: transparent; cursor: zoom-in;
  max-width: 100%;
}
.rd-image img { max-width: min(100%, 240px); max-height: 260px; min-width: 96px; min-height: 72px; object-fit: cover; border-radius: 10px; display: block; background: ${light ? '#eef0f3' : '#2a3140'}; }
.rd-image.is-broken {
  margin: 0; min-width: 148px; min-height: 88px; border-radius: 10px;
  background: ${light ? '#f3f4f6' : '#2a3140'}; cursor: pointer;
  display: inline-flex; align-items: center; justify-content: center;
}
.rd-image-fallback { font-size: 12px; color: ${light ? '#6b7280' : '#9ca3af'}; padding: 12px; }
.rd-caption + .rd-image, .rd-image + .rd-caption { margin-top: 0; }
.rd-bubble:has(> .rd-image:first-child) { padding-top: 8px; }
.rd-msg-menu {
  position: absolute; z-index: 35; display: flex; gap: 0; border-radius: 10px; overflow: hidden;
  background: ${light ? '#ffffff' : '#1f2937'}; border: 1px solid ${light ? '#e5e6eb' : '#374151'};
  box-shadow: 0 8px 24px rgba(15,18,25,.16);
}
.rd-msg-menu[hidden] { display: none !important; }
.rd-msg-menu button {
  border: 0; background: transparent; color: inherit; font: 500 13px system-ui, sans-serif;
  padding: 10px 14px; cursor: pointer;
}
.rd-msg-menu button + button { border-left: 1px solid ${light ? '#eef0f3' : '#374151'}; }
.rd-msg-menu button:hover { background: ${light ? '#f3f4f6' : '#374151'}; color: ${accent}; }
.rd-lightbox {
  position: absolute; inset: 0; z-index: 40; display: flex; align-items: center; justify-content: center;
  background: rgba(15, 18, 25, 0.88); padding: 56px 16px 24px;
}
.rd-lightbox[hidden] { display: none !important; }
.rd-lightbox-toolbar {
  position: absolute; top: 12px; right: 12px; display: flex; align-items: center; gap: 8px;
}
.rd-lightbox-download {
  height: 36px; padding: 0 12px; border-radius: 18px; text-decoration: none;
  background: rgba(255,255,255,.14); color: #fff; display: inline-flex; align-items: center;
  font: 500 13px system-ui, sans-serif;
}
.rd-lightbox-download:hover { background: rgba(255,255,255,.24); }
.rd-lightbox-img { max-width: 100%; max-height: 100%; object-fit: contain; border-radius: 8px; box-shadow: 0 12px 40px rgba(0,0,0,.35); }
.rd-lightbox-close {
  width: 36px; height: 36px; border: 0; border-radius: 18px;
  background: rgba(255,255,255,.14); color: #fff; display: inline-flex; align-items: center; justify-content: center; cursor: pointer;
}
.rd-lightbox-close svg { width: 18px; height: 18px; }
.rd-lightbox-close:hover { background: rgba(255,255,255,.24); }
:host(.rd-lightbox-open) .rd-messages { overflow: hidden; }
.rd-file, .rd-bubble .rd-file {
  display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px;
  background: ${light ? '#f3f4f6' : '#374151'}; color: inherit; text-decoration: none; border: 1px solid ${light ? '#e5e7eb' : '#4b5563'};
}
.rd-bubble .rd-file { color: ${light ? '#1f2329' : '#eef2f1'}; }
.rd-file-name { min-width: 0; flex: 1; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; max-width: 190px; }
.rd-file-size { flex: none; white-space: nowrap; opacity: .7; font-size: 12px; }
.rd-voice { display: flex; flex-direction: column; gap: 2px; min-width: 190px; }
.rd-voice small { font-size: 11px; opacity: .75; }
.rd-reactions { display: flex; flex-wrap: wrap; gap: 4px; }
.rd-reaction {
  display: inline-flex; align-items: center; gap: 4px; padding: 2px 6px; border-radius: 4px;
  background: ${light ? '#f3f4f6' : '#374151'}; border: 1px solid ${light ? '#e5e7eb' : '#4b5563'}; font-size: 12px;
}
.rd-reaction b { font-weight: 600; font-size: 11px; opacity: .8; }
.rd-time { font-size: 11px; color: ${light ? '#939aab' : '#8b91a0'}; display: flex; align-items: center; gap: 6px; }
.rd-edited { opacity: .8; }
.rd-pinned-mark svg { width: 12px; height: 12px; fill: none; stroke: currentColor; stroke-width: 1.8; display: block; }
.rd-state { font-size: 11px; }
.rd-state.is-failed { display: inline-flex; align-items: center; gap: 3px; border: 0; background: transparent; color: #ff4d4f; cursor: pointer; padding: 0; font: inherit; font-size: 11px; }
.rd-state.is-failed svg { width: 12px; height: 12px; fill: none; stroke: currentColor; stroke-width: 2; }
.rd-receipt { display: inline-flex; align-items: center; gap: 3px; font-size: 11px; color: ${light ? '#939aab' : '#8b91a0'}; }
.rd-receipt svg { width: 13px; height: 13px; display: block; }
.rd-receipt.is-read { color: var(--rd-chip-ink, ${questionInk}); }
.rd-sys { align-self: center; font-size: 12px; color: ${light ? '#8c93a3' : '#8b91a0'}; background: ${light ? '#f5f6f8' : '#23262d'}; padding: 3px 8px; border-radius: 4px; }
/* 自动回复角标/气泡跟入口主色走（含白标 --rd-accent），不用写死通语蓝。 */
.rd-auto-badge { display: inline-flex; align-items: center; margin-left: 6px; font-size: 10.5px; font-weight: 600; color: var(--rd-accent-ink, var(--rd-accent, ${accent})); background: color-mix(in srgb, var(--rd-accent, ${accent}) 22%, ${light ? '#ffffff' : '#171b24'}); border-radius: 999px; padding: 1px 7px; vertical-align: middle; }
.rd-bubble.is-auto { background: color-mix(in srgb, var(--rd-accent, ${accent}) 18%, ${light ? '#ffffff' : '#171b24'}); border: 1px solid color-mix(in srgb, var(--rd-accent, ${accent}) 28%, transparent); color: var(--rd-accent-ink, ${light ? '#0c1d40' : '#e8eefc'}); }
.rd-auto-lead { margin: 0 0 8px; font-size: 13.5px; line-height: 1.55; }
.rd-auto-lead:last-child { margin-bottom: 0; }
.rd-auto-steps { list-style: none; margin: 0; padding: 0; }
.rd-auto-steps li { position: relative; padding: 6px 0 6px 16px; font-size: 12.5px; line-height: 1.5; border-top: 1px solid color-mix(in srgb, var(--rd-accent, ${accent}) 14%, transparent); color: var(--rd-accent-ink, ${light ? '#3d4b62' : '#c5d0e8'}); opacity: .92; }
.rd-auto-steps li:first-child { border-top: 0; padding-top: 0; }
.rd-auto-steps li::before { content: ""; position: absolute; left: 0; top: 12px; width: 7px; height: 7px; border-radius: 50%; background: var(--rd-accent, ${accent}); opacity: .55; }
.rd-auto-steps li:first-child::before { top: 6px; }
.rd-row.is-flash .rd-bubble { outline: 2px solid ${accent}88; }
.rd-pinned { display: flex; align-items: center; gap: 8px; margin: 8px 12px 0; padding: 6px 10px; border-radius: 10px; background: ${light ? '#f5f7fb' : '#23262d'}; font-size: 12px; color: ${light ? '#5b6172' : '#a8aebb'}; }
.rd-pinned[hidden] { display: none; }
.rd-pinned-icon svg { width: 14px; height: 14px; fill: none; stroke: currentColor; stroke-width: 1.7; display: block; }
.rd-pinned-body { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.rd-pinned-count { flex: none; opacity: .8; }
.rd-pinned .rd-icon { width: 24px; height: 24px; color: inherit; }
.rd-pinned .rd-icon svg { transform: rotate(-90deg); width: 14px; height: 14px; }
.rd-results { position: absolute; inset: 0; overflow-y: auto; background: ${light ? '#fff' : '#1b1d22'}; z-index: 3; padding: 6px; }
.rd-results[hidden] { display: none; }
.rd-results-head { padding: 8px 10px; font-size: 12px; color: ${light ? '#7a8091' : '#9aa0ad'}; }
.rd-result {
  display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; width: 100%; text-align: left;
  border: 0; background: transparent; padding: 9px 10px; border-radius: 10px; cursor: pointer; font: inherit; color: inherit;
}
.rd-result:hover { background: ${light ? '#f2f5fb' : '#262a32'}; }
.rd-result-main { display: flex; flex-direction: column; gap: 2px; min-width: 0; }
.rd-result-main strong { font-size: 12px; font-weight: 600; color: ${light ? '#7a8091' : '#9aa0ad'}; }
.rd-result-excerpt { font-size: 13px; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
.rd-result mark { background: ${accent}33; color: inherit; border-radius: 3px; padding: 0 2px; }
.rd-result time { font-size: 11px; color: ${light ? '#939aab' : '#8b91a0'}; flex: none; }
.rd-typing { display: flex; align-items: center; gap: 6px; flex-shrink: 0; position: relative; z-index: 5; padding: 6px 16px; background: ${light ? '#ffffff' : '#1e1f24'}; color: ${light ? '#171717' : '#e8eaef'}; font-size: 12px; line-height: 1.4; border-top: 1px solid ${light ? '#E5E8EF' : '#2b2f37'}; }
.rd-typing[hidden] { display: none; }
.rd-typing em { font-style: normal; }
.rd-typing span { width: 6px; height: 6px; border-radius: 50%; background: ${light ? '#646A73' : '#c5cad3'}; animation: rd-bounce 1.2s infinite; }
.rd-typing span:nth-child(2) { animation-delay: .15s; }
.rd-typing span:nth-child(3) { animation-delay: .3s; }
@keyframes rd-bounce { 0%, 60%, 100% { transform: translateY(0); opacity: .5; } 30% { transform: translateY(-4px); opacity: 1; } }
.rd-list { position: absolute; inset: 0; overflow-y: auto; background: ${light ? '#fff' : '#1b1d22'}; z-index: 2; padding: 8px; }
.rd-list[hidden] { display: none; }
.rd-list-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; padding: 8px 10px; font-size: 12px; color: ${light ? '#7a8091' : '#9aa0ad'}; }
.rd-new-chat { border: 0; border-radius: 999px; padding: 4px 10px; font-size: 12px; cursor: pointer; background: ${light ? '#eef3ff' : '#2a3140'}; color: ${accent}; }
.rd-item.is-closed { cursor: default; opacity: .72; }
.rd-item {
  display: flex; align-items: center; justify-content: space-between; gap: 10px; width: 100%; text-align: left;
  border: 0; background: transparent; padding: 10px 12px; border-radius: 12px; cursor: pointer; font: inherit; color: inherit;
}
.rd-item:hover, .rd-item.is-active { background: ${light ? '#f2f5fb' : '#262a32'}; }
.rd-item-main { display: flex; flex-direction: column; min-width: 0; gap: 2px; }
.rd-item-main strong { font-size: 14px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.rd-item-main small { color: ${light ? '#7a8091' : '#9aa0ad'}; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; max-width: 210px; }
.rd-item-meta { display: flex; flex-direction: column; align-items: flex-end; gap: 4px; font-size: 11px; color: ${light ? '#939aab' : '#8b91a0'}; }
.rd-dot { min-width: 18px; height: 18px; border-radius: 999px; background: #ff4d4f; color: #fff; font: 600 11px/18px system-ui; text-align: center; padding: 0 5px; }
.rd-tag { align-self: flex-end; padding: 1px 7px; border-radius: 999px; font: 500 11px/16px var(--rd-font); color: ${light ? '#8a909e' : '#9aa0ad'}; background: ${light ? '#eef1f6' : '#2b303a'}; }
/* 结束条换掉输入栏后，Home 安全区留白必须留在这条上，否则「重新发起」落进指示条。 */
.rd-ended { display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-shrink: 0; padding: 7px 16px calc(7px + env(safe-area-inset-bottom, 0px)); font-size: 12px; line-height: 1.4; color: ${light ? '#8a5a12' : '#f0c98a'}; background: ${light ? '#fff7e8' : '#2a2418'}; }
.rd-ended[hidden] { display: none; }
.rd-begin-new { flex: none; border: 0; border-radius: 999px; padding: 6px 12px; font: 600 12px/1.2 var(--rd-font, system-ui); color: #fff; background: var(--rd-accent, #3370ff); cursor: pointer; }
/* 等待客服接单是一条进行时状态，配色跟企业主色走，加个呼吸点表示「还在跑」而不是卡住。 */
.rd-waiting { flex-shrink: 0; display: flex; align-items: center; gap: 7px; padding: 7px 16px; font-size: 12px; line-height: 1.4; color: ${light ? '#3370ff' : '#9dbaff'}; background: ${light ? '#f0f5ff' : '#1c2334'}; }
.rd-waiting::before { content: ''; width: 6px; height: 6px; border-radius: 50%; background: currentColor; animation: rd-waiting-pulse 1.2s ease-in-out infinite; }
@keyframes rd-waiting-pulse { 0%, 100% { opacity: .25; } 50% { opacity: 1; } }
@media (prefers-reduced-motion: reduce) { .rd-waiting::before { animation: none; } }
/* 单行输入栏格局对齐微信：左语音、中输入框、右「+」；有文字时「+」换成「发送」。配色仍走企业主色与主题。 */
.rd-composer { display: flex; flex-direction: column; border-top: 1px solid ${light ? '#e9edf3' : '#303848'}; background: ${light ? '#ffffff' : '#1e1f24'}; }
.rd-composer[hidden] { display: none; }
.rd-composer-row { display: flex; align-items: flex-end; gap: 8px; padding: 8px; background: ${light ? '#ffffff' : '#1e1f24'}; }
.rd-composer-row .rd-icon { flex: none; width: 44px; height: 44px; padding: 0; border-radius: 8px; background: transparent; color: ${light ? '#646A73' : '#d1d5db'}; }
.rd-composer-row .rd-icon svg { width: 24px; height: 24px; }
.rd-composer-row .rd-icon:hover { background: ${light ? '#f0f3f8' : '#303848'}; color: ${light ? '#646A73' : '#d1d5db'}; }
.rd-tools { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 20px 8px; padding: 22px 16px 16px; background: ${light ? '#f5f6f7' : '#1e1f24'}; border-top: 1px solid ${light ? '#e8ebed' : '#374151'}; }
.rd-tool { display: flex; flex-direction: column; align-items: center; gap: 9px; border: 0; background: transparent; color: inherit; cursor: pointer; font: inherit; font-size: 12px; }
.rd-tool span { display: grid; place-items: center; width: 54px; height: 54px; background: ${light ? '#ffffff' : '#2b3038'}; border-radius: 14px; border: 1px solid ${light ? '#eceeef' : '#374151'}; }
.rd-tool svg { width: 26px; height: 26px; }
.rd-tool:hover span { border-color: ${accent}; }
.rd-upload-status { padding: 4px 16px 10px; font-size: 12px; color: ${accent}; }
.rd-lang-dd { position: relative; display: inline-flex; align-items: center; }
.rd-lang-toggle { display: inline-flex; align-items: center; justify-content: center; gap: 5px; height: 28px; min-width: 30px; padding: 0 8px 0 6px; border: 1px solid ${light ? '#e5e7eb' : '#374151'}; border-radius: 999px; background: transparent; color: ${light ? '#4b5563' : '#d1d5db'}; font: 700 11px/1 var(--rd-font); cursor: pointer; align-self: center; white-space: nowrap; }
.rd-lang-toggle .ks-lang-flag, .rd-lang-item .ks-lang-flag { width: 18px; height: 13.5px; border-radius: 2.5px; flex-shrink: 0; display: block; box-shadow: 0 0 0 1px rgba(15, 23, 42, 0.14); }
.rd-lang-chev { font-size: 10px; opacity: 0.85; line-height: 1; }
.rd-lang-toggle:hover { border-color: ${accent}; color: ${accent}; }
.rd-lang-menu { position: absolute; top: calc(100% + 6px); right: 0; z-index: 40; min-width: 240px; width: max-content; padding: 5px; border-radius: 12px; background: ${light ? '#ffffff' : '#1e2430'}; border: 1px solid ${light ? '#e2e7ff' : '#334155'}; box-shadow: 0 14px 32px rgba(15, 23, 42, 0.18); display: flex; flex-direction: column; gap: 2px; }
.rd-lang-menu[hidden] { display: none; }
.rd-lang-item { width: 100%; border: 0; background: transparent; cursor: pointer; text-align: left; display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 7px 9px; border-radius: 8px; color: ${light ? '#131b2e' : '#f1f5f9'}; font: 500 12.5px/1.2 var(--rd-font); white-space: nowrap; transition: background 0.14s, color 0.14s; }
.rd-lang-item:hover { background: ${light ? '#f4f6ff' : '#2b3344'}; }
.rd-lang-item.is-active { background: ${light ? '#eef2ff' : '#2b3859'}; color: ${light ? '#1d4ed8' : '#93c5fd'}; font-weight: 700; }
.rd-lang-left { display: inline-flex; align-items: center; gap: 8px; white-space: nowrap; }
.rd-lang-sub { font-size: 11px; font-weight: 500; color: ${light ? '#94a3b8' : '#94a3b8'}; white-space: nowrap; }
.rd-lang-item.is-active .rd-lang-sub { color: ${light ? '#3b82f6' : '#93c5fd'}; }
.rd-lang-check { font-size: 12px; font-weight: 700; color: ${light ? '#2563eb' : '#60a5fa'}; opacity: 0; }
.rd-lang-item.is-active .rd-lang-check { opacity: 1; }
.rd-powered { display: flex; justify-content: center; padding: 3px 12px 6px; background: ${light ? '#ffffff' : '#1e1f24'}; }
.rd-powered a { font-size: 11px; color: ${light ? '#94a3b8' : '#64748b'}; text-decoration: none; }
.rd-powered a:hover { color: ${accent}; }
.rd-emojis { flex-shrink: 0; height: 202px; box-sizing: border-box; contain: layout paint; padding: 8px 12px; background: ${light ? '#f5f6f7' : '#1e1f24'}; }
.rd-emoji-tabs { display:flex; gap:8px; margin-bottom:8px; }
.rd-emoji-tabs button { flex:1; border:0; padding:7px 0; border-radius:6px; background:transparent; color:inherit; cursor:pointer; font:inherit; font-size:12px; }
.rd-emoji-tabs button[aria-selected="true"] { background:#e5edff; color:#3370ff; }
.rd-emoji-grid { display:grid; grid-template-columns:repeat(8,minmax(0,1fr)); gap:6px; }
.rd-icon, .rd-emoji, .rd-emoji-tabs button, .rd-tool, .rd-hold { touch-action:manipulation; -webkit-tap-highlight-color:transparent; }
.rd-composer { flex-shrink:0; }
.rd-tools { flex-shrink:0; contain:layout paint; }
.rd-emoji { border: 0; border-radius: 8px; background: transparent; padding: 6px 0; font-size: 24px; cursor: pointer; }
.rd-emoji:hover { background: ${light ? '#e7ebed' : '#374151'}; }
/* 16px 是 iOS 的自动缩放阈值：小于它时聚焦会把整页放大，光标按放大后的坐标绘制，
   表面上就是「点这儿、光标跑到那儿」。宁可字大一点，也不要让浏览器自己缩。 */
.rd-composer-row .rd-input { flex: 1 1 0%; width: 0; min-width: 0; min-height: 44px; max-height: 120px; border: 1px solid ${light ? '#e9edf3' : '#303848'}; border-radius: 8px; background: ${light ? '#ffffff' : '#222733'}; padding: 10px 12px; font-size: 16px; line-height: 20px; }
.rd-composer-row .rd-input:focus { border-color: ${accent}; }
.rd-composer { padding-bottom: env(safe-area-inset-bottom, 0px); }
.rd-panel.is-keyboard .rd-composer { padding-bottom: 0; }
.rd-panel.is-keyboard .rd-ended { padding-bottom: 7px; }
.rd-reply { display: flex; align-items: center; gap: 8px; padding: 8px 16px 0; font-size: 12px; color: ${light ? '#6b7280' : '#9ca3af'}; }
.rd-reply[hidden] { display: none; }
.rd-reply-icon svg { width: 14px; height: 14px; fill: none; stroke: currentColor; stroke-width: 2; display: block; color: ${accent}; }
.rd-reply-body { display: flex; flex-direction: column; min-width: 0; flex: 1; }
.rd-reply-body strong { font-weight: 600; color: ${light ? '#374151' : '#d1d5db'}; }
.rd-reply-body small { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; opacity: .8; }
.rd-reply .rd-icon { width: 24px; height: 24px; color: inherit; }
.rd-reply .rd-icon svg { width: 14px; height: 14px; }
.rd-input {
  overflow-x: hidden; overflow-y: hidden;
  /* 保留长草稿滚动，隐藏右侧滚动条，避免被误认为第二个输入光标。 */
  scrollbar-width: none;
  flex: 1; resize: none; color: inherit; outline: none; font: inherit;
  transition: background-color 0.12s, color 0.12s, border-color 0.12s;
  /* 边框、聚焦主色等外观统一见 .rd-composer-row .rd-input。 */
}
.rd-input::-webkit-scrollbar { width: 0; height: 0; display: none; }
.rd-input::-webkit-scrollbar-button { width: 0; height: 0; display: none; }
.rd-send {
  display: inline-flex; align-items: center; justify-content: center; flex: 0 0 58px; width: 58px; height: 44px;
  border: 0; border-radius: 8px; background: var(--rd-accent, ${accent}); color: var(--rd-accent-ink, ${accentInk}); font: 500 14px/1 var(--rd-font); cursor: pointer;
}
.rd-send:hover:not(:disabled) { filter: brightness(1.05); }
.rd-send svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 2; }
.rd-send:disabled { opacity: .4; cursor: not-allowed; }
.rd-hold {
  display: flex; align-items: center; justify-content: center; flex: 1 1 0%; width: 0; min-width: 0; height: 44px; padding: 0;
  border: 1px solid ${light ? '#e5e6eb' : '#3a4150'}; border-radius: 8px;
  background: ${light ? '#ffffff' : '#2a3140'}; color: ${light ? '#1f2329' : '#eef2f1'};
  font: 500 16px/1 var(--rd-font); cursor: pointer; user-select: none; -webkit-user-select: none;
  -webkit-touch-callout: none; touch-action: none; overscroll-behavior: none;
}
.rd-composer.is-holding .rd-hold { background: var(--rd-accent, ${accent}); border-color: var(--rd-accent, ${accent}); color: var(--rd-accent-ink, ${accentInk}); }
.rd-composer.is-silent .rd-hold { background: #ffb020; border-color: #ffb020; color: #111; }
.rd-composer.is-cancel .rd-hold { background: #fa5151; border-color: #fa5151; color: #fff; }
.rd-voice-mask {
  position: absolute; inset: 0; z-index: 6; display: flex; flex-direction: column; align-items: center;
  justify-content: flex-end; padding: 0 16px 18px; background: rgba(0, 0, 0, .38); pointer-events: none;
}
.rd-voice-mask[hidden] { display: none; }
.rd-voice-card {
  width: 160px; height: 88px; border-radius: 14px; background: var(--rd-accent, ${accent}); color: var(--rd-accent-ink, ${accentInk});
  display: flex; align-items: center; justify-content: center;
}
.rd-voice-mask.is-silent .rd-voice-card { background: #ffb020; color: #111; }
.rd-voice-mask.is-cancel .rd-voice-card { background: #fa5151; color: #fff; }
.rd-voice-mask.is-silent .rd-voice-waves i { animation: none; transform: scaleY(.35); }
.rd-voice-waves { display: flex; align-items: center; justify-content: center; gap: 3px; height: 36px; }
.rd-voice-waves i {
  display: block; width: 3px; height: 16px; border-radius: 2px; background: currentColor; transform-origin: center;
  animation: rd-wave .9s ease-in-out infinite;
}
.rd-voice-waves i:nth-child(2), .rd-voice-waves i:nth-child(8) { animation-delay: .1s; }
.rd-voice-waves i:nth-child(3), .rd-voice-waves i:nth-child(7) { animation-delay: .2s; }
.rd-voice-waves i:nth-child(4), .rd-voice-waves i:nth-child(6) { animation-delay: .3s; }
.rd-voice-waves i:nth-child(5) { animation-delay: .4s; }
.rd-voice-mask.is-live .rd-voice-waves i { animation: none; }
@keyframes rd-wave { 0%, 100% { transform: scaleY(.35); } 50% { transform: scaleY(1.7); } }
.rd-voice-cancel { display: inline-flex; color: inherit; }
.rd-voice-cancel svg { width: 28px; height: 28px; }
.rd-voice-count { font-size: 42px; font-weight: 500; line-height: 1; color: inherit; }
.rd-voice-tip { margin: 16px 0 4px; color: #fff; font-size: 16px; font-weight: 600; text-shadow: 0 1px 2px rgba(0,0,0,.35); }
.rd-voice-toast {
  position: absolute; left: 50%; top: 42%; z-index: 45; transform: translate(-50%, -50%);
  width: max-content; max-width: 220px; padding: 22px 16px 16px; border-radius: 12px;
  background: rgba(28, 28, 28, .82); color: #fff; text-align: center; pointer-events: none;
}
.rd-voice-toast[hidden] { display: none; }
.rd-voice-toast b {
  display: grid; place-items: center; width: 36px; height: 36px; margin: 0 auto 10px;
  border: 2px solid #fff; border-radius: 50%; font-size: 22px; font-weight: 600; line-height: 1;
}
.rd-voice-toast span { display: block; font-size: 14px; line-height: 1.45; }
.rd-rate {
  align-self: center; box-sizing: border-box; width: min(100%, 280px); margin: 2px 0 4px;
  padding: 14px 16px 12px; border-radius: 12px; text-align: center;
  display: flex; flex-direction: column; align-items: center; gap: 8px;
  background: ${light ? '#ffffff' : '#1e1f24'}; border: 1px solid ${light ? '#e9edf3' : '#303848'};
  color: ${light ? '#5b6172' : '#a8aebb'}; font-size: 13px; line-height: 1.45;
}
.rd-rate p { margin: 0; }
.rd-stars { display: inline-flex; gap: 4px; }
.rd-star { border: 0; background: transparent; padding: 6px; cursor: pointer; color: ${light ? '#c9cede' : '#4c525d'}; touch-action: manipulation; -webkit-tap-highlight-color: transparent; }
.rd-star svg { width: 24px; height: 24px; fill: none; stroke: currentColor; stroke-width: 1.6; display: block; }
.rd-rate:not(.is-done) .rd-stars:hover .rd-star svg { fill: #fbbf24; stroke: #fbbf24; }
.rd-rate:not(.is-done) .rd-star:hover ~ .rd-star svg { fill: none; stroke: currentColor; }
.rd-rate.is-done .rd-star { cursor: default; padding: 2px; }
.rd-star.is-on { color: #fbbf24; }
.rd-star.is-on svg { fill: #fbbf24; stroke: #fbbf24; }
@media (max-width: 480px) {
  /* 仅非嵌入浮层用 vw/dvh 铺满手机屏；嵌入态保持上面的 100%。 */
  .rd-panel:not(.is-embedded) { ${side}: 0; bottom: 0; width: 100vw; height: 100vh; height: 100dvh; max-width: none; border-radius: 0; border: 0; }
  .rd-launcher-slot { ${side}: 16px; bottom: calc(16px + var(--kc-bottom-clearance, 0px)); }
}
${light ? `
.rd-panel { color: #1F2329; border-color: #E5E8EF; }
.rd-launcher { position: relative; ${this.#options.launcher === 'bubble' ? `width: 64px; height: 64px; padding: 0; border-radius: 50%; justify-content: center;` : ''} box-shadow: 0 4px 16px ${accent}33; }
${this.#options.launcher === 'bubble' ? '.rd-launcher-label { display: none; }' : ''}
.rd-launcher-icon svg { width: 30px; height: 30px; }
.rd-launcher-badge { background: #F53F3F; top: -2px; right: -2px; border: 2px solid #fff; height: 24px; min-width: 24px; line-height: 20px; }
.rd-panel:not(.is-embedded) { bottom: 96px; height: min(560px, calc(100dvh - 116px)); }
.rd-header { min-height: 64px; padding: 10px 18px; border-color: #E5E8EF; }
.rd-header-main > .rd-avatar { display: none; }
.rd-heading strong { font-size: 17px; }
.rd-subtitle { color: #646A73; font-size: 12px; }
.rd-subtitle.is-online::before { background: #00B42A; width: 7px; height: 7px; }
.rd-service-subtitle { display: none; color: #646A73; font-size: 12px; }
.rd-header-actions { gap: 2px; }
.rd-body, .rd-messages { background: #F5F7FA; }
.rd-messages { gap: 16px; padding: 16px 14px 12px; }
.rd-empty { padding: 12px; border: 1px solid #E5E8EF; border-radius: 12px; background: #fff; box-shadow: 0 2px 6px rgba(31,35,41,.04); gap: 12px; }
.rd-empty .rd-avatar.lg { width: 44px; height: 44px; border-radius: 12px; background: var(--rd-accent, ${accent}); color: var(--rd-accent-ink, ${accentInk}); }
.rd-welcome-body { flex: 1; min-width: 0; }
.rd-welcome-body > strong { font-size: 14px; font-weight: 600; }
.rd-empty p { padding: 0; border: 0; background: transparent; border-radius: 0; max-width: none; color: #646A73; font-size: 13px; line-height: 1.6; margin-top: 3px; }
.rd-welcome-suggestions { margin: 8px 0 0; }
.rd-thread-loading { align-self: center; margin: 28px 0; font-size: 12px; color: #8F959E; }
.rd-guide-title { color: #8F959E; margin-bottom: 6px; }
.rd-channel { border-color: #E5E8EF; padding: 8px 14px; }
.rd-channel-row { gap: 6px; }
/* 芯片铺在浅底上：浅主色用深墨字，深主色可保留品牌色字；勿写死 color:${accent}。 */
.rd-channel-chip { color: var(--rd-chip-ink, ${questionInk}); background: color-mix(in srgb, var(--rd-accent, ${accent}) 18%, #fff); border: 1px solid color-mix(in srgb, var(--rd-accent, ${accent}) 42%, transparent); border-radius: 999px; padding: 4px 10px; font-size: 12px; }
.rd-channel-chip:hover { background: color-mix(in srgb, var(--rd-accent, ${accent}) 28%, #fff); }
.rd-channel-card { border-color: #E5E8EF; border-radius: 10px; }
.rd-row { align-items: flex-start; gap: 8px; }
.rd-avatar.sm { width: 32px; height: 32px; border-radius: 50%; align-self: flex-start; background: color-mix(in srgb, var(--rd-accent, ${accent}) 12%, transparent); color: var(--rd-accent, ${accent}); }
.rd-avatar.sm svg { width: 20px; height: 20px; }
.rd-bubble-group { max-width: calc(100% - 44px); gap: 4px; }
.rd-row.is-mine .rd-bubble-group { max-width: 85%; }
.rd-sender { font-size: 12px; color: #646A73; }
  .rd-ai-badge { display: inline-flex; align-items: center; justify-content: center; margin-left: 6px; padding: 0 6px; height: 15px; font-size: 10px; font-weight: 700; line-height: 1; color: var(--rd-accent-ink, ${accentInk}); background: var(--rd-accent, ${accent}); border-radius: 4px; vertical-align: middle; letter-spacing: .5px; }
  .rd-ai-note { font-size: 11px; color: #8F959E; display: inline-flex; align-items: center; gap: 6px; margin-top: 2px; }
  .rd-handoff-btn { border: 1px solid color-mix(in srgb, var(--rd-accent, ${accent}) 55%, #646A73); color: var(--rd-chip-ink, ${questionInk}); background: color-mix(in srgb, var(--rd-accent, ${accent}) 14%, #fff); border-radius: 999px; padding: 1px 10px; font-size: 11px; line-height: 1.6; cursor: pointer; }
  .rd-handoff-btn:hover { background: var(--rd-accent, ${accent}); color: var(--rd-accent-ink, ${accentInk}); }
.rd-bubble { padding: 9px 12px; border-color: #E5E8EF; border-radius: 4px 12px 12px; color: #1F2329; box-shadow: 0 1px 3px rgba(31,35,41,.02); }
.rd-row.is-mine .rd-bubble { background: var(--rd-accent, ${accent}); color: var(--rd-accent-ink, ${accentInk}); border-color: var(--rd-accent, ${accent}); border-radius: var(--rd-radius, 12px) var(--rd-radius-sm, 4px) var(--rd-radius, 12px) var(--rd-radius, 12px); }
.rd-bubble:has(.rd-image) { padding: 6px; border-radius: 12px; }
.rd-image { margin: 0; }
.rd-image img { border-radius: 8px; min-width: 120px; min-height: 90px; }
.rd-time { color: #8F959E; font-size: 11px; }
.rd-day, .rd-time-separator { align-self: center; color: #8F959E; font-size: 12px; margin: 2px 0; }
/* composer 的格局统一在基础层定义，这里只补浅色主题的占位色。 */
.rd-input::placeholder { color: #8F959E; }
/* iPhone 嵌入：父页 viewport-fit=cover 时 iframe 能读到 safe-area；宿主不垫顶，顶栏必须自己让出，否则与状态栏重叠。 */
.is-embedded .rd-header { position: relative; min-height: 56px; padding: calc(6px + env(safe-area-inset-top, 0px)) 12px 6px; }
.is-embedded .rd-header-main { padding-left: 34px; text-align: left; }
.is-embedded .rd-heading { align-items: flex-start; }
.is-embedded .rd-heading strong { font-size: 18px; }
.is-embedded .rd-service-subtitle { display: block; }
.is-embedded .rd-subtitle { font-size: 11px; }
.is-embedded .rd-header-actions { position: static; }
.is-embedded .rd-page-back { position: absolute; left: 6px; top: calc(50% + env(safe-area-inset-top, 0px) / 2); transform: translateY(-50%); }
.is-embedded .rd-back { display: none; }
.is-embedded .rd-body, .is-embedded .rd-messages { background: #F2F3F5; }
@media (max-width: 480px) {
  .rd-panel:not(.is-embedded) { bottom: 0; height: 100dvh; }
  .rd-panel:not(.is-embedded) .rd-header { min-height: 56px; }
  .rd-messages { padding: 12px; gap: 14px; }
}
` : ''}
/* KitSpry Luminous 浅色系统风格：渐变顶栏、双层白卡输入框、悬浮表情面板与高对比度访客气泡。 */
.rd-panel { border-radius: 20px; border-color: ${light ? '#E2E7FF' : '#303848'}; box-shadow: 0 20px 50px rgba(19, 27, 46, 0.14); }
.rd-panel:not(.is-embedded) { width: 400px; max-width: calc(100vw - 24px); height: 640px; max-height: calc(100dvh - 100px); }
.rd-header { position: relative; flex-shrink: 0; background: ${actionFill}; color: ${accentInk}; padding: 16px 18px; border-bottom: 0; }
.rd-header-main { flex: 1; min-width: 0; }
.rd-header-main > .rd-avatar { display: grid; place-items: center; width: 38px; height: 38px; border-radius: 12px; overflow: hidden; background: rgba(255, 255, 255, 0.92); border: 1px solid rgba(255, 255, 255, 0.36); color: ${accentInk}; flex-shrink: 0; }
.rd-title-row { display: flex; align-items: center; gap: 6px; min-width: 0; max-width: 100%; }
.rd-heading strong { color: ${accentInk}; font-size: 15px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.rd-ai-pill { display: inline-flex; align-items: center; padding: 2px 7px; border-radius: 999px; font: 700 10px/1.2 var(--rd-font); letter-spacing: 0.4px; color: ${accentInk}; background: rgba(255, 255, 255, 0.22); border: 1px solid rgba(255, 255, 255, 0.3); }
.rd-ai-pill[hidden] { display: none; }
.rd-subtitle, .rd-service-subtitle { color: ${accentInk}; font-size: 11px; opacity: .85; }
.rd-header-actions .rd-icon { color: ${accentInk}; background: transparent; }
.rd-header-actions .rd-icon:hover { background: color-mix(in srgb, ${accentInk} 18%, transparent); color: ${accentInk}; }
.rd-header-actions .rd-lang-toggle { color: ${accentInk}; border-color: color-mix(in srgb, ${accentInk} 48%, transparent); background: color-mix(in srgb, ${accentInk} 12%, transparent); }
.rd-header-actions .rd-lang-toggle:hover { color: ${accentInk}; border-color: ${accentInk}; background: color-mix(in srgb, ${accentInk} 24%, transparent); }
.rd-header .rd-page-back { color: ${accentInk}; }
.rd-body, .rd-messages { background: ${light ? '#FAF8FF' : '#171B24'}; }
.rd-messages { padding: 18px 16px; gap: 18px; }
.rd-empty { background: ${light ? '#FFFFFF' : '#222733'}; border-color: ${light ? '#E2E7FF' : '#303848'}; border-radius: 16px; box-shadow: 0 4px 16px rgba(19, 27, 46, 0.05); padding: 16px; }
.rd-bubble { background: ${light ? '#FFFFFF' : '#2A2F38'}; padding: 12px 15px; border-color: ${light ? '#E2E7FF' : '#303848'}; box-shadow: 0 2px 8px rgba(19, 27, 46, 0.04); border-radius: 4px 16px 16px 16px; }
.rd-row.is-mine .rd-bubble { background: ${accent}; color: ${accentInk}; border-color: ${accent}; border-radius: 16px 4px 16px 16px; box-shadow: 0 4px 14px color-mix(in srgb, ${accent} 24%, transparent); }
.rd-avatar.sm { border-radius: 10px; }
.rd-composer { position: relative; border-top: 0; background: ${light ? '#FAF8FF' : '#1E1F24'}; padding: 8px 14px calc(10px + env(safe-area-inset-bottom, 0px)); }
.rd-composer-card { background: ${light ? '#FFFFFF' : '#222733'}; border: 1px solid ${light ? '#E2E7FF' : '#303848'}; border-radius: 16px; padding: 10px 12px 8px; box-shadow: 0 4px 16px rgba(19, 27, 46, 0.06); }
.rd-composer-top { display: flex; align-items: stretch; }
.rd-composer-top .rd-input { flex: 1 1 0%; width: 100%; min-width: 0; min-height: 44px; max-height: 120px; border: 0; background: transparent; padding: 2px 2px 6px; font-size: 14px; line-height: 1.5; color: ${light ? '#131B2E' : '#F3F4F6'}; resize: none; outline: none; }
.rd-composer-top .rd-input::placeholder { color: #8F959E; font-size: 14px; line-height: 1.5; }
.rd-composer-top .rd-hold { flex: 1 1 0%; width: 100%; min-height: 44px; border-radius: 12px; }
.rd-composer-bar { display: flex; align-items: center; justify-content: space-between; gap: 8px; padding-top: 6px; border-top: 1px solid ${light ? '#F2F3FF' : '#2E3440'}; }
.rd-composer-tools { display: flex; align-items: center; gap: 4px; }
.rd-tool-btn { width: 34px; height: 34px; border: 0; border-radius: 10px; background: transparent; color: ${light ? '#646A73' : '#9CA3AF'}; display: inline-flex; align-items: center; justify-content: center; cursor: pointer; transition: background .15s, color .15s; padding: 0; touch-action: manipulation; -webkit-tap-highlight-color: transparent; }
.rd-tool-btn svg { width: 20px; height: 20px; }
.rd-tool-btn:hover, .rd-tool-btn[aria-expanded="true"] { background: ${light ? '#EEF0FF' : '#303848'}; color: ${accent}; }
.rd-send { display: inline-flex; align-items: center; justify-content: center; gap: 5px; width: auto; min-width: 68px; height: 34px; padding: 0 14px; white-space: nowrap; flex-shrink: 0; border: 0; border-radius: 999px; background: ${actionFill}; color: ${accentInk}; font: 600 13px/1 var(--rd-font); cursor: pointer; box-shadow: none; transition: opacity .15s, transform .15s; }
.rd-send[hidden] { display: none; }
.rd-send:disabled { opacity: 0.45; cursor: default; box-shadow: none; }
.rd-panel button:focus-visible { outline: 2px solid currentColor; outline-offset: 2px; }
.rd-emojis { position: absolute; bottom: calc(var(--rd-composer-h, 112px) + 8px); left: 14px; right: 14px; height: auto; max-height: 296px; overflow-y: auto; padding: 12px; border-radius: 16px; background: ${light ? '#FFFFFF' : '#222733'}; border: 1px solid ${light ? '#E2E7FF' : '#303848'}; box-shadow: 0 16px 36px rgba(19, 27, 46, 0.14); z-index: 20; }
.rd-emojis[hidden] { display: none; }
.rd-emoji-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; font-size: 12px; font-weight: 600; color: ${light ? '#131B2E' : '#F3F4F6'}; }
.rd-emoji-head small { font-size: 11px; font-weight: 400; color: #8F959E; }
.rd-emoji-frequent { padding: 6px 8px; margin-bottom: 8px; border-radius: 12px; background: ${light ? '#FAF8FF' : '#1A1E29'}; }
.rd-emoji-freq-label { display: block; font-size: 11px; color: #8F959E; margin-bottom: 4px; }
.rd-emoji-freq-row { display: grid; grid-template-columns: repeat(8, minmax(0, 1fr)); gap: 4px; }
.rd-emoji-tabs { display: flex; gap: 6px; margin-bottom: 8px; }
.rd-emoji-tabs button { flex: 1; border: 0; padding: 6px 0; border-radius: 999px; background: transparent; color: ${light ? '#646A73' : '#9CA3AF'}; cursor: pointer; font: inherit; font-size: 12px; }
.rd-emoji-tabs button[aria-selected="true"] { background: ${light ? '#EEF0FF' : '#303848'}; color: ${accent}; font-weight: 600; }
.rd-emoji { font-size: 20px; padding: 5px 0; border-radius: 8px; }
.rd-powered { background: transparent; padding: 6px 8px 0; }
.is-embedded.rd-panel { border-radius: 0; }
/* PC 嵌入必须压过前面的 400px 浮层，否则宽屏里仍是一扇手机窗，返回键也会留在顶栏左侧。 */
.rd-panel.is-embedded.is-desktop {
  top: 0; right: 0; bottom: 0; left: 0; width: 100%; max-width: none; height: 100%; max-height: none;
  border: 0; border-radius: 0; box-shadow: none;
}
/* 写在嵌入手机顶栏之后，否则安全区和居中标题会把桌面页又收成手机窗口。 */
.is-desktop .rd-page-back,
.is-embedded.is-desktop .rd-back { display: none !important; }
.is-embedded.is-desktop .rd-header {
  position: relative; min-height: 56px; padding: 12px 20px;
}
.is-embedded.is-desktop .rd-header-main { padding-left: 0; }
.is-embedded.is-desktop .rd-heading { align-items: flex-start; }
.is-embedded.is-desktop .rd-heading strong { font-size: 16px; }
.is-embedded.is-desktop .rd-header-actions { position: static; top: auto; right: auto; }
.is-embedded.is-desktop .rd-messages { padding: 24px 32px 16px; }
.is-embedded.is-desktop .rd-bubble-group,
.is-embedded.is-desktop .rd-row.is-mine .rd-bubble-group { max-width: min(720px, 72%); }
.is-embedded.is-desktop .rd-composer { padding: 10px 24px 14px; }
.is-embedded.is-desktop .rd-empty { max-width: 720px; }
/* 官方技术支持：机器人按原比例显示，保留商户独立配置的头像与主题。 */
.is-keenchat-support.is-desktop,
.is-keenchat-support.is-desktop .rd-body,
.is-keenchat-support.is-desktop .rd-messages { background: ${light ? '#FAF8FF' : '#1E1F24'}; }
.is-keenchat-support .rd-row.is-theirs .rd-bubble,
.is-keenchat-support .rd-auto-steps li { color: ${light ? '#202633' : '#F4F6FC'}; }
.is-keenchat-support .rd-auto-badge { color: ${light ? '#4430A5' : '#E5E3FF'}; }
.is-keenchat-support .rd-mascot { object-fit: contain; border-radius: 0; }
.is-keenchat-support .rd-empty { flex: none; gap: 12px; padding: 16px; align-items: center; }
.is-keenchat-support .rd-empty .rd-avatar.lg {
  width: 54px; height: 68px; background: transparent; border-radius: 0; align-self: flex-start;
}
.is-keenchat-support .rd-welcome-body { overflow-wrap: anywhere; }
.is-keenchat-support .rd-welcome-body > strong {
  display: block; color: ${light ? '#202633' : '#F4F6FC'}; line-height: 1.5; text-wrap: balance;
}
.is-keenchat-support .rd-welcome-body > p { margin-top: 5px; color: ${light ? '#586479' : '#C4CDE0'}; }
.is-keenchat-support.is-desktop .rd-messages { padding: 16px; }
.is-keenchat-support.is-desktop .rd-composer { padding: 10px 16px 16px; }
.is-keenchat-support.is-desktop .rd-service-subtitle { display: none; }
.is-keenchat-support .rd-avatar.sm { background: transparent; }
@media (max-width: 400px) {
  .is-embedded.is-desktop .rd-header { padding: 10px 12px; }
  .is-keenchat-support.is-desktop .rd-messages { padding: 12px; }
  .is-keenchat-support .rd-empty { padding: 12px; gap: 10px; }
  .is-keenchat-support .rd-empty .rd-avatar.lg { width: 44px; height: 56px; }
}
/* Offline quick-entry bar & Luminous offline ticket card. */
.rd-offline-bar {
  display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-shrink: 0;
  padding: 8px 14px; font-size: 12px; line-height: 1.4;
  background: ${light ? '#F5F3FF' : '#222736'};
  color: ${light ? '#4C1D95' : '#DDD6FE'};
  border-top: 1px solid ${light ? '#E2E7FF' : '#303848'};
}
.rd-offline-bar[hidden] { display: none; }
.rd-offline-bar-text { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.rd-offline-ticket-btn {
  flex: none; border: 0; border-radius: 999px; padding: 5px 12px; cursor: pointer;
  font: 600 12px/1.2 var(--rd-font); white-space: nowrap;
  background: linear-gradient(135deg, ${accent} 0%, #7928CA 100%);
  color: ${accentInk}; box-shadow: 0 3px 10px color-mix(in srgb, ${accent} 26%, transparent);
}
.rd-offline-ticket-btn:hover { filter: brightness(1.06); }
.rd-ticket-view {
  position: absolute; inset: 0; z-index: 12; overflow-y: auto; padding: 16px;
  background: ${light ? '#FAF8FF' : '#171B24'};
  display: flex; flex-direction: column; align-items: center; justify-content: flex-start;
}
.rd-ticket-view[hidden] { display: none; }
.rd-ticket-card {
  width: 100%; max-width: 368px; border-radius: 16px; padding: 18px;
  background: ${light ? '#FFFFFF' : '#222733'};
  border: 1px solid ${light ? '#E2E7FF' : '#303848'};
  box-shadow: 0 10px 28px rgba(19, 27, 46, 0.08);
  display: flex; flex-direction: column; gap: 12px;
}
.rd-ticket-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; }
.rd-ticket-card h3 { margin: 0; font-size: 16px; font-weight: 700; color: ${light ? '#131B2E' : '#F8FAFC'}; }
.rd-ticket-desc { margin: 4px 0 0; font-size: 12.5px; line-height: 1.5; color: ${light ? '#646A73' : '#94A3B8'}; }
.rd-ticket-close {
  flex: none; width: 30px; height: 30px; border: 0; border-radius: 8px; padding: 0;
  background: transparent; color: ${light ? '#646A73' : '#94A3B8'}; cursor: pointer;
  display: inline-flex; align-items: center; justify-content: center;
}
.rd-ticket-close:hover { background: ${light ? '#F2F3FF' : '#303848'}; color: ${accent}; }
.rd-ticket-close svg { width: 16px; height: 16px; }
.rd-ticket-error {
  padding: 8px 12px; border-radius: 10px; font-size: 12px; line-height: 1.45;
  background: ${light ? '#FEF2F2' : '#3B1D22'}; color: ${light ? '#DC2626' : '#FCA5A5'};
  border: 1px solid ${light ? '#FECACA' : '#7F1D1D'};
}
.rd-ticket-field { display: flex; flex-direction: column; gap: 5px; font-size: 12px; font-weight: 600; color: ${light ? '#334155' : '#CBD5E1'}; }
.rd-ticket-field b { color: #EF4444; font-weight: 600; }
.rd-ticket-field input, .rd-ticket-field textarea {
  width: 100%; border-radius: 10px; padding: 9px 12px; font: 400 13.5px/1.45 var(--rd-font);
  border: 1px solid ${light ? '#E2E7FF' : '#334155'};
  background: ${light ? '#FAF8FF' : '#171B24'}; color: ${light ? '#131B2E' : '#F1F5F9'};
  outline: none; transition: border-color .15s, background-color .15s;
}
.rd-ticket-field textarea { resize: vertical; min-height: 76px; }
.rd-ticket-field input:focus, .rd-ticket-field textarea:focus {
  border-color: ${accent}; background: ${light ? '#FFFFFF' : '#1E2430'};
}
.rd-ticket-actions { display: flex; flex-direction: column; gap: 8px; margin-top: 2px; }
.rd-ticket-submit {
  display: inline-flex; align-items: center; justify-content: center; gap: 8px;
  width: 100%; height: 40px; border: 0; border-radius: 999px; cursor: pointer;
  font: 600 14px/1 var(--rd-font); color: ${accentInk};
  background: ${actionFill};
  box-shadow: none;
}
.rd-ticket-submit:hover:not(:disabled) { filter: brightness(1.05); }
.rd-ticket-submit:disabled { opacity: .65; cursor: default; }
.rd-ticket-secondary {
  width: 100%; height: 36px; border-radius: 10px; cursor: pointer;
  font: 500 13px/1 var(--rd-font);
  border: 1px solid ${light ? '#E2E7FF' : '#334155'};
  background: transparent; color: ${light ? '#475569' : '#CBD5E1'};
}
.rd-ticket-secondary:hover:not(:disabled) { background: ${light ? '#F4F6FF' : '#2B3344'}; }
.rd-ticket-spinner {
  width: 14px; height: 14px; border-radius: 50%;
  border: 2px solid color-mix(in srgb, ${accentInk} 35%, transparent);
  border-top-color: ${accentInk}; animation: rd-spin .7s linear infinite;
}
@keyframes rd-spin { to { transform: rotate(360deg); } }
.rd-ticket-success { align-items: center; text-align: center; padding: 24px 18px; }
.rd-ticket-success-badge {
  width: 48px; height: 48px; border-radius: 16px; display: grid; place-items: center;
  font-size: 22px; font-weight: 700; color: #FFFFFF;
  background: linear-gradient(135deg, #10B981 0%, #059669 100%);
  box-shadow: 0 8px 20px rgba(16, 185, 129, 0.28);
}
.rd-ticket-no-box {
  width: 100%; display: flex; align-items: center; justify-content: space-between; gap: 10px;
  padding: 10px 14px; border-radius: 12px;
  background: ${light ? '#FAF8FF' : '#171B24'};
  border: 1px dashed ${light ? '#C7D2FE' : '#475569'};
  font-size: 12.5px; color: ${light ? '#64748B' : '#94A3B8'};
}
.rd-ticket-no-box strong {
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 14px;
  color: ${light ? '#4F46E5' : '#A5B4FC'}; letter-spacing: 0.4px;
}
.rd-ticket-success .rd-ticket-actions { width: 100%; margin-top: 6px; }
@media (max-width: 480px) { .rd-panel:not(.is-embedded) { width: 100vw; height: 100dvh; max-width: none; max-height: none; border-radius: 0; } .rd-header { padding: 14px 16px; } }
/* 浮窗固定 400px。标题、语言切换与窗口按钮各自保留可点击空间。 */
.rd-panel:not(.is-embedded) .rd-lang-menu { right: -60px; }
.rd-panel:not(.is-embedded) .rd-header { gap: 6px; padding: 12px; }
.rd-panel:not(.is-embedded) .rd-header-main { gap: 8px; }
.rd-panel:not(.is-embedded) .rd-header-actions { gap: 2px; }
.rd-panel:not(.is-embedded) .rd-lang-toggle span:not(.rd-lang-chev) { display: none; }
@media (max-width: 480px) {
  .rd-panel .rd-header, .rd-panel .rd-header-main { gap: 6px; }
  .rd-panel .rd-header-actions { gap: 2px; }
  .rd-panel .rd-heading strong { font-size: 14px; }
  .rd-panel .rd-lang-toggle span:not(.rd-lang-chev),
  .is-embedded .rd-service-subtitle { display: none; }
  .rd-panel .rd-header-main > .rd-avatar { width: 32px; height: 32px; border-radius: 10px; }
}
@media (max-width: 360px) {
  .rd-panel:not(.is-embedded) .rd-minimize { display: none; }
  .rd-panel:not(.is-embedded) .rd-lang-menu { right: -30px; }
  .rd-panel .rd-heading strong { font-size: 13px; }
  .rd-panel .rd-lang-toggle { gap: 3px; padding: 0 4px; }
}
`;
  }
}
